# Karts

A kart is a `CharacterBody3D` on collision layer 2; the road and walls are
on layer 1.

Useful members (read them freely; write with care):

| Member | What |
|---|---|
| `speed`, `max_speed`, `velocity` | current speed and limit (m/s) |
| `move_state` | `0` locked (countdown), `1` driving, `2` spun out |
| `held_item`, `item_count`, `armed_item` | the item, its uses left, and a two-press item that is ready |
| `roulette_timer` | above 0 while the item roulette spins |
| `boosts` | active boosts by source name |
| `controller` | the node that drives it: player, bot or online |
| `course_motion` | a node that moves the kart instead of normal driving (below) |
| `up_direction`, `forward()` | the kart's up and forward vectors |
| `is_invincible()` | star, after a hit, etc. |

Useful calls:

- `apply_boost(time, extra_speed, "my_source", "pad")`: a boost. Use your own
  source name so it doesn't merge with the game's; the last argument picks
  the streak colour.
- `spin_out(time, ...)`, `squash(...)`: knock a kart out (but see
  [Items](items.md#hits): `race.on_projectile_hit` does a full, fair hit).
- `clear_boosts()`, `respawn(transform)`.

### Inputs belong to the controller

Each frame the kart asks its `controller` for inputs (`steer_input`,
`throttle_input`, `item_input`, ...). Anything you write to these from
outside is overwritten. To change how a kart is driven, either wrap its
controller (your node with `poll(kart, delta)` that calls the old one and
then changes the inputs; untested), or take the kart over with a course
motion.

### Moving a kart: course motion

The game's own broom and UFO items move karts this way.

Make a node with two methods and set `kart.course_motion = node`:

- `advance_kart(kart, delta) -> bool`: called every frame instead of the
  kart's normal driving. Move the kart yourself (for example
  `kart.move_and_collide(step)`) and return `true`. Return `false` to let it
  drive normally this frame.
- `cancel_kart(kart)`: the game calls this when the kart is respawned or
  locked, and you call it when you're done. Set `kart.course_motion = null`
  and undo everything you changed. It may be called twice.

Things to handle:

- Don't take a kart that already has a `course_motion`, is on the broom
  (`broom_riding`) or the UFO (`boosts.has("ufo")`), or is finished.
- Karts push each other through their own contact code. While you move one,
  turn off its kart collisions (`set_collision_mask_value(2, false)`) and
  restore them afterwards.
- Undo your changes in `_exit_tree()` too: a restart can free your node in
  the middle of a ride.
- Call `race.sync_checkpoint_position(kart)` when the ride ends.
