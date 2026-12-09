extends SceneTree
const Document = preload("res://addons/pixel_studio/document.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
const AtomicFile = preload("res://addons/pixel_studio/atomic_file.gd")
const DIR = "res://.godot/project-workflows/"
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var transaction := Document.new()
	transaction.begin_change(true)
	transaction.frames[0].set_pixel(1, 1, Color.RED)
	transaction.set_animation_settings("combined", false, false)
	expect(not transaction.pending.is_empty() and transaction.undo_stack.is_empty(), "Metadata respects an existing transaction instead of closing it early")
	transaction.end_change()
	transaction.undo()
	expect(transaction.animation_name == "pixel_art" and transaction.frames[0].get_pixel(1, 1).a == 0, "A combined pixel and settings transaction undoes together")
	var doc := Document.new()
	doc.set_fps(12)
	doc.undo()
	expect(doc.fps == 8 and not doc.dirty, "FPS metadata is undoable and returns to clean state")
	doc.set_animation_settings("walk", false, false)
	expect(doc.dirty and doc.undo_stack.size() == 1, "Animation metadata is an undoable unsaved change")
	doc.undo()
	expect(doc.animation_name == "pixel_art" and doc.loop and doc.autoplay and not doc.dirty, "Undo metadata restores values and clean state")
	doc.redo()
	doc.mark_exported()
	doc.set_animation_settings("run", true, true)
	doc.undo()
	expect(not doc.dirty and doc.animation_name == "walk" and not doc.loop, "Undo returns to the saved metadata revision")
	doc.redo()
	expect(doc.dirty and doc.animation_name == "run", "Redo restores changed metadata")
	var count: int = doc.undo_stack.size()
	doc.set_animation_settings("r", true, true, "name:1")
	doc.set_animation_settings("ru", true, true, "name:1")
	doc.set_animation_settings("running", true, true, "name:1")
	expect(doc.undo_stack.size() == count + 1, "Typing a name merges into one document history action")
	doc.undo()
	expect(doc.animation_name == "run", "Undo name edit restores full previous name")
	doc.mark_exported()
	count = doc.undo_stack.size()
	doc.set_animation_settings("x", true, true, "name:2")
	doc.set_animation_settings("run", true, true, "name:2")
	expect(doc.undo_stack.size() == count and not doc.dirty, "Canceling a name edit restores clean state without no-op history")
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	doc.import_image(image, 8, 8, "res://first.png")
	doc.set_source_path("res://first-saved.png")
	doc.mark_exported()
	doc.begin_change(true)
	doc.frames[0].set_pixel(0, 0, Color.BLUE)
	doc.end_change()
	doc.set_source_path("res://renamed.png")
	doc.undo()
	expect(doc.source_path == "res://renamed.png" and not doc.dirty, "Save As identity survives pixel undo")
	doc.import_image(image, 8, 8, "res://second.png")
	doc.undo()
	expect(doc.source_path == "res://renamed.png", "Undo import restores previous document identity")
	doc.redo()
	expect(doc.source_path == "res://second.png", "Redo import restores imported identity")
	doc.reset(16, 16)
	expect(doc.source_path.is_empty(), "New sprite starts untitled")
	doc.undo()
	expect(doc.source_path == "res://second.png", "Undo New restores previous source path")
	doc.dirty = true
	expect(doc.export_png(DIR + "share.png", true, 8) == OK and doc.dirty, "Sharing export retains unsaved original-resolution state")
	expect(doc.export_png(DIR + "original.png", true, 1) == OK and not doc.dirty, "Original-size export records clean revision")
	var sentinels: Array[String] = [DIR + "safe.png.tmp", DIR + "safe.tscn.tmp.tscn", DIR + "safe.gif.tmp"]
	for filename in sentinels:
		var file := FileAccess.open(filename, FileAccess.WRITE)
		file.store_string("UNRELATED SIBLING")
		file.close()
	expect(doc.export_png(DIR + "safe.png") == OK and doc.export_animated_scene(DIR + "safe.tscn", &"walk", true, true) == OK and doc.export_gif(DIR + "safe.gif") == OK, "PNG, scene, and GIF export with unique temporary filenames")
	var preserved: bool = true
	for filename in sentinels:
		preserved = preserved and FileAccess.get_file_as_string(filename) == "UNRELATED SIBLING"
		DirAccess.remove_absolute(filename)
	expect(preserved, "Exports never overwrite an unrelated predictable temporary sibling")
	expect(AtomicFile.temporary_path(DIR + "x.png") != AtomicFile.temporary_path(DIR + "x.png"), "Temporary reservations have distinct names")
	expect(Document.inspect_png(DIR + "safe.png").error == OK, "Valid PNG passes bounded import preflight")
	var huge := FileAccess.get_file_as_bytes(DIR + "safe.png")
	for offset in [16, 20]:
		huge[offset] = 0
		huge[offset + 1] = 1
		huge[offset + 2] = 0
		huge[offset + 3] = 0
	var huge_file := FileAccess.open(DIR + "huge.png", FileAccess.WRITE)
	huge_file.store_buffer(huge)
	huge_file.close()
	expect(Document.inspect_png(DIR + "huge.png").error == ERR_OUT_OF_MEMORY, "Oversized PNG is rejected before image allocation")
	var studio := Studio.new()
	root.add_child(studio)
	root.size = Vector2i(960, 640)
	studio.size = Vector2(960, 640)
	await process_frame
	var original_pixels := studio.document.frames[0].get_data()
	studio.file_action = "import"
	studio.file_selected(DIR + "huge.png")
	expect(studio.document.frames[0].get_data() == original_pixels and not studio.import_dialog.visible, "Rejected oversized import preserves active work without opening split dialog")
	studio.document.mark_exported()
	studio.loop_toggle.button_pressed = false
	expect(studio.document.dirty and not studio.document.loop, "Loop toggle participates in document state")
	studio.document.undo()
	expect(studio.loop_toggle.button_pressed and not studio.document.dirty, "Undo updates native metadata controls")
	studio.animation_name.grab_focus()
	studio.animation_name.text = "jump"
	studio.animation_name.text_changed.emit("jump")
	expect(studio.document.animation_name == "jump" and studio.document.dirty, "Name editing tracks unsaved metadata")
	studio.canvas.grab_focus()
	studio.artwork_history(false)
	expect(studio.animation_name.text == "pixel_art", "Document undo restores name field")
	studio.palette_panel.store.palettes = [{"name": "W".repeat(64), "colors": [Color.RED]}]
	studio.palette_panel.refresh()
	await process_frame
	await process_frame
	expect(studio.get_combined_minimum_size().x <= 960, "Long valid palette names do not enlarge the native workbench")
	studio.select_tool("Select")
	studio.canvas.selection.rectangle(studio.document.frames[0], Vector2i(2, 2), Vector2i(3, 3))
	studio.palette_panel.grids[0].get_child(0).grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_M
	key.pressed = true
	root.push_input(key)
	await process_frame
	expect(studio.canvas.has_focus(), "Tool hotkey transfers focus from palette to canvas")
	key = InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	root.push_input(key)
	await process_frame
	expect(studio.canvas.selection.bounds.position == Vector2i(3, 2), "Arrow nudge works after switching tool from palette focus")
	studio.show_resize()
	studio.resize_lock.button_pressed = false
	studio.resize_width.get_line_edit().grab_focus()
	studio.resize_width.get_line_edit().text = "47"
	studio.apply_resize()
	expect(studio.document.width == 47, "Confirm resize applies pending native SpinBox text")
	studio.free()
	print("Project workflows: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
