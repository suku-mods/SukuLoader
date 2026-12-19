#!/usr/bin/env bash
# Start a new mod from templates/mod/.
#
#   tools/new-mod.sh <id> ["Display Name"]
#
# Creates $SUKU_MODS_DIR/<id>/ (mod.json, main.gd, README.md, .gitignore)
# and runs `git init` in it. Nothing is committed.
# <id>: lower case letters, digits and _; it is also the folder name.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
id="${1:-}"
[[ "$id" =~ ^[a-z][a-z0-9_]*$ ]] || { echo "usage: tools/new-mod.sh <id> [\"Display Name\"]  (id: a-z, 0-9, _)" >&2; exit 2; }
name="${2:-$id}"
dest="$SUKU_MODS_DIR/$id"
[[ ! -e "$dest" ]] || { echo "$dest already exists" >&2; exit 1; }
author="$(git config user.name 2>/dev/null || echo "$USER")"
cp -r "$SUKULOADER/templates/mod" "$dest"
for f in "$dest"/mod.json "$dest"/main.gd "$dest"/README.md; do
	ID="$id" NAME="$name" AUTHOR="$author" LOADER="$(loader_version)" python3 -I -c '
import os, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
for k in ("ID", "NAME", "AUTHOR", "LOADER"):
    s = s.replace(f"__{k}__", os.environ[k])
open(p, "w", encoding="utf-8").write(s)' "$f"
done
git -C "$dest" init -q
echo "created $dest"
echo "next: edit main.gd, then tools/check.sh $id && tools/install.sh $id"
