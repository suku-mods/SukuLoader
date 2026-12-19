extends Node
## The "Mods" page in the game's menu (main menu and pause menu).
##
## Game hooks (res://ui/main_menu.gd and menu_base.gd, see
## docs/game/menu.md):
## - The menu adds its "LanguageSelector" OptionButton to its _canvas at
##   (1020, 24); the Mods button goes to its left.
## - menu._show(page) clears menu._page (a 490 x 475 area in the settings
##   panel), adds a title and a back button, and builds the known pages.
##   For "mods" it builds nothing, and this script fills the page: the list
##   of mods in a panel on the left half, the selected mod on the right.
## - menu.art_button() and menu._label() make controls in the game's style.

const PAGE := "mods"
const BUTTON_RECT := Rect2(842, 24, 120, 38)
const PAGE_SIZE := Vector2(490, 475)
const ERROR_COLOR := Color("ff8a7a")
## In _page coordinates (_page is at (682, 158) on the 1280 x 720 canvas).
## The game's settings panel is at canvas (646, 82, 572 x 552): the list panel
## mirrors it on the left half, at canvas x 62.
const LIST_PANEL := Rect2(-620, -76, 572, 552)
const LIST_ORIGIN := Vector2(-584, 0)
const TITLE_POS := Vector2(0, -52)
const TITLE_WIDTH := 410.0  # the game's back button is at x 426
const ENTRY_HEIGHT := 48.0
const STATE_RIGHT := 58.0  # space kept free at the right of an entry (arrow)

var loader: Node
var _selected_id := ""
var _list_scroll: ScrollContainer
var _details_scroll: ScrollContainer
var _details_id := ""  # the mod the details were built for
var _list_buttons := {}  # mod id -> its entry Button
var _own_nodes: Array[Node] = []  # children of _page added by _render


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is OptionButton and node.name == "LanguageSelector":
		_add_button.call_deferred(node)


func _add_button(selector: Control) -> void:
	if not is_instance_valid(selector):
		return
	var canvas := selector.get_parent() as Control
	var menu := _find_menu(selector)
	if canvas == null or menu == null or canvas.has_node("ModsButton"):
		return
	var button: Button = menu.art_button(canvas, "Mods", BUTTON_RECT, func() -> void: _toggle(menu))
	button.name = "ModsButton"
	button.add_theme_font_size_override("font_size", 18)
	loader.log_info("Mods button added to the %s" % ("pause menu" if bool(menu.get("pause_menu")) else "main menu"))


func _find_menu(node: Node) -> Node:
	while node != null:
		if node.has_method("_show") and node.has_method("art_button") and "_page" in node:
			return node
		node = node.get_parent()
	return null


## The Mods button opens the page, or closes it (back to the menu's home
## page, like the back button) when it is already open.
func _toggle(menu: Node) -> void:
	if str(menu.get("_tab")) == PAGE:
		menu._show("home")
	else:
		_open(menu)


func _open(menu: Node) -> void:
	_render(menu, true)
	var selected: Button = _list_buttons.get(_selected_id)
	if selected != null:
		selected.grab_focus()


## Build the page. Opening it goes through the game's _show(), which empties
## _page, adds the back button and Esc handling, and animates the page in;
## both halves live inside _page so the game frees them when it leaves.
## Later rebuilds (another mod selected, a mod toggled) only swap the nodes
## added here, so nothing animates again.
func _render(menu: Node, opening := false) -> void:
	var scroll_to := 0
	if is_instance_valid(_list_scroll):
		scroll_to = _list_scroll.scroll_vertical
	# The details keep their place only while the same mod stays selected.
	var details_to := 0
	if is_instance_valid(_details_scroll) and _details_id == _selected_id:
		details_to = _details_scroll.scroll_vertical
	var page: Control = menu._page
	if opening:
		menu._show(PAGE)
		scroll_to = 0
		details_to = 0
	else:
		for node in _own_nodes:
			if is_instance_valid(node) and node.get_parent() == page:
				page.remove_child(node)
				node.queue_free()
	_own_nodes.clear()
	var before := page.get_children()
	if _selected_id.is_empty() or loader.get_mod(_selected_id).is_empty():
		_selected_id = loader.mods[0].id if not loader.mods.is_empty() else ""
	_build_list(menu, page)
	_scroll_later(_list_scroll, scroll_to)
	var mod: Dictionary = loader.get_mod(_selected_id)
	if mod.is_empty():
		menu._label(page, "Mods", TITLE_POS, 29)
		menu._label(page, "No mods installed.", Vector2.ZERO, 16, _color(menu, "MUTED"))
	else:
		_build_details(menu, page, mod)
		_details_id = _selected_id
		_scroll_later(_details_scroll, details_to)
	for node in page.get_children():
		if not node in before:
			_own_nodes.append(node)


## Restore a scroll position once the new content has its size (containers
## lay out at the end of the frame; before that the range is still 0).
func _scroll_later(scroll: ScrollContainer, value: int) -> void:
	if value <= 0:
		return
	await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = value


# --- Left half: the list of mods ---------------------------------------------

func _build_list(menu: Node, page: Control) -> void:
	var muted := _color(menu, "MUTED")
	var panel: Panel = menu.panel(page, LIST_PANEL, true)
	# The panel is see-through and the game's title logo sits on the left
	# half: hide it while the page is open. _show() removes the panel with
	# remove_child, so tree_exiting comes before the next page is built.
	var logo: Variant = menu.get("_logo")
	if logo is CanvasItem and is_instance_valid(logo):
		logo.visible = false
		panel.tree_exiting.connect(func() -> void:
			if is_instance_valid(logo):
				logo.visible = true)
	menu._label(page, "Mods", LIST_ORIGIN + TITLE_POS, 29)
	var count: Label = menu._label(page, "%d installed" % loader.mods.size(), LIST_ORIGIN + Vector2(PAGE_SIZE.x - 150, -42), 14, muted)
	count.size.x = 150
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_list_scroll = ScrollContainer.new()
	_list_scroll.name = "ModsList"
	_list_scroll.position = LIST_ORIGIN
	_list_scroll.size = PAGE_SIZE
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(_list_scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = PAGE_SIZE.x - 18
	list.add_theme_constant_override("separation", 8)
	_list_scroll.add_child(list)
	_list_buttons.clear()
	for mod in loader.mods:
		_add_list_entry(menu, list, mod)
	var footer: Label = menu._label(list, "Mods folder: " + loader.mods_dir, Vector2.ZERO, 12, muted)
	footer.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


func _add_list_entry(menu: Node, list: VBoxContainer, mod: Dictionary) -> void:
	var selected: bool = mod.id == _selected_id
	var id: String = mod.id
	var button: Button = menu.art_button(list, mod.name, Rect2(), func() -> void: _select(menu, id), selected)
	button.name = "ModEntry_" + id
	button.custom_minimum_size = Vector2(list.custom_minimum_size.x, ENTRY_HEIGHT)
	button.add_theme_font_size_override("font_size", 19)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	_list_buttons[id] = button
	# State on the right of the entry: version and on/off, or an error.
	var state := "%s  ·  %s" % [mod.version, "On" if loader.is_enabled_setting(id) else "Off"]
	var color := Color("173e37") if selected else _color(menu, "MUTED")
	if not str(mod.error).is_empty():
		state = "Error"
		color = ERROR_COLOR
	# The game draws an arrow at the right end of the selected (primary)
	# button; every entry keeps its state left of it so the column lines up.
	var label: Label = menu._label(button, state, Vector2(list.custom_minimum_size.x - STATE_RIGHT - 150, 0), 14, color)
	label.size = Vector2(150, ENTRY_HEIGHT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _select(menu: Node, id: String) -> void:
	if id == _selected_id:
		return
	_selected_id = id
	_render(menu)
	var button: Button = _list_buttons.get(id)
	if button != null:
		button.grab_focus()


# --- Right half: the selected mod --------------------------------------------

func _build_details(menu: Node, page: Control, mod: Dictionary) -> void:
	var muted := _color(menu, "MUTED")
	var title: Label = menu._label(page, mod.name, TITLE_POS, 29)
	title.clip_text = true
	title.size.x = TITLE_WIDTH
	var scroll := ScrollContainer.new()
	_details_scroll = scroll
	scroll.name = "ModDetails"
	scroll.size = PAGE_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = PAGE_SIZE.x - 18
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	var byline := "Version %s" % mod.version if not str(mod.version).is_empty() else ""
	if not str(mod.author).is_empty():
		byline += ("  ·  " if not byline.is_empty() else "") + "by %s" % mod.author
	if not byline.is_empty():
		menu._label(list, byline, Vector2.ZERO, 14, muted)
	if not str(mod.description).is_empty():
		var description: Label = menu._label(list, mod.description, Vector2.ZERO, 15)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size.x = list.custom_minimum_size.x

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	list.add_child(row)
	var label: Label = menu._label(row, "Load this mod", Vector2.ZERO, 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var toggle: Button = menu.art_button(row, "", Rect2(), func() -> void: pass)
	toggle.name = "ModToggle_" + str(mod.id)
	toggle.custom_minimum_size = Vector2(118, 34)
	toggle.add_theme_font_size_override("font_size", 16)
	# Built before the closures below: GDScript lambdas capture locals by value.
	var note: Label = menu._label(list, "Restart the game to apply.", Vector2.ZERO, 13, _color(menu, "MINT"))
	if not str(mod.error).is_empty():
		var error: Label = menu._label(list, "Error: " + str(mod.error), Vector2.ZERO, 14, ERROR_COLOR)
		error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		error.custom_minimum_size.x = list.custom_minimum_size.x
	var refresh := func() -> void:
		var on: bool = loader.is_enabled_setting(mod.id)
		toggle.text = "Enabled" if on else "Disabled"
		toggle.modulate = Color.WHITE if on else Color(1, 1, 1, 0.6)
		note.visible = on != bool(mod.loaded)
	toggle.pressed.connect(func() -> void:
		loader.set_setting(mod.id, "enabled", not loader.is_enabled_setting(mod.id))
		refresh.call()
		_render(menu)
		var again: Button = menu._page.find_child(toggle.name, true, false)
		if again != null:
			again.grab_focus())
	refresh.call()

	if not mod.settings.is_empty():
		_gap(list, 8)
		menu._label(list, "Settings", Vector2.ZERO, 21)
	for declaration in mod.settings:
		_add_declared(menu, list, mod.id, declaration)
	# Sections the mod builds itself (loader.add_settings_section), only
	# while it is loaded: its code is what fills them.
	if mod.loaded:
		for build in loader.get_settings_sections(mod.id):
			_gap(list, 8)
			build.call(SectionUI.new(self, menu, list, mod.id))
	_gap(list, 4)
	var footer: Label = menu._label(list, "Folder: " + str(mod.dir), Vector2.ZERO, 12, muted)
	footer.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


## One setting declared in mod.json, stored with the loader's settings.
func _add_declared(menu: Node, list: VBoxContainer, mod_id: String, declaration: Dictionary) -> void:
	var key: String = declaration.key
	var control: Control
	match declaration.type:
		"range":
			control = _make_slider(menu, list, declaration.label, declaration.min, declaration.max,
				declaration.step, float(loader.get_setting(mod_id, key)), declaration.format,
				func(value: float) -> void: loader.set_setting(mod_id, key, value, false),
				loader.save_settings)
		"bool":
			control = _make_toggle(menu, list, declaration.label, bool(loader.get_setting(mod_id, key)),
				func(on: bool) -> void: loader.set_setting(mod_id, key, on))
		"choice":
			control = _make_choice(menu, list, declaration.label, declaration.options,
				loader.get_setting(mod_id, key),
				func(value: Variant) -> void: loader.set_setting(mod_id, key, value))
		"action":
			control = _make_button(menu, list, declaration.label,
				func() -> String: return loader.run_action(mod_id, key))
	if control != null:
		control.name = "ModSetting_%s_%s" % [mod_id, key]


# --- Controls in the game's look (mod.json settings and SectionUI) -----------

func _gap(list: Control, height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	list.add_child(gap)


## A row with a label that takes the free width; returns the row.
func _labeled_row(menu: Node, list: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	list.add_child(row)
	var label: Label = menu._label(row, text, Vector2.ZERO, 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.clip_text = true
	return row


## Label and value above a full-width slider. `on_change(value)` on every
## change, `on_commit()` when the player lets go or leaves it.
func _make_slider(menu: Node, list: Control, text: String, min_value: float, max_value: float,
		step: float, value: float, format: String, on_change: Callable, on_commit := Callable()) -> Range:
	var row := _labeled_row(menu, list, text)
	var readout: Label = menu._label(row, format % value, Vector2.ZERO, 15, _color(menu, "MINT"))
	var slider := _slider(menu)
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(PAGE_SIZE.x - 18, 26)
	slider.value_changed.connect(func(new_value: float) -> void:
		readout.text = format % new_value
		on_change.call(new_value))
	if on_commit.is_valid():
		slider.drag_ended.connect(func(_changed: bool) -> void: on_commit.call())
		# Keyboard/gamepad changes don't end a drag; commit when focus leaves too.
		slider.focus_exited.connect(func() -> void: on_commit.call())
	list.add_child(slider)
	return slider


## An On/Off button; `on_change(on)` after each press.
func _make_toggle(menu: Node, list: Control, text: String, value: bool, on_change: Callable) -> Button:
	var row := _labeled_row(menu, list, text)
	var toggle: Button = menu.art_button(row, "On" if value else "Off", Rect2(), func() -> void: pass)
	toggle.custom_minimum_size = Vector2(90, 32)
	toggle.add_theme_font_size_override("font_size", 15)
	toggle.set_meta("on", value)
	toggle.pressed.connect(func() -> void:
		var on := not bool(toggle.get_meta("on"))
		toggle.set_meta("on", on)
		toggle.text = "On" if on else "Off"
		on_change.call(on))
	return toggle


## A drop-down like the game's video settings (main_menu.gd _choice()).
## `options`: [{value, label}]; `on_change(value)` when one is picked.
func _make_choice(menu: Node, list: Control, text: String, options: Array, value: Variant, on_change: Callable) -> OptionButton:
	var row := _labeled_row(menu, list, text)
	var choice := OptionButton.new()
	for option in options:
		choice.add_item(str(option.label))
	if menu.has_method("style_option"):
		menu.style_option(choice)
	choice.add_theme_font_size_override("font_size", 16)
	choice.custom_minimum_size = Vector2(220, 30)
	row.add_child(choice)
	var values: Array = options.map(func(o: Dictionary) -> Variant: return o.value)
	choice.select(maxi(0, values.find(value)))
	choice.item_selected.connect(func(index: int) -> void: on_change.call(values[index]))
	return choice


## A button; `on_press()` may return a short text shown next to it.
func _make_button(menu: Node, list: Control, text: String, on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	list.add_child(row)
	var button: Button = menu.art_button(row, text, Rect2(), func() -> void: pass)
	button.custom_minimum_size = Vector2(220, 34)
	button.add_theme_font_size_override("font_size", 15)
	var status: Label = menu._label(row, "", Vector2.ZERO, 13, _color(menu, "MINT"))
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(func() -> void:
		var result: Variant = on_press.call()
		status.text = str(result) if result != null else "")
	return button


## A slider like the game's volume sliders (main_menu.gd _slider(); see docs/internals/mods-page.md).
func _slider(menu: Node) -> Range:
	var slider_script: Variant = _constant(menu, "CONTROLLER_SLIDER", null)
	var slider: Range = slider_script.new() if slider_script is Script else HSlider.new()
	if "gamepad_step" in slider:
		slider.gamepad_step = 1.0
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color("22454a")
	rail.set_corner_radius_all(3)
	rail.content_margin_top = 3
	rail.content_margin_bottom = 3
	var fill := rail.duplicate() as StyleBoxFlat
	fill.bg_color = _color(menu, "MINT")
	slider.add_theme_stylebox_override("slider", rail)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	return slider


func _color(menu: Node, name: String) -> Color:
	var fallback := {"MINT": Color("8ee9be"), "MUTED": Color("9db9bc")}
	return _constant(menu, name, fallback.get(name, Color.WHITE))


## A constant of the menu script or a script it extends (menu_base.gd).
func _constant(menu: Node, name: String, fallback: Variant) -> Variant:
	var script: Script = menu.get_script()
	while script != null:
		var constants := script.get_script_constant_map()
		if constants.has(name):
			return constants[name]
		script = script.get_base_script()
	return fallback


## What a mod's settings section gets (loader.add_settings_section): makes
## controls in the game's look under the mod's settings. Every method returns
## the control it made, for further changes.
class SectionUI:
	## The VBoxContainer the controls go into; add your own nodes here too.
	var container: VBoxContainer
	var mod_id: String
	var _page: Node
	var _menu: Node

	func _init(page: Node, menu: Node, list: VBoxContainer, id: String) -> void:
		_page = page
		_menu = menu
		container = list
		mod_id = id

	## A title in the game's display font.
	func heading(text: String) -> Label:
		return _menu._label(container, text, Vector2.ZERO, 21)

	## A paragraph; `muted` draws it in the dimmer colour.
	func text(content: String, muted := false) -> Label:
		var color: Color = _page._color(_menu, "MUTED") if muted else _page._color(_menu, "INK")
		var label: Label = _menu._label(container, content, Vector2.ZERO, 15, color)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = container.custom_minimum_size.x
		return label

	## An On/Off button; `on_change(on: bool)` after each press.
	func toggle(label: String, value: bool, on_change: Callable) -> Button:
		return _page._make_toggle(_menu, container, label, value, on_change)

	## A slider; `on_change(value: float)` on every change while it moves.
	func slider(label: String, min_value: float, max_value: float, step: float, value: float,
			on_change: Callable, format := "%.2f") -> Range:
		return _page._make_slider(_menu, container, label, min_value, max_value, step, value, format, on_change)

	## A drop-down. `options`: values, or {"value": v, "label": text};
	## `on_change(value)` with the picked option's value.
	func choice(label: String, options: Array, value: Variant, on_change: Callable) -> OptionButton:
		var read: Array = _page.loader._read_options(mod_id, label, options)
		return _page._make_choice(_menu, container, label, read, value, on_change)

	## A button; `on_press()` may return a short text shown next to it.
	func button(label: String, on_press: Callable) -> Button:
		return _page._make_button(_menu, container, label, on_press)

	## An empty row (HBoxContainer) for your own controls.
	func row() -> HBoxContainer:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 10)
		container.add_child(box)
		return box

	## Build the page again (all sections run again), after this call returns.
	func refresh() -> void:
		_page._render.call_deferred(_menu)
