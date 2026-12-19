# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

SukuLoader: the mod loader for Touhou Sukusuku Racing (Steam app 5572500), a
Windows Godot 4.7.1 game (on Linux under Proton). The tools find the game
folder (`steamapps/common/东方白泽赛车/`) in the Steam libraries, or use
`SUKUSUKU_GAME_DIR`. Mods are separate repositories next to this one
(`../<id>/`); they depend on this one.

## Layout

- `loader/mod_loader.gd`: the autoload; finds and starts mods, stores settings.
- `loader/mod_menu.gd`: the in-game Mods page (`docs/internals/mods-page.md`).
- `loader/rules_menu.gd`: mod rows on the game's Custom Rules screen (`docs/internals/rules-rows.md`).
- `loader/items.gd`: mod item kinds in races (`docs/internals/items.md`).
- `loader/net.gd`: messages between modded games online, the mod check (`docs/internals/net.md`).
- `loader/race_modes.gd`: mod race modes in the game's mode lists (`docs/internals/race-modes.md`).
- `loader/hud_panels.gd`: race HUD panels grow to fit their content (`docs/internals/hud-panels.md`).
- `tools/`: `new-mod.sh`, `check.sh`, `install.sh`, `uninstall.sh`,
  `package.sh`, `normalize_audio.py`, shared `common.sh`;
  `tools/package/`: the player installers and README that go into zips.
  Documented in `docs/tools.md`.
- `templates/mod/`: the starter mod.
- `docs/`: everything for mod authors; index `docs/README.md`.

## Rules

- Mods use this API: never remove or change a member; add new ones, bump
  `VERSION` (minor), add a row to the table in `docs/api.md`. Planned API is
  in `docs/api-roadmap.md`.
- Docs are public: write behaviour in plain words, mark what is untested,
  never paste the game's code or ship the game's files.
- The player's files are never overwritten: `mods/<id>/music/`, `sounds/`,
  `icons/`, `replace/`, `game_files/` and `mods/mod_settings.cfg`.

## Testing

No test suite. `tools/check.sh`, then `tools/install.sh`, start the game
(`steam steam://rungameid/5572500`) and read `godot.log` (where it is:
`docs/testing.md`; `[ModLoader]` lines, `SCRIPT ERROR`). Stop the game with
`pkill -f TouhouSukusukuRacing.exe` only if you started it.
Never send keyboard or mouse input to the desktop while the user may be using it.
