#!/usr/bin/env bash
# Install SukuLoader and mods into the game folder.
#
#   tools/install.sh               loader + every mod in $SUKU_MODS_DIR
#   tools/install.sh <mod>...      loader + these mods (ids or folder paths)
#   tools/install.sh --loader      only the loader
#
# The player's files are never overwritten: mods/<id>/music/, sounds/,
# icons/, replace/, game_files/ and mods/mod_settings.cfg. Folders: see common.sh.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

install_loader
[[ "${1:-}" == "--loader" ]] && exit 0
while read -r dir; do
	id="$(mod_field "$dir" id)"; id="${id:-$(basename "$dir")}"
	copy_mod "$dir" "$GAME/mods/$id"
	echo "installed $id $(mod_field "$dir" version)"
done < <(mod_dirs "$@")
