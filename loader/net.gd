extends Node
## Messages between modded games in online play (loader.net_send() and
## friends), and the check that every racer has the same online mods.
##
## Game hooks (res://network/game_network.gd, see docs/internals/net.md):
## - Online play uses the SceneTree's default SceneMultiplayer (ENet on LAN,
##   a MultiplayerPeerExtension over Steam). The game never uses
##   send_bytes()/peer_packet, so raw packets that start with MAGIC are ours;
##   games without the loader ignore them.
## - Host is peer 1. On Steam a guest only reaches the host: the host
##   forwards messages between guests.
## - GameNetwork.lobby_changed fires when someone joins, leaves or changes
##   the room; GameNetwork.field_roster lists the karts of a race
##   ({peer, human, ...}, humans first, peer 0 for CPUs).
##
## The hello: every game sends the host its loader version and its online
## mods ({id: version}); the host keeps the table and sends it to everyone.
## A mod is "online" when it registered an item kind or a message handler.
## When a race loads, the host turns each online mod on only if every human
## racer has the same version; otherwise the mod stays off for the race and
## a pop-up says why, on the host and on modded guests.

const MAGIC := "SUKU"
const PROTOCOL := 1
const CHANNEL := 3  # the game uses 3 for room chat only (reliable, little traffic)
const TYPE_HELLO := "hello"
const TYPE_TABLE := "table"
const TYPE_STATE := "state"
const TYPE_MESSAGE := "msg"
const TYPE_STATE_ASK := "state?"
## The loader's own messages (items.gd): every game with a loader gets them,
## and it is not an "online mod" in the check.
const LOADER_ID := "sukuloader"
const LOBBY_CHECK_DELAY := 3.0  # seconds for a new player's hello to arrive

var loader: Node
## peer id -> {"loader": version, "mods": {id: version}}; filled on the host,
## copied to guests with TYPE_TABLE.
var table := {}
## mod id -> true when it is on for the current online race (from the host).
var race_mods := {}
var _handlers := {}  # mod id -> Array[Callable(from_peer: int, data: Variant)]
var _connected_peer: MultiplayerPeer
var _last_hello := {}
var _shown_problems := ""
var _notice: CanvasLayer
var _check_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_packet.connect(_on_packet)
	var network := get_node_or_null("/root/GameNetwork")
	if network != null and network.has_signal("lobby_changed"):
		network.lobby_changed.connect(_on_lobby_changed)
	loader.race_loaded.connect(_on_race_loaded)
	loader.race_left.connect(func() -> void: race_mods.clear())


# --- Mod messages -----------------------------------------------------------------

func on_message(mod_id: String, handler: Callable) -> void:
	if not _handlers.has(mod_id):
		_handlers[mod_id] = []
	_handlers[mod_id].append(handler)


## Send `data` (any Variant var_to_bytes can hold, no Objects) to the copies
## of `mod_id` on other games: `to` 0 = everyone else, else that peer.
## Only peers with the same version of the mod get it. Returns false when
## nothing was sent (offline, or nobody to send to).
func send(mod_id: String, data: Variant, to := 0, reliable := true) -> bool:
	if not loader.is_online():
		return false
	var me := multiplayer.get_unique_id()
	var targets := peers_with(mod_id) if to == 0 else ([to] if to in peers_with(mod_id) else [])
	targets.erase(me)
	if targets.is_empty():
		return false
	var packet := _pack([TYPE_MESSAGE, mod_id, data, me, to])
	var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	if multiplayer.is_server():
		for peer in targets:
			multiplayer.send_bytes(packet, peer, mode, CHANNEL)
	else:
		# Guests reach only the host on Steam; it delivers or forwards.
		multiplayer.send_bytes(packet, 1, mode, CHANNEL)
	return true


## Peers (other games and this one) that have this mod at our version.
func peers_with(mod_id: String) -> Array:
	if mod_id == LOADER_ID:
		return table.keys() if loader.is_online() else []
	var mine: Variant = _online_mods().get(mod_id)
	var result := []
	for peer in table:
		if table[peer].mods.get(mod_id) == mine and mine != null:
			result.append(peer)
	if not loader.is_online():
		result = []
	return result


func _deliver(mod_id: String, data: Variant, from: int) -> void:
	for handler in _handlers.get(mod_id, []):
		if handler.is_valid():
			handler.call(from, data)


# --- Packets --------------------------------------------------------------------

func _pack(fields: Array) -> PackedByteArray:
	var bytes := MAGIC.to_ascii_buffer()
	bytes.append(PROTOCOL)
	bytes.append_array(var_to_bytes(fields))
	return bytes


func _on_packet(from: int, bytes: PackedByteArray) -> void:
	if bytes.size() < 6 or bytes.slice(0, 4).get_string_from_ascii() != MAGIC:
		return  # not ours (another mod's packet)
	if bytes[4] != PROTOCOL:
		loader.log_error("net: packet from peer %d has protocol %d, this loader speaks %d" % [from, bytes[4], PROTOCOL])
		return
	var fields: Variant = bytes_to_var(bytes.slice(5))
	if not fields is Array or fields.is_empty():
		return
	match str(fields[0]):
		TYPE_HELLO:
			if multiplayer.is_server() and fields.size() >= 2 and fields[1] is Dictionary:
				_store_hello(from, fields[1])
		TYPE_TABLE:
			if from == 1 and fields.size() >= 2 and fields[1] is Dictionary:
				table = fields[1]
				_check_lobby_soon()
		TYPE_STATE:
			if from == 1 and fields.size() >= 3 and fields[1] is Dictionary:
				race_mods = fields[1]
				loader.log_info("net: the host says mods on: %s" % [race_mods.keys().filter(func(id: String) -> bool: return race_mods[id])])
				_report(fields[2])
		TYPE_STATE_ASK:
			# A guest loaded the race (after or before our state reached it).
			if multiplayer.is_server() and loader.get_race() != null and not race_mods.is_empty():
				multiplayer.send_bytes(_pack([TYPE_STATE, race_mods, []]), from, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CHANNEL)
		TYPE_MESSAGE:
			if fields.size() >= 5:
				_route_message(from, str(fields[1]), fields[2], int(fields[3]), int(fields[4]), bytes)


func _route_message(from: int, mod_id: String, data: Variant, sender: int, to: int, bytes: PackedByteArray) -> void:
	# Only the host may speak for someone else (forwarding).
	if from != 1 and sender != from:
		return
	var me := multiplayer.get_unique_id()
	if multiplayer.is_server() and from != 1:
		var targets := peers_with(mod_id) if to == 0 else [to]
		for peer in targets:
			if peer != me and peer != sender and peer in multiplayer.get_peers():
				multiplayer.send_bytes(bytes, peer, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CHANNEL)
		if to != 0 and to != me:
			return
	_deliver(mod_id, data, sender)


# --- Hello and the check ----------------------------------------------------------

## Mods that count for online play: they registered an item kind, a race
## mode or a message handler, and are loaded.
func _online_mods() -> Dictionary:
	var result := {}
	for item in loader.get_items():
		result[item.mod_id] = true
	for mode in loader.get_race_modes():
		result[mode.mod_id] = true
	for mod_id in _handlers:
		if mod_id != LOADER_ID:
			result[mod_id] = true
	for mod_id in result.keys():
		var mod: Dictionary = loader.get_mod(mod_id)
		result[mod_id] = str(mod.get("version", ""))
	return result


func _my_hello() -> Dictionary:
	return {"loader": loader.VERSION, "mods": _online_mods()}


func _on_lobby_changed() -> void:
	if not loader.is_online():
		table.clear()
		_connected_peer = null
		_shown_problems = ""
		return
	var peer := multiplayer.multiplayer_peer
	if multiplayer.is_server():
		# A new room, or someone joined or left: keep only connected peers.
		if peer != _connected_peer:
			table.clear()
			_connected_peer = peer
		_store_hello(1, _my_hello())
		for id in table.keys():
			if id != 1 and not id in multiplayer.get_peers():
				table.erase(id)
		_send_table()
	elif peer != _connected_peer or _last_hello != _my_hello():
		_connected_peer = peer
		_last_hello = _my_hello()
		multiplayer.send_bytes(_pack([TYPE_HELLO, _last_hello]), 1, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CHANNEL)
		loader.log_info("net: hello sent to the host (%d online mod(s))" % _last_hello.mods.size())


func _store_hello(peer: int, hello: Dictionary) -> void:
	var mods: Variant = hello.get("mods", {})
	table[peer] = {"loader": str(hello.get("loader", "")), "mods": mods if mods is Dictionary else {}}
	if peer != 1:
		loader.log_info("net: hello from peer %d: loader %s, mods %s" % [peer, table[peer].loader, table[peer].mods])
		_send_table()


func _send_table() -> void:
	var packet := _pack([TYPE_TABLE, table])
	for peer in table:
		if peer != 1 and peer in multiplayer.get_peers():
			multiplayer.send_bytes(packet, peer, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CHANNEL)
	_check_lobby_soon()


## Someone who just joined has not said hello yet: check a little later.
func _check_lobby_soon() -> void:
	if not is_instance_valid(_check_timer):
		_check_timer = Timer.new()
		_check_timer.one_shot = true
		_check_timer.wait_time = LOBBY_CHECK_DELAY
		_check_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		_check_timer.timeout.connect(_check_lobby)
		add_child(_check_timer)
	_check_timer.start()


## Human peers in the room (host included) that are not spectators.
func _room_peers() -> Array:
	var network := get_node_or_null("/root/GameNetwork")
	var result := [1]
	if network == null:
		return result
	for profile in network.get("profiles"):
		var id := int(profile.get("id", 0))
		if id > 1 and not bool(profile.get("spectator", false)):
			result.append(id)
	return result


## Problems with the online mods among `peers`: missing or other versions.
## Returns {problems: Array[String], ok: {mod id: bool}}.
func _compare(peers: Array) -> Dictionary:
	var mine := _online_mods()
	var problems: Array[String] = []
	var ok := {}
	for mod_id in mine:
		ok[mod_id] = true
	for peer in peers:
		var name := _peer_name(peer)
		if not table.has(peer):
			if not mine.is_empty():
				problems.append("%s has no SukuLoader (or it has not answered yet)" % name)
			for mod_id in mine:
				ok[mod_id] = false
			continue
		var theirs: Dictionary = table[peer].mods
		for mod_id in theirs:
			if not mine.has(mod_id):
				# Off for them: the host's race state only turns on mods it has.
				problems.append("%s has %s %s, this game does not" % [name, mod_id, theirs[mod_id]])
		for mod_id in mine:
			var display := str(loader.get_mod(mod_id).get("name", mod_id))
			if not theirs.has(mod_id):
				problems.append("%s does not have %s %s" % [name, display, mine[mod_id]])
				ok[mod_id] = false
			elif str(theirs[mod_id]) != str(mine[mod_id]):
				problems.append("%s has %s %s, this game has %s" % [name, display, theirs[mod_id], mine[mod_id]])
				ok[mod_id] = false
	return {"problems": problems, "ok": ok}


func _peer_name(peer: int) -> String:
	var network := get_node_or_null("/root/GameNetwork")
	if network != null and network.has_method("player_display_name"):
		return "%s (peer %d)" % [network.player_display_name(peer), peer]
	return "peer %d" % peer


## In the room: warn early, on the host and on modded guests.
func _check_lobby() -> void:
	if not loader.is_online():
		return
	var result := _compare(_room_peers())
	_show_problems(result.problems, "Some players' mods do not match. These mods will be off in online races until they do:")


## The host decides which online mods are on for this race and tells the
## modded guests.
func _on_race_loaded(_race: Node) -> void:
	if loader.is_online() and not multiplayer.is_server():
		# The host's state can arrive before this game has loaded the race
		# (a slower PC, Steam): keep it, and ask again in case it is late.
		multiplayer.send_bytes(_pack([TYPE_STATE_ASK]), 1, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CHANNEL)
		return
	race_mods.clear()
	if not loader.is_online():
		return
	var network := get_node_or_null("/root/GameNetwork")
	var peers := [1]
	if network != null:
		for entry in network.get("field_roster"):
			var peer := int(entry.get("peer", 0))
			if bool(entry.get("human", false)) and peer > 1 and not peer in peers:
				peers.append(peer)
	var result := _compare(peers)
	race_mods = result.ok
	loader.log_info("net: online race, mods on: %s" % [race_mods.keys().filter(func(id: String) -> bool: return race_mods[id])])
	var packet := _pack([TYPE_STATE, race_mods, result.problems])
	for peer in peers:
		if peer != 1 and table.has(peer):
			multiplayer.send_bytes(packet, peer, MultiplayerPeer.TRANSFER_MODE_RELIABLE, CHANNEL)
	_report(result.problems)


func _report(problems: Variant) -> void:
	if problems is Array and not problems.is_empty():
		for problem in problems:
			loader.log_error("net: " + str(problem))
		_show_problems(problems, "Mods do not match. These mods are off in this race:", true)


## The pop-up. The same list is not shown twice in a row (lobby updates
## come often), unless `force`.
func _show_problems(problems: Array, title: String, force := false) -> void:
	var text := title + "\n\n" + "\n".join(problems.map(func(p: Variant) -> String: return "• " + str(p)))
	if problems.is_empty():
		_shown_problems = ""
		return
	if text == _shown_problems and not force:
		return
	_shown_problems = text
	if is_instance_valid(_notice):
		_notice.queue_free()
	_notice = _make_notice(title, problems)


## A card in the game's style (like its compatibility notice), drawn with
## the game's menu helpers (res://ui/menu_base.gd) over a blurred screen.
func _make_notice(title: String, problems: Array) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "ModMismatchNotice"
	layer.layer = 90  # above the pause menu (70) and unlock popup (85)
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var base := load("res://ui/menu_base.gd") as GDScript
	var page: Control = base.new()
	layer.add_child(page)
	add_child(layer)  # build_base() needs the viewport
	page.build_base("", false)
	var canvas: Control = page.get("_canvas")
	for child in canvas.get_children():
		child.queue_free()  # the game's footer line; the card is enough
	page.panel(canvas, Rect2(200, 130, 880, 460), true)
	page._label(canvas, "SukuLoader: mods do not match", Vector2(240, 160), 32, Color("ffe0a1"))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(240, 222)
	scroll.size = Vector2(800, 266)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	canvas.add_child(scroll)
	var text := Label.new()
	text.text = title + "\n\n" + "\n".join(problems.map(func(p: Variant) -> String: return "• " + str(p)))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("font_size", 22)
	text.add_theme_color_override("font_color", page.INK)
	text.add_theme_constant_override("line_spacing", 6)
	scroll.add_child(text)
	var l10n := get_node_or_null("/root/L10n")
	var ok_text: String = l10n.text("确认") if l10n != null and l10n.has_method("text") else "OK"
	var button: Button = page.art_button(canvas, ok_text, Rect2(490, 512, 300, 56), func() -> void: layer.queue_free(), true)
	button.grab_focus.call_deferred()
	return layer


# --- Karts --------------------------------------------------------------------------

## The kart's number, the same on every game in the race (-1 if none).
func kart_index(kart: Node) -> int:
	var race: Node = loader.get_race()
	return race.karts.find(kart) if race != null and is_instance_valid(kart) else -1


func kart_at(index: int) -> Node:
	var race: Node = loader.get_race()
	if race == null or index < 0 or index >= race.karts.size():
		return null
	return race.karts[index]


## The peer that drives a kart: its player's peer id, 1 (the host) for bots,
## 0 offline.
func kart_peer(kart: Node) -> int:
	if not loader.is_online() or not is_instance_valid(kart):
		return 0
	var peer := int(kart.get_meta("peer_id", 0))
	return peer if peer > 0 else 1


## Whether this game moves the kart itself: offline every kart; online the
## host moves its own kart and the bots, a guest only its own kart.
func is_local_kart(kart: Node) -> bool:
	if not loader.is_online():
		return true
	return kart_peer(kart) == multiplayer.get_unique_id()
