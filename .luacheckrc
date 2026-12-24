-- luacheck configuration for TrinketDock (WoW Forever, Lua 5.1)
std = "lua51"
max_line_length = false
codes = true

-- Reading WoW API globals (113) is not reported: there are too many to list.
-- Writing globals is, so a typo cannot create a new global without notice.
ignore = { "113", "212/self" }

globals = {
	"SlashCmdList",
	"TrinketDockDB",
	"TrinketDock_OnCompartmentClick",
	"BINDING_HEADER_TRINKETDOCK",
	"SLASH_TRINKETDOCK1",
	"SLASH_TRINKETDOCK2",
	"SLASH_TRINKETDOCK3",
}

-- Blizzard tables that addon code must not write to (#27, like VendorFloor #115: writes taint
-- the game's own code). Setting a field of one is a warning (122); tools/taint_guard.py fails CI.
read_globals = { "StaticPopupDialogs", "UIPanelWindows" }

exclude_files = { ".release/**", "Libs/**" }
