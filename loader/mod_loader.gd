extends Node
## SukuLoader: mod loader for Touhou Sukusuku Racing.
##
## Injected into the game as the autoload "SukusukuModLoader" through the
## override.cfg file that the installer writes next to the game's exe.
## Every folder in <game>/mods/ that contains a mod.json is a mod. Mods are
## loaded in _init(), before the game's first scene exists, so they can
## replace resources before the game loads them.
##
## It also adds a "Mods" page to the game's menu (mod_menu.gd, next to this
## file) where the player turns mods on or off and changes their settings.
## A mod declares its settings in mod.json, under "settings":
##   {"key": "shoulder_side", "label": "Camera side", "type": "range",
##    "min": -2.5, "max": 2.5, "step": 0.05, "default": 1.3, "format": "%+.2f"}
##   {"key": "follow_height", "label": "Aim at true height", "type": "bool",
##    "default": true}
## and reads them with get_setting(id, key); setting_changed reports changes.

signal setting_changed(mod_id: String, key: String, value: Variant)
## A race manager appeared (also after a restart; the loading screen may
## still be up). Karts, HUD and track exist from here on.
signal race_loaded(race: Node)
## The race in the same scene was restarted: old karts and HUD are freed.
## race_loaded follows with the new race manager.
signal race_restarted(race: Node)
## GO.
signal race_started(race: Node)
## The local player finished (bots may still drive). `results` as the game gives them.
signal race_ended(race: Node, results: Array)
## The race scene was left (no race manager any more).
signal race_left()
## A mod item came out of an item box for `kart` (register_item).
signal item_drawn(kart: Node, kind: int)
## A kart armed a mod item that aims (first press).
signal item_armed(kart: Node, kind: int)
## A kart used a mod item (its on_use returned true).
signal item_used(kart: Node, kind: int)

var _action_handlers := {}  # mod id -> Callable(key: String) -> String
var _settings_sections := {}  # mod id -> Array[Callable(ui)]
var _rules: Array[Dictionary] = []  # add_rule() rows, in the order added
var _items: Array[Dictionary] = []  # register_item() kinds, in the order registered
var _items_by_kind := {}  # kind -> the same declarations
var _items_node: Node  # items.gd: the draw, the item key, bots, HUD icon
var _net: Node  # net.gd: messages between modded games online, the mod check
var _modes_node: Node  # race_modes.gd: mod race modes in the game's mode lists
var _hud_node: Node  # hud_panels.gd: race HUD panels fit their content

const VERSION := "0.1.1"
const LOG_PREFIX := "[ModLoader] "
const SETTINGS_FILE := "mod_settings.cfg"

## Absolute path of the game's mods/ folder.
var mods_dir: String
## One Dictionary per discovered mod: id, name, version, author,
## description, dir, enabled, loaded, error, node, settings (declarations).
var mods: Array[Dictionary] = []

var _settings := ConfigFile.new()
var _race: Node
var _race_scene: Node
var _in_race := false
## {mod_id, filter: String or Callable, callback: Callable, deferred: bool}
var _node_watchers: Array[Dictionary] = []
## mod id -> {setting key -> declaration from mod.json}
var _declarations := {}


func _init() -> void:
	mods_dir = OS.get_executable_path().get_base_dir().path_join("mods")
	log_info("v%s, mods folder: %s" % [VERSION, mods_dir])
	# Missing settings file is fine: every mod then uses its manifest default.
	_settings.load(mods_dir.path_join(SETTINGS_FILE))
	# Made before the mods load, so _mod_init() and _ready() can already
	# call net_on_message() and friends; added to the tree in _ready().
	_net = _make_part("net.gd", "Net", "no online messages between mods")
	_items_node = _make_part("items.gd", "Items", "mod items are off")
	_modes_node = _make_part("race_modes.gd", "RaceModes", "no mod race modes")
	_hud_node = _make_part("hud_panels.gd", "HudPanels", "HUD panels keep their size")
	_discover()


func _ready() -> void:
	# Default process mode on purpose: mods are children and inherit it, so
	# they pause with the game. A restart from the pause menu is seen once
	# the game runs again (same scene, so it is still race_restarted).
	get_tree().node_added.connect(_on_node_added)
	# Before the mods: they run after the loader's own parts each frame.
	for part in [_net, _items_node, _modes_node, _hud_node]:
		if part != null:
			add_child(part)
	var enabled := 0
	for mod in mods:
		if mod.node != null:
			add_child(mod.node)
		if mod.loaded:
			enabled += 1
	log_info("%d mod(s) found, %d loaded" % [mods.size(), enabled])
	var rules_script := load(mods_dir.path_join("rules_menu.gd")) as GDScript
	if rules_script != null and rules_script.can_instantiate():
		var rules_menu: Node = rules_script.new()
		rules_menu.name = "RulesMenu"
		rules_menu.set("loader", self)
		add_child(rules_menu)
	else:
		log_error("cannot load rules_menu.gd; no mod rows in Custom Rules")
	var menu_script := load(mods_dir.path_join("mod_menu.gd")) as GDScript
	if menu_script != null and menu_script.can_instantiate():
		var menu: Node = menu_script.new()
		menu.name = "ModMenu"
		menu.set("loader", self)
		add_child(menu)
	else:
		log_error("cannot load mod_menu.gd; no Mods page in the menu")


func _make_part(file: String, node_name: String, without: String) -> Node:
	var script := load(mods_dir.path_join(file)) as GDScript
	if script == null or not script.can_instantiate():
		log_error("cannot load %s; %s" % [file, without])
		return null
	var node: Node = script.new()
	node.name = node_name
	node.set("loader", self)
	return node


func _physics_process(_delta: float) -> void:
	_track_race()


## Mods that are enabled and loaded without errors.
func get_loaded_mods() -> Array[Dictionary]:
	return mods.filter(func(m: Dictionary) -> bool: return m.loaded)


func get_mod(id: String) -> Dictionary:
	for mod in mods:
		if mod.id == id:
			return mod
	return {}


## A mod's setting: the saved value from mods/mod_settings.cfg (section =
## mod id), else `default`, else the "default" declared in mod.json.
func get_setting(mod_id: String, key: String, default: Variant = null) -> Variant:
	if default == null:
		default = get_declaration(mod_id, key).get("default")
	return _settings.get_value(mod_id, key, default)


## Store a mod setting and emit setting_changed. Pass save = false while a value
## is still changing (e.g. a slider being dragged), then call save_settings().
func set_setting(mod_id: String, key: String, value: Variant, save := true) -> void:
	_settings.set_value(mod_id, key, value)
	setting_changed.emit(mod_id, key, value)
	if save:
		save_settings()


## The declaration of one setting from a mod's mod.json, or {}.
func get_declaration(mod_id: String, key: String) -> Dictionary:
	return _declarations.get(mod_id, {}).get(key, {})


## Whether a mod is set to load on the next start (the toggle on the Mods page).
func is_enabled_setting(mod_id: String) -> bool:
	var mod := get_mod(mod_id)
	return bool(_settings.get_value(mod_id, "enabled", mod.get("default_enabled", true)))


func save_settings() -> void:
	var error := _settings.save(mods_dir.path_join(SETTINGS_FILE))
	if error != OK:
		log_error("cannot save %s (error %d)" % [SETTINGS_FILE, error])


func log_info(message: String) -> void:
	print(LOG_PREFIX + message)


func log_error(message: String) -> void:
	printerr(LOG_PREFIX + message)
	push_error(LOG_PREFIX + message)


func _discover() -> void:
	if not DirAccess.dir_exists_absolute(mods_dir):
		log_error("mods folder does not exist")
		return
	var dir_names := DirAccess.get_directories_at(mods_dir)
	dir_names.sort()
	for dir_name in dir_names:
		var dir := mods_dir.path_join(dir_name)
		var manifest_path := dir.path_join("mod.json")
		if FileAccess.file_exists(manifest_path):
			mods.append(_load_mod(dir, manifest_path))


func _load_mod(dir: String, manifest_path: String) -> Dictionary:
	var mod := {
		"id": dir.get_file(), "name": dir.get_file(), "version": "", "author": "",
		"description": "", "dir": dir, "enabled": false, "loaded": false,
		"error": "", "node": null, "settings": [], "default_enabled": true,
	}
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if typeof(manifest) != TYPE_DICTIONARY:
		mod.error = "mod.json is not a valid JSON object"
		log_error("%s: %s" % [mod.id, mod.error])
		return mod
	for key in ["id", "name", "version", "author", "description"]:
		if manifest.has(key):
			mod[key] = str(manifest[key])
	# "loader": the oldest SukuLoader version the mod works with.
	var needs := str(manifest.get("loader", "0"))
	if compare_versions(VERSION, needs) < 0:
		mod.error = "needs SukuLoader %s or newer (installed: %s)" % [needs, VERSION]
		log_error("%s: %s" % [mod.id, mod.error])
		return mod
	mod.settings = _read_declarations(mod.id, manifest.get("settings", []))
	mod.default_enabled = bool(manifest.get("enabled", true))
	mod.enabled = bool(_settings.get_value(mod.id, "enabled", mod.default_enabled))
	if not mod.enabled:
		log_info("%s %s: disabled" % [mod.id, mod.version])
		return mod

	var script_path := dir.path_join(str(manifest.get("main", "main.gd")))
	var script := load(script_path) as GDScript
	if script == null or not script.can_instantiate():
		mod.error = "cannot load %s" % script_path
		log_error("%s: %s" % [mod.id, mod.error])
		return mod
	var node: Object = script.new()
	if not node is Node:
		mod.error = "%s does not extend Node" % script_path
		log_error("%s: %s" % [mod.id, mod.error])
		return mod
	node.name = mod.id
	if "mod_dir" in node:
		node.mod_dir = dir
	if "loader" in node:
		node.loader = self
	if node.has_method("_mod_init"):
		node._mod_init()
	mod.node = node
	mod.loaded = true
	log_info("%s %s: loaded" % [mod.id, mod.version])
	return mod


## Keep only well-formed setting declarations (a key and a known type).
func _read_declarations(mod_id: String, raw: Variant) -> Array:
	var result := []
	var by_key := {}
	if not raw is Array:
		log_error("%s: mod.json \"settings\" must be a list" % mod_id)
		return result
	for entry in raw:
		if not entry is Dictionary or not entry.has("key") or str(entry.get("type", "")) not in ["range", "bool", "choice", "action"]:
			log_error("%s: ignoring a setting without key or with an unknown type: %s" % [mod_id, entry])
			continue
		var declaration: Dictionary = entry.duplicate()
		declaration.key = str(entry.key)
		declaration.label = str(entry.get("label", declaration.key))
		if declaration.type == "range":
			declaration.min = float(entry.get("min", 0.0))
			declaration.max = float(entry.get("max", 1.0))
			declaration.step = float(entry.get("step", 0.01))
			declaration.default = float(entry.get("default", declaration.min))
			declaration.format = str(entry.get("format", "%.2f"))
		elif declaration.type == "bool":
			declaration.default = bool(entry.get("default", false))
		elif declaration.type == "choice":
			declaration.options = _read_options(mod_id, declaration.key, entry.get("options", []))
			if declaration.options.is_empty():
				log_error("%s: choice setting \"%s\" has no options; skipped" % [mod_id, declaration.key])
				continue
			var values: Array = declaration.options.map(func(o: Dictionary) -> Variant: return o.value)
			declaration.default = entry.get("default") if entry.get("default") in values else values[0]
		else:
			declaration.default = null
		result.append(declaration)
		by_key[declaration.key] = declaration
	_declarations[mod_id] = by_key
	return result


## "options" of a choice setting: values, or {"value": v, "label": text}.
## Returns [{value, label}], without entries it cannot read.
func _read_options(mod_id: String, key: String, raw: Variant) -> Array:
	var result := []
	if not raw is Array:
		return result
	for option in raw:
		if option is Dictionary and option.has("value"):
			result.append({"value": option.value, "label": str(option.get("label", option.value))})
		elif option is String or option is float or option is int or option is bool:
			result.append({"value": option, "label": str(option)})
		else:
			log_error("%s: ignoring an option of \"%s\": %s" % [mod_id, key, option])
	return result


## Buttons on the Mods page ("type": "action" in mod.json). A mod registers
## one handler; it gets the action's key and returns a short message that the
## page shows next to the button ("" for none).
func register_action_handler(mod_id: String, handler: Callable) -> void:
	_action_handlers[mod_id] = handler


## Add a section to the mod's page on the Mods page, under its mod.json
## settings. `build(ui)` runs every time the page is shown; `ui` makes
## controls in the game's look (see docs/settings.md, "Your own section").
func add_settings_section(mod_id: String, build: Callable) -> void:
	if not _settings_sections.has(mod_id):
		_settings_sections[mod_id] = []
	_settings_sections[mod_id].append(build)


## The section builders a mod added, in order; invalid ones are left out.
func get_settings_sections(mod_id: String) -> Array:
	return _settings_sections.get(mod_id, []).filter(func(c: Callable) -> bool: return c.is_valid())


func run_action(mod_id: String, key: String) -> String:
	var handler: Callable = _action_handlers.get(mod_id, Callable())
	if not handler.is_valid():
		return "Not available (mod not loaded)"
	return str(handler.call(key))


## Compare dotted versions ("0.10.1" > "0.9"): -1, 0 or 1.
static func compare_versions(a: String, b: String) -> int:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return -1 if p < q else 1
	return 0


# --- Files -----------------------------------------------------------------

const AUDIO_EXTENSIONS: PackedStringArray = ["ogg", "mp3", "wav"]


## An .ogg, .mp3 or .wav file as an AudioStream, or null (logged). With
## `loop`, it plays again from the start when it ends.
func load_audio(path: String, loop := false) -> AudioStream:
	if not FileAccess.file_exists(path):
		log_error("no such sound file: %s" % path)
		return null
	var stream: AudioStream = null
	match path.get_extension().to_lower():
		"ogg": stream = AudioStreamOggVorbis.load_from_file(path)
		"mp3": stream = AudioStreamMP3.load_from_file(path)
		"wav": stream = AudioStreamWAV.load_from_file(path)
		_:
			log_error("not an .ogg, .mp3 or .wav file: %s" % path)
			return null
	if stream == null:
		log_error("cannot decode %s" % path)
		return null
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		if loop:
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
	else:
		stream.set("loop", loop)
	return stream


## A .png, .jpg, .webp or .svg file as a texture, or null (logged).
func load_texture(path: String) -> Texture2D:
	var image := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if image == null or image.is_empty():
		log_error("cannot read image %s" % path)
		return null
	return ImageTexture.create_from_image(image)


## A .glb or .gltf file as a new Node3D, or null (logged). Add it to the tree yourself.
func load_model(path: String) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if not FileAccess.file_exists(path) or document.append_from_file(path, state) != OK:
		log_error("cannot read model %s" % path)
		return null
	return document.generate_scene(state) as Node3D


## File names (not paths) in `dir`, sorted; only these extensions if given
## (without dots, any case). Empty if the folder does not exist.
func list_files(dir: String, extensions: PackedStringArray = []) -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return result
	for file in DirAccess.get_files_at(dir):
		if extensions.is_empty() or file.get_extension().to_lower() in extensions:
			result.append(file)
	result.sort()
	return result


## The path of `<dir>/<base_name>.<ext>` for the first extension that exists
## (default: ogg, mp3, wav), or "".
func find_file(dir: String, base_name: String, extensions: PackedStringArray = AUDIO_EXTENSIONS) -> String:
	for ext in extensions:
		var path := dir.path_join("%s.%s" % [base_name, ext])
		if FileAccess.file_exists(path):
			return path
	return ""


# --- Race --------------------------------------------------------------------

## The current race manager, or null.
func get_race() -> Node:
	return _race if is_instance_valid(_race) else null


## Between GO and the end of the race (also after the player finished).
func is_race_running() -> bool:
	var race := get_race()
	return race != null and int(race.get("phase")) in [2, 4]


## Connected to other players (race room or shrine session).
func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Whether this game runs the game logic: offline, or the online host.
## On a guest, race logic (items, hits, bots) happens on the host instead.
func is_host() -> bool:
	return not is_online() or multiplayer.is_server()


func _track_race() -> void:
	var found := get_tree().get_first_node_in_group("race_manager")
	if found != null and found.is_queued_for_deletion():
		found = null
	var scene := get_tree().current_scene
	if found == null:
		# A restart frees the old manager before it makes the new one: wait
		# while the race scene is still current. (_race may be freed here, so
		# _in_race says whether race_left is still owed.)
		if _in_race and (not is_instance_valid(_race_scene) or scene != _race_scene):
			_leave_race()
		return
	if found == get_race():
		return
	var restarted := _in_race and is_instance_valid(_race_scene) and scene == _race_scene
	if _in_race and not restarted:
		_leave_race()
	_in_race = true
	_race = found
	_race_scene = scene
	if found.has_signal("race_started"):
		found.race_started.connect(func() -> void: race_started.emit(found))
	if found.has_signal("race_over"):
		found.race_over.connect(func(results: Array) -> void: race_ended.emit(found, results))
	if restarted:
		log_info("race restarted")
		race_restarted.emit(found)
	else:
		log_info("race loaded")
	race_loaded.emit(found)


func _leave_race() -> void:
	_in_race = false
	_race = null
	_race_scene = null
	log_info("race left")
	race_left.emit()


# --- Watching nodes ---------------------------------------------------------

## Call `callback(node)` for every node added to the tree from now on that
## matches `filter`: a script path ("res://ui/menu_base.gd"), a node name,
## or a Callable(node) -> bool. With `deferred` (default) the call happens
## at the end of the frame, when the node's children and _ready() are done;
## the node may be freed by then, which is checked for you.
func watch_nodes(mod_id: String, filter: Variant, callback: Callable, deferred := true) -> void:
	if not (filter is String or filter is StringName or filter is Callable):
		log_error("%s: watch_nodes filter must be a script path, a node name or a Callable" % mod_id)
		return
	_node_watchers.append({"mod_id": mod_id, "filter": filter, "callback": callback, "deferred": deferred})


func _on_node_added(node: Node) -> void:
	for watcher in _node_watchers:
		if not watcher.callback.is_valid() or not _node_matches(node, watcher.filter):
			continue
		if watcher.deferred:
			_call_watcher.call_deferred(watcher.callback, node)
		else:
			watcher.callback.call(node)


func _node_matches(node: Node, filter: Variant) -> bool:
	if filter is Callable:
		return bool(filter.call(node))
	var text := str(filter)
	if text.begins_with("res://"):
		var script: Script = node.get_script()
		return script != null and script.resource_path == text
	return node.name == text


func _call_watcher(callback: Callable, node: Node) -> void:
	if is_instance_valid(node) and callback.is_valid():
		callback.call(node)


# --- Custom Rules rows --------------------------------------------------------

const RULE_TABS := {"race": 0, "items": 2}  # the game's tab index on the Custom Rules screen


## Add a row to the game's Custom Rules screen (rules_menu.gd). `rule`:
## key (required), label, tab ("race" or "items"), tip, min, max, step,
## default, suffix, icon (Texture2D), icon_tint, can_disable. Values are
## saved in mod_settings.cfg as rule_<key> and rule_<key>_disabled.
func add_rule(mod_id: String, rule: Dictionary) -> void:
	if not rule.has("key"):
		log_error("%s: add_rule needs a key" % mod_id)
		return
	var key := str(rule.key)
	if not get_rule_declaration(mod_id, key).is_empty():
		log_error("%s: rule %s was already added" % [mod_id, key])
		return
	var tab := str(rule.get("tab", "race"))
	if not RULE_TABS.has(tab):
		log_error("%s: rule %s: tab must be \"race\" or \"items\"" % [mod_id, key])
		return
	var declaration := {
		"mod_id": mod_id, "key": key, "tab": tab,
		"label": str(rule.get("label", key)), "tip": str(rule.get("tip", "")),
		"min": float(rule.get("min", 0.0)), "max": float(rule.get("max", 1000.0)),
		"step": float(rule.get("step", 0.01)), "default": float(rule.get("default", 1.0)),
		"suffix": str(rule.get("suffix", "×" if tab == "items" else "")),
		"icon": rule.get("icon") as Texture2D, "icon_tint": rule.get("icon_tint", Color.WHITE),
		"can_disable": bool(rule.get("can_disable", tab == "items")),
	}
	_rules.append(declaration)


## Every rule added, or those of one tab, in the order they were added.
func get_rules(tab := "") -> Array[Dictionary]:
	return _rules.filter(func(r: Dictionary) -> bool: return tab.is_empty() or r.tab == tab)


func get_rule_declaration(mod_id: String, key: String) -> Dictionary:
	for rule in _rules:
		if rule.mod_id == mod_id and rule.key == key:
			return rule
	return {}


## The value that applies now: the default while Custom Rules are off, 0 when
## the row is disabled, else what the player set. In a race this follows the
## race's own rules (they were fixed when it started), like the game's rows.
func get_rule(mod_id: String, key: String) -> float:
	var declaration := get_rule_declaration(mod_id, key)
	if not custom_rules_enabled():
		return float(declaration.get("default", 0.0))
	if is_rule_disabled(mod_id, key):
		return 0.0
	return get_rule_value(mod_id, key)


## What the player set on the Custom Rules screen, whether rules are on or not.
func get_rule_value(mod_id: String, key: String) -> float:
	var declaration := get_rule_declaration(mod_id, key)
	var value := float(_settings.get_value(mod_id, "rule_" + key, declaration.get("default", 0.0)))
	return clampf(value, declaration.get("min", value), declaration.get("max", value))


func is_rule_disabled(mod_id: String, key: String) -> bool:
	return bool(_settings.get_value(mod_id, "rule_%s_disabled" % key, false))


## Store a rule (as the Custom Rules screen does); emits setting_changed.
func set_rule(mod_id: String, key: String, value: float, disabled := false) -> void:
	set_setting(mod_id, "rule_" + key, value, false)
	set_setting(mod_id, "rule_%s_disabled" % key, disabled)


## Whether Custom Rules are on: for the current race if there is one (the
## game fixes them when the race starts), else on the Custom Rules screen.
func custom_rules_enabled() -> bool:
	var options := get_node_or_null("/root/RaceOptions")
	if options == null:
		return false
	if get_race() != null:
		return bool(options.get("session").get("enabled", false))
	return bool(options.menu_profile().get("enabled", false))


# --- Item kinds ----------------------------------------------------------------

## Mod item kinds are ITEM_KIND_BASE and up; the game's own go up to 20.
const ITEM_KIND_BASE := 200
## How many kind numbers mod items can take (ITEM_KIND_BASE + 0..65535).
const ITEM_KIND_RANGE := 65536


## Add a new item kind to the item boxes (offline races). Returns its kind
## number, or 0 on an error. The number comes from the mod id and the key
## alone (ITEM_KIND_BASE + a hash), so it is the same on every game online,
## whatever other mods each player has. `item`: key, name (required); weights (one per position
## band, 1st place first, like ItemDB.WEIGHTS); icon (Texture2D), icon_tint;
## aims (two presses: arm, then use); on_arm(kart), on_use(kart) -> bool
## (false keeps the item), ai_wants(kart, armed, held_time, style) -> bool;
## rule (default true: a weight row in Custom Rules > item weights);
## uses (default 1: presses before the item is gone; the slot shows how
## many are left when more than 1); cooldown (seconds after a use before the
## next press counts, default 0.3; 0 lets the player mash the key).
func register_item(mod_id: String, item: Dictionary) -> int:
	if not item.has("key") or not item.has("name"):
		log_error("%s: register_item needs a key and a name" % mod_id)
		return 0
	var key := str(item.key)
	if item_kind(mod_id, key) != 0:
		log_error("%s: item %s was already registered" % [mod_id, key])
		return 0
	var weights: Array = item.get("weights", [])
	var declaration := {
		"kind": _new_item_kind(mod_id, key), "mod_id": mod_id, "key": key,
		"name": str(item.name), "weights": weights.map(func(w: Variant) -> float: return float(w)),
		"icon": item.get("icon") as Texture2D, "icon_tint": item.get("icon_tint", Color.WHITE),
		"aims": bool(item.get("aims", false)),
		"on_arm": item.get("on_arm", Callable()), "on_use": item.get("on_use", Callable()),
		"ai_wants": item.get("ai_wants", Callable()),
		"rule": bool(item.get("rule", true)), "rule_key": "item_" + key,
		"uses": maxi(1, int(item.get("uses", 1))),
		"cooldown": maxf(0.0, float(item.get("cooldown", 0.3))),
	}
	if not declaration.on_use is Callable or not (declaration.on_use as Callable).is_valid():
		log_error("%s: item %s has no on_use; pressing the item key just uses it up" % [mod_id, key])
		declaration.on_use = Callable()
	for field in ["on_arm", "ai_wants"]:
		if not declaration[field] is Callable:
			declaration[field] = Callable()
	_items.append(declaration)
	_items_by_kind[declaration.kind] = declaration
	if declaration.rule:
		add_rule(mod_id, {"key": declaration.rule_key, "label": declaration.name, "tab": "items",
			"min": 0.0, "max": 1000.0, "step": 0.01, "default": 1.0,
			"icon": declaration.icon, "icon_tint": declaration.icon_tint})
	log_info("%s: item %s is kind %d" % [mod_id, declaration.name, declaration.kind])
	return declaration.kind


## Every registered mod item, in the order they were registered.
func get_items() -> Array[Dictionary]:
	return _items.duplicate()


## Whether the kart holds its mod item armed (aimed, waiting for the second
## press). Use this, not kart.armed_item: online that field stays empty for
## mod items.
func is_item_armed(kart: Node) -> bool:
	return _items_node != null and _items_node.is_armed(kart)


## The registered item with this kind number, or {} (also for the game's kinds).
func get_item(kind: int) -> Dictionary:
	return _items_by_kind.get(kind, {})


## ITEM_KIND_BASE + a hash of "mod/key"; the next free number on the (rare)
## clash with another mod item.
func _new_item_kind(mod_id: String, key: String) -> int:
	var offset := ("%s/%s" % [mod_id, key]).hash() % ITEM_KIND_RANGE
	while _items_by_kind.has(ITEM_KIND_BASE + offset):
		log_error("%s: item %s clashes with another mod item's kind; online, players need the same item mods" % [mod_id, key])
		offset = (offset + 1) % ITEM_KIND_RANGE
	return ITEM_KIND_BASE + offset


## The kind number of a mod's item, or 0.
func item_kind(mod_id: String, key: String) -> int:
	for item in _items:
		if item.mod_id == mod_id and item.key == key:
			return item.kind
	return 0


## Put an item (a mod kind or a game kind) in a kart's slot, as if drawn.
func give_item(kart: Node, kind: int) -> void:
	if _items_node != null:
		_items_node.give(kart, kind)


## Press the item key for a kart holding a mod item (arm or use), as the
## player's key and bots do.
func press_item(kart: Node) -> void:
	if _items_node != null and _items_node.active():
		_items_node.press(kart)


## "player" or "bot <name> (place N)", for logs.
func describe_kart(kart: Node) -> String:
	if not is_instance_valid(kart):
		return "nobody"
	var race := get_race()
	if race != null and kart == race.get("player"):
		return "player"
	if is_online() and bool(kart.get_meta("human_player", false)):
		return "player %s (peer %d, place %d)" % [kart.name, kart_peer(kart), int(kart.get("place"))]
	return "bot %s (place %d)" % [kart.name, int(kart.get("place"))]


# --- Online: messages between modded games ---------------------------------------

## Receive `mod_id`'s messages from other games: handler(from_peer, data).
## Registering one makes the mod an "online" mod: every racer must have the
## same version for it to be on in an online race (net_mod_ready()).
func net_on_message(mod_id: String, handler: Callable) -> void:
	if _net != null:
		_net.on_message(mod_id, handler)


## Send `data` (no Objects; send kart_index() for karts) to `mod_id` on the
## other games: `to` 0 = all of them, else one peer. Only games with the
## same version of the mod receive it. False when nothing was sent.
func net_send(mod_id: String, data: Variant, to := 0, reliable := true) -> bool:
	return _net != null and _net.send(mod_id, data, to, reliable)


## Peers (this game included) that have `mod_id` at the same version.
func net_peers(mod_id: String) -> Array:
	return _net.peers_with(mod_id) if _net != null else []


## Whether an online mod may run in this race: always offline; online only
## when every human racer has the same version (the host checks at load).
func net_mod_ready(mod_id: String) -> bool:
	if not is_online():
		return true
	return _net != null and bool(_net.race_mods.get(mod_id, false))


## This game's peer id online (1 on the host), 0 offline.
func net_peer_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 0


## The kart's number, the same on every game in the race (-1 if none).
func kart_index(kart: Node) -> int:
	return _net.kart_index(kart) if _net != null else -1


func kart_at(index: int) -> Node:
	return _net.kart_at(index) if _net != null else null


## The peer that drives a kart (1 for bots online), 0 offline.
func kart_peer(kart: Node) -> int:
	return _net.kart_peer(kart) if _net != null else 0


## Whether this game moves the kart: offline all; online the host its own
## kart and the bots, a guest only its own kart.
func is_local_kart(kart: Node) -> bool:
	return _net == null or _net.is_local_kart(kart)


# --- Race modes --------------------------------------------------------------

## Add a race mode to the game's mode lists (course select and the online
## lobby), after the game's own. `mode`: key (required), name. Picking it
## starts a standard race; your mod sees it with race_mode() and changes the
## race (laps, scoring, the end). Online, the host's choice is sent to the
## guests, and the mode counts as off when a racer lacks your mod.
## Returns false on an error.
func register_race_mode(mod_id: String, mode: Dictionary) -> bool:
	return _modes_node != null and _modes_node.add(mod_id, mode)


## The mod race mode picked for this race: "mod_id/key", or "" for the
## game's own modes (or when the mode's mod is off for this online race).
func race_mode() -> String:
	return _modes_node.current() if _modes_node != null else ""


## Every registered race mode: {mod_id, key, id ("mod_id/key"), name}.
func get_race_modes() -> Array[Dictionary]:
	return _modes_node.modes if _modes_node != null else ([] as Array[Dictionary])


## Whether this race plays your mode `key`.
func is_race_mode(mod_id: String, key: String) -> bool:
	return race_mode() == mod_id + "/" + key

