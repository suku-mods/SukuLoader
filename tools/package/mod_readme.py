"""Print the README-<id>.txt of a mod's release zip: what it is, how to
install it, and the "## Credits" section of the mod's README.md.

    python3 -I mod_readme.py <mod dir>
"""
import json
import re
import sys

d = sys.argv[1]
m = json.load(open(f"{d}/mod.json", encoding="utf-8"))
name = f"{m.get('name', m['id'])} {m.get('version', '')}".strip()
RULE = "-" * 44
LOADER_URL = "https://github.com/suku-mods/SukuLoader/releases"
out = [
    name,
    "=" * len(name),
    "",
    m.get("description", ""),
    "",
    f"Needs SukuLoader {m.get('loader', '')} or newer: install it first, from its own zip.".replace("  ", " "),
    f"Download it here: {LOADER_URL}",
    "",
    "Install",
    RULE,
    "1. In Steam: right-click the game > Manage > Browse local files.",
    "2. Unzip everything from this zip into that folder (next to",
    f"   TouhouSukusukuRacing.exe). It adds the folder mods/{m['id']}/.",
    "3. Start the game. The mod's settings are on the Mods page (main menu,",
    "   top right).",
    "4. Have fun!",
    "",
    "Updating",
    RULE,
    "Unzip the new zip over the old files. Your own files (music, sounds,",
    "settings) are kept.",
    "",
    "Removing",
    RULE,
    f"Delete the folder mods/{m['id']}/, or switch the mod off on the Mods page.",
    "",
    f"More: mods/{m['id']}/README.md",
]
try:
    readme = open(f"{d}/README.md", encoding="utf-8").read()
    found = re.search(r"^## Credits\s*\n(.*?)(?=^## |\Z)", readme, re.M | re.S)
    if found:
        out += ["", "Credits", RULE, found.group(1).strip()]
except OSError:
    pass
print("\n".join(out))
