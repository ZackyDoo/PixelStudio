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

func stroke(studio: Control, points: Array, mouse_button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = mouse_button
	event.pressed = true
	event.position = studio.canvas.canvas_rect().position + (Vector2(points[0]) + Vector2(0.5, 0.5)) * studio.canvas.pixel_scale()
	studio.canvas._gui_input(event)
	for point in points.slice(1):
		var motion := InputEventMouseMotion.new()
		motion.position = studio.canvas.canvas_rect().position + (Vector2(point) + Vector2(0.5, 0.5)) * studio.canvas.pixel_scale()
		studio.canvas._gui_input(motion)
	studio.canvas.finish_stroke()

func run() -> void:
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1400, 900)
	await process_frame
	studio.document.reset(16, 16)
	studio.canvas.fit_view()
	studio.canvas.ink = Color.RED
	var corner: Array = [Vector2i(4, 4), Vector2i(5, 4), Vector2i(5, 5)]
	stroke(studio, corner)
	expect(studio.document.frames[0].get_pixel(5, 4) == Color.RED, "Default pencil retains normal corners")
	studio.document.reset(16, 16)
	studio.document.frames[0].set_pixel(5, 4, Color.GREEN)
	studio.perfect_toggle.button_pressed = true
	expect(studio.canvas.pixel_perfect, "Native checkbox enables pixel-perfect pencil")
	var history_before: int = studio.document.undo_stack.size()
	stroke(studio, corner)
	var image: Image = studio.document.frames[0]
	expect(image.get_pixel(4, 4) == Color.RED and image.get_pixel(5, 5) == Color.RED, "Pixel-perfect keeps diagonal endpoints")
	expect(image.get_pixel(5, 4) == Color.GREEN, "Removed corner restores existing artwork rather than erasing it")
	expect(studio.document.undo_stack.size() == history_before + 1, "Complete cleaned stroke is a single undo step")
	studio.document.undo()
	expect(studio.document.frames[0].get_pixel(4, 4).a == 0 and studio.document.frames[0].get_pixel(5, 4) == Color.GREEN, "Undo restores exact pre-stroke pixels")
	studio.document.redo()
	expect(studio.document.frames[0].get_pixel(5, 5) == Color.RED and studio.document.frames[0].get_pixel(5, 4) == Color.GREEN, "Redo restores cleaned stroke")
	studio.document.reset(16, 16)
	stroke(studio, [Vector2i(4, 4), Vector2i(5, 4), Vector2i(5, 5), Vector2i(6, 5), Vector2i(6, 6)])
	expect(studio.document.frames[0].get_pixel(5, 4).a == 0 and studio.document.frames[0].get_pixel(6, 5).a == 0 and studio.document.frames[0].get_pixel(5, 5) == Color.RED, "Repeated stair-step corners clean continuously")
	studio.document.reset(16, 16)
	studio.canvas.mirror = true
	stroke(studio, corner)
	expect(studio.document.frames[0].get_pixel(5, 4).a == 0 and studio.document.frames[0].get_pixel(10, 4).a == 0 and studio.document.frames[0].get_pixel(10, 5) == Color.RED, "Mirrored strokes clean both sides")
	studio.canvas.mirror = false
	studio.document.reset(16, 16)
	studio.canvas.mirror = true
	stroke(studio, [Vector2i(7, 4), Vector2i(8, 4), Vector2i(8, 5)])
	expect(studio.document.frames[0].get_pixel(7, 4) == Color.RED and studio.document.frames[0].get_pixel(8, 4) == Color.RED, "Corner cleanup preserves overlapping earlier mirrored paint")
	studio.canvas.mirror = false
	studio.document.reset(16, 16)
	stroke(studio, [Vector2i(4, 4), Vector2i(7, 7)])
	expect(studio.document.frames[0].get_pixel(5, 5) == Color.RED and studio.document.frames[0].get_pixel(6, 6) == Color.RED, "Fast motion keeps continuous diagonal coverage")
	studio.document.reset(16, 16)
	stroke(studio, [Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4)])
	expect(studio.document.frames[0].get_pixel(5, 4) == Color.RED, "Straight strokes keep their middle pixel")
	studio.document.reset(16, 16)
	stroke(studio, [Vector2i(4, 4)])
	expect(studio.document.frames[0].get_pixel(4, 4) == Color.RED, "Single click remains a dot")
	studio.document.reset(16, 16)
	studio.canvas.secondary = Color.BLUE
	stroke(studio, corner, MOUSE_BUTTON_RIGHT)
	expect(studio.document.frames[0].get_pixel(4, 4) == Color.BLUE and studio.document.frames[0].get_pixel(5, 4).a == 0, "Secondary-color pencil also uses pixel-perfect cleanup")
	studio.document.frames[0].fill(Color.WHITE)
	studio.canvas.right_click_eraser = true
	stroke(studio, corner, MOUSE_BUTTON_RIGHT)
	expect(studio.document.frames[0].get_pixel(5, 4).a == 0, "Right-click eraser is not cleaned as pencil")
	studio.canvas.right_click_eraser = false
	studio.select_tool("Eraser")
	studio.document.frames[0].fill(Color.WHITE)
	stroke(studio, corner)
	expect(studio.document.frames[0].get_pixel(5, 4).a == 0, "Dedicated eraser retains normal stroke behavior")
	studio.select_tool("Pencil")
	studio.brush_spin.value = 3
	expect(studio.perfect_toggle.disabled, "Pixel-perfect control explains its 1px scope by disabling on larger brushes")
	studio.document.reset(16, 16)
	stroke(studio, corner)
	var large := studio.document.frames[0].get_data()
	studio.document.reset(16, 16)
	studio.perfect_toggle.button_pressed = false
	stroke(studio, corner)
	expect(studio.document.frames[0].get_data() == large, "Large brushes remain identical with toggle on or off")
	expect(not studio.canvas.perfect_active and studio.canvas.perfect_points.is_empty(), "Stroke history clears on release")
	studio.free()
	print("Pixel-perfect pencil: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
