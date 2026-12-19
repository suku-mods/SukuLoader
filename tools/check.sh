#!/usr/bin/env bash
# Compile-check mod scripts without starting the game.
#
#   tools/check.sh                every mod in $SUKU_MODS_DIR, and the loader
#   tools/check.sh <mod>...       these mods (ids or folder paths)
#   tools/check.sh <file.gd>...   these files
#
# Needs a headless Godot 4: set GODOT to its binary (the Godot editor works).
# Without GODOT: `godot` or `godot4` on PATH, else GDRE Tools
# (gdre_tools.x86_64) on PATH.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
here="$SUKULOADER/tools"
godot="${GODOT:-}"
if [[ -z "$godot" ]]; then
	godot="$(command -v godot || command -v godot4 || command -v gdre_tools.x86_64 || true)"
fi
[[ -n "$godot" && -x "$godot" ]] || { echo "No Godot found: set GODOT=/path/to/godot (Godot 4.x)" >&2; exit 2; }

files=()
add_dir() { while IFS= read -r f; do files+=("$f"); done < <(find "$1" -name '*.gd' -not -path "$1/tools/*" | sort); }
if [[ $# -eq 0 ]]; then
	add_dir "$SUKULOADER/loader"
	while read -r dir; do add_dir "$dir"; done < <(mod_dirs)
else
	for arg in "$@"; do
		if [[ "$arg" == *.gd ]]; then
			files+=("$(realpath "$arg")")
		else
			while read -r dir; do add_dir "$dir"; done < <(mod_dirs "$arg")
		fi
	done
fi
[[ ${#files[@]} -gt 0 ]] || { echo "nothing to check" >&2; exit 2; }
# Godot's banner and blank lines are noise; script errors and results stay.
"$godot" --headless -s "$here/check.gd" -- "${files[@]}" 2>&1 | grep -vE '^$|^Godot Engine'
exit "${PIPESTATUS[0]}"
