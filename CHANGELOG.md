# Changelog

## Unreleased

- German translation: on a German client the addon speaks German.
- New: TrinketDock also runs on Retail (Midnight), Mists of Pandaria Classic, Burning Crusade Classic Anniversary and Classic Era. Nothing changes on Forever.
- Settings: the small page switch is easier to read, with larger and brighter text.

## 2.0.1

- Fixed: with swap rules, logging in on another character no longer makes the first one keep the rule's trinket instead of getting the one worn before back.
- Fixed: Export and Import now include your own frame line and hover colours.
- Fixed: a Shift-drag running when combat starts is dropped right there, instead of the dock following the mouse until combat ends.
- Settings window: Cancel in the colour picker no longer saves a colour, and imported looks keep working without a reload; the version shows only once.

## 2.0.0

TrinketDock 2.0: swap rules for mounted and rested, a Button look with shapes, a new look for the buttons and the flyout, Edit Mode with snapping, and fixes for taint, swaps while dead and drags into combat.

### New

- Swap rules: a trinket of your choice per slot while mounted (Carrot on a Stick is preselected when you have it) or while rested in a city or inn; the one worn before goes back afterwards. Swaps wait for the end of combat, a cast or death, and a trinket you put on yourself meanwhile stays on.
- Button look: shape (square, rounded, round), spacing, frame line and its colour, hover colour, dark well and cooldown numbers. The dock frame follows the button shape, with a Padding slider.
- Edit Mode: the dock snaps to the grid and to other frames, and a click opens a panel with its scale. Shift-drag snaps too when Snap is on.
- Settings in tabs: Dock, Swap rules and Look, with Export and Import at the bottom.
- Share settings: Export gives your settings as one line of text; Import shows every change before anything is applied.
- What's new: after an update a window lists the changes once; the sparkle button in the settings header opens it any time.
- Report a bug: the bug button in the settings header gives the link for a new issue and a report to copy (version, client, the errors the addon caught). When the addon causes a Lua error, a small message says so once (never in combat).
- Accent colour of your own (Look tab).
- Short commands: /td, /tdock menu.

### Look

- Buttons and flyout in a new look: trimmed icons in a thin frame on a dark background, the accent colour on hover. Style "Blizzard (game look)" keeps the old buttons.
- New settings window in TrinketDock blue (styles Logo, Slate, Graphite), with tiles, icons and switches. No text is cut off any more.
- Colour picker in the look of the settings window, with an opacity slider for the background.

### Fixes

- No more taint: the Key bindings tile tells you where to set the keys instead of opening the game's options, opening TrinketDock from the game's options no longer closes them, and the game's popups and Escape menu stay untouched.
- Swapping while dead: a click in the flyout queues the trinket and swaps it once you are alive again.
- A Shift-drag that runs into combat now saves the new place when combat ends.
- No Lua error when the game hides a trinket's cooldown.

## 1.5.0

- The flyout now opens in two columns, centred over the whole dock, so it stays low with many trinkets. New setting "Columns" (1 to 4) in the Flyout section; 1 is the old single column over the hovered button.
- With two or more columns the flyout stays open while the mouse is on the dock, so you can move from one slot to the other.
- With the opacity below 100 %, the trinket button under the mouse (and the one whose flyout is open) is shown at full opacity.

## 1.4.1

- Code cleanup, no change in behaviour.

## 1.4.0

- Minimap button (LibDBIcon), so minimap button collectors pick it up. It can be turned off in the settings.

## 1.3.0

- Trinket swaps while casting (a mount, for example) are queued like in combat and done as soon as the cast ends, so the cast is not cancelled.
- Empty trinket slots are now hidden automatically: with one trinket equipped only that slot is shown, and with none equipped the dock hides (still visible in Edit Mode).
- Tooltips on the dock and in the flyout now show only the hovered trinket, without equipped comparison tooltips.
- Settings window: "More from Bencepo" button in the footer links to all Bencepo addons (BencepoUI 6).
- Code cleanup, no change in behaviour.

## 1.2.1

- Fixed: clicking a trinket in combat with slight mouse movement no longer triggers `ADDON_ACTION_BLOCKED` in `OnDragStop`; exiting Edit Mode as combat begins no longer leaves the Edit Mode mover blocking the trinket buttons; queued post-combat swaps now wait if you are dead or casting instead of being lost, and out-of-combat swaps verify the bag slot first.
- Lower memory and event overhead: bag scans read item IDs and links directly without allocating `ContainerItemInfo` tables for every slot, `BAG_UPDATE_COOLDOWN` only refreshes cooldowns, and `PLAYER_EQUIPMENT_CHANGED` updates only the changed slot.
- Shared settings window updated to BencepoUI 5.

## 1.2.0

- The dock can be placed in the game's Edit Mode: it shows there (blue, with its name) even when hidden or locked. With Edit Mode's "Snap" on it snaps flush to the other Edit Mode frames, the screen edges and the screen centre; without it, it stays where you drop it. Shift-drag still works as before.

## 1.1.1

- The shared settings window (BencepoUI) is now one version for all Bencepo addons: "Report a bug" sits in a footer of its own, and the hint in the title row no longer runs into the title.

## 1.1.0

- Frame and background for the dock, each on or off, with a colour of your choice (window: Look). The background also has its own opacity.
- Opacity of the whole dock from 0 to 100 %. At 0 % the buttons are invisible but still clickable, and keybindings keep working.

## 1.0.1

- New icon in the addon list and in the addon menu at the minimap, part of the new Bencepo logo family.

## 1.0.0

- Two use buttons for the top and bottom trinket, with cooldowns. Keybindings for both.
- Flyout with the trinkets in your bags: left-click equips to the top slot, right-click to the bottom slot.
- In combat the flyout queues the swap: it happens as soon as combat ends, shown as a small icon on the button.
- No background work: bags are read only when the flyout opens.
- Side by side or stacked, flyout up or down, scale, lock, Shift-drag to move.
- Settings window of its own with a "Report a bug" button.
