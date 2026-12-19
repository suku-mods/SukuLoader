# Mod item kinds

How `loader/items.gd` runs `loader.register_item()` items (game 4.7.1).

- Kinds are `ITEM_KIND_BASE` (200) + `"mod/key".hash() % 65536` (the next
  free number on a clash, logged): the same on every game whatever other
  mods it has, which online play needs.
- **Draw.** Every physics frame, for each kart whose `roulette_timer` is
  above 0, a snapshot of `race._race_time`, `_global_item_ready` and
  `_last_draw_was_ufo` is taken. `item_inventory_changed` with the roulette
  at 0 after it spun is a fresh draw: the game has drawn from its pool (total
  T, summed like `ItemDB.draw()`: `_position_pool(band)`, the race's
  `_item_multipliers_for_draw(place)`, minus kinds cooling down in the
  snapshot). With probability W / (T + W), W the mod items' weights for the
  band times their Custom Rules multiplier, a mod item replaces it; the
  global cooldown or UFO mark the game's pick set is undone. An empty band
  falls back to every band, like the game.
- **Use.** The node's `_physics_process` runs before the race scene (the
  loader is an autoload), so it sees the item key press first. The player's
  key and bots' `ai_wants` call `press()`: arm (`armed_item`, the game's
  "arm" sound, 0.25 s cooldown) or `on_use`; then the slot is cleared and a
  0.3 s `_item_cooldowns` entry stops the race manager acting on the same
  press. Conditions match the game's `_use_item()`.
- **Bots.** Skipped while `_item_delay` or `_reverse_time` is above 0; after
  a press `_item_delay` is set to 0.65–0.8 s like the game does.
- **HUD.** A TextureRect and a name Label are added as children of the HUD's
  `_item_icon` and shown while the local player holds a mod item.
- **Online.** Only items whose
  mod `net_mod_ready()` (every racer has it, same version) are drawn or
  usable. The host does all of the above for every kart. Guests:
  `held_item`/`item_count` arrive through the game's snapshots and its
  `item_inventory` event; their item key is sent by the game itself for any
  held kind (`_actions`, bit 1, `item_kind` = the held kind) into
  `GameNetwork._inputs[peer]`. The host reads that bit there (before
  `remote_controller.gd` turns it into `item_input`), clears it, and calls
  `press()`. Armed state online is kept in items.gd (`_armed`), never in
  `kart.armed_item`: the game sends that field to guests, whose
  `_apply_item_inventory` would build a held-item model
  (`items/held_item.gd`) for an unknown kind. The host sends `arm` and
  `use` (with `kart_index`) on the loader's own channel (`sukuloader`);
  guests run `on_arm` and emit the signals. The HUD icon works on guests
  for their own kart.
