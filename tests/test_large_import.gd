extends SceneTree
const Document = preload("res://addons/pixel_studio/document.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
var checks := 0
var failures := 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/pixel_studio_tests")
	var path := "res://.godot/pixel_studio_tests/large_input.png"
	var arguments := OS.get_cmdline_user_args()
	if not arguments.is_empty():
		path = arguments[0]
	else:
		var fixture := Image.create(640, 640, false, Image.FORMAT_RGBA8)
		fixture.fill(Color.TRANSPARENT)
		fixture.fill_rect(Rect2i(120, 30, 200, 530), Color("1ba8e0"))
		fixture.save_png(path)
	var original := Image.load_from_file(path)
	if original == null:
		push_error("Missing input PNG")
		quit(1)
		return
	original.convert(Image.FORMAT_RGBA8)
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1400, 900)
	await process_frame
	await process_frame
	studio.file_action = "import"
	studio.file_selected(path)
	expect(studio.import_mode.selected == 0 and not studio.import_width.editable, "Import defaults to Single Image with frame splitting disabled")
	expect(studio.import_width.value == original.get_width() and studio.import_height.value == original.get_height(), "Import fields show full original dimensions")
	if studio.import_mode.selected == 1 and not studio.import_grid_error:
		studio.import_picker.select_all()
	studio.confirm_import()
	expect(studio.document.frames.size() == 1, "Large PNG imports as exactly one frame")
	expect(studio.document.width == original.get_width() and studio.document.height == original.get_height(), "Import preserves original width and height")
	expect(studio.document.frames[0].get_data() == original.get_data(), "Import preserves every source pixel and alpha value")
	expect(studio.canvas.pixel_scale() < 1.0 and studio.canvas.canvas_rect().size.x <= studio.canvas.size.x and studio.canvas.canvas_rect().size.y <= studio.canvas.size.y, "Large image fits entirely in the editor using overview zoom")
	var scale_before := studio.canvas.pixel_scale()
	studio.canvas.change_zoom(1.25)
	expect(studio.canvas.pixel_scale() > scale_before, "Overview zoom responds to the zoom controls")
	var output := "res://.godot/pixel_studio_tests/large_output.png"
	expect(studio.document.export_png(output) == OK, "Large image exports to PNG")
	var exported := Image.load_from_file(output)
	expect(exported.get_size() == original.get_size() and exported.get_data() == original.get_data(), "PNG export roundtrip is pixel-exact at original dimensions")
	var scene_path := "res://.godot/pixel_studio_tests/large_sprite.tscn"
	expect(studio.document.export_animated_scene(scene_path, &"large_art", true, true) == OK, "Large single-image artwork exports as a native Godot scene")
	var packed: PackedScene = load(scene_path)
	var sprite: AnimatedSprite2D = packed.instantiate()
	var texture := sprite.sprite_frames.get_frame_texture(&"large_art", 0).get_image()
	expect(sprite.sprite_frames.get_frame_count(&"large_art") == 1 and texture.get_size() == original.get_size() and texture.get_data() == original.get_data(), "Reloaded AnimatedSprite2D contains one complete pixel-exact large frame")
	sprite.free()
	studio.document.undo()
	expect(studio.document.width == 32 and studio.document.frames.size() == 1, "Undo restores the artwork from before import")
	studio.document.redo()
	expect(studio.document.frames[0].get_data() == original.get_data(), "Redo restores the complete imported image")
	# Reopening any file resets to Single Image even after explicitly splitting.
	studio.file_action = "import"
	studio.file_selected(path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 128
	studio.import_height.value = 128
	if studio.import_mode.selected == 1 and not studio.import_grid_error:
		studio.import_picker.select_all()
	studio.confirm_import()
	expect(studio.document.frames.size() == 25, "Explicit Sprite Sheet mode still splits a 640px image into chosen cells")
	studio.file_selected(path)
	expect(studio.import_mode.selected == 0, "A new file never inherits a prior sprite-sheet choice")
	studio.import_dialog.hide()
	var large := Image.create(2048, 2048, false, Image.FORMAT_RGBA8)
	expect(studio.document.import_image(large, 2048, 2048) == OK and studio.document.frames.size() == 1, "2048px single-image import is supported")
	var history := Document.new()
	history.reset(8, 8)
	for i in 5:
		history.begin_change()
		history.frames[0].set_pixel(i, 0, Color.RED)
		history.end_change()
	history.trim_history(512)
	expect(history.undo_stack.size() == 2, "History budget drops farthest snapshots rather than growing unbounded")
	history.undo()
	expect(history.frames[0].get_pixel(4, 0).a == 0, "Nearest undo survives history trimming")
	var bounded := Document.new()
	bounded.reset(8, 8)
	for i in 16:
		bounded.add_frame()
	expect(bounded.resize_artwork(2048, 2048, true) == ERR_OUT_OF_MEMORY and bounded.width == 8 and bounded.frames.size() == 17, "Over-budget animation resize is rejected before allocating or changing artwork")
	expect(studio.canvas.ghost == null and studio.canvas.next_ghost == null, "Disabled onion skin does not process large neighboring images")
	studio.document.dirty = false
	studio.queue_free()
	await process_frame
	print("Pixel Studio large PNG import: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
