# Settings and buttons

Give your mod settings in `mod.json` under `settings`. The Mods page draws
them, no UI code needed.

```json
"settings": [
  {"key": "side", "label": "Camera side", "type": "range",
   "min": -2.5, "max": 2.5, "step": 0.05, "default": 1.3, "format": "%+.2f"},
  {"key": "true_height", "label": "Aim at real height", "type": "bool", "default": true},
  {"key": "camera", "label": "Camera", "type": "choice", "default": "near",
   "options": [{"value": "near", "label": "Close"}, {"value": "far", "label": "Far away"}]},
  {"key": "give_rifle", "label": "Give Assault Rifle", "type": "action"}
]
```

| Type | Control | Fields |
|---|---|---|
| `range` | slider | `min` (0), `max` (1), `step` (0.01), `default` (min), `format` (`"%.2f"`) |
| `bool` | On/Off | `default` (false) |
| `choice` | drop-down list | `options`: values (`["easy", "hard"]`, `[1, 2, 3]`) or `{"value": ..., "label": "..."}` entries; `default` (the first option) |
| `action` | button | none |

Every entry has a `key` and a `label` (default: the key). A `choice`
stores the option's `value`, not its label, so you can rename labels freely.
A JSON number comes back as a float (`2.0`). Entries with an
unknown `type` or no `key` are skipped with an error in the log.

## Reading values

- `loader.get_setting(ID, key)` returns the saved value, else the declared
  `default`.
- `loader.setting_changed(mod_id, key, value)` fires when the player changes
  one; check `mod_id` first.
- `loader.set_setting(ID, key, value)` stores a value yourself. Pass
  `save = false` while it is still changing, then call `save_settings()`.

Values are stored in `<game>/mods/mod_settings.cfg`, one section per mod id.
Your mod can store values that are not on the Mods page the same way.

## Buttons

Register one handler for all your `action` entries; it gets the key and
returns a short text that the page shows next to the button (`""` for none):

```gdscript
func _ready() -> void:
	loader.register_action_handler(ID, _on_action)


func _on_action(key: String) -> String:
	if key == "give_rifle":
		return "Rifle given"
	return ""
```

## Your own section

When `mod.json` settings are not enough (values that depend on each other, a
list that changes, a status line), build a section yourself. It appears on
your mod's page, under the `mod.json` settings, while your mod is loaded:

```gdscript
func _ready() -> void:
	loader.add_settings_section(ID, _build_section)


func _build_section(ui) -> void:
	ui.heading("Bananas")
	ui.text("How bananas behave in races.", true)         # true: dimmer text
	ui.toggle("Glow", glow, func(on): glow = on)
	ui.slider("Size", 0.5, 2.0, 0.1, size, func(v): size = v, "%.1f")
	ui.choice("Colour", ["Yellow", "Green"], colour, func(v): colour = v)
	ui.button("Reset", func(): return "Done")             # text shown next to it
	var row := ui.row()                                   # your own controls
	ui.refresh()                                          # build the page again
```

- `build(ui)` runs every time the page is shown, so read your current values
  there. The page frees the controls when it closes or changes mod.
- The values are yours: keep them in variables, or store them with
  `loader.set_setting(ID, key, value)` so they are saved.
- `ui.choice` takes the same options as a `choice` setting and calls back
  with the option's value.
- `ui.slider` calls back on every change while it moves: store with
  `set_setting(..., false)` and call `save_settings()` when you need to.
- Every method returns its control (`Label`, `Button`, `Range`,
  `OptionButton`, `HBoxContainer`) for further changes; `ui.container` is
  the VBoxContainer they go into, and `ui.mod_id` your id.
- `ui.refresh()` rebuilds the page after the current call returns, e.g. when
  a toggle shows or hides other controls.
