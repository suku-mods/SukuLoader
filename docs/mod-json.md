# mod.json

Every mod folder has a `mod.json`; a folder without one is not a mod.

```json
{
  "id": "hello_world",
  "name": "Hello World",
  "version": "0.1.0",
  "author": "you",
  "description": "Shown on the Mods page.",
  "main": "main.gd",
  "enabled": true,
  "loader": "0.1.0",
  "settings": []
}
```

| Field | Needed | What |
|---|---|---|
| `id` | yes | lower case letters, digits and `_`; must equal the folder name. Settings are stored under it |
| `name` | no | shown on the Mods page (default: the id) |
| `version` | yes | `MAJOR.MINOR.PATCH`; release zips are named after it |
| `author`, `description` | no | shown on the Mods page |
| `main` | no | the script the loader starts (default `main.gd`) |
| `enabled` | no | on or off for a new player (default `true`); the player switches it on the Mods page, applied on the next start |
| `loader` | yes | the oldest SukuLoader version the mod works with. An older loader does not start the mod and shows "needs SukuLoader X or newer". Use the "Since" column in [api.md](api.md#reference) |
| `settings` | no | sliders, switches and buttons on the Mods page: [settings.md](settings.md) |
