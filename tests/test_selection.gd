extends SceneTree

const Studio = preload("res://addons/pixel_studio/studio.gd")
const Selection = preload("res://addons/pixel_studio/selection.gd")
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func mouse(canvas: Control, point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = canvas.canvas_rect().position + point * canvas.pixel_scale()
	canvas._gui_input(event)

func motion(canvas: Control, point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = canvas.canvas_rect().position + point * canvas.pixel_scale()
	canvas._gui_input(event)

func rectangle(canvas: Control, first: Vector2i, last: Vector2i) -> void:
	mouse(canvas, Vector2(first) + Vector2(0.5, 0.5), true)
	motion(canvas, Vector2(last) + Vector2(0.5, 0.5))
	mouse(canvas, Vector2(last) + Vector2(0.5, 0.5), false)

func fixture(studio: Control) -> void:
	studio.document.reset(16, 16)
	studio.canvas.fit_view()
	studio.document.frames[0].set_pixel(2, 2, Color.RED)
	studio.document.frames[0].set_pixel(3, 2, Color(0.1, 0.5, 0.9, 0.5))
	studio.document.frames[0].set_pixel(6, 5, Color.GREEN)
	studio.document.frames[0].set_pixel(1, 1, Color.WHITE)
	studio.refresh()

func run() -> void:
	var studio := Studio.new()
	root.add_child(studio)
	root.size = Vector2i(1400, 900)
	studio.size = Vector2(1400, 900)
	await process_frame
	fixture(studio)
	studio.select_tool("Select")
	expect(studio.selection_controls.visible and not studio.brush_controls.visible, "Selection has contextual native controls")
	var before := studio.document.frames[0].get_data()
	var history: int = studio.document.undo_stack.size()
	rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
	expect(studio.canvas.selection.bounds == Rect2i(2, 2, 2, 2), "Rectangle selection includes both dragged endpoint pixels")
	expect(studio.document.frames[0].get_data() == before and studio.document.undo_stack.size() == history, "Making a selection changes no pixels or history")
	var translucent: Color = studio.document.frames[0].get_pixel(3, 2)
	mouse(studio.canvas, Vector2(2.5, 2.5), true)
	motion(studio.canvas, Vector2(6.5, 4.5))
	expect(studio.canvas.selection.moving and studio.canvas.selection.offset == Vector2i(4, 2), "Dragging inside starts an integer-pixel move")
	expect(studio.document.frames[0].get_data() == before, "Move preview leaves original artwork untouched until release")
	var preview: Image = studio.canvas.selection.preview()
	if "--save-preview" in OS.get_cmdline_user_args():
		expect(studio.canvas.selection_preview.get_image().get_data() == preview.get_data(), "GPU preview texture retains exact image pixels")
	expect(preview.get_pixel(2, 2).a == 0 and preview.get_pixel(6, 4) == Color.RED, "Preview shows cut source and moved artwork")
	expect(preview.get_pixel(7, 4) == translucent, "Preview preserves exact partial-alpha pixels")
	expect(preview.get_pixel(6, 5) == Color.GREEN, "Transparent selection holes do not erase destination artwork")
	mouse(studio.canvas, Vector2(6.5, 4.5), false)
	expect(studio.document.undo_stack.size() == history + 1, "One completed move creates one undo step")
	expect(studio.document.frames[0].get_data() == preview.get_data(), "Committed pixels exactly match preview")
	expect(studio.canvas.selection.bounds == Rect2i(6, 4, 2, 2), "Selection follows the moved pixels")
	var moved := studio.document.frames[0].get_data()
	studio.document.undo()
	expect(studio.document.frames[0].get_data() == before and not studio.canvas.selection.valid(), "Undo restores source and destination and clears stale selection")
	studio.document.redo()
	expect(studio.document.frames[0].get_data() == moved, "Redo restores exact moved pixels")
	fixture(studio)
	rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
	before = studio.document.frames[0].get_data()
	history = studio.document.undo_stack.size()
	mouse(studio.canvas, Vector2(2.5, 2.5), true)
	motion(studio.canvas, Vector2(3.5, 2.5))
	mouse(studio.canvas, Vector2(3.5, 2.5), false)
	expect(studio.document.frames[0].get_pixel(3, 2) == Color.RED and studio.document.frames[0].get_pixel(4, 2) == translucent, "Overlapping move reads the original patch, avoiding smearing")
	studio.document.undo()
	expect(studio.document.frames[0].get_data() == before, "Overlapping move is losslessly undoable")
	rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
	mouse(studio.canvas, Vector2(2.5, 2.5), true)
	motion(studio.canvas, Vector2(8.5, 8.5))
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	studio._shortcut_input(escape)
	expect(studio.document.frames[0].get_data() == before and studio.canvas.selection_preview == null and not studio.canvas.selection.valid(), "Escape cancels preview without moving or deleting pixels")
	rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
	mouse(studio.canvas, Vector2(2.5, 2.5), true)
	mouse(studio.canvas, Vector2(2.5, 2.5), false)
	expect(studio.document.undo_stack.size() == history, "Click without movement creates no undo entry")
	mouse(studio.canvas, Vector2(2.5, 2.5), true)
	motion(studio.canvas, Vector2(50.5, 50.5))
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = studio.canvas.get_global_transform_with_canvas() * (studio.canvas.canvas_rect().position + Vector2(50.5, 50.5) * studio.canvas.pixel_scale())
	studio.canvas._input(release)
	expect(studio.canvas.selection.bounds == Rect2i(14, 14, 2, 2), "Release outside canvas commits a bounded move")
	expect(studio.document.frames[0].get_pixel(14, 14) == Color.RED and studio.document.frames[0].get_pixel(15, 14) == translucent, "Bounds prevent clipping selected pixels off the canvas")
	fixture(studio)
	studio.select_tool("Lasso")
	studio.document.frames[0].set_pixel(5, 4, Color.YELLOW)
	mouse(studio.canvas, Vector2(2, 2), true)
	motion(studio.canvas, Vector2(6, 2))
	motion(studio.canvas, Vector2(2, 6))
	mouse(studio.canvas, Vector2(2, 6), false)
	expect(studio.canvas.selection.contains(Vector2i(2, 2)) and not studio.canvas.selection.contains(Vector2i(5, 4)), "Lasso selects only pixel centers inside its polygon")
	before = studio.document.frames[0].get_data()
	mouse(studio.canvas, Vector2(2.5, 2.5), true)
	motion(studio.canvas, Vector2(6.5, 2.5))
	mouse(studio.canvas, Vector2(6.5, 2.5), false)
	expect(studio.document.frames[0].get_pixel(6, 2) == Color.RED and studio.document.frames[0].get_pixel(5, 4) == Color.YELLOW, "Lasso move leaves pixels outside the shape intact")
	studio.document.undo()
	expect(studio.document.frames[0].get_data() == before, "Lasso movement undo restores entire image")
	studio.select_tool("Select")
	rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
	var arrow := InputEventKey.new()
	arrow.pressed = true
	arrow.keycode = KEY_RIGHT
	studio._shortcut_input(arrow)
	expect(studio.canvas.selection.bounds.position == Vector2i(3, 2), "Arrow key nudges selection one pixel")
	arrow.shift_pressed = true
	studio._shortcut_input(arrow)
	expect(studio.canvas.selection.bounds.position == Vector2i(13, 2), "Shift-arrow nudges ten pixels within bounds")
	mouse(studio.canvas, Vector2(13.5, 2.5), true)
	motion(studio.canvas, Vector2(12.5, 2.5))
	before = studio.document.frames[0].get_data()
	history = studio.document.undo_stack.size()
	var undo := InputEventKey.new()
	undo.pressed = true
	undo.ctrl_pressed = true
	undo.keycode = KEY_Z
	studio._input(undo)
	expect(studio.document.frames[0].get_data() == before and studio.document.undo_stack.size() == history and not studio.canvas.selection.moving, "Undo during a move cancels only the uncommitted preview")
	mouse(studio.canvas, Vector2(13.5, 2.5), true)
	motion(studio.canvas, Vector2(12.5, 2.5))
	studio.artwork_history(false)
	expect(studio.document.frames[0].get_data() == before and studio.document.undo_stack.size() == history and not studio.canvas.selection.moving, "Toolbar undo also cancels only the uncommitted preview")
	mouse(studio.canvas, Vector2(13.5, 2.5), true)
	motion(studio.canvas, Vector2(12.5, 2.5))
	studio.select_tool("Pencil")
	expect(studio.document.frames[0].get_data() == before and not studio.canvas.selection.valid() and studio.canvas.selection_preview == null, "Changing tools cancels a preview and clears its selection")
	studio.select_tool("Select")
	rectangle(studio.canvas, Vector2i(13, 2), Vector2i(14, 3))
	studio.document.add_frame(false)
	expect(not studio.canvas.selection.valid(), "Changing frames clears old selection state")
	studio.select_tool("Lasso")
	mouse(studio.canvas, Vector2(4.5, 4.5), true)
	mouse(studio.canvas, Vector2(4.5, 4.5), false)
	expect(not studio.canvas.selection.valid(), "Degenerate lasso is safely ignored")
	var model := Selection.new()
	model.lasso(studio.document.frames[0], PackedVector2Array([Vector2(2, 2), Vector2(6, 2), Vector2(6, 3), Vector2(3, 3), Vector2(3, 6), Vector2(2, 6)]))
	expect(model.contains(Vector2i(2, 4)) and model.contains(Vector2i(4, 2)) and not model.contains(Vector2i(4, 4)), "Concave lasso uses the actual shape rather than its bounding rectangle")
	fixture(studio)
	studio.select_tool("Select")
	rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
	studio.canvas.right_click_eraser = true
	before = studio.document.frames[0].get_data()
	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	right_click.position = studio.canvas.canvas_rect().position + Vector2(2.5, 2.5) * studio.canvas.pixel_scale()
	studio.canvas._gui_input(right_click)
	expect(not studio.canvas.selection.valid() and studio.document.frames[0].get_data() == before, "Selection right-click deselects without invoking right-click eraser")
	if "--save-preview" in OS.get_cmdline_user_args():
		fixture(studio)
		studio.select_tool("Select")
		rectangle(studio.canvas, Vector2i(2, 2), Vector2i(3, 3))
		mouse(studio.canvas, Vector2(2.5, 2.5), true)
		motion(studio.canvas, Vector2(6.5, 4.5))
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/selection-preview.png")
	studio.free()
	print("Selection tools: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
