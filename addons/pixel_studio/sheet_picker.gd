@tool
extends Control
signal selection_changed
signal view_changed
var source: Image
var texture: ImageTexture
var cell := Vector2i.ONE
var counts := Vector2i.ONE
var separation := Vector2i.ZERO
var offset := Vector2i.ZERO
var selected: Array[int] = []
var display_order: int = 0
var show_grid: bool = false
var scale_factor: float = 1
var origin := Vector2.ZERO
var panning: bool = false
var dragging: bool = false
var drag_add: bool = true
var visited: Dictionary = {}
var hover: int = -1

func _ready() -> void:
	custom_minimum_size = Vector2(240, 180)
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	texture_filter = TEXTURE_FILTER_NEAREST
	clip_contents = true
	mouse_default_cursor_shape = CURSOR_CROSS
	tooltip_text = "Click or drag to select frames. Wheel to zoom; middle mouse to move the preview."
	resized.connect(fit)
	mouse_exited.connect(func(): hover = -1; queue_redraw())

func set_source(image: Image) -> void:
	source = image
	var preview: Image = image.duplicate()
	var factor: float = minf(1, 4096.0 / maxi(image.get_width(), image.get_height()))
	if factor < 1:
		preview.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_NEAREST)
	texture = ImageTexture.create_from_image(preview)
	selected.clear()
	call_deferred("fit")

func configure(value: Vector2i, grid: Vector2i, gap: Vector2i, start: Vector2i, enabled: bool) -> void:
	var changed: bool = cell != value or counts != grid or separation != gap or offset != start or show_grid != enabled
	cell = value
	counts = grid
	separation = gap
	offset = start
	show_grid = enabled
	if changed:
		selected.clear()
		dragging = false
		selection_changed.emit()
	queue_redraw()

func region(index: int) -> Rect2i:
	return Rect2i(offset + Vector2i(index % counts.x, index / counts.x) * (cell + separation), cell)

func hit(position: Vector2) -> int:
	if not show_grid or source == null:
		return -1
	var point := Vector2i(((position - origin) / scale_factor).floor()) - offset
	if point.x < 0 or point.y < 0:
		return -1
	var grid := Vector2i(point.x / (cell.x + separation.x), point.y / (cell.y + separation.y))
	if grid.x >= counts.x or grid.y >= counts.y:
		return -1
	var index: int = grid.y * counts.x + grid.x
	return index if region(index).has_point(point + offset) else -1

func fit() -> void:
	if source == null:
		return
	scale_factor = maxf(0.001, minf((size.x - 24) / source.get_width(), (size.y - 24) / source.get_height()))
	origin = (size - Vector2(source.get_size()) * scale_factor) / 2
	queue_redraw()
	view_changed.emit()

func zoom(factor: float, anchor: Vector2 = Vector2(-1, -1)) -> void:
	if source == null:
		return
	if anchor.x < 0:
		anchor = size / 2
	var point := (anchor - origin) / scale_factor
	scale_factor = clampf(scale_factor * factor, 0.001, 64)
	origin = anchor - point * scale_factor
	queue_redraw()
	view_changed.emit()

func select_all() -> void:
	if counts.x * counts.y > 512:
		return
	selected.clear()
	for index in counts.x * counts.y:
		selected.append(index)
	selection_changed.emit()
	queue_redraw()

func select_none() -> void:
	selected.clear()
	selection_changed.emit()
	queue_redraw()

func selected_regions(order: int = 0) -> Array[Rect2i]:
	var indices: Array[int] = selected.duplicate()
	if order == 1:
		indices.sort()
	elif order == 2:
		indices.sort_custom(func(a, b): return (a % counts.x) * counts.y + int(a / counts.x) < (b % counts.x) * counts.y + int(b / counts.x))
	var result: Array[Rect2i] = []
	for index in indices:
		result.append(region(index))
	return result

func choose(index: int) -> void:
	if index < 0 or visited.has(index):
		return
	visited[index] = true
	if drag_add and not index in selected and selected.size() < 512:
		selected.append(index)
	elif not drag_add:
		selected.erase(index)
	selection_changed.emit()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT: dragging = false
		if event.button_index == MOUSE_BUTTON_MIDDLE: panning = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		dragging = false
		panning = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				zoom(1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8, event.position)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if dragging:
				visited.clear()
				var index := hit(event.position)
				drag_add = not index in selected
				choose(index)
			accept_event()
	elif event is InputEventMouseMotion:
		if panning:
			origin += event.relative
		hover = hit(event.position)
		if dragging:
			choose(hover)
		queue_redraw()

func _draw() -> void:
	var background := get_theme_color("dark_color_2", "Editor") if has_theme_color("dark_color_2", "Editor") else Color(0.08, 0.09, 0.1)
	draw_rect(Rect2(Vector2.ZERO, size), background)
	if texture == null:
		return
	draw_texture_rect(texture, Rect2(origin, Vector2(source.get_size()) * scale_factor), false)
	if not show_grid:
		return
	var accent := get_theme_color("accent_color", "Editor") if has_theme_color("accent_color", "Editor") else Color(0.25, 0.65, 1)
	if cell.x * scale_factor >= 6 and cell.y * scale_factor >= 6:
		var line := get_theme_color("font_color", "Label")
		line.a = 0.35
		for column in counts.x:
			var x: float = origin.x + (offset.x + column * (cell.x + separation.x)) * scale_factor
			for edge in [x, x + cell.x * scale_factor]:
				draw_line(Vector2(edge, origin.y + offset.y * scale_factor), Vector2(edge, origin.y + region((counts.y - 1) * counts.x).end.y * scale_factor), line)
		for row in counts.y:
			var y: float = origin.y + (offset.y + row * (cell.y + separation.y)) * scale_factor
			for edge in [y, y + cell.y * scale_factor]:
				draw_line(Vector2(origin.x + offset.x * scale_factor, edge), Vector2(origin.x + region(counts.x - 1).end.x * scale_factor, edge), line)
	var font := get_theme_font("font", "Label")
	var font_size := get_theme_font_size("font_size", "Label")
	var ordered: Array[Rect2i] = selected_regions(display_order)
	for index in selected:
		var area := Rect2(origin + Vector2(region(index).position) * scale_factor, Vector2(cell) * scale_factor)
		draw_rect(area, Color(accent, 0.22))
		draw_rect(area, accent, false, 2)
		if area.size.x >= 36 and area.size.y >= font_size + 8:
			var text := str(ordered.find(region(index)) + 1)
			var badge := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 8, font_size + 4)
			draw_rect(Rect2(area.position, badge), accent)
			draw_string(font, area.position + Vector2(4, font.get_ascent(font_size) + 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.BLACK if accent.get_luminance() > 0.5 else Color.WHITE)
	if hover >= 0:
		draw_rect(Rect2(origin + Vector2(region(hover).position) * scale_factor, Vector2(cell) * scale_factor), Color.WHITE, false)
