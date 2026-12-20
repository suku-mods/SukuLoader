extends Node
## Mod rows on the game's Custom Rules screen (loader.add_rule()).
##
## Game hooks (res://ui/custom_options.gd, see
## docs/internals/rules-rows.md):
## - The screen has tabs (_tab: 0 race rules, 1 laps per map, 2 item
##   weights). _show(index) empties _content (inside RulesScroll) and builds
##   the tab's rows, then sets _content.custom_minimum_size.y to their height.
## - Rows of the race tab are 74 px apart: title (fit to 540 px), optional
##   tip under it, a SpinBox at x 566 and a reset icon_button at x 785.
##   Item rows are 60 px apart (from y 0; from y 38 before the game's
##   "Disable all" header): icon 47 x 47, title at x 59, SpinBox at x 460,
##   禁用/启用 button at x 670, reset at x 785.
## - Values the game does not know are dropped when it saves its rules, so
##   the loader stores mod rows in mod_settings.cfg (rule_<key>).
## The game's _refresh() only touches its own rows; this script redraws
## ours when a value, the editable state or the tab's content changes.

const MENU_SCRIPT := "res://ui/custom_options.gd"
const RACE_ROW_HEIGHT := 74.0
const ITEM_ROW_HEIGHT := 60.0

var loader: Node
var _menu: Node
var _rows: Array[Dictionary] = []
var _built_tab := -1
var _shown := ""  # last state drawn, so typing in a box isn't overwritten


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# At once (not deferred), as the screen enters the tree: only stores it.
	loader.watch_nodes("SukuLoader", MENU_SCRIPT, func(node: Node) -> void: _menu = node, false)


func _process(_delta: float) -> void:
	if not is_instance_valid(_menu) or not _menu.is_inside_tree():
		_rows.clear()
		return
	var content: Control = _menu.get("_content")
	if content == null:
		return
	var tab := int(_menu.get("_tab"))
	var rules: Array[Dictionary] = []
	for name in loader.RULE_TABS:
		if loader.RULE_TABS[name] == tab:
			rules = loader.get_rules(name)
	if rules.is_empty():
		_rows.clear()
		return
	_hook_toggle_all()
	# The game rebuilt the tab (tab switch, language change): our rows are gone.
	if _rows.is_empty() or _built_tab != tab or not is_instance_valid(_rows[0].input) \
			or _rows[0].input.get_parent() != content:
		_build(content, tab, rules)
	_refresh()


func _build(content: Control, tab: int, rules: Array[Dictionary]) -> void:
	_rows.clear()
	_shown = ""
	_built_tab = tab
	var items: bool = tab == loader.RULE_TABS.items
	var height := ITEM_ROW_HEIGHT if items else RACE_ROW_HEIGHT
	# The game has just set the height of its own rows: ours go below them.
	var top: float = content.custom_minimum_size.y
	for i in rules.size():
		_rows.append(_build_row(content, rules[i], top + i * height, items))
	content.custom_minimum_size.y = top + rules.size() * height


func _build_row(content: Control, rule: Dictionary, y: float, items: bool) -> Dictionary:
	var mod_id: String = rule.mod_id
	var key: String = rule.key
	var x := 0.0
	if items:
		var frame := Control.new()
		frame.name = "ModRuleIcon_%s_%s" % [mod_id, key]
		frame.position = Vector2(0, y + 4)
		frame.size = Vector2(47, 47)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.clip_contents = true
		content.add_child(frame)
		if rule.icon != null:
			var icon := TextureRect.new()
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.texture = rule.icon
			icon.self_modulate = rule.icon_tint
			icon.size = frame.size
			frame.add_child(icon)
		x = 59.0
	var title: Label = _menu.call("_label", content, rule.label, Vector2(x, y + 1), 21)
	title.size.x = (390.0 if items else 540.0) - (0.0 if items or not rule.can_disable else 106.0)
	title.clip_text = true
	if str(rule.tip).is_empty():
		title.size.y = 51
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		var tip: Label = _menu.call("_label", content, rule.tip, Vector2(x, y + 34), 12, _const("MUTED", Color("9db9bc")))
		tip.size = Vector2(550 - x, 35)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var input := SpinBox.new()
	input.name = "ModRule_%s_%s" % [mod_id, key]
	input.min_value = rule.min
	input.max_value = rule.max
	input.step = rule.step
	input.position = Vector2(460 if rule.can_disable else 566, y + 5)
	input.size = Vector2(195, 43)
	input.suffix = rule.suffix
	var line := input.get_line_edit()
	line.add_theme_font_override("font", _menu.get("_font"))
	line.add_theme_font_size_override("font_size", 18)
	line.add_theme_stylebox_override("normal", _menu.call("surface", 1, Color.WHITE, true))
	line.add_theme_color_override("font_color", _const("INK", Color("effbf5")))
	content.add_child(input)
	if _menu.has_method("wire_gamepad_number"):
		_menu.call("wire_gamepad_number", input)
	input.value_changed.connect(func(value: float) -> void:
		_menu.call("_sound", "select")
		loader.set_rule(mod_id, key, value, loader.is_rule_disabled(mod_id, key)))

	var toggle: Button = null
	if rule.can_disable:
		# Chinese captions: the game's buttons translate them (L10n).
		toggle = _menu.call("art_button", content, "禁用", Rect2(670, y + 5, 100, 43), func() -> void:
			loader.set_rule(mod_id, key, loader.get_rule_value(mod_id, key), not loader.is_rule_disabled(mod_id, key)))
		toggle.name = "ModRuleToggle_%s_%s" % [mod_id, key]
		toggle.add_theme_font_size_override("font_size", 17)
	var reset: Button = _menu.call("icon_button", content, "reset", Rect2(785, y + 5, 45, 43),
		func() -> void: loader.set_rule(mod_id, key, rule.default, false), "恢复此项默认值")
	return {"rule": rule, "title": title, "input": input, "toggle": toggle, "reset": reset}


## The item weights tab's "Disable all / Enable all" button (game versions
## that have it) only switches the game's items. Connected after the game's
## own action, this makes every mod item follow: off when the game's items
## are now all off, on otherwise (a mod item at 0 goes back to its default,
## as the game puts its own back to 1x).
func _hook_toggle_all() -> void:
	var button: Variant = _menu.get("_toggle_all_items")
	if not button is BaseButton or button.pressed.is_connected(_on_toggle_all):
		return
	button.pressed.connect(_on_toggle_all)


func _on_toggle_all() -> void:
	var options: Node = _menu.get("_options")
	# has_enabled_items() came with the button (static on RaceOptions' script).
	if options == null or not options.has_method("menu_profile"):
		return
	if not bool(options.editable()):
		return
	var disable := not bool(options.has_enabled_items(options.menu_profile()))
	for rule in loader.get_rules("items"):
		if not rule.can_disable:
			continue
		var value: float = loader.get_rule_value(rule.mod_id, rule.key)
		if not disable and is_zero_approx(value):
			value = rule.default
		loader.set_rule(rule.mod_id, rule.key, value, disable)
	loader.log_info("Custom Rules: mod items %s with the game's" % ("disabled" if disable else "enabled"))


## Same look as custom_options.gd's _refresh() for a row: " *" and the
## MODIFIED colour when changed, read-only when the game says so.
func _refresh() -> void:
	var options: Node = _menu.get("_options")
	var editable: bool = options != null and bool(options.editable())
	var state := str(editable)
	for row in _rows:
		var rule: Dictionary = row.rule
		state += "|%s:%s:%s" % [rule.key, loader.get_rule_value(rule.mod_id, rule.key), loader.is_rule_disabled(rule.mod_id, rule.key)]
	if state == _shown:
		return
	_shown = state
	var modified_color := _const("MODIFIED", Color("f5d36c"))
	var ink := _const("INK", Color("effbf5"))
	var muted := _const("MUTED", Color("9db9bc"))
	for row in _rows:
		var rule: Dictionary = row.rule
		var value: float = loader.get_rule_value(rule.mod_id, rule.key)
		var disabled: bool = loader.is_rule_disabled(rule.mod_id, rule.key)
		if row.toggle != null:
			row.toggle.text = "启用" if disabled else "禁用"
			row.toggle.set("selected", disabled)
			row.toggle.disabled = not editable
			row.toggle.set("accent", Color("e9b585") if disabled else _const("MINT", Color("8ee9be")))
		var modified := disabled or not is_equal_approx(value, rule.default)
		var color := modified_color if modified else ink
		row.title.text = str(rule.label) + (" *" if modified else "")
		row.title.add_theme_color_override("font_color", color)
		var line: LineEdit = row.input.get_line_edit()
		line.add_theme_color_override("font_color", color)
		line.add_theme_color_override("font_uneditable_color", muted if disabled else Color(color, 0.85))
		row.input.set_value_no_signal(0.0 if disabled else value)
		row.input.editable = editable and not disabled
		line.editable = editable and not disabled
		line.focus_mode = Control.FOCUS_ALL if editable and not disabled else Control.FOCUS_NONE
		row.reset.disabled = not editable


## A colour constant of the screen's script or one it extends.
func _const(name: String, fallback: Color) -> Color:
	var script: Script = _menu.get_script()
	while script != null:
		var constants := script.get_script_constant_map()
		if constants.has(name):
			return constants[name]
		script = script.get_base_script()
	return fallback
