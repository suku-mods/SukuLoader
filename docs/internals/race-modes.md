# Race modes (loader/race_modes.gd)

How `register_race_mode()` puts mod modes into the game's menus. Game 4.7.1.

## Course select

The course screen keeps its mode list in an OptionButton (standard, points
series, time trial, in that order) and stores the picked index in
ProjectSettings meta `menu_race_mode`. Only "points series" and "time trial"
change what the start button does; any other index starts a standard race.

- The loader adds one entry per mod mode after the game's three, and stores
  the picked mode in ProjectSettings meta `sukuloader_race_mode`
  (`"mod_id/key"`, `""` for a game mode).
- On opening, the screen selects its stored index clamped to the game's
  three: ours would come back as "time trial". So before the screen is
  ready the loader sets `menu_race_mode` to 0, and afterwards selects the
  mod entry again and lets the screen refresh its other controls.
- In a race the mod mode counts while `menu_race_mode` points past the
  game's three (a points series, time trial or split screen clears it).

## Online lobby

The room page builds its mode list (standard, points series) each time it
is rebuilt, which happens on every room change. Only the host can change
it; the game reads "points series or not" from it, so any other entry plays
a standard race.

- The loader adds the mod entries to every new list and selects the room's
  mode in it.
- The host's choice goes to every guest as a loader message
  (`["race_mode", "mod_id/key"]`), again when someone joins and when a race
  loads. Leaving the room forgets it.
- `race_mode()` online is the host's choice, and `""` while that mod is off
  for the race (the mod check, [net.md](net.md)).
