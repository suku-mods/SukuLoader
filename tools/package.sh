#!/usr/bin/env bash
# Build release zips into $SUKU_DIST_DIR (default: dist/ next to SukuLoader):
#   loader/SukuLoader-<version>.zip  the loader and its installers
#   mods/<mod>/<mod>-<version>.zip   one mod each; players pick the ones they
#                                    want and extract them next to the loader
#
#   tools/package.sh [--with-sounds] [--with-assets] [mod...]   default: every mod
#
# --with-sounds puts your own sounds (<game>/mods/<mod>/sounds/) into the
# zips. Music and settings are never included.
# --with-assets also builds mods/<mod>/<mod>-<version>-with-assets.zip: the
# mod with its git-ignored files too (art and sounds you may not publish, to
# share privately), but without git-ignored src/ folders (sources) and the
# player's folders. The normal zip stays as the repository holds it.
#
# A released zip is never replaced: an existing one is kept, so a changed
# mod (or loader) needs a new version first.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
WITH_SOUNDS=0
WITH_ASSETS=0
while [[ "${1:-}" == --* ]]; do
	case "$1" in
		--with-sounds) WITH_SOUNDS=1 ;;
		--with-assets) WITH_ASSETS=1 ;;
		*) echo "unknown option $1" >&2; exit 2 ;;
	esac
	shift
done
command -v 7z >/dev/null || { echo "7z is needed to build zips" >&2; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$SUKU_DIST_DIR"
SUKU_DIST_DIR="$(cd "$SUKU_DIST_DIR" && pwd)"

stage_loader() {  # stage_loader <root>
	mkdir -p "$1/mods"
	cp "$SUKULOADER"/loader/*.gd "$1/mods/"
	cp "$SUKULOADER"/tools/package/install-linux.sh "$SUKULOADER"/tools/package/install.ps1 \
		"$SUKULOADER"/tools/package/*.bat "$1/"
}

## Copy the files git tracks or would track (not in .gitignore), without the
## developer's files and the player's folders: a zip holds what the repository
## holds, so git-ignored files (art you can't share, for example) never ship.
copy_tracked() {  # copy_tracked <mod dir> <dest>
	local src="$1" dest="$2" f
	mkdir -p "$dest"
	(cd "$src" && git ls-files -z --cached --others --exclude-standard) |
		while IFS= read -r -d '' f; do
			case "$f" in
				.gitignore|CLAUDE.md|tools/*|music/*|sounds/*|icons/*|replace/*|game_files/*) continue ;;
			esac
			[[ -f "$src/$f" ]] || continue  # deleted, still in the index
			mkdir -p "$dest/$(dirname "$f")"
			cp "$src/$f" "$dest/$f"
		done
}

stage_mod() {  # stage_mod <mod dir> <root>
	local id; id="$(mod_field "$1" id)"
	if git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		copy_tracked "$1" "$2/mods/$id"
	else
		echo "warning: $1 is not a git repository: zipping every file (.gitignore not applied)" >&2
		copy_mod "$1" "$2/mods/$id"
	fi
	if [[ $WITH_SOUNDS == 1 && -d "$GAME/mods/$id/sounds" ]]; then
		mkdir -p "$2/mods/$id/sounds"
		find "$GAME/mods/$id/sounds" -maxdepth 1 -type f ! -name '_*' -exec cp {} "$2/mods/$id/sounds/" \;
	fi
}

## The whole mod for a private build: copy_mod (every file but the
## developer's and the player's), minus src/ folders git ignores.
stage_mod_with_assets() {  # stage_mod_with_assets <mod dir> <root>
	local id d; id="$(mod_field "$1" id)"
	copy_mod "$1" "$2/mods/$id"
	if git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		while IFS= read -r d; do
			if git -C "$1" check-ignore -q "${d#"$2/mods/$id/"}/"; then
				rm -rf "$d"
			fi
		done < <(find "$2/mods/$id" -type d -name src -prune)
	fi
}

zip_dir() {  # zip_dir <dir> <out.zip>
	if [[ -e "$2" ]]; then
		echo "kept $2 (already released; bump the version to release a change)"
		return 0
	fi
	mkdir -p "$(dirname "$2")"
	(cd "$1" && 7z a -tzip -bso0 -bsp0 "$2" .)
	echo "$2"
}

mapfile -t DIRS < <(mod_dirs "$@")

# The loader alone.
stage_loader "$TMP/loader"
cp "$SUKULOADER/tools/package/README.txt" "$TMP/loader/README.txt"
zip_dir "$TMP/loader" "$SUKU_DIST_DIR/loader/SukuLoader-$(loader_version).zip"

# One zip per mod.
for dir in "${DIRS[@]}"; do
	id="$(mod_field "$dir" id)"
	stage_mod "$dir" "$TMP/$id"
	python3 -I "$SUKULOADER/tools/package/mod_readme.py" "$dir" > "$TMP/$id/README-$id.txt"
	zip_dir "$TMP/$id" "$SUKU_DIST_DIR/mods/$id/$id-$(mod_field "$dir" version).zip"
	if [[ $WITH_ASSETS == 1 ]]; then
		stage_mod_with_assets "$dir" "$TMP/$id-assets"
		cp "$TMP/$id/README-$id.txt" "$TMP/$id-assets/"
		zip_dir "$TMP/$id-assets" "$SUKU_DIST_DIR/mods/$id/$id-$(mod_field "$dir" version)-with-assets.zip"
	fi
done
