# Tools

Scripts in SukuLoader's `tools/` for writing, testing and releasing mods
(Linux; they need bash and python3, `package.sh` also 7z).

They expect your mods in folders next to SukuLoader:

```
suku-mods/
├── SukuLoader/
├── my_mod/        (mod.json, main.gd, ...)
├── other_mod/
└── dist/          (release zips, made by package.sh)
```

Set `SUKU_MODS_DIR` to use another folder, `SUKU_DIST_DIR` for the zips and
`SUKUSUKU_GAME_DIR` for the game (default: the Steam library one). A mod can
be given by id (a folder in `SUKU_MODS_DIR`) or by its path.

| Command | What |
|---|---|
| `tools/new-mod.sh <id> ["Name"]` | a new mod from `templates/mod/`, with `git init` |
| `tools/check.sh [mod...]` | compile-check scripts without the game (all mods and the loader by default). Needs a headless Godot 4: `GODOT=/path/to/godot` |
| `tools/install.sh [mod...]` | the loader and the mods (all by default) into the game. `--loader`: only the loader |
| `tools/uninstall.sh` | turn mods off: removes `override.cfg` and the loader scripts, keeps `mods/` |
| `tools/second-copy.sh` | a second copy of the game on this PC (own Wine prefix, saves and log) to test online play over LAN: the Steam copy hosts, it joins `127.0.0.1`; `--log` prints its log path |
| `tools/package.sh [--with-sounds] [--with-assets] [mod...]` | release zips, below |
| `tools/normalize_audio.py --lufs -14 FILE...` | even out loudness (music -16, voices and effects -14); `--out new.mp3` converts |

Install and package never overwrite or ship the player's files:
`mods/<id>/music/`, `sounds/`, `icons/`, `replace/`, `game_files/`
and `mods/mod_settings.cfg`. These folder names are reserved for files the
player adds: read the player's own files from them, and don't ship your
mod's files in them. A mod's
`tools/` folder is for its own helper scripts and is never installed.

## Release zips

`package.sh` writes into `dist/`:

| Zip | For |
|---|---|
| `loader/SukuLoader-<version>.zip` | the loader, its installers and README.txt: every player needs it |
| `mods/<id>/<id>-<version>.zip` | one mod (`mods/<id>/` plus `README-<id>.txt`: install, needed loader, credits). Players pick the mods they want |

A mod's zip holds the files git tracks or would track: anything in the
mod's `.gitignore` (art or sounds you can't share, for example) stays out
of the zip, while `install.sh` still copies it into your own game. A mod
folder that is not a git repository is zipped whole, with a warning.

There is no zip with everything: players choose what to install.
An existing zip is never replaced and old zips are never deleted.
`--with-sounds` adds your own `<game>/mods/<id>/sounds/` to the zips.
`--with-assets` also builds `mods/<id>/<id>-<version>-with-assets.zip`: the
mod with its git-ignored files too (your own build of art or sounds you may
not publish, to share privately), still without git-ignored `src/` folders
(sources such as `.kra` files), the player's folders and developer files.
