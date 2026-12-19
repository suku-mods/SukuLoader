#!/usr/bin/env bash
# Installs SukuLoader for the game running under Proton: writes
# override.cfg next to the game. Run from the game folder: ./install-linux.sh
set -euo pipefail
GAME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ -f "$GAME/TouhouSukusukuRacing.exe" ]] || { echo "Extract the zip into the game folder first." >&2; exit 1; }
if [[ -f "$GAME/override.cfg" ]] && ! grep -qE "sukusuku-mods|SukuLoader" "$GAME/override.cfg"; then
	echo "override.cfg exists and is not from SukuLoader; not touching it." >&2; exit 1
fi
printf '; Written by SukuLoader installer\n; Delete this file to play without mods.\n\n[autoload]\n\nSukusukuModLoader="*Z:%s/mods/mod_loader.gd"\n' "$GAME" > "$GAME/override.cfg"
echo "SukuLoader installed. Start the game; the main menu has a Mods button."
