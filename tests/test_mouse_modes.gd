extends SceneTree

const Studio = preload("res://addons/pixel_studio/studio.gd")
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func stroke(studio: Control, button: MouseButton, point: Vector2i) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = studio.canvas.canvas_rect().position + (Vector2(point) + Vector2(0.5, 0.5)) * studio.canvas.pixel_scale()
	studio.canvas._gui_input(event)
	studio.canvas.finish_stroke()

func run() -> void:
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1400, 900)
	await process_frame
	studio.document.reset(16, 16)
	studio.canvas.fit_view()
	studio.canvas.ink = Color.RED
	studio.canvas.secondary = Color.BLUE
	stroke(studio, MOUSE_BUTTON_RIGHT, Vector2i(4, 4))
	expect(studio.document.frames[0].get_pixel(4, 4) == Color.BLUE, "Default right-click paints secondary color")
	studio.right_click_mode.select(1)
	studio.right_click_mode.item_selected.emit(1)
	expect(studio.canvas.right_click_eraser, "Native right-click option enables eraser")
	stroke(studio, MOUSE_BUTTON_RIGHT, Vector2i(4, 4))
	expect(studio.document.frames[0].get_pixel(4, 4).a == 0, "Right-click erases without changing tools")
	expect(studio.canvas.tool == "Pencil" and studio.canvas.secondary == Color.BLUE, "Eraser binding preserves selected tool and secondary ink")
	studio.document.undo()
	expect(studio.document.frames[0].get_pixel(4, 4) == Color.BLUE, "Right-click eraser stroke has artwork undo")
	studio.document.redo()
	expect(studio.document.frames[0].get_pixel(4, 4).a == 0, "Right-click eraser stroke has artwork redo")
	stroke(studio, MOUSE_BUTTON_LEFT, Vector2i(5, 5))
	expect(studio.document.frames[0].get_pixel(5, 5) == Color.RED, "Left-click continues painting primary ink")
	studio.document.frames[0].fill(Color.WHITE)
	studio.select_tool("Fill")
	stroke(studio, MOUSE_BUTTON_RIGHT, Vector2i(6, 6))
	expect(studio.document.frames[0].get_pixel(6, 6).a == 0 and studio.document.frames[0].get_pixel(7, 6) == Color.WHITE, "Right eraser uses brush rather than flood fill")
	studio.select_tool("Picker")
	stroke(studio, MOUSE_BUTTON_RIGHT, Vector2i(7, 7))
	expect(studio.document.frames[0].get_pixel(7, 7).a == 0, "Right eraser works with picker selected")
	studio.brush_spin.value = 3
	studio.select_tool("Pencil")
	stroke(studio, MOUSE_BUTTON_RIGHT, Vector2i(10, 10))
	expect(studio.document.frames[0].get_pixel(9, 9).a == 0 and studio.document.frames[0].get_pixel(11, 11).a == 0 and studio.document.frames[0].get_pixel(12, 12) == Color.WHITE, "Right eraser respects brush size")
	studio.right_click_mode.select(0)
	studio.right_click_mode.item_selected.emit(0)
	stroke(studio, MOUSE_BUTTON_RIGHT, Vector2i(10, 10))
	expect(studio.document.frames[0].get_pixel(10, 10) == Color.BLUE, "Switching back restores secondary-color drawing")
	studio.select_tool("Eraser")
	stroke(studio, MOUSE_BUTTON_LEFT, Vector2i(10, 10))
	expect(studio.document.frames[0].get_pixel(10, 10).a == 0, "Dedicated eraser tool still works")
	studio.free()
	print("Mouse modes: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
