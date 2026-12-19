# Contributing

Thanks for helping! SukuLoader is the mod loader for Touhou Sukusuku Racing;
each mod lives in its own repository.

## Setup

1. Own the game on Steam (app 5572500). On Linux it runs under Proton.
2. Put this repository and the mods you work on side by side:

   ```
   suku-mods/
     SukuLoader/
     my_mod/
     ...
   ```

3. A Godot 4 binary for `tools/check.sh`: `godot` on your PATH, or set
   `GODOT=/path/to/godot`.
4. The tools find the game in your Steam libraries; if not, set
   `SUKUSUKU_GAME_DIR` to the game folder.

## Making a change

```sh
tools/check.sh            # compile-check the loader and every mod
tools/install.sh          # install the loader and the mods into the game
```

Then start the game and read `godot.log` ([docs/testing.md](docs/testing.md)):
`[ModLoader]` lines show what the loader did, `SCRIPT ERROR` what broke.
There is no test suite: a change is done when the log shows it working.

## Rules

- **Mods depend on the API.** Never remove or change a member of the loader
  API; add new ones, raise `VERSION` in `loader/mod_loader.gd` (minor), and
  add a row to the table in [docs/api.md](docs/api.md#reference).
- **Never ship the game's files**: no extracted models, sounds, textures or
  scripts. The docs describe how the game behaves in plain words; they never
  paste its code.
- **The player's files are never overwritten**: `mods/<id>/music/`,
  `sounds/`, `icons/`, `replace/`, `game_files/` and `mods/mod_settings.cfg`.
- Mark in the docs what is untested (follows from the game's code, but no
  mod has tried it yet).

## Assets

The repositories hold code and docs. Pictures, sounds, music and models are
not in them: the mods fall back to the game's own icons and sounds, or let
players add their own files (each mod's README says where). Releases may
come with assets.

## Pull requests

Small, focused changes are easiest to review. Describe what you changed and
how you checked it in the game (a few `godot.log` lines help).
