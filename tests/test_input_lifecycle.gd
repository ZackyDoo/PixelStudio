extends SceneTree

const Canvas = preload("res://addons/pixel_studio/canvas.gd")
const Document = preload("res://addons/pixel_studio/document.gd")
var checks: int = 0
var failures: int = 0
var canvas: Canvas
var document: Document

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func local_position(source: Vector2) -> Vector2:
	return canvas.canvas_rect().position + source * canvas.pixel_scale()

func pointer(source: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT, global_release: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.position = local_position(source)
	event.pressed = pressed
	event.button_index = button
	if global_release:
		event.position = canvas.get_global_transform_with_canvas() * event.position
		canvas._input(event)
	else:
		canvas._gui_input(event)

func motion(source: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = local_position(source)
	canvas._gui_input(event)

func reset(tool: String = "Pencil") -> void:
	canvas.finish_stroke()
	canvas.clear_selection()
	document.reset(16, 16)
	document.undo_stack.clear()
	document.redo_stack.clear()
	document.dirty = false
	canvas.tool = tool
	canvas.ink = Color.RED
	canvas.secondary = Color.BLUE
	canvas.refresh()

func run() -> void:
	document = Document.new()
	document.reset(16, 16)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(400, 400)
	root.add_child(viewport)
	canvas = Canvas.new()
	canvas.document = document
	viewport.add_child(canvas)
	canvas.size = Vector2(400, 400)
	canvas.fit_view()
	await process_frame
	reset()
	pointer(Vector2(4.5, 4.5), true)
	expect(canvas.drawing and canvas.stroke_button == MOUSE_BUTTON_LEFT, "Paint press establishes its owning mouse button")
	root.focus_exited.emit()
	expect(not canvas.drawing and canvas.stroke_button == MOUSE_BUTTON_NONE and document.pending.is_empty(), "Window focus loss closes paint gesture and releases ownership")
	expect(document.undo_stack.size() == 1 and document.frames[0].get_pixel(4, 4) == Color.RED, "Focus loss commits completed paint as one undo step")
	var before := document.frames[0].get_data()
	motion(Vector2(10.5, 10.5))
	expect(document.frames[0].get_data() == before, "Returning mouse motion after focus loss cannot paint a connecting line")
	document.undo()
	expect(document.frames[0].get_pixel(4, 4).a == 0, "Focus-interrupted paint remains undoable")
	reset()
	pointer(Vector2(3.5, 4.5), true)
	pointer(Vector2(10.5, 10.5), true, MOUSE_BUTTON_RIGHT)
	expect(canvas.stroke_button == MOUSE_BUTTON_LEFT and canvas.stroke_color == Color.RED and document.frames[0].get_pixel(10, 10).a == 0, "A second button cannot change active stroke ink or add a remote dot")
	pointer(Vector2(10.5, 10.5), false, MOUSE_BUTTON_RIGHT, true)
	expect(canvas.drawing and document.undo_stack.is_empty(), "Releasing a non-owning button cannot commit the active stroke")
	motion(Vector2(5.5, 4.5))
	pointer(Vector2(8.5, 4.5), false)
	expect(document.frames[0].get_pixel(8, 4) == Color.RED and document.frames[0].get_pixel(6, 4) == Color.RED, "Paint release includes final coordinates even without a final motion")
	expect(document.undo_stack.size() == 1 and not canvas.drawing, "Owning release commits the complete stroke exactly once")
	pointer(Vector2(8.5, 4.5), false, MOUSE_BUTTON_LEFT, true)
	expect(document.undo_stack.size() == 1, "Duplicate global/GUI release paths do not add a second history entry")
	reset()
	pointer(Vector2(3.5, 4.5), true, MOUSE_BUTTON_RIGHT)
	pointer(Vector2(3.5, 4.5), false, MOUSE_BUTTON_LEFT, true)
	expect(canvas.drawing and canvas.stroke_button == MOUSE_BUTTON_RIGHT, "Right-button strokes ignore unrelated left-button releases")
	pointer(Vector2(6.5, 4.5), false, MOUSE_BUTTON_RIGHT, true)
	expect(not canvas.drawing and document.frames[0].get_pixel(6, 4) == Color.BLUE and document.undo_stack.size() == 1, "Viewport-coordinate release commits secondary ink at the correct local pixel")
	reset()
	pointer(Vector2(3.5, 4.5), true)
	pointer(Vector2(10000, 4.5), false, MOUSE_BUTTON_LEFT, true)
	expect(document.frames[0].get_pixel(15, 4) == Color.RED and not canvas.drawing, "Outside release is bounded and finishes the visible line to the image edge")
	reset("Select")
	pointer(Vector2(2.5, 2.5), true)
	pointer(Vector2(5.5, 5.5), false)
	expect(canvas.selection.bounds == Rect2i(2, 2, 4, 4), "Rectangle creation includes release endpoint without a motion event")
	pointer(Vector2(2.5, 2.5), true)
	pointer(Vector2(9.5, 9.5), false, MOUSE_BUTTON_RIGHT, true)
	expect(canvas.selection.moving, "Unrelated right-button release does not drop a left-button selection move")
	root.focus_exited.emit()
	expect(not canvas.selection.moving and canvas.selection_preview == null and canvas.selection.bounds == Rect2i(2, 2, 4, 4), "Focus loss cancels move preview while retaining original selection")
	expect(document.undo_stack.is_empty() and not document.dirty, "Canceled selection move changes neither artwork nor history")
	canvas.clear_selection()
	pointer(Vector2(3.5, 3.5), true)
	motion(Vector2(7.5, 7.5))
	root.focus_exited.emit()
	expect(not canvas.selecting and not canvas.selection.valid() and canvas.selection_path.is_empty(), "Focus loss cancels an unfinished selection outline")
	reset("Lasso")
	pointer(Vector2(2, 2), true)
	motion(Vector2(6, 2))
	pointer(Vector2(2, 6), false)
	expect(canvas.selection.valid() and canvas.selection.contains(Vector2i(2, 2)), "Lasso includes its release point before closing the polygon")
	reset("Select")
	document.frames[0].set_pixel(2, 2, Color.RED)
	pointer(Vector2(2.5, 2.5), true)
	pointer(Vector2(3.5, 3.5), false)
	pointer(Vector2(2.5, 2.5), true)
	pointer(Vector2(6.5, 5.5), false, MOUSE_BUTTON_LEFT, true)
	expect(document.frames[0].get_pixel(6, 5) == Color.RED and document.frames[0].get_pixel(2, 2).a == 0, "Selection move commits final viewport release coordinates without motion")
	expect(canvas.selection.bounds.position == Vector2i(6, 5) and document.undo_stack.size() == 1, "Release-only selection move has one history entry and correct outline")
	# A PASS canvas with no Control parent proves the picker itself consumes
	# the click, rather than relying on an ancestor's mouse filter.
	reset("Picker")
	document.frames[0].set_pixel(2, 2, Color.GREEN)
	canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	var picked: Array[Color] = []
	canvas.picked.connect(func(color): picked.append(color))
	var pick := InputEventMouseButton.new()
	pick.button_index = MOUSE_BUTTON_LEFT
	pick.pressed = true
	pick.position = local_position(Vector2(2.5, 2.5))
	viewport.push_input(pick)
	expect(picked.size() == 1 and picked[0] == Color.GREEN and viewport.is_input_handled(), "Color-picker click consumes input after selecting ink")
	canvas.tool = "Pencil"
	pick.alt_pressed = true
	viewport.push_input(pick)
	expect(picked.size() == 2 and viewport.is_input_handled() and not canvas.drawing, "Alt-pick consumes input without beginning a paint stroke")
	viewport.free()
	print("Input lifecycle: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
