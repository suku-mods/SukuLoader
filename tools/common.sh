# Shared by the tools in this folder. Sourced, not run.
#
# Folders (override with environment variables):
#   SUKULOADER        this repository
#   SUKU_MODS_DIR     where your mods are: every folder in it with a mod.json
#                     (default: the folder that contains SukuLoader)
#   SUKU_DIST_DIR     where release zips go (default: $SUKU_MODS_DIR/dist)
#   SUKUSUKU_GAME_DIR the game folder (default: found in your Steam
#                     libraries, see find_game below)
SUKULOADER="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUKU_MODS_DIR="$(cd "${SUKU_MODS_DIR:-$SUKULOADER/..}" && pwd)"
SUKU_DIST_DIR="${SUKU_DIST_DIR:-$SUKU_MODS_DIR/dist}"
GAME_FOLDER="东方白泽赛车"  # the game's folder name under steamapps/common

# The game folder: in one of the Steam libraries listed in
# libraryfolders.vdf (native Steam, the ~/.steam link, Flatpak Steam).
find_game() {
	local vdf path
	for vdf in "$HOME/.steam/steam/steamapps/libraryfolders.vdf" \
		"$HOME/.local/share/Steam/steamapps/libraryfolders.vdf" \
		"$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/libraryfolders.vdf"; do
		[[ -f "$vdf" ]] || continue
		while IFS= read -r path; do
			if [[ -d "$path/steamapps/common/$GAME_FOLDER" ]]; then
				echo "$path/steamapps/common/$GAME_FOLDER"
				return 0
			fi
		done < <(grep -oP '^\s*"path"\s*"\K[^"]+' "$vdf")
	done
	return 0
}
GAME="${SUKUSUKU_GAME_DIR:-$(find_game)}"

loader_version() {
	grep -oP 'const VERSION := "\K[^"]+' "$SUKULOADER/loader/mod_loader.gd"
}

# Mod folders: each argument is a mod id (a folder in $SUKU_MODS_DIR) or a
# path to a mod folder; no arguments means every mod in $SUKU_MODS_DIR.
mod_dirs() {
	local arg d
	if [[ $# -gt 0 ]]; then
		for arg in "$@"; do
			if [[ -f "$arg/mod.json" ]]; then
				(cd "$arg" && pwd)
			elif [[ -f "$SUKU_MODS_DIR/$arg/mod.json" ]]; then
				echo "$SUKU_MODS_DIR/$arg"
			else
				echo "No mod '$arg' (not a folder with mod.json, nor one in $SUKU_MODS_DIR)" >&2
				exit 1
			fi
		done
	else
		for d in "$SUKU_MODS_DIR"/*/; do [[ -f "$d/mod.json" ]] && echo "${d%/}"; done
	fi
	return 0
}

mod_field() {  # mod_field <dir> <key>
	python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$1/mod.json" "$2"
}

# Copy a mod's game files into <dest>. Never copied: .git, .gitignore,
# CLAUDE.md, tools/ (helper scripts) and the player's music/, sounds/,
# icons/, replace/ and game_files/. Files removed from the mod are removed
# from <dest>, except in those player folders.
copy_mod() {  # copy_mod <mod dir> <dest>
	local src="$1" dest="$2"
	mkdir -p "$dest"
	(cd "$dest" && find . -type f ! -path './sounds/*' ! -path './music/*' ! -path './icons/*' \
		! -path './replace/*' ! -path './game_files/*' -print0) |
		while IFS= read -r -d '' f; do
			[[ -e "$src/$f" ]] || rm -f "$dest/$f"
		done
	(cd "$src" && find . -type f ! -path './.git/*' ! -name '.gitignore' ! -name 'CLAUDE.md' ! -path './tools/*' \
		! -path './music/*' ! -path './sounds/*' ! -path './icons/*' ! -path './replace/*' ! -path './game_files/*' -print0) |
		while IFS= read -r -d '' f; do
			mkdir -p "$dest/$(dirname "$f")"
			cp "$src/$f" "$dest/$f"
		done
}

# Write the loader into <game>/mods/ and the override.cfg that loads it.
install_loader() {
	[[ -f "$GAME/TouhouSukusukuRacing.exe" ]] || { echo "Game not found: $GAME (set SUKUSUKU_GAME_DIR)" >&2; exit 1; }
	if [[ -f "$GAME/override.cfg" ]] && ! grep -qE "sukusuku-mods|SukuLoader" "$GAME/override.cfg"; then
		echo "$GAME/override.cfg exists and was not written by SukuLoader; not touching it." >&2
		exit 1
	fi
	mkdir -p "$GAME/mods"
	cp "$SUKULOADER"/loader/*.gd "$GAME/mods/"
	# Under Proton Z: is the Linux root. On native Windows set
	# SUKUSUKU_WINDOWS_GAME_DIR (for example C:/Games/Sukusuku), or use the
	# installer from a release zip.
	local win_game="${SUKUSUKU_WINDOWS_GAME_DIR:-Z:$GAME}"
	cat > "$GAME/override.cfg" <<CFG
; Written by SukuLoader tools/install.sh
; Loads SukuLoader. Delete this file to start the game without mods.

[autoload]

SukusukuModLoader="*$win_game/mods/mod_loader.gd"
CFG
	echo "installed SukuLoader $(loader_version) into $GAME"
}
