#!/usr/bin/env bash
# Turn mods off: remove override.cfg and the loader scripts from the game
# folder. The mods/ folder (mods, settings, the player's files) is kept.
#
#   tools/uninstall.sh
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
if [[ -f "$GAME/override.cfg" ]]; then
	if grep -qE "sukusuku-mods|SukuLoader" "$GAME/override.cfg"; then
		rm "$GAME/override.cfg"
		echo "removed $GAME/override.cfg"
	else
		echo "$GAME/override.cfg was not written by SukuLoader; not touching it." >&2
	fi
fi
for f in "$SUKULOADER"/loader/*.gd; do rm -f "$GAME/mods/$(basename "$f")"; done
echo "mods are off; $GAME/mods/ was kept"
