# Testing and debugging

There is no test suite: a mod works when the game log says so.

## The log

- Windows: `%APPDATA%\Godot\app_userdata\TouhouSukusukuRacing\logs\godot.log`
- Linux (Proton): `<steam library>/steamapps/compatdata/5572500/pfx/drive_c/users/steamuser/AppData/Roaming/Godot/app_userdata/TouhouSukusukuRacing/logs/godot.log`

Every loader line starts with `[ModLoader]`: `<id> <version>: loaded`,
`disabled`, or the reason a mod could not load.

## Checking

- **The log is your test.** Log what your mod does with `loader.log_info`
  and `loader.log_error`, start the game and read `godot.log`. A script error
  shows as `SCRIPT ERROR`, and the Mods page marks the mod as not loaded.
- The game writes the log in batches: lines from a race may only appear
  after a while, or when the game closes.
- **Compile-check without the game:** `tools/check.sh <id>` ([tools.md](tools.md)) checks every
  script of a mod with a headless Godot (set `GODOT` to any Godot 4 binary).
  Game classes like `Kart` or `RaceManager` don't exist there, so keep
  references to game objects untyped (`Node`, `Object`) and call them by
  name, as the examples do.
- Common errors:
  - `Cannot infer the type of "x"`: with `:=` the value needs a known type;
    write `var x: Node3D = ...` instead.
  - Reading a constant through an untyped object (`some_node.MY_CONST`)
    fails; use `get_script().get_script_constant_map()` or a function.
  - Writing to a game constant (a weight table, a sound list) is silently
    ignored.
