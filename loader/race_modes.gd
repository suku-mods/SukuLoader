extends Node
## Race modes from mods (loader.register_race_mode): extra entries in the
## game's mode lists, and which one is on (loader.race_mode()).
##
## Game hooks (see docs/internals/race-modes.md):
## - Course select (res://ui/circuit_select.gd) keeps its mode list in
##   `_mode` (OptionButton: 0 standard, 1 points series, 2 time trial) and
##   writes the chosen index to ProjectSettings meta "menu_race_mode"; on
##   opening it selects that index clamped to 0-2. Our entries come after
##   the game's; picking one starts a standard race (only 1 and 2 are
##   special to the game).
## - The online lobby (res://ui/lan_lobby.gd) builds an OptionButton named
##   "Choice_模式" (0 standard, 1 points series) every time the room page is
##   rebuilt; only the host can change it, and the game reads "points series
##   or not" from it. The host's choice of a mod mode goes to the guests in
##   a loader message (["race_mode", "mod_id/key"]).

const NET_ID := "sukuloader"  # net.gd LOADER_ID
const COURSE_SCRIPT := "res://ui/circuit_select.gd"
const LOBBY_CHOICE := "Choice_模式"
const GAME_COURSE_MODES := 3  # standard, points series, time trial
const GAME_LOBBY_MODES := 2  # standard, points series
## ProjectSettings meta: the mod mode picked on course select ("mod/key").
const META := "sukuloader_race_mode"

var loader: Node
var modes: Array[Dictionary] = []  # {mod_id, key, name, id ("mod/key")}
## Online: the mod mode the host picked in the lobby ("" = a game mode).
var online_mode := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	loader.watch_nodes("sukuloader", COURSE_SCRIPT, _on_course_entering, false)
	loader.watch_nodes("sukuloader", COURSE_SCRIPT, _on_course_ready)
	loader.watch_nodes("sukuloader", func(node: Node) -> bool: return node is OptionButton and node.name == LOBBY_CHOICE, _on_lobby_choice)
	loader.net_on_message(NET_ID, _on_message)
	var network := get_node_or_null("/root/GameNetwork")
	if network != null and network.has_signal("lobby_changed"):
		network.lobby_changed.connect(func() -> void: _share.call_deferred())
	loader.race_loaded.connect(func(_race: Node) -> void: _share())


## A left room forgets its mode.
func _process(_delta: float) -> void:
	if online_mode != "" and not loader.is_online():
		online_mode = ""


func add(mod_id: String, mode: Dictionary) -> bool:
	var key := str(mode.get("key", ""))
	if key.is_empty():
		loader.log_error("%s: register_race_mode needs a key" % mod_id)
		return false
	var id := mod_id + "/" + key
	for known in modes:
		if known.id == id:
			loader.log_error("%s: race mode %s registered twice" % [mod_id, key])
			return false
	modes.append({"mod_id": mod_id, "key": key, "id": id, "name": str(mode.get("name", key))})
	loader.log_info("%s: race mode %s" % [mod_id, mode.get("name", key)])
	return true


## The mod mode of the current (or next) race: "mod/key", or "" for the
## game's own modes. Online, a mode whose mod is off for the race is "".
func current() -> String:
	var id := online_mode if loader.is_online() else _offline_mode()
	var mode := _mode(id)
	if mode.is_empty() or not bool(loader.get_mod(mode.mod_id).get("loaded", false)):
		return ""
	if loader.is_online() and not loader.net_mod_ready(mode.mod_id) and loader.get_race() != null:
		return ""
	return id


func _offline_mode() -> String:
	var local := get_node_or_null("/root/LocalPlay")
	if local != null and bool(local.get("active")):
		return ""  # split screen has no mode list of its own
	var id := str(ProjectSettings.get_meta(META, ""))
	# Only while course select's own index points past the game's modes:
	# a points series, time trial, split screen... clear it.
	if int(ProjectSettings.get_meta("menu_race_mode", 0)) < GAME_COURSE_MODES:
		return ""
	return id


func _mode(id: String) -> Dictionary:
	for mode in modes:
		if mode.id == id:
			return mode
	return {}


# --- Course select -------------------------------------------------------------

## Before its _ready(): it would clamp our index to 2 (time trial); make it
## select standard, ours is selected again in _on_course_ready.
func _on_course_entering(_menu: Node) -> void:
	if int(ProjectSettings.get_meta("menu_race_mode", 0)) >= GAME_COURSE_MODES:
		ProjectSettings.set_meta("menu_race_mode", 0)
		ProjectSettings.set_meta("sukuloader_restore_mode", true)


func _on_course_ready(menu: Node) -> void:
	var choice: Variant = menu.get("_mode")
	if not choice is OptionButton or modes.is_empty():
		if not modes.is_empty():
			loader.log_error("race modes: course select has no _mode list; mod modes are not offered")
		return
	for mode in modes:
		choice.add_item(mode.name)
	choice.item_selected.connect(func(index: int) -> void:
		ProjectSettings.set_meta(META, modes[index - GAME_COURSE_MODES].id if index >= GAME_COURSE_MODES else ""))
	var restore := bool(ProjectSettings.get_meta("sukuloader_restore_mode", false))
	ProjectSettings.set_meta("sukuloader_restore_mode", false)
	var index := _index_of(str(ProjectSettings.get_meta(META, "")))
	if restore and index >= 0:
		choice.select(GAME_COURSE_MODES + index)
		ProjectSettings.set_meta("menu_race_mode", GAME_COURSE_MODES + index)
		if menu.has_method("_sync_custom_rules"):
			menu._sync_custom_rules()


func _index_of(id: String) -> int:
	for i in modes.size():
		if modes[i].id == id:
			return i
	return -1


# --- Online lobby --------------------------------------------------------------

func _on_lobby_choice(choice: OptionButton) -> void:
	if modes.is_empty():
		return
	for mode in modes:
		choice.add_item(mode.name)
	var index := _index_of(online_mode)
	if index >= 0:
		choice.select(GAME_LOBBY_MODES + index)
	if loader.is_host():
		choice.item_selected.connect(func(selected: int) -> void:
			online_mode = modes[selected - GAME_LOBBY_MODES].id if selected >= GAME_LOBBY_MODES else ""
			loader.log_info("race modes: the room plays %s" % (online_mode if online_mode != "" else "a game mode"))
			_share())


## Host: tell every guest which mod mode the room plays.
func _share() -> void:
	if loader.is_online() and multiplayer.is_server():
		loader.net_send(NET_ID, ["race_mode", online_mode])


func _on_message(from: int, data: Variant) -> void:
	if from != 1 or not data is Array or data.size() < 2 or str(data[0]) != "race_mode":
		return
	var id := str(data[1])
	if id == online_mode:
		return
	online_mode = id
	loader.log_info("race modes: the host plays %s" % (id if id != "" else "a game mode"))
	var lobby := _find_lobby_choice()
	if lobby != null:
		var index := _index_of(id)
		lobby.select(GAME_LOBBY_MODES + index if index >= 0 else lobby.selected if lobby.selected < GAME_LOBBY_MODES else 0)


func _find_lobby_choice() -> OptionButton:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var found := scene.find_child(LOBBY_CHOICE, true, false)
	return found as OptionButton
