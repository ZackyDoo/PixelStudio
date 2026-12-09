@tool
extends Control

signal picked(color: Color)
signal hovered(point: Vector2i)
signal view_changed
const Document = preload("res://addons/pixel_studio/document.gd")
const Checker = preload("res://addons/pixel_studio/checker.gd")
const Selection = preload("res://addons/pixel_studio/selection.gd")
var selection := Selection.new()
var selecting: bool = false
var selection_first := Vector2i.ZERO
var selection_last := Vector2i.ZERO
var selection_path := PackedVector2Array()
var selection_drag_start := Vector2i.ZERO
var selection_preview: ImageTexture
var document: Document
var tool: String = "Pencil"
var ink := Color.WHITE
var secondary := Color.BLACK
var right_click_eraser: bool = false
var pixel_perfect: bool = false
var perfect_active: bool = false
var perfect_points: Array[Vector2i] = []
var perfect_backups: Array[Dictionary] = []
var show_grid: bool = false
var onion: bool = false:
	set(value):
		onion = value
		if is_node_ready() and document != null:
			refresh_onion()
		queue_redraw()
var mirror: bool = false
var zoom: float = 1.0:
	set(value):
		zoom = clampf(value, 1.0, 32.0)
var base_scale: float = 0.0
var zoom_offset := Vector2.ZERO
var drawing: bool = false
var stroke_button: MouseButton = MOUSE_BUTTON_NONE
var last := Vector2i(-1, -1)
var stroke_color := Color.WHITE
var texture: ImageTexture
var ghost: ImageTexture
var next_ghost: ImageTexture
var onion_cache: Dictionary = {}
const PREVIOUS_TINT = Color("f08080")
const NEXT_TINT = Color("70baff")
const ONION_OPACITY: float = 0.35
var cached_size := Vector2i.ZERO
var checker: Texture2D
var brush_size: int = 1:
	set(value):
		brush_size = clampi(value, 1, 32)
		cached_brush.clear()
		queue_redraw()
var round_brush: bool = false:
	set(value):
		round_brush = value
		cached_brush.clear()
		queue_redraw()
var cached_brush: Array[Vector2i] = []

func brush_offsets() -> Array[Vector2i]:
	if cached_brush.is_empty():
		var start := -floori(float(brush_size - 1) / 2.0)
		var center := float(brush_size - 1) / 2.0
		var radius := center + 0.25
		for y in brush_size:
			for x in brush_size:
				if not round_brush or Vector2(x - center, y - center).length_squared() <= radius * radius:
					cached_brush.append(Vector2i(x + start, y + start))
	return cached_brush

func _ready() -> void:
	if document != null:
		document.pixels_changed.connect(invalidate_onion)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	custom_minimum_size = Vector2(300, 180)
	clip_contents = true
	resized.connect(func(): queue_redraw(); view_changed.emit())
	# Alt-Tab and native dialogs can take focus without delivering a release
	# back to this canvas. Keep the completed paint, cancel move previews.
	get_window().focus_exited.connect(finish_stroke)
	mouse_default_cursor_shape = Control.CURSOR_CROSS

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		checker = null
		queue_redraw()

func refresh(refresh_ghosts: bool = true) -> void:
	if document == null:
		return
	var img: Image = document.frames[document.current]
	if selection.valid() and selection.image_ref != img:
		clear_selection()
	if texture == null or cached_size != img.get_size():
		texture = ImageTexture.create_from_image(img)
		cached_size = img.get_size()
	else:
		texture.update(img)
	if refresh_ghosts:
		invalidate_onion()
		refresh_onion()
	queue_redraw()

func use_frame_texture(value: ImageTexture) -> void:
	var image: Image = document.frames[document.current]
	if selection.valid() and selection.image_ref != image:
		clear_selection()
	texture = value
	cached_size = image.get_size()
	refresh_onion()
	queue_redraw()

func refresh_onion() -> void:
	ghost = null
	next_ghost = null
	if not onion:
		return
	var retained: Dictionary = {}
	if document.current > 0:
		var image: Image = document.frames[document.current - 1]
		ghost = cached_ghost(image, true)
		retained[image.get_instance_id()] = onion_cache[image.get_instance_id()]
	if document.current + 1 < document.frames.size():
		var image: Image = document.frames[document.current + 1]
		next_ghost = cached_ghost(image, false)
		retained[image.get_instance_id()] = onion_cache[image.get_instance_id()]
	onion_cache = retained

func invalidate_onion(index: int = -1) -> void:
	if index < 0:
		onion_cache.clear()
	elif index < document.frames.size():
		onion_cache.erase(document.frames[index].get_instance_id())

func cached_ghost(image: Image, previous: bool) -> ImageTexture:
	var key := image.get_instance_id()
	if not onion_cache.has(key):
		onion_cache[key] = {}
	var entry: Dictionary = onion_cache[key]
	if not entry.has(previous):
		entry[previous] = ImageTexture.create_from_image(onion_image(image, PREVIOUS_TINT if previous else NEXT_TINT))
	return entry[previous]

static func onion_image(source: Image, tint: Color) -> Image:
	# Transparent sprites become silhouettes. Opaque images retain brightness
	# contrast, so drawn shapes remain distinct from their opaque background.
	var result := Image.create(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8)
	var opaque := source.detect_alpha() == Image.ALPHA_NONE
	for y in source.get_height():
		for x in source.get_width():
			var pixel := source.get_pixel(x, y)
			var brightness := 0.35 + 0.65 * (pixel.r * 0.2126 + pixel.g * 0.7152 + pixel.b * 0.0722) if opaque else 1.0
			result.set_pixel(x, y, Color(tint.r * brightness, tint.g * brightness, tint.b * brightness, pixel.a))
	return result

func finish_stroke() -> void:
	cancel_selection_gesture()
	if drawing:
		drawing = false
		document.end_change()
	stroke_button = MOUSE_BUTTON_NONE
	perfect_active = false
	perfect_points.clear()
	perfect_backups.clear()

func pixel_scale() -> float:
	var base := base_scale if base_scale > 0 else fitted_scale()
	var view_scale := base * zoom
	return roundf(view_scale) if view_scale >= 1.0 else maxf(1.0 / 32.0, view_scale)

func usable_rect() -> Rect2:
	var margin := Vector2(maxf(32, ruler_width() + 4), maxf(32, ruler_height() + 4))
	return Rect2(margin, size - margin * 2)

func fitted_scale() -> float:
	var margin := Vector2(maxf(32, ruler_width() + 4), maxf(32, ruler_height() + 4))
	var fitted := maxf(1.0 / 32.0, minf((size.x - margin.x * 2) / document.width, (size.y - margin.y * 2) / document.height))
	return floorf(fitted) if fitted >= 1.0 else fitted

func fit_view() -> void:
	base_scale = fitted_scale()
	zoom = 1.0
	zoom_offset = Vector2.ZERO
	queue_redraw()
	view_changed.emit()

func change_zoom(factor: float, cursor_position: Vector2 = Vector2(-1, -1)) -> void:
	if drawing or selecting or selection.moving:
		return
	if base_scale <= 0:
		base_scale = fitted_scale()
	var old_rect := canvas_rect()
	var anchor := cursor_position if cursor_position.x >= 0 and cursor_position.y >= 0 else size / 2.0
	anchor = anchor.clamp(old_rect.position, old_rect.end - Vector2(0.001, 0.001))
	var artwork_point := (anchor - old_rect.position) / pixel_scale()
	zoom *= factor
	if is_equal_approx(zoom, 1.0):
		zoom_offset = Vector2.ZERO
	else:
		var extent := Vector2(document.width, document.height) * pixel_scale()
		zoom_offset = anchor - artwork_point * pixel_scale() - (size - extent) / 2.0
	queue_redraw()
	view_changed.emit()

func canvas_rect() -> Rect2:
	var extent := Vector2(document.width, document.height) * pixel_scale()
	var origin := (size - extent) / 2.0 + zoom_offset
	# Cursor zoom may reposition the view, but can never push the art away
	# from the workspace. Smaller axes remain fully visible; larger axes
	# always cover the usable view. There is still no drag-panning input.
	var margin := Vector2(maxf(32, ruler_width() + 4), maxf(32, ruler_height() + 4))
	var available := usable_rect()
	for axis in 2:
		var first: float = available.position[axis]
		var last: float = available.end[axis] - extent[axis]
		origin[axis] = clampf(origin[axis], minf(first, last), maxf(first, last))
	return Rect2(origin.floor(), extent)

func to_pixel(position: Vector2) -> Vector2i:
	return Vector2i(((position - canvas_rect().position) / pixel_scale()).floor())

func inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < document.width and p.y < document.height

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Checker.background(self))
	if document == null:
		return
	# Establish the first fit after container layout, then preserve it across resizes.
	if base_scale <= 0:
		base_scale = fitted_scale()
		view_changed.emit()
	var rect := canvas_rect()
	var unit := pixel_scale()
	if checker == null:
		checker = Checker.texture_for(self)
	if show_grid:
		# Two unrelated repeating patterns create a woven/moire effect. Use a
		# quiet transparency backing while the pixel grid supplies the structure.
		draw_rect(rect, Checker.background(self).lightened(0.06))
	else:
		Checker.draw_background(self, checker, rect)
	if selection_preview != null:
		draw_texture_rect(selection_preview, rect, false)
	elif texture != null:
		draw_texture_rect(texture, rect, false)
	# Overlay the guides so they remain visible even over an opaque current frame.
	if onion:
		if ghost != null:
			draw_texture_rect(ghost, rect, false, Color(1, 1, 1, ONION_OPACITY))
		if next_ghost != null:
			draw_texture_rect(next_ghost, rect, false, Color(1, 1, 1, ONION_OPACITY))
	if show_grid and unit >= 6:
		for x in document.width + 1:
			draw_grid_line(rect.position + Vector2(x * unit, 0), rect.position + Vector2(x * unit, rect.size.y))
		for y in document.height + 1:
			draw_grid_line(rect.position + Vector2(0, y * unit), rect.position + Vector2(rect.size.x, y * unit))
	var edge := get_theme_color("font_color", "Label")
	edge.a = 0.3
	draw_rect(rect.grow(1), edge, false)
	var p := to_pixel(get_local_mouse_position())
	if inside(p):
		if tool in ["Pencil", "Eraser"]:
			draw_brush_cursor(p, rect, unit)
			if mirror:
				draw_brush_cursor(p, rect, unit, true)
		else:
			draw_rect(Rect2(rect.position + Vector2(p) * unit, Vector2.ONE * unit), Color(1, 1, 1, 0.7), false)
	draw_selection(rect, unit)
	draw_rulers(rect, unit)

func draw_selection(rect: Rect2, unit: float) -> void:
	var points := PackedVector2Array()
	if selecting and tool == "Lasso":
		points = selection_path.duplicate()
	elif selecting or selection.valid():
		if not selecting and not selection.polygon.is_empty():
			points = selection.polygon.duplicate()
			for index in points.size():
				points[index] += Vector2(selection.offset)
		else:
			var area: Rect2i = selection.bounds
			if selecting:
				var first := selection_first.min(selection_last)
				area = Rect2i(first, selection_first.max(selection_last) - first + Vector2i.ONE)
			else:
				area.position += selection.offset
			points = PackedVector2Array([Vector2(area.position), Vector2(area.end.x, area.position.y), Vector2(area.end), Vector2(area.position.x, area.end.y)])
		points.append(points[0])
	if points.size() >= 2:
		for index in points.size():
			points[index] = rect.position + points[index] * unit
		draw_polyline(points, Color.BLACK, 3)
		draw_polyline(points, Color.WHITE, 1)

func draw_grid_line(start: Vector2, end: Vector2) -> void:
	var shade := 0.55 if Checker.background(self).get_luminance() < 0.4 else 0.35
	var extent := (end - start).abs()
	# Integer-aligned rectangles make exactly one screen-pixel stroke, with
	# identical intersections and no outlines or heavier periodic guide bands.
	var line_size := Vector2(1, extent.y) if extent.x < 0.5 else Vector2(extent.x, 1)
	draw_rect(Rect2(start.floor(), line_size), Color(shade, shade, shade))

func draw_brush_cursor(p: Vector2i, rect: Rect2, unit: float, reflected: bool = false) -> void:
	var footprint: Dictionary = {}
	for delta in brush_offsets():
		var q := p + delta
		if reflected:
			q.x = document.width - 1 - q.x
		if inside(q):
			footprint[q] = true
	for q in footprint:
		var origin: Vector2 = rect.position + Vector2(q) * unit
		for edge in [[Vector2i.UP, Vector2.ZERO, Vector2(unit, 0)], [Vector2i.DOWN, Vector2(0, unit), Vector2(unit, unit)], [Vector2i.LEFT, Vector2.ZERO, Vector2(0, unit)], [Vector2i.RIGHT, Vector2(unit, 0), Vector2(unit, unit)]]:
			if not footprint.has(q + edge[0]):
				draw_line(origin + edge[1], origin + edge[2], Color.BLACK, 3)
				draw_line(origin + edge[1], origin + edge[2], Color.WHITE, 1)

func ruler_step(unit: float, spacing: float) -> int:
	var step: int = 1
	while step * unit < spacing:
		step *= 2
	return step

func ruler_height() -> float:
	return maxf(20, get_theme_default_font().get_height(maxi(12, get_theme_default_font_size())) + 4)

func ruler_width() -> float:
	return ruler_height() + 5

func draw_rulers(rect: Rect2, unit: float) -> void:
	var background := Checker.background(self).lightened(0.04)
	var foreground := get_theme_color("font_color", "Label")
	foreground.a = 0.85
	var font := get_theme_default_font()
	var font_size := maxi(12, get_theme_default_font_size())
	var top := ruler_height()
	var left := ruler_width()
	var baseline := font.get_ascent(font_size) + 2
	draw_rect(Rect2(0, 0, size.x, top), background)
	draw_rect(Rect2(0, 0, left, size.y), background)
	var label_width: float = font.get_string_size(str(maxi(document.width, document.height)), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var step := ruler_step(unit, maxf(48, label_width + 16))
	for x in range(0, document.width + 1, step):
		var px := rect.position.x + x * unit
		if px > left + 1 and px < size.x - label_width - 3:
			draw_line(Vector2(px, top - 4), Vector2(px, top), foreground)
			draw_string(font, Vector2(px + 3, baseline), str(x), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, foreground)
	for y in range(0, document.height + 1, step):
		var py := rect.position.y + y * unit
		if py > top + label_width + 3 and py < size.y:
			draw_line(Vector2(left - 5, py), Vector2(left, py), foreground)
			draw_set_transform(Vector2(baseline, py - 3), -PI / 2)
			draw_string(font, Vector2.ZERO, str(y), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, foreground)
			draw_set_transform(Vector2.ZERO)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and tool in ["Select", "Lasso"] and not (event.ctrl_pressed or event.meta_pressed or event.alt_pressed):
		var direction := Vector2i.ZERO
		match event.keycode:
			KEY_LEFT: direction = Vector2i.LEFT
			KEY_RIGHT: direction = Vector2i.RIGHT
			KEY_UP: direction = Vector2i.UP
			KEY_DOWN: direction = Vector2i.DOWN
			KEY_ESCAPE: clear_selection()
		if direction != Vector2i.ZERO:
			nudge_selection(direction * (10 if event.shift_pressed else 1))
		if direction != Vector2i.ZERO or event.keycode == KEY_ESCAPE:
			accept_event()
			return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				change_zoom(1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8, event.position)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			# Navigation is centered and zoom-only; middle drag never moves art.
			accept_event()
			return
	if tool in ["Select", "Lasso"]:
		selection_input(event)
		return
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
			return
		if not event.pressed:
			release_pointer(event.button_index, event.position)
			accept_event()
			return
		if drawing:
			# The button that began a stroke owns it until release. A second
			# mouse button must not replace its ink or split its undo record.
			accept_event()
			return
		var p := to_pixel(event.position)
		if not inside(p) or event.position.x < ruler_width() or event.position.y < ruler_height():
			return
		grab_focus()
		var erase_with_right: bool = event.button_index == MOUSE_BUTTON_RIGHT and right_click_eraser
		if (tool == "Picker" and not erase_with_right) or event.alt_pressed:
			picked.emit(document.frames[document.current].get_pixelv(p))
			accept_event()
			return
		stroke_color = secondary if event.button_index == MOUSE_BUTTON_RIGHT else ink
		if tool == "Eraser" or erase_with_right:
			stroke_color = Color.TRANSPARENT
		document.begin_change(true)
		if tool == "Fill" and not erase_with_right:
			document.flood(p, stroke_color)
			document.end_change()
			refresh()
		else:
			drawing = true
			stroke_button = event.button_index
			perfect_active = pixel_perfect and brush_size == 1 and tool == "Pencil" and not erase_with_right
			perfect_points.clear()
			perfect_backups.clear()
			last = p
			stroke_point(p)
			refresh(false)
		accept_event()
	elif event is InputEventMouseMotion:
		var p := to_pixel(event.position)
		hovered.emit(p)
		if drawing:
			# Clip outside motion to a small boundary to keep line traversal bounded.
			p = p.clamp(Vector2i(-brush_size, -brush_size), Vector2i(document.width + brush_size, document.height + brush_size))
			line(last, p)
			last = p
		queue_redraw()

func _input(event: InputEvent) -> void:
	# Releases can occur outside the canvas, or while a different editor tab is visible.
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			var local_position: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			release_pointer(event.button_index, local_position)

func release_pointer(button: MouseButton, position: Vector2) -> void:
	# Input can coalesce a final motion with release. Use the release's actual
	# position, then make the global and GUI release paths idempotent.
	if (selecting or selection.moving) and button == MOUSE_BUTTON_LEFT:
		update_selection_gesture(position)
		finish_selection_gesture()
	elif drawing and button == stroke_button:
		var point := to_pixel(position).clamp(Vector2i(-brush_size, -brush_size), Vector2i(document.width + brush_size, document.height + brush_size))
		line(last, point)
		last = point
		finish_stroke()

func selection_position(position: Vector2) -> Vector2:
	return ((position - canvas_rect().position) / pixel_scale()).clamp(Vector2.ZERO, Vector2(document.width, document.height))

func selection_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				clear_selection()
			accept_event()
			return
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		if not event.pressed:
			release_pointer(event.button_index, event.position)
			accept_event()
			return
		if selecting or selection.moving:
			accept_event()
			return
		var point := to_pixel(event.position)
		if not inside(point) or event.position.x < ruler_width() or event.position.y < ruler_height():
			return
		grab_focus()
		if selection.contains(point):
			selection_drag_start = point
			selection.begin_move()
			mouse_default_cursor_shape = Control.CURSOR_MOVE
			update_selection_preview()
		else:
			clear_selection()
			selecting = true
			selection_first = point
			selection_last = point
			selection_path = PackedVector2Array([selection_position(event.position)])
		accept_event()
	elif event is InputEventMouseMotion:
		var point := to_pixel(event.position)
		mouse_default_cursor_shape = Control.CURSOR_MOVE if selection.moving or selection.contains(point) else Control.CURSOR_CROSS
		hovered.emit(point)
		update_selection_gesture(event.position)
	queue_redraw()

func update_selection_gesture(position: Vector2) -> void:
	var point := to_pixel(position)
	if selection.moving:
		var previous: Vector2i = selection.offset
		selection.set_offset(point - selection_drag_start)
		if previous != selection.offset:
			update_selection_preview()
	elif selecting:
		selection_last = point.clamp(Vector2i.ZERO, Vector2i(document.width - 1, document.height - 1))
		var sample := selection_position(position)
		if selection_path[-1].distance_to(sample) >= 0.25:
			if selection_path.size() >= 8192:
				var reduced := PackedVector2Array()
				for index in range(0, selection_path.size(), 2):
					reduced.append(selection_path[index])
				selection_path = reduced
			selection_path.append(sample)

func update_selection_preview() -> void:
	var image := selection.preview()
	if selection_preview == null:
		selection_preview = ImageTexture.create_from_image(image)
	else:
		selection_preview.update(image)
	queue_redraw()

func finish_selection_gesture() -> void:
	if selection.moving:
		selection_preview = null
		selection.commit(document)
		refresh(false)
	elif selecting:
		selecting = false
		if tool == "Lasso":
			selection.lasso(document.frames[document.current], selection_path)
		else:
			selection.rectangle(document.frames[document.current], selection_first, selection_last)
		selection_path.clear()
	queue_redraw()

func cancel_selection_gesture() -> bool:
	var active: bool = selecting or selection.moving
	if selecting:
		selecting = false
		selection_path.clear()
	selection.cancel_move()
	selection_preview = null
	queue_redraw()
	return active

func clear_selection() -> void:
	cancel_selection_gesture()
	selection.clear()
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	queue_redraw()

func nudge_selection(direction: Vector2i) -> void:
	if selection.valid() and not selecting and not selection.moving:
		selection.begin_move()
		selection.set_offset(direction)
		selection.commit(document)
		refresh(false)

func paint(p: Vector2i, refresh_canvas: bool = true) -> void:
	for delta in brush_offsets():
		var q := p + delta
		if inside(q):
			if stroke_color.a != 0 or document.frames[document.current].get_pixelv(q).a != 0:
				document.frames[document.current].set_pixelv(q, stroke_color)
		if mirror:
			q.x = document.width - 1 - q.x
			if inside(q):
				if stroke_color.a != 0 or document.frames[document.current].get_pixelv(q).a != 0:
					document.frames[document.current].set_pixelv(q, stroke_color)
	if refresh_canvas:
		refresh(false)

func line(a: Vector2i, b: Vector2i) -> void:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in steps + 1:
		stroke_point(Vector2i(Vector2(a).lerp(Vector2(b), float(i) / maxi(steps, 1)).round()))
	refresh(false)

func stroke_point(point: Vector2i) -> void:
	if not perfect_active:
		paint(point, false)
		return
	if not inside(point):
		perfect_points.clear()
		perfect_backups.clear()
		return
	if not perfect_points.is_empty() and perfect_points[-1] == point:
		return
	if perfect_points.size() == 2:
		var first := perfect_points[0]
		var middle := perfect_points[1]
		var before := middle - first
		var after := point - middle
		if absi(before.x) + absi(before.y) == 1 and absi(after.x) + absi(after.y) == 1 and (point - first).abs() == Vector2i.ONE:
			# Undo only this stroke's corner pixel, preserving existing artwork
			# and earlier visits to the same pixel, including mirrored overlap.
			for position in perfect_backups[-1]:
				document.frames[document.current].set_pixelv(position, perfect_backups[-1][position])
			perfect_points.pop_back()
			perfect_backups.pop_back()
	var backup: Dictionary = {point: document.frames[document.current].get_pixelv(point)}
	if mirror:
		var reflected := Vector2i(document.width - 1 - point.x, point.y)
		backup[reflected] = document.frames[document.current].get_pixelv(reflected)
	perfect_points.append(point)
	perfect_backups.append(backup)
	if perfect_points.size() > 2:
		perfect_points.pop_front()
		perfect_backups.pop_front()
	paint(point, false)
