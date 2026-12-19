# SukuLoader API

What the loader gives your mod. Every member in the [reference](#reference)
is kept in all later versions.

## How the game loads it

The installer writes `<game>/override.cfg`:

```
[autoload]
SukusukuModLoader="*Z:/<linux game dir>/mods/mod_loader.gd"
```

Godot reads `override.cfg` next to the exe at startup and adds the autoload
after the game's own. The path must be absolute (a relative one resolves
inside `res://`). Under Proton `Z:` is the Linux root; on Windows it is the
real folder (`install.ps1`). The game's files are never modified; deleting
`override.cfg` turns mods off.

Inside the game `OS.get_executable_path()` may be on another drive letter
(Proton maps the Steam library to `S:`); the loader finds `mods/` next to the
exe, so this does not matter.

## Loading

Your main script must `extends Node`. Declare `var mod_dir: String` and
`var loader: Node` to receive them.


In `_init()`, before the first scene loads, the loader scans
`<game>/mods/*/mod.json` in alphabetical order. For each enabled mod it loads
`main` (default `main.gd`), instantiates it, sets the `mod_dir` and `loader`
properties if the script declares them, and calls `_mod_init()`. In
`_ready()` the mod nodes are added as children of the loader, so the mod's own
`_ready()` and `_process()` run after the game's autoloads are ready.
Every log line starts with `[ModLoader]` in `godot.log`.

The `mod.json` fields are in [mod-json.md](mod-json.md), settings and
buttons in [settings.md](settings.md).

## Your files

Files in your mod's folder are not imported like in a Godot project; these
read them at runtime. Each returns null (or empty) and logs an error when the
file is missing or broken, so check the result.

```gdscript
var hit := loader.load_audio(mod_dir.path_join("sounds/hit.ogg"))
var engine := loader.load_audio(path, true)            # loops
var icon := loader.load_texture(mod_dir.path_join("icon.png"))
var model := loader.load_model(mod_dir.path_join("models/sword.glb"))
for file in loader.list_files(mod_dir.path_join("sounds"), ["ogg", "mp3", "wav"]):
	...
var path := loader.find_file(mod_dir.path_join("sounds"), "hit")  # hit.ogg, .mp3 or .wav, or ""
```

`load_audio` reads `.ogg`, `.mp3` and `.wav` by extension; `loop` sets the
whole file to loop (a WAV's own loop points are replaced). Music in a loop
with its own loop points: set them after loading.

## Race events

The loader finds the race for you; connect once in `_ready()`:

| Signal | When |
|---|---|
| `race_loaded(race)` | a race manager appeared: a new race, or the same race restarted. Karts, track and HUD exist; the loading screen may still be up |
| `race_restarted(race)` | before `race_loaded` when the race in the same scene was restarted: the old karts and HUD are freed |
| `race_started(race)` | GO |
| `race_ended(race, results)` | the local player finished (bots may still drive) |
| `race_left()` | the race scene was left |

`race` is the game's race manager ([Races](game/races.md)). Calls:

- `get_race()`: the current race manager, or null.
- `is_race_running()`: between GO and the end of the race.
- `is_online()`: connected to other players (race room or shrine).
- `is_host()`: this game runs the game logic, offline or as the online host.
  On a guest the host runs items, hits and bots.

The loader checks for the race once per physics frame, so `race_loaded`
comes at most one frame after the game creates it.

## Watching nodes

To change something the game builds (a menu, a slider, a screen), have the
loader tell you when it appears instead of connecting to
`get_tree().node_added` yourself:

```gdscript
loader.watch_nodes(ID, "res://ui/menu_base.gd", _on_menu)   # by script path
loader.watch_nodes(ID, "LanguageSelector", _on_selector)     # by node name
loader.watch_nodes(ID, func(n): return n is Slider, _on_slider)
```

The callback gets the node. By default it runs at the end of the frame, when
the node and its children are ready (skipped if the node was freed by then);
pass `false` as the fourth argument to be called at once, inside
`node_added`. Only nodes added after the call are reported.

## Custom Rules rows

Add your own row to the game's Custom Rules screen, with the game's look:
a number box, a reset button, " *" when changed, read-only when the game
does not allow changes (online guest, a match running):

```gdscript
loader.add_rule(ID, {"key": "banana_weight", "label": "Banana", "tab": "items",
	"min": 0.0, "max": 1000.0, "step": 0.01, "default": 1.0,
	"icon": icon_texture})                        # items tab: icon and 禁用 button
loader.add_rule(ID, {"key": "slip_time", "label": "Slip time", "tab": "race",
	"tip": "How long a banana spins a kart; 0.1–5", "min": 0.1, "max": 5.0, "default": 1.0,
	"suffix": "×"})

var weight := loader.get_rule(ID, "banana_weight")  # what applies now
```

| Field | Default | |
|---|---|---|
| `key` | required | unique in your mod |
| `label`, `tip` | the key, none | the tip is a small line under the label |
| `tab` | `"race"` | `"race"` (race rules) or `"items"` (item weights) |
| `min`, `max`, `step`, `default` | 0, 1000, 0.01, 1 | |
| `suffix` | `"×"` on items, else none | shown after the number |
| `icon`, `icon_tint` | none, white | a Texture2D left of the label, items tab |
| `can_disable` | true on items, else false | a 禁用/启用 (disable/enable) button |

`get_rule(id, key)` is the value that applies now: the `default` while
Custom Rules are off, 0 while the row is disabled, else what the player set.
In a race it follows the race's own rules, which the game fixes when the race
starts. `get_rule_value()`, `is_rule_disabled()` and `set_rule()` read and write
what the player set; `custom_rules_enabled()` says whether rules are on.
Values are saved in `mod_settings.cfg` (`rule_<key>`, `rule_<key>_disabled`),
not in the game's rules: the game drops keys it doesn't know. They are not
sent to other players online.

## Item kinds

Add a new item to the item boxes. The loader puts it into the draw next to
the game's items, shows its icon in the HUD slot (like the game's items, no name), handles the
player's item key and the bots' presses, clears the slot after use, and adds
a weight row in Custom Rules > item weights. Your mod says what the item does:

```gdscript
var kind: int = loader.register_item(ID, {
	"key": "banana", "name": "Banana",
	"weights": [0, 6, 8, 6, 4],   # per position band: 1st place, then bands 2-5
	"icon": loader.load_texture(mod_dir.path_join("icon.png")),
	"aims": true,                 # first press arms (on_arm), second uses
	"on_arm": _arm, "on_use": _use, "ai_wants": _ai_wants,
})

func _use(kart) -> bool:          # false: nothing happened, the kart keeps it
	...
	return true

func _ai_wants(kart, armed: bool, held_time: float, style: int) -> bool:
	return held_time > 2.0        # a bot presses the key when this is true
```

| Field | Default | |
|---|---|---|
| `key`, `name` | required | `name` shows on Custom Rules |
| `weights` | none (never drawn) | like the game's `ItemDB.WEIGHTS`, e.g. the ofuda is 0, 16, 18, 10, 0 |
| `icon`, `icon_tint` | none, white | about 256×256 with a transparent background |
| `aims` | false | two presses: arm (`on_arm(kart)`), then use |
| `on_use(kart) -> bool` | none | what the item does; true uses it up (one use) |
| `uses` | 1 | presses before the item is gone (`kart.item_count` counts down); more than 1 shows "x15" in the slot. |
| `cooldown` | 0.3 | seconds after a use before the next press counts; 0: the player can mash the key. |
| `ai_wants(kart, armed, held_time, style) -> bool` | none | bots: `style` 0 soft, 1 serious, 2 ruthless; without it bots keep the item |
| `rule` | true | a weight row in Custom Rules (key `item_<key>`) |

- `register_item` returns the kind number (200 and up, made from your mod id
  and the key, so it is the same on every game), or 0 on an error. Register
  in `_ready()` or `_mod_init()`.
- Like the game's items, the weights are drawn for the kart's place when its
  roulette ends; the game's own items keep their odds relative to each other.
  The Custom Rules row multiplies the weights only while Custom Rules are on.
- Signals: `item_drawn(kart, kind)`, `item_armed(kart, kind)`,
  `item_used(kart, kind)`. Calls: `get_items()`, `get_item(kind)`,
  `item_kind(id, key)`, `give_item(kart, kind)` (also game kinds),
  `press_item(kart)`, `is_item_armed(kart)` (use it, not
  `kart.armed_item`: online that field stays empty for mod items),
  `describe_kart(kart)` ("player", "bot …" or "player … (peer N)", for logs).
- Online: the host draws, runs `on_use`,
  `ai_wants` and the bots, like the game does with its own items. Guests see
  the item in their HUD, and their key works. `on_arm` runs on every game,
  so each can show the aim. Whatever `on_use` does on the host, the other
  games only see through the game's own sync (karts, hits, spins); send
  your effects yourself ([Online](#online)). The item is in online races
  only when every racer has your mod at the same version.
- What an item does in the race (hits, moving karts, effects): see
  [Items](game/items.md), [Karts](game/karts.md) and [Bots](game/bots.md).

## Online

Messages between copies of your mod on the players' games, and the check
that everyone has it.

```gdscript
func _ready() -> void:
	loader.net_on_message(ID, _on_message)

func _on_item_thrown(kart, path) -> void:     # on the host
	loader.net_send(ID, ["throw", loader.kart_index(kart), path])

func _on_message(from_peer: int, data) -> void:
	var kart = loader.kart_at(data[1])         # the same kart on this game
	...
```

- A mod that calls `net_on_message`, `register_item` or
  `register_race_mode` is an **online mod**.
  In the room every game tells the host its online mods and versions. If
  someone lacks one, or has another version, a notice lists who has what;
  in the race that mod is off for everyone (`net_mod_ready(ID)` is false;
  its items are not drawn). Other mods (music, sounds, menus) need not match.
- `net_send(ID, data, to := 0, reliable := true)`: `to` 0 sends to every
  other game with your mod, else to that peer (1 is the host). `data` is
  anything `var_to_bytes` keeps (numbers, strings, arrays, dictionaries,
  vectors; no nodes: send `kart_index(kart)`). Returns false offline or when
  nobody gets it. On Steam guests only reach the host; the loader forwards.
- The host decides (`is_host()`), as the game does: run the item's logic
  there, send what happened, and let other games show it.
- A kart can only be moved by the game that drives it:
  `is_local_kart(kart)` (offline every kart; online the host's own kart and
  the bots on the host, a guest's own kart on that guest).
  `kart_peer(kart)` says whose it is (1 for bots online).
- Also: `net_peers(ID)` (peers with your mod at your version, this game
  included), `net_peer_id()` (0 offline), `kart_index(kart)`, `kart_at(i)`.

## Race modes

Your own mode in the game's mode lists: course select (after
standard, points series and time trial) and the online lobby (after
standard and points series).

```gdscript
func _ready() -> void:
	loader.register_race_mode(ID, {"key": "tag", "name": "Tag"})

func _process(_delta) -> void:
	if loader.get_race() != null and loader.is_race_mode(ID, "tag"):
		...  # change this race: laps, scoring, the end
```

- Picking your mode starts a **standard race**; everything that makes it
  your mode is up to your mod. `race_mode()` gives `"mod_id/key"`, or `""`
  for the game's own modes. Check it after `race_loaded` and keep checking:
  online, the host's choice and the mod check can arrive after the race
  scene.
- Course select remembers your mode for its next visit. Split screen has
  no mode list: `race_mode()` is `""` there.
- Online the host picks it in the lobby; the guests' lists show the host's
  choice. A mod with a race mode is an online mod: when a racer lacks it
  (or has another version) the mode is off for that race, like an item.
- To end a race your way (on the host, or offline): set `race.phase` to
  4 (finish), call `race._finish(kart)` for every kart in your order (on the
  player's kart set the meta `debug_ai_autopilot` first, so no track record
  is saved), set the phase back to 2 (racing) and call `race._end_race()`. The
  game's results screen and online flow do the rest.
- Internals: [internals/race-modes.md](internals/race-modes.md).

## HUD panels

The race HUD's panels (top-left RankPanel, SpeedPanel and the
others under the HUD's `AutumnHUD`) grow to fit what is inside them. Put
your own label or control into a panel and it stays inside its background:

```gdscript
var panel = loader.get_race().get_tree().current_scene.find_child("RankPanel", true, false)
var label := Label.new()
label.text = "Your line"
label.position = Vector2(16, 108)   # below the game's labels
panel.add_child(label)              # the panel grows to hold it
```

- Measured every frame from the visible children: a label by its own text
  (its alignment counted), other controls by their rectangle. A panel is
  never smaller than the game made it, so it only changes when content
  needs room. Hide the game's labels you replace (`visible = false`).
- The background, its outline and the map emblem in RankPanel's corner
  follow the new size. Panels on the right half of the screen grow to the
  left.
- Internals: [internals/hud-panels.md](internals/hud-panels.md).

## Reference

| Member | Since | |
|---|---|---|
| `VERSION` | 0.1.0 | the loader's version string |
| `mods_dir` | 0.1.0 | absolute path of `<game>/mods` |
| `mods` | 0.1.0 | every discovered mod: id, name, version, author, description, dir, enabled, loaded, error, settings |
| `get_loaded_mods()`, `get_mod(id)` | 0.1.0 | |
| `log_info(text)`, `log_error(text)` | 0.1.0 | prefix your mod id |
| `get_setting(id, key, default = null)` | 0.1.0 | |
| `set_setting(id, key, value, save := true)` | 0.1.0 | emits `setting_changed` |
| `save_settings()` | 0.1.0 | |
| `setting_changed(mod_id, key, value)` | 0.1.0 | signal |
| `get_declaration(id, key)`, `is_enabled_setting(id)` | 0.1.0 | a setting's mod.json entry; whether the mod loads on the next start |
| `"range"`, `"bool"`, `"choice"` and `"action"` settings, the Mods page | 0.1.0 | [settings.md](settings.md) |
| `register_action_handler(id, callable)`, `run_action(id, key)` | 0.1.0 | |
| `add_settings_section(id, build)`, `get_settings_sections(id)` | 0.1.0 | your own controls on the Mods page, [settings.md](settings.md#your-own-section) |
| `add_rule(id, rule)`, `get_rule(id, key)`, `get_rule_value(id, key)`, `is_rule_disabled(id, key)`, `set_rule(id, key, value, disabled := false)` | 0.1.0 | [Custom Rules rows](#custom-rules-rows) |
| `get_rules(tab := "")`, `get_rule_declaration(id, key)`, `custom_rules_enabled()`, `RULE_TABS` | 0.1.0 | |
| `register_item(id, item)`, `get_items()`, `get_item(kind)`, `item_kind(id, key)`, `ITEM_KIND_BASE` | 0.1.0 | [Item kinds](#item-kinds) |
| `give_item(kart, kind)`, `press_item(kart)`, `is_item_armed(kart)`, `describe_kart(kart)` | 0.1.0 | |
| `item_drawn(kart, kind)`, `item_armed(kart, kind)`, `item_used(kart, kind)` | 0.1.0 | signals |
| `"loader"` in mod.json, `compare_versions(a, b)` | 0.1.0 | |
| `load_audio(path, loop := false)`, `load_texture(path)`, `load_model(path)` | 0.1.0 | [your files](#your-files) |
| `list_files(dir, extensions := [])`, `find_file(dir, base_name, extensions := ["ogg", "mp3", "wav"])` | 0.1.0 | |
| `race_loaded(race)`, `race_restarted(race)`, `race_started(race)`, `race_ended(race, results)`, `race_left()` | 0.1.0 | signals, [race events](#race-events) |
| `get_race()`, `is_race_running()`, `is_online()`, `is_host()` | 0.1.0 | |
| `watch_nodes(mod_id, filter, callback, deferred := true)` | 0.1.0 | [watching nodes](#watching-nodes) |
| `net_on_message(id, handler)`, `net_send(id, data, to := 0, reliable := true)`, `net_peers(id)`, `net_mod_ready(id)`, `net_peer_id()` | 0.1.0 | [online](#online) |
| `kart_index(kart)`, `kart_at(index)`, `kart_peer(kart)`, `is_local_kart(kart)` | 0.1.0 | |
| `register_race_mode(id, mode)`, `race_mode()`, `is_race_mode(id, key)`, `get_race_modes()` | 0.1.0 | [race modes](#race-modes) |
| `register_item` fields `uses` (items with several uses), `cooldown` | 0.1.0 | [item kinds](#item-kinds) |
| HUD panels fit their content | 0.1.0 | behaviour, no call: [HUD panels](#hud-panels) |

Keep this table up to date: it is how mod authors pick their `"loader"` value.
New API means a new minor version; never remove or change a member mods use.
