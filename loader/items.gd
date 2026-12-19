extends Node
## New item kinds from mods (loader.register_item()), offline and online.
##
## Game hooks (res://race/race_manager.gd, items/item_db.gd, see
## docs/internals/items.md):
## - The race manager runs the roulette and stores the drawn item in
##   kart.held_item; its _use_item() knows only ItemDB's kinds and ignores
##   any other, and the HUD has no icon for them.
## - The draw: when a kart's roulette ends the game has drawn from its own
##   pool (total weight T). With probability W / (T + W), W being the mod
##   items' weights for that position band, one of them is given instead.
##   That is the same as one draw from the game's pool with ours added: the
##   game's items keep their odds relative to each other. T is computed the
##   way ItemDB.draw() does (band, the race's multipliers, items on global
##   cooldown) from a snapshot taken just before the draw.
## - The item key: this node's _physics_process runs before the karts' and
##   the race manager's (the loader sits before the race scene in the
##   tree), and the race manager does nothing with a press for an unknown
##   kind. Bots (AiDriver) never press for an unknown kind: each item's
##   ai_wants() decides for them.
## Online (see docs/internals/items.md): the host draws items for every
## kart and runs on_use, ai_wants and the bots, as the game does with its
## own items. A mod item is on only when every racer has its mod at the
## same version (loader.net_mod_ready()). held_item and item_count reach
## guests through the game's snapshots. A guest's item key reaches the host
## through the game's own action message (sent for any held kind); the host
## takes it from GameNetwork._inputs before the game reads it. Armed state
## is kept here, not in kart.armed_item: guests' games would try to build a
## held-item model for a kind they do not know. The host sends "arm" and
## "use" to the other games (the loader's own channel), where on_arm runs
## too, so the owner sees its aim.

# Game values (res://race/race_manager.gd, kart.gd, item_db.gd).
const PHASE_RACING := 2
const PHASE_FINISH := 4
const MOVE_DRIVING := 1
const KIND_NONE := 0
const KIND_UFO := 20
const USE_COOLDOWN := 0.3
const ITEM_DB := "res://items/item_db.gd"
const NET_ID := "sukuloader"  # net.gd LOADER_ID

var loader: Node
var race: Node
var _item_db: GDScript
var _rolling := {}  # kart instance id -> true while its roulette spins
var _ai_held := {}  # bot instance id -> seconds it has held a mod item
## kart instance id -> race state just before its draw: {time, ready, ufo}.
var _snapshots := {}
var _rng := RandomNumberGenerator.new()
var _hud_icon: TextureRect
var _next_hud_search := 0
var _overlay: TextureRect
var _overlay_label: Label
var _overlay_count: Label
## Online: kart instance id -> the mod item kind it holds armed.
var _armed := {}


func _ready() -> void:
	_rng.randomize()
	_item_db = load(ITEM_DB) as GDScript
	if _item_db == null:
		loader.log_error("items: %s not found; mod items are off" % ITEM_DB)
		set_physics_process(false)
		set_process(false)
		return
	loader.race_loaded.connect(_attach)
	loader.race_left.connect(_attach.bind(null))
	loader.net_on_message(NET_ID, _on_message)


func _attach(found: Node) -> void:
	if is_instance_valid(race) and race.item_inventory_changed.is_connected(_on_inventory_changed):
		race.item_inventory_changed.disconnect(_on_inventory_changed)
	race = found
	_rolling.clear()
	_snapshots.clear()
	_ai_held.clear()
	_armed.clear()
	_hud_icon = null
	if race == null or loader.get_items().is_empty():
		return
	race.item_inventory_changed.connect(_on_inventory_changed)
	if active():
		var rules := "custom rules: " + ", ".join(loader.get_items().map(func(item: Dictionary) -> String:
			return "%s %sx" % [item.name, _multiplier(item)])) if not race._item_weights.is_empty() else "standard rules"
		var ready: Array = loader.get_items().filter(func(item: Dictionary) -> bool: return loader.net_mod_ready(item.mod_id))
		loader.log_info("items: race found%s, %d of %d mod item(s) in the item draw (%s)" % [
			" (online, host)" if loader.is_online() else "", ready.size(), loader.get_items().size(), rules])
	elif _guest():
		loader.log_info("items: online race (guest); the host draws and uses items")


## This game runs the items: offline with a local player, or the host of an
## online race (it draws for everyone).
func active() -> bool:
	if not is_instance_valid(race) or race.network_replica or not is_instance_valid(race.player):
		return false
	return not loader.is_online() or loader.is_host()


## A guest in an online race: shows its own item and the aims.
func _guest() -> bool:
	return is_instance_valid(race) and loader.is_online() and not loader.is_host()


func _physics_process(delta: float) -> void:
	if _guest():
		_forget_unarmed()
		return
	if not active():
		return
	_forget_unarmed()
	for kart in race.karts:
		if is_instance_valid(kart) and kart.roulette_timer > 0.0:
			_take_snapshot(kart)
	_player_input()
	if loader.is_online():
		_guest_input()
	_run_ai(delta)


func _process(_delta: float) -> void:
	var player: Node = race.get("player") if is_instance_valid(race) else null
	_show_icon(held_item(player) if active() or _guest() else {}, int(player.item_count) if is_instance_valid(player) else 0)


## The mod item a kart holds, or {} (also when its mod is off in this
## online race).
func held_item(kart: Node) -> Dictionary:
	if not is_instance_valid(kart):
		return {}
	var item: Dictionary = loader.get_item(int(kart.held_item))
	if item.is_empty() or not loader.net_mod_ready(item.mod_id):
		return {}
	return item


## Whether the kart holds its mod item armed (aiming).
func is_armed(kart: Node) -> bool:
	if not is_instance_valid(kart) or held_item(kart).is_empty():
		return false
	if loader.is_online():
		return int(_armed.get(kart.get_instance_id(), KIND_NONE)) == int(kart.held_item)
	return int(kart.armed_item) == int(kart.held_item)


## Online: drop armed marks of karts that no longer hold that item (used,
## hit, finished).
func _forget_unarmed() -> void:
	for id in _armed.keys():
		var kart := instance_from_id(id) as Node
		if not is_instance_valid(kart) or int(kart.held_item) != int(_armed[id]):
			_armed.erase(id)


# --- Using -------------------------------------------------------------------

## The local player's item key.
func _player_input() -> void:
	var player: Node = race.player
	var item := held_item(player)
	if item.is_empty():
		return
	var controller: Object = player.controller
	if controller == null or not controller.has_method("action_name"):
		return
	if Input.is_action_just_pressed(controller.action_name("kart_item")) and _can_use(player):
		press(player)


## Host: a guest's item key. The game sends the press for any held kind
## (GameNetwork._actions: bit 1 of buttons, item_kind = the kind held);
## remote_controller.gd turns it into kart.item_input later this frame and
## the race manager would ignore it. Take it here and clear the bit.
func _guest_input() -> void:
	var network := get_node_or_null("/root/GameNetwork")
	if network == null or not ("_inputs" in network):
		return
	var inputs: Dictionary = network.get("_inputs")
	for kart in race.karts:
		if not is_instance_valid(kart):
			continue
		var peer: int = loader.kart_peer(kart)
		if peer <= 1 or not inputs.has(peer):
			continue
		var input: Dictionary = inputs[peer]
		if (int(input.get("buttons", 0)) & 1) == 0:
			continue
		var item := held_item(kart)
		if item.is_empty() or int(input.get("item_kind", -1)) != int(item.kind):
			continue
		input.buttons = int(input.buttons) & ~1
		if _can_use(kart):
			press(kart)


## Bots: item.ai_wants(kart, armed, held_time, style) decides, style being
## AiDriver.attack_style (0 soft, 1 serious, 2 ruthless). Like the game's
## own item use, a press is followed by the bot's _item_delay.
func _run_ai(delta: float) -> void:
	for kart in race.karts:
		if not is_instance_valid(kart) or kart == race.player:
			continue
		var id: int = kart.get_instance_id()
		var item := held_item(kart)
		var controller: Object = kart.controller
		if item.is_empty() or controller == null or not ("attack_style" in controller):
			_ai_held.erase(id)
			continue
		var held := float(_ai_held.get(id, 0.0)) + delta
		_ai_held[id] = held
		if not item.ai_wants.is_valid():
			continue
		if float(controller.get("_item_delay")) > 0.0 or float(controller.get("_reverse_time")) > 0.0 or not _can_use(kart):
			continue
		if bool(item.ai_wants.call(kart, is_armed(kart), held, int(controller.get("attack_style")))):
			press(kart)
			controller.set("_item_delay", 0.65 + _rng.randf_range(0.0, 0.15))


## One press of the item key with a mod item held: arm it if it aims and
## isn't armed yet, else use it (on_use returning false keeps the item).
func press(kart: Node) -> void:
	var item := held_item(kart)
	if item.is_empty():
		return
	var kind: int = item.kind
	if item.aims and not is_armed(kart):
		if loader.is_online():
			_armed[kart.get_instance_id()] = kind
			loader.net_send(NET_ID, ["arm", loader.kart_index(kart), kind])
		else:
			kart.armed_item = kind
		if item.on_arm.is_valid():
			item.on_arm.call(kart)
		race._sound("arm", kart, -3.0)
		race._item_cooldowns[kart.get_instance_id()] = 0.25
		race.item_inventory_changed.emit(kart)
		loader.item_armed.emit(kart, kind)
		return
	if item.on_use.is_valid() and not bool(item.on_use.call(kart)):
		return
	_armed.erase(kart.get_instance_id())
	if loader.is_online():
		loader.net_send(NET_ID, ["use", loader.kart_index(kart), kind])
	if int(kart.held_item) == kind:
		kart.item_count = int(kart.item_count) - 1
		if int(kart.item_count) <= 0:
			kart.held_item = KIND_NONE
			kart.item_count = 0
		kart.armed_item = KIND_NONE
	# A player's press reaches the race manager later this frame: a game
	# item the mod item just gave must not fire at once.
	race._item_cooldowns[kart.get_instance_id()] = float(item.get("cooldown", USE_COOLDOWN))
	race.item_inventory_changed.emit(kart)
	loader.item_used.emit(kart, kind)


## Same conditions as the game's own _use_item() (and for the player, no
## menu open).
func _can_use(kart: Node) -> bool:
	if int(race.phase) not in [PHASE_RACING, PHASE_FINISH] or kart.finished:
		return false
	if int(kart.move_state) != MOVE_DRIVING or kart.roulette_timer > 0.0 or kart.boosts.has("ufo"):
		return false
	if float(race._item_cooldowns.get(kart.get_instance_id(), 0.0)) > 0.0:
		return false
	if kart != race.player:
		return true
	var flow := get_node_or_null("/root/GameFlow")
	return flow == null or not flow.menu_open()


## Guests: the host armed or used a kart's mod item. on_arm runs here too
## (the aim); on_use runs only on the host.
func _on_message(from: int, data: Variant) -> void:
	if from != 1 or not _guest() or not data is Array or data.size() < 3:
		return
	var kart: Node = loader.kart_at(int(data[1]))
	var kind := int(data[2])
	var item: Dictionary = loader.get_item(kind)
	if not is_instance_valid(kart) or item.is_empty() or not loader.net_mod_ready(item.mod_id):
		return
	match str(data[0]):
		"arm":
			_armed[kart.get_instance_id()] = kind
			if item.on_arm.is_valid():
				item.on_arm.call(kart)
			loader.item_armed.emit(kart, kind)
		"use":
			_armed.erase(kart.get_instance_id())
			loader.item_used.emit(kart, kind)


## Put a mod item (or a game item) in a kart's slot, as if drawn.
func give(kart: Node, kind: int) -> void:
	if not is_instance_valid(race) or not is_instance_valid(kart):
		return
	race.clear_held_item(kart)
	kart.held_item = kind
	kart.item_count = int(loader.get_item(kind).get("uses", 1))
	kart.armed_item = KIND_NONE
	race.item_inventory_changed.emit(kart)


# --- The draw ----------------------------------------------------------------

## The race manager reports every change of a kart's item. The one with the
## roulette just finished is a fresh draw: maybe swap it for a mod item.
func _on_inventory_changed(kart: Node) -> void:
	if not active():
		return
	var id: int = kart.get_instance_id()
	if kart.roulette_timer > 0.0:
		_rolling[id] = true
		return
	if not _rolling.has(id):
		return
	_rolling.erase(id)
	var snapshot: Dictionary = _snapshots.get(id, {})
	# KIND_NONE is a draw too: the game's pool can be empty (every item
	# disabled in Custom Rules) while ours is not.
	if not loader.get_item(int(kart.held_item)).is_empty() or snapshot.is_empty():
		return
	var items: Array[Dictionary] = []
	for item in loader.get_items():
		if loader.net_mod_ready(item.mod_id):
			items.append(item)
	if items.is_empty():
		return
	var band: int = _item_db.weight_band(int(kart.place), race.karts.size())
	var ours := _weights(items, [band])
	var ours_total := _sum(ours)
	var game_total := _game_pool_total(kart, band, snapshot)
	if game_total + ours_total <= 0.0:
		# Nothing in this band: like ItemDB.draw(), draw from every band's
		# items together (the game does not apply cooldowns there).
		var all_bands: Array[int] = []
		for i in _item_db.get_script_constant_map().get("WEIGHTS", []).size():
			all_bands.append(i + 1)
		ours = _weights(items, all_bands)
		ours_total = _sum(ours)
		game_total = _game_fallback_total()
	if ours_total <= 0.0 or _rng.randf() * (game_total + ours_total) >= ours_total:
		return
	var roll := _rng.randf() * ours_total
	var index := 0
	for i in ours.size():
		if ours[i] <= 0.0:
			continue
		index = i
		roll -= ours[i]
		if roll <= 0.0:
			break
	var item: Dictionary = items[index]
	var drawn := int(kart.held_item)
	_undo_draw(kart, drawn, snapshot)
	race.clear_held_item(kart)
	kart.held_item = item.kind
	kart.item_count = int(item.uses)
	loader.log_info("items: box gave %s (%s) to %s (%.1f%% in band %d; the game had drawn item %d)" % [
		item.name, item.mod_id, loader.describe_kart(kart), 100.0 * ours[index] / (game_total + ours_total), band, drawn])
	loader.item_drawn.emit(kart, item.kind)


## The items' weights summed over `bands`, with the Custom Rules multipliers.
func _weights(items: Array[Dictionary], bands: Array[int]) -> Array[float]:
	var result: Array[float] = []
	for item in items:
		var weight := 0.0
		var weights: Array = item.weights
		for band in bands:
			weight += float(weights[clampi(band - 1, 0, weights.size() - 1)]) if not weights.is_empty() else 0.0
		result.append(weight * _multiplier(item))
	return result


## Like the game's own weights: the Custom Rules row only counts while
## Custom Rules are on (the race manager's _item_weights is empty otherwise).
func _multiplier(item: Dictionary) -> float:
	if not item.rule or not is_instance_valid(race) or race._item_weights.is_empty():
		return 1.0
	var key: String = item.rule_key
	return 0.0 if loader.is_rule_disabled(item.mod_id, key) else loader.get_rule_value(item.mod_id, key)


static func _sum(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total


## The game's fallback pool when a band is empty: every band's items added
## up, with the multipliers but without cooldowns (ItemDB.draw()).
func _game_fallback_total() -> float:
	var multipliers: Dictionary = race._item_weights
	var total := 0.0
	for i in _item_db.get_script_constant_map().get("WEIGHTS", []).size():
		var pool: Dictionary = _item_db._position_pool(i + 1)
		for kind in pool:
			total += float(pool[kind]) * float(multipliers.get(str(kind), 1.0))
	return total


## Race state the game's draw uses (and changes): global item cooldowns and
## whether this kart's last draw was a UFO. Taken every frame while the
## kart's roulette spins; the race manager draws after this node's
## _physics_process in the same frame. (Two karts drawing in the same frame:
## the second sees the first's cooldowns in the game but not here; rare and
## harmless.)
func _take_snapshot(kart: Node) -> void:
	_snapshots[kart.get_instance_id()] = {
		"time": float(race._race_time),
		"ready": race._global_item_ready.duplicate(),
		"ufo": race._last_draw_was_ufo.has(kart.get_instance_id()),
	}


## Total weight of the game's pool for this draw, as ItemDB.draw() sums it.
func _game_pool_total(kart: Node, band: int, snapshot: Dictionary) -> float:
	var pool: Dictionary = _item_db._position_pool(band)
	var multipliers: Dictionary = race._item_multipliers_for_draw(int(kart.place))
	var cooling: Array[int] = []
	var cooldowns: Dictionary = race.get_script().get_script_constant_map().get("GLOBAL_ITEM_COOLDOWNS", {})
	for kind in cooldowns:
		if float(snapshot.time) < float(snapshot.ready.get(kind, 0.0)):
			cooling.append(int(kind))
	if snapshot.ufo:
		cooling.append(KIND_UFO)
	var total := 0.0
	for kind in pool:
		if int(kind) not in cooling:
			total += float(pool[kind]) * float(multipliers.get(str(kind), 1.0))
	return total


## The game's draw started a global cooldown (watch, mallet) or marked a UFO
## for the item it drew; the kart gets ours instead, so put those back.
func _undo_draw(kart: Node, drawn: int, snapshot: Dictionary) -> void:
	if snapshot.ready.has(drawn):
		race._global_item_ready[drawn] = snapshot.ready[drawn]
	else:
		race._global_item_ready.erase(drawn)
	if drawn == KIND_UFO and not snapshot.ufo:
		race._last_draw_was_ufo.erase(kart.get_instance_id())


# --- HUD icon ----------------------------------------------------------------

func _show_icon(item: Dictionary, count := 1) -> void:
	if item.is_empty():
		if is_instance_valid(_overlay):
			_overlay.visible = false
			_overlay_label.visible = false
			_overlay_count.visible = false
		return
	if not is_instance_valid(_hud_icon):
		_hud_icon = _find_hud_icon()
		if _hud_icon == null:
			return
	if not is_instance_valid(_overlay) or _overlay.get_parent() != _hud_icon:
		_make_overlay()
	_overlay.texture = item.icon
	_overlay.self_modulate = item.icon_tint
	_overlay.visible = true
	# Like the game's own items: the icon only, no name in the slot.
	_overlay_label.text = item.name
	_overlay_label.visible = false
	# Items with several uses: how many are left, in the slot's corner.
	_overlay_count.text = "x%d" % count
	_overlay_count.visible = int(item.uses) > 1 and count > 0


## The HUD script (res://ui/hud.gd, also the tutorial's) keeps its item slot
## in _item_icon.
func _find_hud_icon() -> TextureRect:
	var now := Time.get_ticks_msec()
	if now < _next_hud_search:
		return null
	_next_hud_search = now + 1000
	var scene := get_tree().current_scene
	if scene == null:
		return null
	for node in scene.find_children("*", "", true, false):
		if "_item_icon" in node and node.get("_item_icon") is TextureRect:
			return node.get("_item_icon")
	loader.log_error("items: HUD item slot not found; mod items have no icon")
	return null


func _make_overlay() -> void:
	_overlay = TextureRect.new()
	_overlay.name = "ModItemIcon"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_icon.add_child(_overlay)
	_overlay_label = Label.new()
	_overlay_label.name = "ModItemName"
	_overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.anchor_left = 0.0
	_overlay_label.anchor_right = 1.0
	_overlay_label.anchor_top = 1.0
	_overlay_label.anchor_bottom = 1.0
	_overlay_label.offset_left = -40.0
	_overlay_label.offset_right = 40.0
	_overlay_label.offset_top = -4.0
	_overlay_label.offset_bottom = 18.0
	_overlay_label.add_theme_font_size_override("font_size", 14)
	_overlay_label.add_theme_constant_override("outline_size", 5)
	_overlay_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud_icon.add_child(_overlay_label)
	_overlay_count = Label.new()
	_overlay_count.name = "ModItemUses"
	_overlay_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_overlay_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_overlay_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_count.offset_right = 4.0
	_overlay_count.offset_bottom = 4.0
	_overlay_count.add_theme_font_size_override("font_size", 22)
	_overlay_count.add_theme_constant_override("outline_size", 6)
	_overlay_count.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_hud_icon.add_child(_overlay_count)
