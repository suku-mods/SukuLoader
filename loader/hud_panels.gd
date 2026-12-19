extends Node
## The race HUD's panels grow to fit what is inside them, so a mod can put
## its own labels or controls into a panel (RankPanel, SpeedPanel...) and the
## panel still looks right.
##
## Game hooks (res://ui/hud.gd, see docs/internals/hud-panels.md):
## - A HUD panel is a Control (fixed size) with three drawn children: a
##   rounded-rectangle Polygon2D background ("PanelMist" with a shader that
##   takes its size as "panel_size", or "PanelFill"), its outline (Line2D
##   "SoftBorder") and a short accent line on the top edge
##   ("QuietHighlight"). Nothing in the game resizes them after they are
##   built.
## - RankPanel also has the map emblem ("SceneEmblem") and its pulse bars
##   ("ScenePulse") in its top-right corner.
##
## Every frame, for each panel: the box around its visible content (a
## label's own text, not its rectangle) plus a margin, at least the panel's
## first size. The background, outline and size follow; the corner pieces
## keep their distance to the right edge. Panels on the right half of the
## screen grow to the left.

const HUD_SCRIPT := "res://ui/hud.gd"
const BACKGROUNDS: PackedStringArray = ["PanelMist", "PanelFill"]
const DRAWN: PackedStringArray = ["PanelMist", "PanelFill", "SoftBorder", "QuietHighlight"]
## Pinned to the top-right corner: move with the right edge.
const CORNER: PackedStringArray = ["SceneEmblem", "ScenePulse"]
const MARGIN := Vector2(14, 10)
const CORNER_GAP := 18.0  # between the content and the corner emblem
const RADIUS := 12.0

var loader: Node
## panel instance id -> {panel, size (the game's), corner: {node: position}, fitted}
var _panels := {}


func _ready() -> void:
	loader.watch_nodes("sukuloader", HUD_SCRIPT, _on_hud)


func _on_hud(hud: Node) -> void:
	for panel in hud.find_children("*", "Control", true, false):
		if _is_panel(panel) and not _panels.has(panel.get_instance_id()):
			var corner := {}
			for name in CORNER:
				var piece := panel.get_node_or_null(name) as Control
				if piece != null:
					corner[piece] = piece.position
			# Children already outside the panel as the game built it (the item
			# glow) are decoration: never measured. The game's own spacing,
			# where tighter than MARGIN, is the margin: a panel as the game
			# laid it out never grows.
			var outside := {}
			var bounds := Rect2(Vector2.ZERO, panel.size)
			for child in panel.get_children():
				if child is Control and not child.name in DRAWN and not corner.has(child):
					if not bounds.encloses(_rect_of(child).grow(-0.5)):
						outside[child] = true
			var content := _content(panel, corner, outside)
			var margin := MARGIN
			if content.size != Vector2.ZERO:
				margin = MARGIN.min((panel.size - content.end).max(Vector2.ZERO))
			_panels[panel.get_instance_id()] = {"panel": panel, "size": panel.size,
				"corner": corner, "outside": outside, "margin": margin,
				"fitted": panel.size, "shift": 0.0}


func _is_panel(node: Node) -> bool:
	for name in BACKGROUNDS:
		if node.get_node_or_null(name) is Polygon2D:
			return node.get_node_or_null("SoftBorder") is Line2D
	return false


func _process(_delta: float) -> void:
	for id in _panels.keys():
		var entry: Dictionary = _panels[id]
		var panel: Control = entry.panel
		if not is_instance_valid(panel):
			_panels.erase(id)
			continue
		if panel.is_visible_in_tree():
			_fit(entry)


func _fit(entry: Dictionary) -> void:
	var panel: Control = entry.panel
	var base: Vector2 = entry.size
	var grow_left := panel.position.x + base.x * 0.5 > panel.get_parent_area_size().x * 0.5
	var content := _content(panel, entry.corner, entry.outside)
	content.position.x -= float(entry.shift)  # measured as the game placed it
	var wanted := base
	if content.size != Vector2.ZERO:
		var corner_room := 0.0
		for piece in entry.corner:
			corner_room = maxf(corner_room, base.x - float(entry.corner[piece].x) + CORNER_GAP)
		wanted.x = maxf(base.x, content.end.x + maxf(entry.margin.x, corner_room))
		wanted.y = maxf(base.y, content.end.y + entry.margin.y)
	wanted = wanted.round()
	if wanted == entry.fitted:
		return
	var extra: float = wanted.x - base.x
	if grow_left:
		# Keep the right edge: move the panel left, its content right.
		var shift: float = extra - float(entry.shift)
		panel.position.x -= shift
		for child in panel.get_children():
			if child is Control and not child.name in DRAWN:
				child.position.x += shift
		entry.shift = extra
	entry.fitted = wanted
	panel.size = wanted
	for piece in entry.corner:
		if is_instance_valid(piece):
			piece.position.x = float(entry.corner[piece].x) + extra
	_redraw(panel, wanted)


## The box around the visible content (not the drawn background, not the
## corner pieces, not the decoration in `outside`), in the panel's
## coordinates.
func _content(panel: Control, corner: Dictionary, outside: Dictionary = {}) -> Rect2:
	var box := Rect2()
	var first := true
	for child in panel.get_children():
		if not child is Control or child.name in DRAWN or corner.has(child) or outside.has(child) or not child.visible:
			continue
		var rect := _rect_of(child)
		if rect.size == Vector2.ZERO:
			continue
		box = rect if first else box.merge(rect)
		first = false
	return box


func _rect_of(control: Control) -> Rect2:
	var size := control.size
	var position := control.position
	if control is Label and control.text != "":
		var text := control.get_minimum_size()
		match control.horizontal_alignment:
			HORIZONTAL_ALIGNMENT_RIGHT:
				position.x += size.x - text.x
			HORIZONTAL_ALIGNMENT_CENTER:
				position.x += (size.x - text.x) * 0.5
		size = Vector2(text.x, maxf(size.y, text.y))
	elif control is Label:
		return Rect2()
	return Rect2(position, size * control.scale)


func _redraw(panel: Control, size: Vector2) -> void:
	var outline := _rounded_rect(size)
	for name in BACKGROUNDS:
		var background := panel.get_node_or_null(name) as Polygon2D
		if background != null:
			background.polygon = outline
			if background.material is ShaderMaterial:
				background.material.set_shader_parameter("panel_size", size)
	var border := panel.get_node_or_null("SoftBorder") as Line2D
	if border != null:
		border.points = outline


## A rectangle with round corners (radius RADIUS), as a closed outline.
static func _rounded_rect(size: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var centers := [Vector2(RADIUS, RADIUS), Vector2(size.x - RADIUS, RADIUS),
		size - Vector2(RADIUS, RADIUS), Vector2(RADIUS, size.y - RADIUS)]
	for corner in 4:
		for step in 9:
			var angle := PI + corner * PI * 0.5 + step * PI / 16.0
			points.append(centers[corner] + Vector2(cos(angle), sin(angle)) * RADIUS)
	return points
