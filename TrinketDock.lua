-- TrinketDock
-- Copyright (c) 2026 Bencepo. All rights reserved.
--
-- Two secure use buttons for the trinket slots (13, 14). Hovering one out of combat opens a flyout
-- with the trinkets in the bags: left click equips to the top slot, right click to the bottom slot.
-- Lightweight on purpose: the bags are read only when the flyout opens, and the only events are
-- trinket equipment changes and item cooldowns. Nothing runs when combat starts or ends.

local ADDON, ns = ...
local pairs, ipairs, next, type, tonumber, pcall, wipe = pairs, ipairs, next, type, tonumber, pcall, wipe
local ceil, min = math.ceil, math.min
local format = format
local L = ns.L

local VERSION = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") or ""
if VERSION:find("@") then VERSION = "dev" end
local BUG_URL = "https://github.com/Bencepo/TrinketDock/issues/new/choose"
local PREFIX = "|cff4fc3f7TrinketDock:|r "

local BLUE = { 0.31, 0.76, 0.97 } -- TrinketDock's accent (PREFIX in chat too)
local SLOTS = { 13, 14 }
local SIZE = 36
local EMPTY_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket"

local DEFAULTS = {
	scale = 1,
	locked = false,
	vertical = false,
	direction = "UP",
	columns = 2,        -- flyout columns; 2+ opens centred over the whole dock
	tooltips = true,
	hidden = false,
	minimap = {},       -- LibDBIcon position and hide flag
	border = false,     -- thin frame around the dock
	background = false, -- dark background behind the dock
	alpha = 100,        -- opacity of the whole dock in percent (0 = invisible, still clickable)
	borderColor = { 0.239, 0.188, 0.118 },  -- r, g, b of the frame (logo family)
	bgColor = { 0.067, 0.055, 0.043, 0.85 }, -- r, g, b, a of the background
	btnShape = "square", -- trinket buttons: "square", "rounded" or "round"
	btnEdge = true,      -- frame line around each button
	btnWell = true,      -- dark well behind each icon
	btnHover = true,     -- accent colour on hover
	cdNumbers = true,    -- countdown numbers on the cooldown swipe
	gap = 4,             -- space between the buttons and in the flyout
	pad = 4,             -- how far frame and background reach around the buttons
	rules = {},          -- swap rules: [key] = { on, [13] = itemID, [14] = itemID }
	ruleSwap = {},       -- ["Name - Realm"][slot]: what a rule put on and what goes back
	-- btnEdgeColor, btnHoverColor: { r, g, b } once picked; nil = colours of the style
}

local db
local ruleSwap -- this character's part of db.ruleSwap: what the swap rules put on
local dock, flyout, settingsWin, events, LDBIcon
local buttons, flyButtons = {}, {}
local queue = {}                -- [13|14] = { link, icon }: swap waiting for the end of combat
local pendingLayout = false
local editMode = false          -- the game's Edit Mode is open: the dock shows and moves there
local dragging = false
local dropPending = false       -- a Shift-drag let go in combat: stopped and saved after combat
local queueDeferred = false
local rulesPending = false      -- a swap rule waits for the end of combat, a cast or death

BINDING_HEADER_TRINKETDOCK = "TrinketDock"
_G["BINDING_NAME_CLICK TrinketDockButton1:LeftButton"] = L["Use top trinket"]
_G["BINDING_NAME_CLICK TrinketDockButton2:LeftButton"] = L["Use bottom trinket"]

---------------------------------------------------------------------------
-- Bags and equipping
---------------------------------------------------------------------------

local bagList, bagPool = {}, {}

local function BagTrinkets()
	wipe(bagList)
	local n = 0
	local getID = C_Container.GetContainerItemID
	local getLink = C_Container.GetContainerItemLink
	local getIcon = C_Item.GetItemIconByID
	local getInfo = C_Item.GetItemInfoInstant
	for bag = 0, 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local itemID = getID(bag, slot)
			if itemID and select(4, getInfo(itemID)) == "INVTYPE_TRINKET" then
				local link = getLink(bag, slot)
				local icon = getIcon(itemID)
				if not icon then
					local info = C_Container.GetContainerItemInfo(bag, slot)
					icon = info and info.iconFileID
				end
				n = n + 1
				local e = bagPool[n]
				if not e then
					e = {}
					bagPool[n] = e
				end
				e.bag, e.slot, e.icon, e.link = bag, slot, icon, link
				bagList[n] = e
			end
		end
	end
	return bagList
end

-- By link, or with link nil by item ID (swap rules).
local function FindInBags(link, itemID)
	local getLink, getID = C_Container.GetContainerItemLink, C_Container.GetContainerItemID
	for bag = 0, 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			if link and getLink(bag, slot) == link or not link and getID(bag, slot) == itemID then return bag, slot end
		end
	end
end

local function SwapNow(bag, slot, invSlot)
	ClearCursor()
	C_Container.PickupContainerItem(bag, slot)
	PickupInventoryItem(invSlot)
	ClearCursor()
end

local UpdateQueue -- defined with the dock
local RunQueue

-- Registered only while a swap waits outside combat: the end of a cast, alive again.
-- true: a unit event of the player.
local WAIT_EVENTS = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
	PLAYER_ALIVE = false, PLAYER_UNGHOST = false }

local function SetQueueDeferEvents(on)
	if queueDeferred == on or not events then return end
	queueDeferred = on
	for event, unit in pairs(WAIT_EVENTS) do
		if not on then events:UnregisterEvent(event)
		elseif unit then events:RegisterUnitEvent(event, "player")
		else events:RegisterEvent(event) end
	end
end

local issecret = issecretvalue or function() return false end

-- The unit's cast or channel name; one the game hides (secret, Retail) is a cast too.
local function Busy(name) return issecret(name) or name ~= nil end

-- Why a swap has to wait, or nil: in combat equipping is not allowed, while dead it fails, and
-- during a cast it would cancel the cast (a mount, for example).
local WAIT_TEXT = {
	combat = L["In combat: queued, swapped when combat ends"],
	dead = L["Dead: queued, swapped when you are alive again"],
	cast = L["Casting: queued, swapped when the cast ends"],
}
local function QueueReason()
	if InCombatLockdown() then return "combat" end
	if UnitIsDeadOrGhost("player") then return "dead" end
	if Busy((UnitCastingInfo("player"))) or Busy((UnitChannelInfo("player"))) then return "cast" end
end

-- In combat, while dead or while casting, the swap is queued and done as soon as that ends;
-- the same click again cancels it.
local function Equip(entry, invSlot)
	if QueueReason() then
		local q = queue[invSlot]
		if q and q.link == entry.link then
			queue[invSlot] = nil
		else
			queue[invSlot] = { link = entry.link, icon = entry.icon }
			local other = invSlot == 13 and 14 or 13
			if queue[other] and queue[other].link == entry.link then queue[other] = nil end
		end
		UpdateQueue()
		-- out of combat, RunQueue waits for the cast to end (UNIT_SPELLCAST_STOP) or for the player
		-- to be alive again (PLAYER_ALIVE, PLAYER_UNGHOST) and swaps then
		if not InCombatLockdown() then RunQueue() end
		return
	end
	local bag, slot = entry.bag, entry.slot
	if C_Container.GetContainerItemLink(bag, slot) ~= entry.link then
		bag, slot = FindInBags(entry.link)
	end
	if bag then SwapNow(bag, slot, invSlot) end
end

RunQueue = function()
	if InCombatLockdown() or not next(queue) then return end
	if QueueReason() then
		SetQueueDeferEvents(true)
		return
	end
	SetQueueDeferEvents(false)
	for _, invSlot in ipairs(SLOTS) do
		local q = queue[invSlot]
		if q then
			queue[invSlot] = nil
			local bag, slot = FindInBags(q.link)
			if bag then SwapNow(bag, slot, invSlot) end
		end
	end
	UpdateQueue()
end

---------------------------------------------------------------------------
-- Swap rules: a chosen trinket while a condition holds (mounted, rested), the one worn before
-- back when it ends. Only the events of switched-on rules are registered; the bags are read
-- only when a swap is due. In combat, dead or casting they wait like the swap queue.
-- db.rules[key] = { on = bool, [13] = itemID, [14] = itemID }
-- db.ruleSwap["Name - Realm"][slot] = { rule = key, put = itemID, back = link worn before,
-- manual = true once the player changed the slot by hand: no swap back then }
---------------------------------------------------------------------------

-- In priority order: the first rule that holds and has a trinket for a slot wins.
local RULES = {
	{ key = "mount", event = "PLAYER_MOUNT_DISPLAY_CHANGED", holds = function() return IsMounted() end },
	{ key = "rest", event = "PLAYER_UPDATE_RESTING", holds = function() return IsResting() end },
}
local RULE_EVENTS = {}
for _, r in ipairs(RULES) do RULE_EVENTS[r.event] = true end

local function RuleFor(invSlot)
	for _, r in ipairs(RULES) do
		local cfg = db.rules[r.key]
		if cfg and cfg.on and cfg[invSlot] and r.holds() then return r.key, cfg[invSlot] end
	end
end

-- Compares what should be worn with what is worn. When a swap cannot happen now (combat, dead,
-- casting), it runs again once that ends, so a condition that ended meanwhile swaps nothing.
local function ApplyRules()
	if not db then return end
	if QueueReason() then
		rulesPending = true
		if not InCombatLockdown() then SetQueueDeferEvents(true) end
		return
	end
	rulesPending = false
	for _, invSlot in ipairs(SLOTS) do
		local key, itemID = RuleFor(invSlot)
		local st = ruleSwap[invSlot]
		local cur = GetInventoryItemID("player", invSlot)
		if key then
			if st and (st.manual or cur == itemID) then
				st.rule = key -- the player's own choice, or the right one already on
			elseif cur ~= itemID then
				local bag, slot = FindInBags(nil, itemID)
				if bag then
					ruleSwap[invSlot] = { rule = key, put = itemID,
						back = st and st.back or GetInventoryItemLink("player", invSlot) }
					SwapNow(bag, slot, invSlot)
				end
			end
		elseif st then
			ruleSwap[invSlot] = nil
			if not st.manual and st.back and cur == st.put then
				local bag, slot = FindInBags(st.back)
				if bag then SwapNow(bag, slot, invSlot) end
			end
		end
	end
end

-- A trinket slot changed: anything but the rule's own trinket is the player's choice.
local function RuleSlotChanged(invSlot)
	local st = ruleSwap and ruleSwap[invSlot]
	if not st or st.manual then return end
	if GetInventoryItemID("player", invSlot) ~= st.put then st.manual = true end
end

local function RegisterRuleEvents()
	for _, r in ipairs(RULES) do
		local cfg = db.rules[r.key]
		if cfg and cfg.on then events:RegisterEvent(r.event) else events:UnregisterEvent(r.event) end
	end
end

-- Values the game hides (secret) cannot be compared: they go to the cooldown frame unchecked,
-- which takes them as they are. Otherwise a swipe under 1.5 s (the global cooldown) is left out.
local function SetCooldown(cd, start, duration, enable)
	if issecret(start) or issecret(duration) or issecret(enable) then
		if not pcall(cd.SetCooldown, cd, start, duration) then cd:Clear() end
		return
	end
	if start and duration and duration > 1.5 and (enable == 1 or enable == true) then
		cd:SetCooldown(start, duration)
	else
		cd:Clear()
	end
end

---------------------------------------------------------------------------
-- Dock
---------------------------------------------------------------------------

local Layout, HideFlyout

local function SlotEquipped(slot)
	return GetInventoryItemID("player", slot) ~= nil or GetInventoryItemTexture("player", slot) ~= nil
end

local function UpdateButton(b)
	local id = GetInventoryItemID("player", b.slot)
	local tex = GetInventoryItemTexture("player", b.slot) or (id and C_Item.GetItemIconByID(id))
	local equipped = SlotEquipped(b.slot)
	b.icon:SetTexture(tex or EMPTY_ICON)
	b.icon:SetDesaturated(not tex)
	SetCooldown(b.cd, GetInventoryItemCooldown("player", b.slot))
	if b.equipped ~= equipped then
		b.equipped = equipped
		Layout()
	end
end

local function UpdateCooldowns()
	for _, b in ipairs(buttons) do
		SetCooldown(b.cd, GetInventoryItemCooldown("player", b.slot))
	end
end

local function UpdateAll()
	for _, b in ipairs(buttons) do UpdateButton(b) end
end

-- Small icon in the corner of a dock button: the trinket queued for that slot.
function UpdateQueue()
	for _, b in ipairs(buttons) do
		local q = queue[b.slot]
		b.queued:SetShown(q ~= nil)
		b.queuedBorder:SetShown(q ~= nil)
		if q then b.queued:SetTexture(q.icon) end
	end
	for _, fb in ipairs(flyButtons) do
		if fb:IsShown() and fb.entry then
			local link = fb.entry.link
			fb.mark:SetShown((queue[13] ~= nil and queue[13].link == link) or (queue[14] ~= nil and queue[14].link == link))
		end
	end
end

-- Secure buttons cannot be moved, scaled or hidden in combat: the change waits for combat to end.
Layout = function()
	if not dock then return end
	if InCombatLockdown() then
		pendingLayout = true
		return
	end
	pendingLayout = false
	dock:SetScale(db.scale)
	local shown = 0
	local prev
	for _, b in ipairs(buttons) do
		local eq = SlotEquipped(b.slot)
		b.equipped = eq
		local show = editMode or eq
		b:ClearAllPoints()
		if show then
			shown = shown + 1
			if not prev then
				b:SetPoint("TOPLEFT", dock, "TOPLEFT", 0, 0)
			elseif db.vertical then
				b:SetPoint("TOP", prev, "BOTTOM", 0, -db.gap)
			else
				b:SetPoint("LEFT", prev, "RIGHT", db.gap, 0)
			end
			prev = b
		end
		b:SetShown(show)
	end
	local n = math.max(shown, 1)
	local len = SIZE * n + db.gap * (n - 1)
	if db.vertical then dock:SetSize(SIZE, len) else dock:SetSize(len, SIZE) end
	dock:ClearAllPoints()
	local p = db.point
	if p then dock:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else dock:SetPoint("CENTER", UIParent, "CENTER", 0, -200) end
	local visible = (not db.hidden and shown > 0) or editMode
	if not visible then HideFlyout() end
	dock:SetShown(visible)
end

-- Frame, background and opacity. None of it is protected, so it also applies in combat.
local WHITE = "Interface\\Buttons\\WHITE8x8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
-- Nine pieces of one shape picture (corners kept, sides stretched), so the frame and background
-- of the dock follow the button shape at any dock size.
local ART = "Interface\\AddOns\\TrinketDock\\Libs\\BencepoUI\\art\\"
local function Slices(parent, layer)
	local t = {}
	for i = 1, 9 do t[i] = parent:CreateTexture(nil, layer) end
	function t:Set(file, cut, size, r, g, b, a)
		local x = { 0, cut, 1 - cut, 1 }
		local pos = { { "TOPLEFT", 0, 0 }, { "TOP", 1, 0 }, { "TOPRIGHT", 2, 0 },
			{ "LEFT", 0, 1 }, { "CENTER", 1, 1 }, { "RIGHT", 2, 1 },
			{ "BOTTOMLEFT", 0, 2 }, { "BOTTOM", 1, 2 }, { "BOTTOMRIGHT", 2, 2 } }
		for i, p in ipairs(pos) do
			local tex, col, row = self[i], p[2], p[3]
			tex:SetTexture(file)
			tex:SetTexCoord(x[col + 1], x[col + 2], x[row + 1], x[row + 2])
			tex:SetVertexColor(r, g, b, a)
			tex:ClearAllPoints()
			-- corners keep their size, sides and centre fill the space between them
			local x1 = col == 0 and 0 or (col == 1 and size or nil)
			local x2 = col == 2 and 0 or (col == 1 and -size or nil)
			local y1 = row == 0 and 0 or (row == 1 and -size or nil)
			local y2 = row == 2 and 0 or (row == 1 and size or nil)
			if x1 and y1 then tex:SetPoint("TOPLEFT", parent, "TOPLEFT", x1, y1) end
			if x2 and y2 then tex:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", x2, y2) end
			if x1 and y2 and not (x2 and y1) then tex:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x1, y2) end
			if x2 and y1 and not (x1 and y2) then tex:SetPoint("TOPRIGHT", parent, "TOPRIGHT", x2, y1) end
			if col ~= 1 then tex:SetWidth(size) end
			if row ~= 1 then tex:SetHeight(size) end
			tex:Show()
		end
	end
	function t:Hide() for i = 1, 9 do self[i]:Hide() end end
	return t
end

local function ApplyLook()
	if not dock then return end
	local bg, c, f = dock.bg, db.bgColor, db.borderColor
	-- the dock takes the shape of the buttons (logo styles only; Blizzard keeps the square)
	local shape = db.style ~= "blizzard" and db.btnShape or "square"
	local pad = tonumber(db.pad) or 4
	bg:ClearAllPoints()
	bg:SetPoint("TOPLEFT", -pad, pad)
	bg:SetPoint("BOTTOMRIGHT", pad, -pad)
	local square = shape == "square"
	bg:SetBackdropColor(c[1], c[2], c[3], (square and db.background) and (c[4] or 0.85) or 0)
	bg:SetBackdropBorderColor(f[1], f[2], f[3], (square and db.border) and 1 or 0)
	if not square then
		bg.fill = bg.fill or Slices(bg, "BACKGROUND")
		bg.line = bg.line or Slices(bg, "BORDER")
		-- round: half circles at the ends (a pill); rounded: the corners of the buttons, a bit wider
		local short = math.min(bg:GetWidth() or 0, bg:GetHeight() or 0)
		if short <= 0 then short = SIZE + 2 * pad end
		local size = shape == "round" and math.floor(short / 2) or (8 + pad)
		local cut = shape == "round" and 0.49 or (30 / 128)
		local fillArt = ART .. (shape == "round" and "circle" or "mask_rounded")
		local lineArt = ART .. (shape == "round" and "ring" or "edge_rounded")
		if db.background then bg.fill:Set(fillArt, cut, size, c[1], c[2], c[3], c[4] or 0.85) else bg.fill:Hide() end
		if db.border then bg.line:Set(lineArt, cut, size, f[1], f[2], f[3], 1) else bg.line:Hide() end
	elseif bg.fill then
		bg.fill:Hide()
		bg.line:Hide()
	end
	-- Opacity sits on the background and each button, not on the dock, so a hovered button
	-- (or the one whose flyout is open) can go back to full visibility on its own.
	local a = (tonumber(db.alpha) or 100) / 100
	dock:SetAlpha(1)
	bg:SetAlpha(a)
	for _, b in ipairs(buttons) do
		local active = b:IsMouseOver() or (flyout and flyout:IsShown() and flyout.anchor == b)
		b:SetAlpha(active and 1 or a)
	end
end

-- The logo look of the Bencepo menus for the buttons and the flyout: trimmed icons in a thin
-- frame on a dark well, the accent on hover. Appearance "Blizzard (game look)" keeps the game's.
local Skin = {}

-- Colours of the logo family with TrinketDock's blue and the player's style and window look on
-- top. A new table each time: ApplyStyle writes into the accent it is given.
local function Theme()
	local UI = LibStub("BencepoUI-1.0")
	return UI:ApplyStyle({ accent = { BLUE[1], BLUE[2], BLUE[3], 1 } }, db.style, UI:Look(db))
end

function Skin.init()
	if db.style == "blizzard" then return end
	Skin.UI, Skin.T = LibStub("BencepoUI-1.0"), Theme()
end

local MASKS = {
	round = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
	rounded = ART .. "mask_rounded",
}

-- Builds the parts once; Skin.style puts the chosen look on them (also live from the settings).
function Skin.button(b)
	local T = Skin.T
	if not T then return end
	b.cd:ClearAllPoints()
	b.cd:SetPoint("TOPLEFT", 1, -1)
	b.cd:SetPoint("BOTTOMRIGHT", -1, 1)
	b.well = b:CreateTexture(nil, "BACKGROUND")
	b.well:SetAllPoints()
	b.edge = CreateFrame("Frame", nil, b, "BackdropTemplate")
	b.edge:SetAllPoints()
	b.edge:SetFrameLevel(b.cd:GetFrameLevel() + 1)
	b.edge:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	-- the round frame line (ring art), shown instead of the square one for the round shape
	b.ring = b.edge:CreateTexture(nil, "OVERLAY")
	b.ring:SetPoint("TOPLEFT", -1, 1)
	b.ring:SetPoint("BOTTOMRIGHT", 1, -1)
	b.hover = b.edge:CreateTexture(nil, "ARTWORK")
	b.hover:SetPoint("TOPLEFT", 1, -1)
	b.hover:SetPoint("BOTTOMRIGHT", -1, 1)
	b.hover:SetTexture(WHITE)
	b.hover:SetBlendMode("ADD")
	b.hover:Hide()
	b:SetHighlightTexture(WHITE, "ADD")
	b:GetHighlightTexture():SetAlpha(0)
	if b.SetPushedTexture and b:GetPushedTexture() then
		b:SetPushedTexture(WHITE)
		b:GetPushedTexture():SetVertexColor(0, 0, 0, 0.35)
	end
	b:HookScript("OnEnter", function() b.over = true Skin.style(b) end)
	b:HookScript("OnLeave", function() b.over = false Skin.style(b) end)
	Skin.all = Skin.all or {}
	Skin.all[#Skin.all + 1] = b
	Skin.style(b)
end

function Skin.style(b)
	local T = Skin.T
	if not (T and b.well) then return end
	local shape = db.btnShape
	local edge = db.btnEdgeColor or T.line
	local hov = db.btnHoverColor or T.accent
	local line = (b.over and db.btnHover) and hov or edge
	-- icon: trimmed, inside the line, masked for the rounded shapes
	b.icon:ClearAllPoints()
	local inset = db.btnEdge and 1 or 0
	b.icon:SetPoint("TOPLEFT", inset, -inset)
	b.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if b.mask then b.icon:RemoveMaskTexture(b.mask) b.well:RemoveMaskTexture(b.mask) b.hover:RemoveMaskTexture(b.mask) end
	if MASKS[shape] and b.icon.AddMaskTexture then
		b.mask = b.mask or b:CreateMaskTexture()
		b.mask:SetTexture(MASKS[shape], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		b.mask:SetAllPoints(b.icon)
		b.icon:AddMaskTexture(b.mask)
		b.well:AddMaskTexture(b.mask)
		b.hover:AddMaskTexture(b.mask)
	end
	b.cd:SetUseCircularEdge(shape == "round")
	if b.cd.SetSwipeTexture then
		b.cd:SetSwipeTexture(MASKS[shape] or WHITE)
	end
	b.cd:SetHideCountdownNumbers(not db.cdNumbers)
	b.well:SetColorTexture(T.well[1], T.well[2], T.well[3], db.btnWell and 1 or 0)
	-- the square line for square, the ring for round; rounded uses the hover tint and well only
	b.edge:SetBackdropBorderColor(line[1], line[2], line[3], (db.btnEdge and shape == "square") and 1 or 0)
	b.ring:SetTexture(ART .. (shape == "round" and "ring" or "edge_rounded"))
	b.ring:SetVertexColor(line[1], line[2], line[3], 1)
	b.ring:SetShown(db.btnEdge and shape ~= "square")
	b.hover:SetVertexColor(hov[1], hov[2], hov[3], 0.18)
	b.hover:SetShown(b.over and db.btnHover)
end

function Skin.restyle()
	for _, b in ipairs(Skin.all or {}) do Skin.style(b) end
end

-- BencepoUI's own colour picker (the game's ColorPickerFrame is left alone) for the frame or the
-- background; the background also gets an opacity. Cancel restores the old colour, and a colour
-- that followed the style (db[key] nil) follows it again.
-- anchor: the swatch, the picker opens below it.
local function PickColor(key, title, withAlpha, default, anchor)
	local stored = db[key]
	local c = stored or default
	local r, g, b, a = c[1], c[2], c[3], c[4] or 1
	local function apply()
		ApplyLook()
		Skin.restyle()
		if settingsWin then settingsWin:Refresh() end
	end
	LibStub("BencepoUI-1.0"):PickColor(settingsWin and settingsWin.T, title, { r, g, b, a },
		function(nr, ng, nb, na)
			db[key] = { nr, ng, nb, (withAlpha and na) or c[4] }
			apply()
		end,
		function(ok)
			if not ok and stored == nil and db[key] ~= nil then
				db[key] = nil
				apply()
			end
		end, withAlpha, anchor)
end

local function SavePosition()
	local p, _, rp, x, y = dock:GetPoint()
	db.point = { p, rp, x, y }
end

-- End of a Shift-drag: with Edit Mode's Snap on it snaps like in Edit Mode (grid, screen, other
-- frames). Out of combat only: the dock holds the secure buttons.
local function FinishDrag()
	dropPending = false
	dock:StopMovingOrSizing()
	LibStub("BencepoUI-1.0"):Snap(dock)
	SavePosition()
end

-- The one way a Shift-drag ends: let go, or combat starting (PLAYER_REGEN_DISABLED, just before
-- the lockdown). Already locked down (safety net): the drop waits for the end of combat.
local function EndDrag()
	dragging = false
	events:UnregisterEvent("PLAYER_REGEN_DISABLED")
	if InCombatLockdown() then dropPending = true else FinishDrag() end
end

---------------------------------------------------------------------------
-- Flyout
---------------------------------------------------------------------------

-- Own tooltip without supportsItemComparison, so hovering a trinket never opens the
-- equipped comparison tooltips (ShoppingTooltip1/2), even with Always Compare Items or Shift.
---@type GameTooltip
local dockTip
local function OpenTip(owner)
	if not dockTip then
		dockTip = CreateFrame("GameTooltip", "TrinketDockTooltip", UIParent, "GameTooltipTemplate") --[[@as GameTooltip]]
		dockTip:SetFrameStrata("TOOLTIP")
		dockTip:SetClampedToScreen(true)
	end
	dockTip:SetOwner(owner, "ANCHOR_RIGHT")
	return dockTip
end

local function HideTip()
	if dockTip then dockTip:Hide() end
end

HideFlyout = function()
	if flyout then flyout:Hide() end
end

local function FlyButton(i)
	local fb = flyButtons[i]
	if fb then return fb end
	fb = CreateFrame("Button", nil, flyout)
	fb:SetSize(SIZE, SIZE)
	fb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	fb.icon = fb:CreateTexture(nil, "ARTWORK")
	fb.icon:SetAllPoints()
	fb:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	fb.cd = CreateFrame("Cooldown", nil, fb, "CooldownFrameTemplate")
	fb.cd:SetAllPoints()
	Skin.button(fb)
	fb.mark = fb:CreateTexture(nil, "OVERLAY")
	fb.mark:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	fb.mark:SetBlendMode("ADD")
	fb.mark:SetAllPoints()
	fb.mark:Hide()
	fb:SetScript("OnClick", function(self, mouse)
		Equip(self.entry, mouse == "RightButton" and 14 or 13)
		HideFlyout()
	end)
	fb:SetScript("OnEnter", function(self)
		if not (db.tooltips and self.entry) then return end
		local t = OpenTip(self)
		t:SetBagItem(self.entry.bag, self.entry.slot)
		t:AddLine(L["Left-click: top slot   Right-click: bottom slot"], BLUE[1], BLUE[2], BLUE[3])
		local why = QueueReason()
		if why then t:AddLine(WAIT_TEXT[why], 1, 0.82, 0) end
		t:Show()
	end)
	fb:SetScript("OnLeave", HideTip)
	flyButtons[i] = fb
	return fb
end

local function ShowFlyout(anchor)
	local list = BagTrinkets()
	for _, fb in ipairs(flyButtons) do fb:Hide() end
	if #list == 0 then
		HideFlyout()
		return
	end
	local up = db.direction == "UP"
	local cols = tonumber(db.columns) or 1
	if cols < 1 then cols = 1 end
	local n = #list
	local GAP = db.gap
	local step = SIZE + GAP
	-- Rows fill from the dock outwards, left to right, so the first trinkets sit nearest the buttons.
	for i, e in ipairs(list) do
		local fb = FlyButton(i)
		fb.entry = e
		fb.icon:SetTexture(e.icon)
		SetCooldown(fb.cd, C_Container.GetContainerItemCooldown(e.bag, e.slot))
		local x = ((i - 1) % cols) * step
		local y = math.floor((i - 1) / cols) * step
		fb:ClearAllPoints()
		if up then fb:SetPoint("BOTTOMLEFT", flyout, "BOTTOMLEFT", x, y)
		else fb:SetPoint("TOPLEFT", flyout, "TOPLEFT", x, -y) end
		fb:Show()
	end
	flyout:SetScale(db.scale)
	flyout:SetSize(min(n, cols) * step - GAP, ceil(n / cols) * step - GAP)
	flyout:ClearAllPoints()
	-- One column: over the hovered button. More columns: centred over the whole dock.
	local base = cols > 1 and dock or anchor
	if up then flyout:SetPoint("BOTTOM", base, "TOP", 0, GAP)
	else flyout:SetPoint("TOP", base, "BOTTOM", 0, -GAP) end
	flyout.anchor = anchor
	flyout:Show()
	UpdateQueue()
end

---------------------------------------------------------------------------
-- Edit Mode: the dock shows there (also when hidden or unequipped) and moves like the game's
-- frames, with Snap and its scale on a click (BencepoUI's UI:EditMode). Edit Mode is never open
-- in combat.
---------------------------------------------------------------------------

-- Scale of the dock and the flyout, in the settings window and Edit Mode's panel.
local function GetScale() return db.scale end
local function SetScale(v) db.scale = v Layout() end
local function ScaleText(v) return format("%.2f", v) end

local function HookEditMode()
	local UI = LibStub("BencepoUI-1.0")
	UI:EditMode(dock, {
		addon = "TrinketDock",
		theme = Theme(),
		onEnter = function()
			editMode = true
			HideFlyout()
			Layout() -- both slots show so the dock can be placed
		end,
		onExit = function()
			editMode = false
			Layout() -- back to shown or hidden as set (defers safely if in combat)
		end,
		onDragStart = HideFlyout,
		onMoved = SavePosition,
		sliders = { { L["Scale"], 0.5, 2, 0.05, GetScale, SetScale, ScaleText, L["Size of the buttons and the flyout."] } },
	})
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local function Create()
	dock = CreateFrame("Frame", "TrinketDockFrame", UIParent)
	dock:SetMovable(true)
	dock:SetClampedToScreen(true)
	-- Frame and background sit behind the buttons, a few pixels around them.
	dock.bg = CreateFrame("Frame", nil, dock, "BackdropTemplate") -- placed by ApplyLook
	dock.bg:SetFrameLevel(dock:GetFrameLevel())
	dock.bg:SetBackdrop(BACKDROP)
	-- the round shape's ends are half the dock's height, so they follow its size
	dock.bg:SetScript("OnSizeChanged", function() ApplyLook() end)

	flyout = CreateFrame("Frame", nil, UIParent)
	flyout:SetFrameStrata("DIALOG")
	flyout:Hide()
	Skin.init()
	if Skin.T then
		-- the flyout on a dark panel with a thin line, like the menus
		local back = CreateFrame("Frame", nil, flyout)
		back:SetPoint("TOPLEFT", -4, 4)
		back:SetPoint("BOTTOMRIGHT", 4, -4)
		back:SetFrameLevel(flyout:GetFrameLevel())
		Skin.UI:Skin(back, Skin.T, { alpha = 0.92, top = true })
	end
	-- Closes when the mouse leaves both the flyout and its button. It stays usable in combat: clicks queue.
	local flyElapsed = 0
	flyout:SetScript("OnShow", function() flyElapsed = 0 end)
	flyout:SetScript("OnHide", function()
		ApplyLook()
		local owner = dockTip and dockTip:GetOwner()
		if owner and owner:GetParent() == flyout then dockTip:Hide() end
	end)
	flyout:SetScript("OnUpdate", function(self, elapsed)
		flyElapsed = flyElapsed + elapsed
		if flyElapsed < 0.05 then return end
		flyElapsed = 0
		if not (self:IsMouseOver(4, -4, -4, 4) or (self.anchor and self.anchor:IsMouseOver())
			or (db.columns or 1) > 1 and dock:IsMouseOver(4, -4, -4, 4)) then self:Hide() end
	end)

	for i, slot in ipairs(SLOTS) do
		local b = CreateFrame("Button", "TrinketDockButton" .. i, dock, "SecureActionButtonTemplate")
		b.slot = slot
		b:SetSize(SIZE, SIZE)
		-- Up and down, like the action bars: the template acts on one of them (ActionButtonUseKeyDown),
		-- and keybindings send the down click.
		b:RegisterForClicks("AnyUp", "AnyDown")
		-- The same as a player macro "/use 13": works in combat exactly like one.
		b:SetAttribute("type", "macro")
		b:SetAttribute("macrotext", "/use " .. slot)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
		b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
		b.cd:SetAllPoints()
		Skin.button(b)
		local overlay = CreateFrame("Frame", nil, b)
		overlay:SetAllPoints()
		overlay:SetFrameLevel(b.cd:GetFrameLevel() + 2)
		b.queuedBorder = overlay:CreateTexture(nil, "ARTWORK")
		b.queuedBorder:SetColorTexture(1, 0.82, 0, 1)
		b.queuedBorder:SetSize(18, 18)
		b.queuedBorder:SetPoint("BOTTOMRIGHT", 2, -2)
		b.queued = overlay:CreateTexture(nil, "OVERLAY")
		b.queued:SetSize(16, 16)
		b.queued:SetPoint("CENTER", b.queuedBorder, "CENTER")
		b.queued:Hide()
		b.queuedBorder:Hide()
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", function()
			if db.locked or not IsShiftKeyDown() or InCombatLockdown() then return end
			dragging = true
			-- fires just before the lockdown: the last moment to drop the dock (registered only while dragging)
			events:RegisterEvent("PLAYER_REGEN_DISABLED")
			HideTip()
			HideFlyout()
			dock:StartMoving()
		end)
		b:SetScript("OnDragStop", function()
			if dragging then EndDrag() end
		end)
		b:SetScript("OnEnter", function(self)
			if db.tooltips then
				local t = OpenTip(self)
				if GetInventoryItemTexture("player", self.slot) then
					t:SetInventoryItem("player", self.slot)
				else
					t:SetText(self.slot == 13 and L["Top trinket slot"] or L["Bottom trinket slot"])
				end
				local q = queue[self.slot]
				if q then t:AddLine(format(L["Queued: %s"], q.link), 1, 0.82, 0) end
				if not db.locked then t:AddLine(L["Shift-drag to move"], BLUE[1], BLUE[2], BLUE[3]) end
				t:Show()
			end
			if not editMode then ShowFlyout(self) end
			ApplyLook()
		end)
		b:SetScript("OnLeave", function()
			HideTip()
			ApplyLook()
		end)
		b:SetScript("PostClick", function(self, mouse, down)
			if ns.debug then
				print(PREFIX .. ("click %s %s, combat %s, slot %d"):format(tostring(mouse), down and "down" or "up",
					InCombatLockdown() and "yes" or "no", self.slot))
			end
		end)
		buttons[i] = b
	end
	Layout()
	ApplyLook()
	UpdateAll()
end

---------------------------------------------------------------------------
-- Settings: a window of its own, live while you play
---------------------------------------------------------------------------

local BUTTON_LOOK = { "btnShape", "btnEdge", "btnWell", "btnHover", "cdNumbers", "gap" } -- Reset button look
local FLYOUT_DIRS = { { "UP", L["Upwards"] }, { "DOWN", L["Downwards"] } }
local FLYOUT_COLS = { { 1, L["1 (over the button)"] }, { 2, "2" }, { 3, "3" }, { 4, "4" } }
local CARROT = 11122 -- Carrot on a Stick: preselected for the mount rule when it is in the bags

-- Choices for a swap rule's trinket: None, the chosen one (even in the bank), the trinkets on
-- you and in your bags. Read only while the settings window refreshes or a list opens.
local function RuleChoices(chosen)
	local list, seen = { { 0, L["None"] } }, {}
	local function add(id)
		if not id or seen[id] then return end
		seen[id] = true
		list[#list + 1] = { id, C_Item.GetItemNameByID(id) or format(L["Item %d"], id) }
	end
	add(chosen)
	for _, slot in ipairs(SLOTS) do add(GetInventoryItemID("player", slot)) end
	local getID, getInfo = C_Container.GetContainerItemID, C_Item.GetItemInfoInstant
	for bag = 0, 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = getID(bag, slot)
			if id and select(4, getInfo(id)) == "INVTYPE_TRINKET" then add(id) end
		end
	end
	return list
end

-- get and set of a switch for db[key]; after() runs once it changed.
local function Bool(key, after)
	return function() return db[key] end,
		function(v) db[key] = v and true or false if after then after() end end
end

local function SetMinimapShown(show)
	db.minimap.hide = not show
	if not LDBIcon then return end
	if show then LDBIcon:Show(ADDON) else LDBIcon:Hide(ADDON) end
end

local function BuildSettings()
	local UI = LibStub("BencepoUI-1.0")
	local THEME = Theme()
	settingsWin = UI:CreateWindow({ solid = true,
		name = "TrinketDockSettingsFrame", title = "TrinketDock", addon = "TrinketDock", subtitle = VERSION,
		width = 400, height = 400, theme = THEME, accent = THEME.accent,
		db = db, posKey = "settingsPoint", bugUrl = BUG_URL,
		tabs = true, site = "https://bencepo.github.io/trinketdock/",
	})
	local w = settingsWin
	local X1, X2 = 16, 210
	-- tabs instead of eight closed sections (menu audit, Dec 25): Dock, Swap rules, Look (pages
	-- Buttons, Dock frame, Window)
	for _, t in ipairs({ { "dock", L["Dock"], "layers" }, { "rules", L["Swap rules"], "refresh" }, { "look", L["Look"], "palette" } }) do
		w:Tab(t[1], t[2], t[3])
	end
	local lookPages = w:Tab("look"):SubTabs({ { "buttons", L["Buttons"], "target" }, { "frame", L["Dock frame"], "droplet" },
		{ "window", L["Window"], "palette" } })
	w:Tab("dock")

	-- always visible: how it works
	local top = w:Banner(112)
	top:Tiles(0, 0, 376, 2, {
		{ "target", L["Reset position"], function()
			db.point = nil
			Layout()
		end, L["Moves the dock back to the middle of the screen. The game's Edit Mode moves it too, with snapping."] },
		-- only tells where: opening the game's options from addon code taints them (#27)
		{ "key", L["Key bindings"], function()
			print(PREFIX .. L["Key bindings: Esc > Options > Keybindings, section AddOns > TrinketDock (\"Use top trinket\", \"Use bottom trinket\")."])
		end, L["Shows where to set them in the game's options: Keybindings, section AddOns > TrinketDock."] },
	}, 50)
	top:Text(2, -60, L["Click a button to use the trinket. Hover it for the flyout: left-click equips to the top slot, right-click to the bottom slot. In combat or while casting, the swap is queued and done right after."], 372)

	local sec = w:Section("buttons", L["Buttons"], 56, "layers")
	sec:Check(X1, -8, L["Show the buttons"], L["Hides or shows both trinket buttons."],
		function() return not db.hidden end, function(v) db.hidden = not v Layout() end)
	sec:Check(X1, -32, L["Lock position"], L["When unlocked, Shift-drag a button to move the dock. The game's Edit Mode always moves it."],
		Bool("locked"))
	sec:Check(X2, -8, L["Vertical"], L["Stacks the two buttons instead of placing them side by side."],
		Bool("vertical", Layout))
	sec:Check(X2, -32, L["Tooltips"], L["Item tooltips on the buttons and in the flyout."],
		Bool("tooltips"))

	sec = w:Section("flyout", L["Flyout"], 56, "list")
	sec:Dropdown(X1, -6, L["Opens"], 170, FLYOUT_DIRS,
		function() return db.direction end, function(v) db.direction = v end,
		L["Direction of the list of trinkets in your bags."])
	sec:Dropdown(X2, -6, L["Columns"], 170, FLYOUT_COLS,
		function() return db.columns end, function(v) db.columns = v HideFlyout() end,
		L["Trinkets per row in the flyout. With 2 or more, the flyout opens centred over both buttons, so it stays low."])

	-- Swap rules: per rule a switch and a trinket per slot; a change applies at once
	w:Tab("rules")
	sec = w:Section("rules", L["Swap rules"], 200, "refresh")
	local function RuleRow(key, y, label, tip)
		local cfg = db.rules[key]
		local function apply() RegisterRuleEvents() ApplyRules() end
		sec:Check(X1, y, label, tip, function() return cfg.on end, function(v)
			cfg.on = v and true or false
			if cfg.on and key == "mount" and not (cfg[13] or cfg[14]) and FindInBags(nil, CARROT) then cfg[13] = CARROT end
			apply()
		end)
		for i, slot in ipairs(SLOTS) do
			sec:Dropdown(i == 1 and X1 or X2, y - 26, i == 1 and L["Top slot"] or L["Bottom slot"], 170,
				function() return RuleChoices(cfg[slot]) end, function() return cfg[slot] or 0 end,
				function(v) cfg[slot] = v ~= 0 and v or nil apply() end,
				L["The trinket for this slot while the rule holds. None leaves the slot alone."], L["None"])
		end
	end
	RuleRow("mount", -8, L["While mounted"], L["Puts the chosen trinkets on when you mount and the ones worn before back when you dismount. Comes first when you are mounted and rested."])
	RuleRow("rest", -84, L["While rested"], L["Puts the chosen trinkets on in a city or an inn and the ones worn before back when you leave."])
	sec:Text(X1, -160, L["Swaps happen out of combat only; in combat, while casting or dead they wait. A trinket you put on yourself meanwhile stays on."], 360)

	-- A colour swatch: a small square of its own (a BencepoUI button grows to its label).
	local function Swatch(parent, x, y, get, pick, tip)
		local sw = CreateFrame("Button", nil, parent, "BackdropTemplate")
		sw:SetSize(30, 18)
		sw:SetPoint("TOPLEFT", x, y)
		sw:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
		sw:SetBackdropBorderColor(THEME.line[1], THEME.line[2], THEME.line[3], 1)
		local fill = sw:CreateTexture(nil, "ARTWORK")
		fill:SetPoint("TOPLEFT", 3, -3)
		fill:SetPoint("BOTTOMRIGHT", -3, 3)
		sw:SetScript("OnClick", pick)
		sw:SetScript("OnEnter", function(self)
			self:SetBackdropBorderColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 1)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		sw:SetScript("OnLeave", function(self)
			self:SetBackdropBorderColor(THEME.line[1], THEME.line[2], THEME.line[3], 1)
			GameTooltip:Hide()
		end)
		w:OnRefresh(function()
			local c = get()
			fill:SetColorTexture(c[1], c[2], c[3], 1)
		end)
	end

	-- Look > Buttons: every size and distance together (menu audit), then the buttons' look
	sec = lookPages.buttons:Section("size", L["Size and spacing"], 88, "sliders")
	sec:Slider(X1, -8, L["Scale"], 0.5, 2, 0.05, GetScale, SetScale, L["Size of the buttons and the flyout."], 160, ScaleText)
	sec:Slider(X2, -8, L["Spacing"], 0, 16, 1, function() return db.gap end,
		function(v) db.gap = v Layout() HideFlyout() end, L["Space between the buttons and in the flyout."], 110,
		function(v) return v .. " px" end)
	sec:Slider(X1, -48, L["Padding"], 0, 16, 1, function() return db.pad end,
		function(v) db.pad = v ApplyLook() end, L["How far frame and background reach around the buttons."], 110,
		function(v) return v .. " px" end)

	-- the trinket buttons themselves (logo style; Blizzard keeps the game's buttons)
	local skinned = Skin.T ~= nil
	sec = lookPages.buttons:Section("buttonlook", L["Button look"], skinned and 164 or 34, "target")
	if skinned then
		local function restyle() Skin.restyle() ApplyLook() HideFlyout() end
		sec:Dropdown(X1, -6, L["Shape"], 170, { { "square", L["Square"] }, { "rounded", L["Rounded"] }, { "round", L["Round"] } },
			function() return db.btnShape end, function(v) db.btnShape = v restyle() end,
			L["Shape of the trinket buttons and the flyout buttons."])
		sec:Check(X1, -60, L["Frame line"], L["A thin line around each button."],
			Bool("btnEdge", restyle))
		Swatch(sec, 140, -58, function() return db.btnEdgeColor or Skin.T.line end,
			function(sw) PickColor("btnEdgeColor", L["Frame line colour"], false, Skin.T.line, sw) end, L["Colour of the frame line. Click to pick."])
		sec:Check(X1, -84, L["Hover colour"], L["The line and a soft tint in this colour while the mouse is over a button."],
			Bool("btnHover", restyle))
		Swatch(sec, 140, -82, function() return db.btnHoverColor or Skin.T.accent end,
			function(sw) PickColor("btnHoverColor", L["Hover colour"], false, Skin.T.accent, sw) end, L["Colour on hover. Click to pick."])
		sec:Check(X2, -14, L["Dark well"], L["A dark square behind each icon."],
			Bool("btnWell", restyle))
		sec:Check(X2, -38, L["Cooldown numbers"], L["The seconds left on the cooldown swipe."],
			Bool("cdNumbers", restyle))
		local resetBtn = sec:Button(L["Reset button look"], 160, function()
			for _, k in ipairs(BUTTON_LOOK) do db[k] = DEFAULTS[k] end
			db.btnEdgeColor, db.btnHoverColor = nil, nil
			restyle() Layout()
			w:Refresh()
		end, L["Back to the default button look."])
		resetBtn:SetPoint("TOPLEFT", X1, -116)
	else
		sec:Text(X1, -10, L["The style Blizzard (game look) keeps the game's buttons. Pick another style under Look > Window."], 360)
	end

	-- the dock behind the buttons
	sec = lookPages.frame:Section("look", L["Dock"], 98, "droplet")
	sec:Check(X1, -8, L["Frame"], L["A thin frame around the dock."],
		Bool("border", ApplyLook))
	Swatch(sec, 140, -6, function() return db.borderColor end,
		function(sw) PickColor("borderColor", L["Frame colour"], false, nil, sw) end, L["Colour of the frame. Click to pick."])
	sec:Check(X1, -32, L["Background"], L["A dark background behind the dock."],
		Bool("background", ApplyLook))
	Swatch(sec, 140, -30, function() return db.bgColor end,
		function(sw) PickColor("bgColor", L["Background colour"], true, nil, sw) end, L["Colour and opacity of the background. Click to pick."])
	sec:Slider(X2, -8, L["Opacity"], 0, 100, 5, function() return db.alpha end,
		function(v) db.alpha = v ApplyLook() end, L["Opacity of the whole dock. Hovering a button shows it at full opacity. At 0% it is invisible but still clickable, and keybindings keep working."], 110,
		function(v) return format("%d%%", v) end)
	local resetLook = sec:Button(L["Reset colours"], 160, function()
		db.borderColor = CopyTable(DEFAULTS.borderColor)
		db.bgColor = CopyTable(DEFAULTS.bgColor)
		ApplyLook()
		w:Refresh()
	end, L["Back to the default frame and background colours."])
	resetLook:SetPoint("TOPLEFT", X1, -70)

	sec = lookPages.window:Section("style", L["Window"], 70, "palette")
	local function CurrentStyle() return db.style or "logo" end
	sec:Dropdown(X1, -6, L["Style"], 170, UI:StyleChoices(true), CurrentStyle, function(v)
		if v == CurrentStyle() then return end
		db.style = v
		UI:AskReload()
	end, L["Colours of TrinketDock's window, buttons and flyout. Blizzard keeps the game's look for the buttons. Applies after reloading the interface."])
	sec:Text(X2, -10, L["A new style applies after reloading the interface (/reload)."], 170)
	sec:WindowLook(UI:Look(db), nil, true)
	-- the minimap switch sits here in every Bencepo addon (menu audit, Dec 25)
	sec = lookPages.window:Section("general", L["General"], 32, "gear")
	sec:Check(X1, -8, L["Minimap button"], L["Show the TrinketDock button at the minimap."],
		function() return not db.minimap.hide end, SetMinimapShown)
	-- settings strings (BencepoUI 33): Export and Import in the footer
	w:Footer()
end

local function EnsureSettings()
	if not settingsWin then BuildSettings() end
	return settingsWin
end

local function ToggleSettings()
	if not db then return end
	EnsureSettings():Toggle()
end

function TrinketDock_OnCompartmentClick()
	ToggleSettings()
end

local function RegisterMinimap()
	local LDB = LibStub("LibDataBroker-1.1", true)
	LDBIcon = LibStub("LibDBIcon-1.0", true)
	if not (LDB and LDBIcon) then return end
	local obj = LDB:NewDataObject(ADDON, {
		type = "launcher",
		text = ADDON,
		icon = "Interface\\AddOns\\TrinketDock\\Icons\\minimap",
		OnClick = function(_, button)
			if button == "LeftButton" then ToggleSettings() end
		end,
		OnTooltipShow = function(tt)
			tt:AddLine(ADDON)
			tt:AddLine(L["|cffffffffLeft-click:|r settings"], 0.8, 0.8, 0.8)
		end,
	})
	LDBIcon:Register(ADDON, obj, db.minimap)
end

local function RegisterSettings()
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnCategory) then return end
	local category, layout = Settings.RegisterVerticalLayoutCategory("TrinketDock")
	if layout and CreateSettingsButtonInitializer then
		layout:AddInitializer(CreateSettingsButtonInitializer(L["TrinketDock has its own settings window"], L["Open"], function()
			-- the game's options stay open under it: HideUIPanel from addon code taints the game's
			-- panels (as closing the auction house did, BencepoUI minor 14)
			if not db then return end
			EnsureSettings():Show()
		end, L["Opens the TrinketDock settings. The window can be dragged anywhere and stays open while you play."], true))
	end
	Settings.RegisterAddOnCategory(category)
end

SLASH_TRINKETDOCK1 = "/tdock"
SLASH_TRINKETDOCK2 = "/trinketdock"
SLASH_TRINKETDOCK3 = "/td"
SlashCmdList.TRINKETDOCK = function(msg)
	LibStub("BencepoUI-1.0"):Trail(ADDON, "/tdock " .. tostring(msg or ""))
	if (msg or ""):lower():match("^%s*debug") then
		ns.debug = not ns.debug
		print(PREFIX .. "click debug " .. (ns.debug and "on" or "off") .. ".")
		return
	end
	ToggleSettings() -- /tdock, /tdock menu or /tdock settings: the window
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, arg1)
	if event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		TrinketDockDB = TrinketDockDB or {}
		db = TrinketDockDB
		for k, v in pairs(DEFAULTS) do
			if db[k] == nil then db[k] = type(v) == "table" and CopyTable(v) or v end
		end
		-- 0.1.0 saved { point, "UIParent", relPoint, x, y }
		if db.point and db.point[2] == "UIParent" then
			db.point = { db.point[1], db.point[3], db.point[4], db.point[5] }
		end
		db.up = nil
		db.showMinimap = nil -- 1.4.0 mirrored db.minimap.hide
		for _, r in ipairs(RULES) do db.rules[r.key] = db.rules[r.key] or { on = false } end
		-- Per character (the settings are account-wide): otherwise another character's login
		-- forgets what goes back. Entries of 2.0.0 (by slot) go to the character logging in.
		local me = (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
		ruleSwap = db.ruleSwap[me] or {}
		db.ruleSwap[me] = ruleSwap
		for _, slot in ipairs(SLOTS) do
			ruleSwap[slot] = ruleSwap[slot] or db.ruleSwap[slot]
			db.ruleSwap[slot] = nil
		end
		Create()
		RegisterMinimap()
		pcall(RegisterSettings)
		pcall(HookEditMode)
		-- Report a bug, What's new and settings strings (BencepoUI 33)
		pcall(function()
			local UI = LibStub("BencepoUI-1.0")
			UI:Register(ADDON, { sv = db, theme = Theme, bugUrl = BUG_URL, site = "https://bencepo.github.io/trinketdock/",
				whatsNew = ns.WhatsNew, share = { version = 1, db = function() return db end, defaults = DEFAULTS,
					keys = function()
						-- the picked colours have no default (nil: the style's)
						local list = { "look", "style", "btnEdgeColor", "btnHoverColor" }
						for k in pairs(DEFAULTS) do
							if not k:lower():find("pos") and not k:lower():find("point") and k ~= "ruleSwap" then list[#list + 1] = k end
						end
						table.sort(list)
						return list
					end } })
		end)
		self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
		self:RegisterEvent("BAG_UPDATE_COOLDOWN")
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		RegisterRuleEvents()
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		if arg1 == 13 or arg1 == 14 then
			local b = buttons[arg1 == 13 and 1 or 2]
			if b then UpdateButton(b) end
			RuleSlotChanged(arg1)
		end
	elseif event == "BAG_UPDATE_COOLDOWN" then
		UpdateCooldowns()
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- combat starts during a Shift-drag (only registered then): drop the dock before the lockdown
		EndDrag()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if dropPending then FinishDrag() end
		if pendingLayout then Layout() end
		if rulesPending then ApplyRules() end
		if next(queue) then RunQueue() end
	elseif WAIT_EVENTS[event] ~= nil then
		if rulesPending then ApplyRules() end
		if next(queue) then RunQueue() elseif not rulesPending then SetQueueDeferEvents(false) end
	elseif RULE_EVENTS[event] then
		ApplyRules()
	else
		UpdateAll()
		ApplyRules() -- PLAYER_ENTERING_WORLD: mounted or rested at login, or a rule ended meanwhile
	end
end)
