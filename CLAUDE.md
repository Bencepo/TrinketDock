# Notes for Claude

TrinketDock: lightweight trinket menu for WoW Forever (Lua 5.1, modern C_Container/C_Item APIs). Two secure use buttons for inventory slots 13 and 14, a flyout to swap trinkets from the bags. Author and rights holder: Bencepo. All rights reserved, no open-source license.

## Layout

- `TrinketDock.lua`: everything (buttons, flyout, equipping, settings window, events).
- `Bindings.xml`: keybindings as `CLICK TrinketDockButton1/2:LeftButton`.
- `Libs/BencepoUI`: shared settings-window toolkit of all Bencepo addons; `opts.bugUrl` gives the "Report a bug" button. It must be the same file in each addon (canonical: minor 25, Dec 2026: sections (centred titles), banner, styles, sound picks, crest header, tiles, switches, compact header, texts never cut, dropdowns kept inside the window, skin helpers for own frames, UI:RoundButton, UI:ArtTex, UI:Coins, buttons with icons, centred compact header, UI:SkinAHTabs, UI:SkinCloseButton, labels and slider bars fit their section, sections centred (top to bottom, one-column ones also left to right), window look per addon (UI:Look, sec:WindowLook, UI:Paint: opacity and background live, accent after reload), opts.addon required, own reload prompt and colour picker in the look of UI:ShowLink (StaticPopupDialogs and ColorPickerFrame untouched), UI:PickColor for an addon's own colours (optional opacity slider), UI:AskReload(T, text), a background colour of the window look also colours panels and wells (minor 23: kept dark by luminance for contrast on a bright colour; settings windows keep the style colours completely; no background colour with WindowLook noOpacity; minor 24: no discs behind the round buttons, header bars in theme.head (dark on a bright colour), the background colour applies fully live, UI:OnLook(owner, fn) for colours an addon sets itself; minor 25: with a background colour the header is a gradient from near black into it, UI:HeaderShade); art in Libs/BencepoUI/art: icons, shapes, Cinzel font under OFL; the radar card art (radar_face*, arc*, glow_sq, sweep, donut*) only in Bonanza, the one addon using it). Change it in one repo, bump the LibStub minor, copy it to the others: two different copies with the same minor make the result depend on load order.
- `media/logo.png`: project logo for CurseForge, Wago and the website (not packaged).

## Why it exists

Ben used ItemRack only for its trinket menu. SpikeSpotter showed ItemRack costing ~27 ms on every combat start/end and after item data loads (it rebuilds its quick-access snapshots), even with its events and queues off. TrinketDock must stay cheap: no work on combat events, no bag scans outside the flyout.

## Rules

- Empty slots are hidden (`Layout`, `SlotEquipped`); with none equipped the dock hides, Edit Mode shows both. Tooltips use an own `TrinketDockTooltip` without item comparison (1.3.0).
- No background work. Bags are read only in `ShowFlyout`. Events: `PLAYER_EQUIPMENT_CHANGED` (13/14 only), `BAG_UPDATE_COOLDOWN`, `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_ENABLED` (only applies a layout change deferred from combat).
- Secure buttons: never move, scale, show or hide the dock in combat; `Layout()` defers itself to `PLAYER_REGEN_ENABLED`.
- Edit Mode (hooked via `EventRegistry` "EditMode.Enter/Exit"): a mover frame above the buttons takes the drag; with Edit Mode's Snap on the dock snaps to `EditModeManagerFrame.registeredSystemFrames`, the screen edges and centre lines. Edit Mode is never open in combat.
- Swapping uses `C_Container.PickupContainerItem` + `PickupInventoryItem`, out of combat only. In combat the flyout (insecure frames) still opens and `Equip` fills `queue[13|14]` = { link, icon }; `RunQueue` on `PLAYER_REGEN_ENABLED` finds the item by link and swaps. Ben wants this: queue in combat, swap right after. The same queue is used out of combat while the player is casting or channeling (`MustQueue`; equipping would cancel a mount cast, 1.3.0): `RunQueue` waits for `UNIT_SPELLCAST_STOP` / `CHANNEL_STOP`, registered only while a swap waits.
- Use buttons are `type = "macro"` with `/use 13` / `/use 14`: `type = "item"` with the slot number did nothing in combat on Forever. Clicks registered `AnyUp` + `AnyDown` (keybindings send down). `/tdock debug` prints every click to chat.
- English only: UI texts and descriptions, no translations, no `Notes-xxXX` in the .toc. Settings in the BencepoUI window, not in Blizzard's options.
- CI runs luacheck and LuaLS with the WoW API annotations; LuaLS must report zero diagnostics or the release stops. New Blizzard globals go into `.luarc.json`.
- Release: new version heading at the top of `CHANGELOG.md` (`## 1.0.1`), push to `main`; the workflow tags, builds and uploads to CurseForge and Wago (secrets `CF_API_KEY`, `WAGO_API_TOKEN`). The release reaches players right away, so test changes in the game before pushing.
- Release rhythm (Ben, Nov 2026): at most one release per addon per week. Tested changes are collected under `## Unreleased` at the top of `CHANGELOG.md` (the workflow only releases a numbered heading, so pushes to `main` with `## Unreleased` release nothing); the weekly release renames it to the version. Exception: hotfixes for Lua errors or a broken core feature go out at once.
- Comments (Ben, Dec 2026): before each release read the comments on CurseForge (and Wago, if any) and take open requests and bug reports into the release. After the release, reply to everyone whose topic it covers (what changed, which version). Every reply is drafted first and posted only after Ben's go.
