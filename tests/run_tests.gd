extends SceneTree

const Document = preload("res://addons/pixel_studio/document.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
var checks: int = 0
var failures: int = 0

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run")

func painted_pixels(image: Image) -> int:
	var total := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0:
				total += 1
	return total

func check_resize() -> void:
	var doc := Document.new()
	doc.reset(2, 2)
	doc.frames[0].set_pixel(0, 0, Color.RED)
	doc.frames[0].set_pixel(1, 1, Color.BLUE)
	doc.add_frame(true)
	doc.fps = 14
	expect(doc.resize_artwork(4, 4, true) == OK, "Scale artwork succeeds")
	expect(doc.frames[0].get_pixel(1, 1) == Color.RED and doc.frames[0].get_pixel(2, 2) == Color.BLUE, "Nearest neighbor scales without blending colors")
	expect(doc.frames.size() == 2 and doc.current == 1 and doc.fps == 14 and doc.frames[1].get_size() == Vector2i(4, 4), "Resize preserves every frame, selection, and playback timing")
	doc.undo()
	expect(doc.width == 2 and doc.frames[1].get_pixel(1, 1) == Color.BLUE, "Undo resize restores dimensions and exact pixels")
	doc.redo()
	expect(doc.width == 4 and painted_pixels(doc.frames[0]) == 8, "Redo restores scaled artwork")
	doc.undo()
	expect(doc.resize_artwork(4, 4, false, Vector2i.ONE) == OK, "Canvas padding succeeds")
	expect(doc.frames[0].get_pixel(1, 1) == Color.RED and doc.frames[0].get_pixel(2, 2) == Color.BLUE and doc.frames[0].get_pixel(0, 0).a == 0, "Centered padding keeps pixel size and fills new space transparently")
	expect(doc.resize_artwork(2, 2, false, Vector2i.ONE) == OK and doc.frames[0].get_pixel(0, 0) == Color.RED and doc.frames[0].get_pixel(1, 1) == Color.BLUE, "Centered cropping keeps the correct pixels")
	doc.resize_artwork(4, 4, false, Vector2i(2, 2))
	expect(doc.frames[0].get_pixel(2, 2) == Color.RED and doc.frames[0].get_pixel(3, 3) == Color.BLUE, "Bottom-right anchor places padding correctly")
	doc.resize_artwork(2, 2, false, Vector2i(2, 2))
	expect(doc.frames[0].get_pixel(0, 0) == Color.RED, "Bottom-right crop aligns correctly")
	var history := doc.undo_stack.size()
	expect(doc.resize_artwork(Document.MAX_SIZE + 1, 2, true) != OK and doc.width == 2 and doc.undo_stack.size() == history, "Invalid resize preserves artwork and history")
	doc.resize_artwork(2, 2, true)
	expect(doc.undo_stack.size() == history, "No-op resize adds no undo step")

func check_onion(studio: Control) -> void:
	studio.document.reset(8, 8)
	var previous: Image = studio.document.blank()
	previous.set_pixel(2, 2, Color.BLACK)
	previous.set_pixel(3, 3, Color(0, 0, 0, 0.5))
	var current: Image = studio.document.blank()
	current.fill(Color.WHITE)
	var following: Image = studio.document.blank()
	following.set_pixel(5, 5, Color.WHITE)
	studio.document.frames.assign([previous, current, following])
	studio.document.current = 1
	studio.refresh()
	studio.onion_button.button_pressed = true
	expect(studio.canvas.onion, "Toolbar enables onion skin")
	var red: Image = studio.canvas.ghost.get_image()
	var blue: Image = studio.canvas.next_ghost.get_image()
	expect(red.get_pixel(2, 2).r > 0.8 and red.get_pixel(2, 2).r > red.get_pixel(2, 2).b, "Black ink becomes a visible red silhouette")
	expect(red.get_pixel(0, 0).a == 0 and red.get_pixel(3, 3).a == previous.get_pixel(3, 3).a, "Onion skin preserves source transparency")
	expect(blue.get_pixel(5, 5).b > blue.get_pixel(5, 5).r, "Next frame uses a distinct blue tint")
	studio.document.begin_change()
	following.set_pixel(5, 5, Color.TRANSPARENT)
	studio.document.end_change()
	expect(studio.canvas.next_ghost.get_image().get_pixel(5, 5).a == 0, "Document changes refresh cached adjacent-frame guides")
	studio.document.undo()
	expect(studio.canvas.next_ghost.get_image().get_pixel(5, 5).a == 1, "Undo refreshes adjacent-frame guides")
	expect(studio.document.frames[1].get_pixel(2, 2) == Color.WHITE, "Onion guides never modify artwork")
	studio.document.current = 0
	studio.refresh()
	expect(studio.canvas.ghost == null and studio.canvas.next_ghost != null, "First frame shows the next frame without wrapping")
	studio.document.current = 2
	studio.refresh()
	expect(studio.canvas.ghost != null and studio.canvas.next_ghost == null, "Last frame shows the previous frame without wrapping")
	studio.document.frames.assign([current])
	studio.document.current = 0
	studio.refresh()
	expect(studio.canvas.ghost == null and studio.canvas.next_ghost == null, "Single-frame sprites clear stale guides")
	var opaque := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	opaque.fill(Color.WHITE)
	opaque.set_pixel(2, 2, Color.BLACK)
	var tinted: Image = studio.canvas.onion_image(opaque, studio.canvas.PREVIOUS_TINT)
	expect(tinted.get_pixel(2, 2).r > 0.2 and tinted.get_pixel(0, 0).r > tinted.get_pixel(2, 2).r + 0.3, "Opaque frames preserve shape contrast while making black ink visible")
	studio.onion_button.button_pressed = false
	expect(not studio.canvas.onion, "Toolbar disables onion skin")

func check_brush(studio: Control) -> void:
	studio.document.reset(12, 12)
	studio.canvas.mirror = false
	studio.brush_spin.value = 3
	studio.brush_shape.selected = 0
	studio.canvas.round_brush = false
	studio.canvas.stroke_color = Color.RED
	studio.document.begin_change()
	studio.canvas.line(Vector2i(4, 4), Vector2i(6, 4))
	studio.document.end_change()
	expect(painted_pixels(studio.document.frames[0]) == 15, "Three-pixel square brush draws a continuous thick stroke")
	studio.document.undo()
	expect(painted_pixels(studio.document.frames[0]) == 0, "One undo removes the complete thick stroke")
	studio.document.redo()
	studio.select_tool("Eraser")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = studio.canvas.canvas_rect().position + Vector2(5.5, 4.5) * studio.canvas.pixel_scale()
	studio.canvas._gui_input(press)
	studio.canvas.finish_stroke()
	expect(painted_pixels(studio.document.frames[0]) == 6, "Eraser uses the selected brush size")
	studio.document.undo()
	expect(painted_pixels(studio.document.frames[0]) == 15, "Large eraser is undoable")
	studio.document.reset(12, 12)
	studio.select_tool("Pencil")
	studio.canvas.stroke_color = Color.BLUE
	studio.canvas.round_brush = true
	studio.canvas.paint(Vector2i(5, 5))
	expect(painted_pixels(studio.document.frames[0]) == 5, "Round brush has a round pixel footprint")
	studio.document.reset(12, 12)
	studio.canvas.round_brush = false
	studio.canvas.paint(Vector2i.ZERO)
	expect(painted_pixels(studio.document.frames[0]) == 4, "Brush clips safely at a canvas corner")
	studio.document.reset(12, 12)
	studio.brush_spin.value = 2
	studio.canvas.mirror = true
	studio.canvas.paint(Vector2i(2, 4))
	expect(painted_pixels(studio.document.frames[0]) == 8 and studio.document.frames[0].get_pixel(8, 4) == Color.BLUE, "Even-sized brush mirrors individual pixels symmetrically")
	studio.select_tool("Fill")
	expect(not studio.brush_spin.editable and studio.brush_shape.disabled, "Brush controls disable for fill")
	studio.select_tool("Pencil")
	studio.show_resize()
	studio.resize_width.value = 24
	expect(studio.resize_height.value == 24, "Resize UI keeps aspect ratio")
	studio.resize_lock.button_pressed = false
	studio.resize_height.value = 16
	studio.apply_resize()
	expect(studio.document.width == 24 and studio.document.height == 16, "Resize UI applies dimensions to artwork")
	studio.document.undo()
	expect(studio.document.width == 12, "Resize UI creates one undoable change")
	studio.document.reset(16, 8)
	studio.resize_lock.button_pressed = true
	studio.show_resize()
	studio.resize_height.value = Document.MAX_SIZE
	expect(studio.resize_width.value == Document.MAX_SIZE and studio.resize_height.value == Document.MAX_SIZE / 2, "Aspect ratio remains locked at maximum dimension")
	studio.resize_dialog.hide()

func run() -> void:
	check_resize()
	var doc := Document.new()
	doc.reset(8, 8)
	doc.begin_change()
	for y in 8:
		doc.frames[0].set_pixel(4, y, Color.WHITE)
	doc.end_change()
	doc.begin_change()
	doc.flood(Vector2i(0, 0), Color.RED)
	doc.end_change()
	expect(doc.frames[0].get_pixel(3, 7) == Color.RED, "Flood fills connected region")
	expect(doc.frames[0].get_pixel(5, 0).a == 0, "Flood respects boundary")
	doc.undo()
	expect(doc.frames[0].get_pixel(0, 0).a == 0, "Undo restores pixels")
	doc.redo()
	expect(doc.frames[0].get_pixel(0, 0) == Color.RED, "Redo restores pixels")
	doc.add_frame(true)
	doc.begin_change()
	doc.frames[1].set_pixel(0, 0, Color.BLUE)
	doc.end_change()
	expect(doc.frames[0].get_pixel(0, 0) == Color.RED, "Duplicate owns independent pixels")
	var sheet := doc.sheet()
	expect(sheet.get_size() == Vector2i(16, 8), "Sprite sheet dimensions")
	expect(sheet.get_pixel(8, 0) == Color.BLUE, "Frame order in sprite sheet")
	expect(sheet.get_pixel(15, 7).a == 0, "Export retains transparency")
	var directory := "res://.godot/pixel_studio_tests"
	DirAccess.make_dir_recursive_absolute(directory)
	var test_path := directory + "/roundtrip.png"
	expect(doc.export_png(test_path) == OK, "PNG sheet saves")
	var loaded := Document.new()
	var imported := Image.load_from_file(test_path)
	expect(loaded.import_image(imported, 8, 8) == OK, "PNG sheet splits into frames")
	expect(loaded.frames.size() == 2 and loaded.frames[1].get_data() == doc.frames[1].get_data(), "PNG roundtrip is pixel exact")
	expect(loaded.import_image(imported, 7, 8) != OK, "Invalid cell dimensions rejected")
	expect(loaded.frames.size() == 2 and loaded.width == 8, "Rejected import preserves artwork")
	# Native Godot resources must survive saving and reloading, including pixels.
	doc.fps = 12
	var scene_path := directory + "/native_sprite.tscn"
	expect(doc.export_animated_scene(scene_path, &"walk", true, true) == OK, "Native scene saves")
	var packed: PackedScene = load(scene_path)
	var sprite: AnimatedSprite2D = packed.instantiate()
	expect(sprite.sprite_frames.get_frame_count(&"walk") == 2, "Reloaded native scene has every frame")
	expect(sprite.sprite_frames.get_animation_speed(&"walk") == 12, "Native scene preserves FPS")
	expect(sprite.sprite_frames.get_animation_loop(&"walk") and sprite.autoplay == &"walk", "Loop and autoplay exported")
	expect(sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Native sprite uses nearest filtering")
	var pixels := sprite.sprite_frames.get_frame_texture(&"walk", 1).get_image()
	expect(pixels.get_data() == doc.frames[1].get_data(), "Native scene contains exact independent pixels")
	doc.frames[1].fill(Color.GREEN)
	expect(pixels.get_pixel(0, 0) == Color.BLUE, "Exported resource is isolated from later canvas edits")
	sprite.free()
	var still := doc.animated_sprite(&"idle", false, false)
	expect(not still.sprite_frames.get_animation_loop(&"idle") and still.autoplay.is_empty(), "Loop and autoplay can be disabled")
	still.free()
	loaded.delete_frame()
	loaded.delete_frame()
	expect(loaded.frames.size() == 1, "Cannot delete final frame")
	loaded.undo()
	expect(loaded.frames.size() == 2, "Frame deletion is undoable")
	loaded.reset(16, 24)
	loaded.undo()
	expect(loaded.width == 8 and loaded.height == 8 and loaded.frames.size() == 2, "New artwork can be undone")
	loaded.redo()
	loaded.undo()
	loaded.add_frame()
	expect(loaded.redo_stack.is_empty(), "New edit invalidates redo")
	# Instantiate the real interface and exercise its input path.
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1400, 900)
	await process_frame
	await process_frame
	studio.document.reset(8, 8)
	await process_frame
	studio.canvas.mirror = true
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = studio.canvas.canvas_rect().position + Vector2(1.5, 2.5) * studio.canvas.pixel_scale()
	studio.canvas._gui_input(press)
	studio.canvas.finish_stroke()
	expect(studio.document.frames[0].get_pixel(1, 2).a == 1, "Canvas mouse input paints")
	expect(studio.document.frames[0].get_pixel(6, 2).a == 1, "Canvas mirrors stroke")
	studio.document.undo()
	expect(studio.document.frames[0].get_pixel(6, 2).a == 0, "One undo removes whole mirrored stroke")
	studio.document.redo()
	studio.move_frame(1)
	studio.document.add_frame(true)
	studio.move_frame(-1)
	expect(studio.document.current == 0, "Timeline reorder selects moved frame")
	studio.transform_frame(true)
	studio.file_action = "png"
	studio.png_mode.selected = 1
	studio.file_selected(directory + "/sheet.png")
	var exported := Image.load_from_file(directory + "/sheet.png")
	expect(exported != null and exported.get_width() == 16, "UI exports actual PNG")
	studio.file_action = "import"
	studio.file_selected(directory + "/sheet.png")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 8
	studio.import_height.value = 8
	if studio.import_mode.selected == 1 and not studio.import_grid_error:
		studio.import_picker.select_all()
	studio.confirm_import()
	expect(studio.document.width == 8 and studio.document.frames.size() == 2, "UI imports PNG sheet as frames")
	studio.png_mode.selected = 0
	studio.document.dirty = true
	studio.file_action = "png"
	studio.file_selected(directory + "/single.png")
	expect(Image.load_from_file(directory + "/single.png").get_width() == 8, "Current frame exports alone")
	expect(studio.document.dirty, "Exporting one frame does not mark other frames exported")
	studio.file_action = "scene"
	studio.animation_name.text = "jump"
	studio.loop_toggle.button_pressed = false
	studio.autoplay_toggle.button_pressed = true
	studio.file_selected(directory + "/ui_sprite.tscn")
	var ui_scene: PackedScene = load(directory + "/ui_sprite.tscn")
	var ui_sprite: AnimatedSprite2D = ui_scene.instantiate()
	expect(ui_sprite.animation == &"jump" and not ui_sprite.sprite_frames.get_animation_loop(&"jump"), "UI exports animation options")
	ui_sprite.free()
	expect(not studio.document.dirty, "Full native export marks artwork exported")
	expect(studio.theme == null, "Studio inherits the editor theme")
	expect(studio.frame_list is ItemList and studio.frame_list.item_count == 2, "Native ItemList represents frames")
	studio.canvas.change_zoom(1.25)
	expect(studio.canvas.pixel_scale() == floorf(studio.canvas.pixel_scale()), "Zoom preserves uniform whole-pixel cells")
	expect(studio.canvas.canvas_rect().position == studio.canvas.canvas_rect().position.floor(), "Canvas edges align to screen pixels")
	expect(studio.preview.size.x == studio.preview.size.y, "Preview remains square without overflowing its tab")
	check_brush(studio)
	check_onion(studio)
	studio.document.dirty = false
	studio.queue_free()
	await process_frame
	print("Pixel Studio: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
