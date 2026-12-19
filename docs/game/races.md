# Races

## Finding things in a race

| What | How |
|---|---|
| Race manager | `loader.get_race()` and the loader's [race events](../api.md#race-events); or `get_tree().get_first_node_in_group("race_manager")` (it joins the group while the loading screen is still up) |
| Race scene root | `get_tree().current_scene`, it has `activate_race()` |
| All karts | `race.karts` (in start order) or the group `"kart"` |
| The local player's kart | `race.player` |
| Track | `race.track` |
| HUD | `get_tree().current_scene.hud`, a CanvasLayer named `HUD` |
| Camera | group `"chase_camera"` |
| Bots' drivers | `get_tree().current_scene.drivers`, or `kart.controller` |

Signals on the race manager:

| Signal | When |
|---|---|
| `race_started` | GO |
| `countdown_changed(text, big)` | each countdown step |
| `lap_changed(kart, lap, total)` | a kart starts a new lap |
| `standings_changed(order)` | places changed |
| `item_inventory_changed(kart)` | a kart's item changed (roulette, draw, use) |
| `attack_landed(owner, target, kind)` | an item hit someone |
| `race_over(results)` | **the player** finished; bots keep driving |

Also `kart_repositioned(kart)` (a kart was moved or respawned). On each
kart: `race_finished(place)`, `spun_out`, `boost_started(source)`,
`body_contacted(strength)`, `mini_turbo_fired(tier)`.

Race phases (`race.phase`): `0` intro, `1` countdown, `2` racing, `4` the
player has finished. Use 2 and 4 as "the race is running". Phase 3 exists
but is never set.

## Races and laps

- A race has `race.total_laps`; each kart has `lap` (1 on the first lap,
  `total_laps + 1` once finished), `place`, `progress` (distance along the
  track, for ranking) and `finished`. The race manager rewrites `place`,
  `progress` and `lap` every frame: read them, don't set them.
- **Laps are counted by geometry**, not by checkpoints. A lap only counts
  when the kart has covered most of the track and crossed the line.
- **When you move a kart by script, tell the race:**
  - after any move, call `race.sync_checkpoint_position(kart)`;
  - for a jump **forwards** that skips track (like Yukari's gap does),
    also call `race.register_route_transfer(kart, from_offset, distance)`,
    or the next lap won't count (untested from a mod);
  - moving a kart **backwards**, or forwards by real movement each frame,
    needs no transfer.
- Custom rules (`RaceOptions` autoload) hold the player's rule set: speed,
  laps, item weights. They are switched off every time the game starts.
  The game deletes keys it doesn't know when it saves them, so a mod can't
  store its own values there: use [mod settings](../settings.md).
