# Bots

- Bots are karts whose `controller` is an `AiDriver`
  (`res://kart/ai_driver.gd`). The difficulty picks the class: normal, hard
  and ruthless, and from the 17th racer on a simpler driver that never
  drifts.
- `controller.attack_style`: `0` soft, `1` serious, `2` ruthless. Softer
  bots wait longer before attacking, and deliberately miss some shots.
- Bots don't get speed catch-up; only the item draw favours racers behind.
- Bots only run offline and on the online host.

### Making bots use a new item

A bot will hold an item kind it doesn't know forever. With
[`loader.register_item`](../api.md#item-kinds) you only write `ai_wants`: the
loader runs the step below and presses the key for the bot. How it works:

- each physics frame, for every bot holding your item, track how long it
  has held it;
- skip it while `controller._item_delay > 0` (the bot's pause after any
  item, 0.65–0.8 s), while it reverses out of trouble
  (`controller._reverse_time > 0`), during the roulette, or when it isn't
  driving;
- decide: for an attack, aim at racers **ahead**, where they will be when
  it arrives; let softer styles wait longer and need a surer chance; use it
  anyway after a while, so no bot holds it forever;
- use the item, then set `controller._item_delay` again like the game does.

Handy, up-to-date fields on the driver: `_ahead`, `_behind`, `_held_time`,
`_curve`, `_lateral` (private).

### Things that break bots

- A node in the `"projectile"` group must have `owner_kart`, `kind`,
  `velocity` and `_dead`, or every bot's planning errors. Keep your own
  projectiles out of that group unless they extend the game's projectile.
- Changing kart stats or the bot's `skill` after the race starts has no
  effect on how fast bots think they can corner.
