#!/usr/bin/env bash
# Start a second copy of the game on this PC (Linux, Proton), to test online
# play over LAN: the Steam copy hosts, this one joins 127.0.0.1.
#
#   tools/second-copy.sh            start it (the first run copies the prefix)
#   tools/second-copy.sh --log      print its log path and exit
#   tools/second-copy.sh --reset    delete its prefix and exit
#
# It runs the same game folder (and so the same mods) with its own Wine
# prefix, so its saves and godot.log are its own. The prefix starts as a
# copy of the game's Steam prefix (your unlocks), in $SECOND_COPY_DIR
# (default ~/.local/share/sukuloader-second-copy). Proton: $PROTON (default
# Proton - Experimental in the Steam library).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

STEAM_ROOT="${STEAM_ROOT:-$HOME/.local/share/Steam}"
STEAM_PREFIX="${STEAM_PREFIX:-$(dirname "$(dirname "$GAME")")/compatdata/5572500}"
COPY_DIR="${SECOND_COPY_DIR:-$HOME/.local/share/sukuloader-second-copy}"
PROTON="${PROTON:-$STEAM_ROOT/steamapps/common/Proton - Experimental/proton}"
LOG="$COPY_DIR/pfx/drive_c/users/steamuser/AppData/Roaming/Godot/app_userdata/TouhouSukusukuRacing/logs/godot.log"

case "${1:-}" in
	--log) echo "$LOG"; exit 0 ;;
	--reset) rm -rf "$COPY_DIR"; echo "removed $COPY_DIR"; exit 0 ;;
	"") ;;
	*) echo "usage: $0 [--log | --reset]" >&2; exit 2 ;;
esac

[[ -x "$PROTON" ]] || { echo "No Proton at $PROTON (set PROTON=/path/to/proton)" >&2; exit 1; }
[[ -f "$GAME/TouhouSukusukuRacing.exe" ]] || { echo "No game in $GAME" >&2; exit 1; }
if [[ ! -d "$COPY_DIR/pfx" ]]; then
	[[ -d "$STEAM_PREFIX/pfx" ]] || { echo "No Steam prefix at $STEAM_PREFIX; start the game from Steam once" >&2; exit 1; }
	echo "copying the game's prefix to $COPY_DIR (once)..."
	mkdir -p "$COPY_DIR"
	cp -a "$STEAM_PREFIX/." "$COPY_DIR/"
fi
echo "starting the second copy; its log: $LOG"
cd "$GAME"
STEAM_COMPAT_DATA_PATH="$COPY_DIR" STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_ROOT" SteamAppId=5572500 \
	exec "$PROTON" run "$GAME/TouhouSukusukuRacing.exe"
