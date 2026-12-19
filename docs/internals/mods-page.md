# The Mods page and the game menu

How `loader/mod_menu.gd` fits into the game's menu (checked 2026-12-18, game 4.7.1).

- One script, `main_menu.gd` (extends `menu_base.gd`), runs both the main menu
  and the pause menu (`pause_menu = true`).
- Layout is in a 1280 x 720 canvas, `_canvas` (a Control). The language selector
  (`LanguageSelector`, an OptionButton) sits at `(1020, 24)` with a globe icon at
  `(976, 28)`. The loader's Mods button is at `(842, 24, 120 x 38)`.
- `_show(page)` empties `_page` and rebuilds it. `"home"` is the button column;
  any other page opens the settings panel (`_settings_panel`, `(646, 82, 572 x
  552)`). `_page` is placed at `(682, 158)`, 490 x 475, and gets a title label
  at `(0, -52)` plus a back button. `"video"`, `"audio"` and `"controls"` are
  filled in by the game; other names stay empty, which is how the Mods page
  gets in.
- Helpers in `menu_base.gd`: `_label(parent, text, pos, font_size, color = INK)`,
  `art_button(parent, text, rect, action, primary = false)`,
  `icon_button(...)`, `panel(...)`. Colors: `INK`, `MUTED` (`#9db9bc`), `MINT`
  (`#8ee9be`).
- The volume sliders are `CONTROLLER_SLIDER` instances (`ui/controller_slider.gd`)
  styled with a `#22454a` rail and `MINT` fill (see settings.md).

## Layout of the Mods page

- Left half: a dark `panel()` at canvas `(62, 82, 572 x 552)`, the mirror of the
  settings panel, with the title "Mods", the number of mods and a scrolling
  list: one `art_button` per mod (the selected one is `primary`), its version
  and On/Off (or "Error") on the right of the entry, and the mods folder at the
  bottom.
- Right half, in the game's settings panel: the selected mod's name as the
  page title, version and author, description, the "Load this mod" toggle
  (with "Restart the game to apply."), its error, its settings and its folder.
- Everything is a child of `_page`, given as offsets from `(682, 158)`, so the
  game's `_show()` frees it like its own pages. `_show("mods")` runs only when
  the page opens (it slides and fades the page in and pops the panel).
  Selecting or toggling a mod removes only the loader's own nodes and builds
  both halves again, without that animation (the list keeps its scroll
  position, focus goes back to the pressed control). The game's back button
  and Esc go back to the home page as before.
- The Mods button toggles: when the page is open (`menu._tab == "mods"`) it
  calls `_show("home")`, like the back button.
- The see-through list panel would show the title logo (`_logo`) on the left
  half: it is hidden while the page is open and shown again when the panel
  leaves the tree.
- The selected entry is a `primary` button, which draws an arrow at its right
  end; each entry's state text stops 58 px before the right edge.
