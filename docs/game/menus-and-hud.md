# Menus and the HUD

### Matching the game's look

Menu screens extend `res://ui/menu_base.gd`. Its helpers build buttons and
labels that look and sound like the game's: `_label(...)`,
`art_button(...)`, `icon_button(...)`, `surface(...)`, `_sound(...)`. Find the
screen node (`loader.watch_nodes(ID, "res://ui/<screen>.gd", ...)`), and
call its helpers to build your controls (the loader builds Custom Rules
rows this way). For a setting, prefer the Mods page
([settings](../settings.md)); for a Custom Rules row, use
[`loader.add_rule`](../api.md#custom-rules-rows).

Things to know:

- Screens rebuild their content when you switch tabs or the language
  changes; anything you added there is freed. Re-add it when you see it is
  gone.
- Gamepad and keyboard focus is wired by each screen; controls you add are
  not in it unless you wire them yourself.
- Text is translated by the game's own Chinese strings; your own text isn't
  translated unless you do it.

The main menu has a free page mechanism: SukuLoader's Mods page is one.

### The race HUD

The HUD (`current_scene.hud`) draws at a 1152×648 reference size under
`hud._root`. The item slot is `hud._item_icon`, a TextureRect.

- The HUD only refreshes the slot when the item changes, so a texture you
  set stays until the next change.
- A custom item icon: the loader adds its own TextureRect as a child of
  `_item_icon` and shows it while a mod item is held.
- A restart makes a new HUD; split screen has one HUD per player.
