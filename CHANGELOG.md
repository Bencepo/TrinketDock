# Changelog

## Unreleased

TrinketDock 2.0: a new look for the buttons, the flyout and the settings window, a Button look section, a dock frame that follows the button shape, Edit Mode with snapping, a window look of your own, and fixes for taint, swaps while dead and drags into combat.

### New

- Settings reorganised: tabs instead of eight closed sections. Dock (Buttons, Flyout), Swap rules, and Look with three pages: Buttons (Scale, Spacing and Padding together, then the button look), Dock frame and Window (style, window look, Minimap button).
- Settings window with a centred header (logo next to the name, Report a bug, What's new and Website as round buttons) and tabs; settings strings: Export and Import at the bottom (BencepoUI 33).
- Report a bug (round bug button in the settings header): a window with the link for a new issue and a report to copy: version, game client, language, the errors this addon caught (with how often) and its last steps. "Clear errors" empties the list.
- When this addon causes a Lua error, a small message says so once per error and session (never in combat); a click opens the report.
- What's new: after an update, once per version, a window lists the changes of that version. Switch "Show after an update" in it; the round sparkle button in the settings header opens it any time.
- Share settings: Export gives your settings as one line of text, Import takes such a line and shows each change ("setting: now -> new") before anything is applied. Window positions, histories and records are not part of it.
- Shared toolkit updated to BencepoUI 35: the round buttons in the settings header (What's new, Report a bug, Website) keep at least 14 px from the logo; with a long name they move closer to the edge and get a little smaller instead of touching it, the close button takes the same size.
- Swap rules (settings, tab Swap rules): a trinket of your choice per slot while mounted (Carrot on a Stick is preselected when it is in your bags) or while rested in a city or an inn; the one worn before goes back when it ends. Mounted comes first. Swaps happen out of combat only (in combat, while casting or dead they wait), and a trinket you put on yourself meanwhile stays on.
- New section Button look: shape (square, rounded, round), spacing, frame line and its colour, hover colour, dark well, cooldown numbers, reset. The section Look is now Dock; its colour swatches no longer cover the Opacity slider.
- Dock: new slider Padding (0 to 16 px), how far frame and background reach around the buttons.
- Edit Mode (BencepoUI 27): the dock's mover is now the shared one of the Bencepo addons (same look, snapping and Scale panel as before, now also snapping to Edit Mode's grid when it is shown).
- Dock moved with Shift-drag: with Edit Mode's Snap on (Esc > Edit Mode), it now also snaps when you drag it outside Edit Mode: to the grid when it is switched on, the screen's edges and centre lines, and other frames.
- Appearance > window look: background colour (applies at once) and an accent colour of your own (applies after a reload), with Reset look.
- Short command /td opens the addon (next to the long one).
- /tdock menu (or /tdock alone) opens the window.

### Look

- The buttons and the flyout in the new look: trimmed icons in a thin frame on a dark background, the accent colour on hover, the flyout on a dark panel. Default frame and background colours follow the logo (Reset colours applies them). Appearance > Style "Blizzard (game look)" keeps the old buttons.
- Frame and background of the dock follow the button shape: rounded corners for Rounded, a pill for Round.
- New look of the settings window: the logo large at the top with the name in Cinzel, Report a bug, Ko-fi and the website as round buttons, the main actions as tiles with icons, sections with icons and switches instead of tick boxes.
- The settings window keeps the short how-to and Reset position on top; the settings below are in sections that open and close with a click on their heading (Buttons, Flyout, Look, General, Appearance), all closed at first. The window is only as tall as the open sections.
- Colours of the Bencepo logo family (warm black, TrinketDock blue). Appearance > Style: Logo, Slate (the old blue grey) or Graphite; applies after a reload.
- The logo in the game (header of the windows) is round now, without the dark square corners, so it fits every background colour.
- Frame line, hover, frame and background colours (settings window): the toolkit's own colour picker in the look of the settings window instead of the game's, opening below the colour box; the background colour has its opacity slider in it, and Cancel puts the old colour back. Shared settings window (BencepoUI 22): a background colour of your own under Appearance > window look now also colours the panels, darker than the frame, and the picker offers a light silver grey instead of the TrinketDock blue.
- Shared settings window (BencepoUI 21): the colour boxes of the window look (background and accent colour) open a small colour picker in the addon's look, with 16 presets and a hex field, instead of the game's. The prompt to reload after a style or accent change is a small window in the same look.
- Settings window (BencepoUI 23): Appearance > window look no longer offers a background colour. The settings window is the addon's only window and keeps the style's own colours completely, frame lines included; a background colour saved before is dropped when the settings window opens. Accent colour and Reset look stay.
- Settings window (BencepoUI 24): the round buttons at the top (Report a bug, Ko-fi, More from Bencepo, Close) have no discs any more.
- Edit Mode panel (Scale): it now uses your own accent colour from the window look, like the settings window.
- Section titles are centred; dropdowns stay inside the window (a long choice uses a smaller font) and show a chevron.
- Settings: the options of a section are centred from top to bottom; with one column also from left to right.
- Settings: switch labels and slider bars always stay inside their section (smaller font or a second line where needed).
- No text in the windows is cut off any more: buttons, tiles and dropdowns grow or wrap to fit their text.
- Shared settings window (BencepoUI 20): simpler and faster code, no visible change.
- Shared toolkit updated to BencepoUI 25 (the header gradient in the other Bencepo addons' windows); no visible change here.
- Shared toolkit updated to BencepoUI 26 (the auction house close button of VendorFloor and TransmogSweep without its ring); no visible change here.
- Shared toolkit updated to BencepoUI 28 (auction house helpers for VendorFloor and TransmogSweep: centred tab text, the auction house window movable by its header); no visible change here.
- Shared toolkit updated to BencepoUI 29 (choices as dropdown rows in the Edit Mode panel, for SwingCast's strip presets later); no visible change here.
- Shared toolkit updated to BencepoUI 30 (a confirm dialog in the popup look, for ProfCD's questions later; Edit Mode panels can be redrawn by the addon); no visible change here.
- Code: unused game globals removed from the lint settings; no visible change.
- Code tidied up for 2.0 (shorter, same behaviour); no visible change.

### Fixes

- Fix: the Key bindings tile no longer opens the game's options (opening them from the addon could taint the game's panels, for example the character frame). It now says in chat where to set the keys: Esc > Options > Keybindings, section AddOns > TrinketDock.
- Fix: Options > AddOns > TrinketDock > Open no longer closes the game's options (that tainted them). The TrinketDock window opens on top of them.
- Fix: the settings toolkit no longer taints the game's popups and Escape menu (blocked actions such as stopping a cast or opening the spellbook).
- Fix: if combat starts while you Shift-drag the dock, the drag is now ended and the new place saved (and snapped) when combat is over. Before, the drag was never ended and the place was lost at the next login.
- Swapping while dead: a click in the flyout now queues the trinket and swaps it once you are alive again (before, the click did nothing). The flyout tooltip says so. The queued line on a dock button reads "Queued:" instead of "Queued after combat:", since a swap also waits for a cast.
- Cooldown swipes: no Lua error if the game hides a trinket's cooldown from addons (secret values); the swipe then shows the game's values as they are.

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
