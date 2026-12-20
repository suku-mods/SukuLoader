# Mod rows on the Custom Rules screen

How `loader/rules_menu.gd` puts `loader.add_rule()` rows into the game's
Custom Rules screen (checked 2026-12-19, game 4.7.1).

- The screen is `res://ui/custom_options.gd`. The loader watches for it with
  `watch_nodes` (at once, not deferred) and checks it every frame.
- Tabs: `_tab` 0 race rules, 1 laps per map, 2 item weights. `_show(index)`
  empties `_content` (inside the `RulesScroll` ScrollContainer), builds the
  tab's rows and sets `_content.custom_minimum_size.y` to their height. Mod
  rows go below that height, and the height grows by the mod rows.
- When the first mod row is no longer a child of `_content`, or the tab
  changed, the game has rebuilt the tab, so the mod rows are built again.
- Race tab rows are 74 px apart: title (540 px), optional tip at y + 34, a
  `SpinBox` at x 566 (x 460 with a disable button at x 670), reset
  `icon_button` at x 785. Item rows are 60 px apart (from y 0; from y 38 in
  game versions without the "Disable all" header): icon frame
  47 x 47, title at x 59 (390 px), `SpinBox` at x 460, 禁用/启用 at x 670,
  reset at x 785. Same sizes and fonts as the game's `_row()`.
- The game's `_refresh()` only touches its own rows (`_inputs`). The loader
  redraws its rows when a value, a disabled state or `RaceOptions.editable()`
  changes: " *" and `MODIFIED` colour when changed, read-only when not
  editable. Captions are the game's Chinese strings, which its buttons
  translate.
- The item weights tab has a "Disable all / Enable all" button above the
  list (`_toggle_all_items`, calling `RaceOptions.toggle_all_items()`; added
  in a game update after 2026-12-19). It only switches the game's items. The
  loader connects to its `pressed` after the game's action and sets every
  mod item the same way: disabled when `RaceOptions.has_enabled_items()` is
  now false, enabled otherwise (a mod item at 0 goes back to its default).
  The button's caption still counts only the game's items.
- Values live in `mod_settings.cfg`: `RaceOptions.sanitize()` drops unknown
  keys from the game's profile. `custom_rules_enabled()` reads
  `RaceOptions.session.enabled` during a race, else `menu_profile().enabled`.
- Not done: gamepad focus for mod rows (the game wires focus only for its
  own rows), sending mod rules to other players online.
