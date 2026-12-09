extends SceneTree

const Studio = preload("res://addons/pixel_studio/studio.gd")
const Document = preload("res://addons/pixel_studio/document.gd")
const FrameCache = preload("res://addons/pixel_studio/frame_cache.gd")
const AtomicFile = preload("res://addons/pixel_studio/atomic_file.gd")
const Selection = preload("res://addons/pixel_studio/selection.gd")
const DIR = "res://.godot/demo-tests/"
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func reference_fill(image: Image, point: Vector2i, color: Color) -> void:
	var original := image.get_pixelv(point)
	if color == original:
		return
	var pending: Array[Vector2i] = [point]
	image.set_pixelv(point, color)
	while not pending.is_empty():
		var p: Vector2i = pending.pop_back()
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p + direction
			if Rect2i(Vector2i.ZERO, image.get_size()).has_point(q) and image.get_pixelv(q) == original:
				image.set_pixelv(q, color)
				pending.append(q)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var document := Document.new()
	document.begin_change(true)
	document.frames[0].set_pixel(1, 1, Color.RED)
	document.end_change()
	document.undo()
	document.dirty = false
	document.begin_change(true)
	document.flood(Vector2i.ZERO, Color.TRANSPARENT)
	document.end_change()
	expect(document.undo_stack.is_empty() and document.redo_stack.size() == 1 and not document.dirty, "No-op fill preserves redo history and clean state")
	document.begin_change(true)
	document.frames[0].set_pixel(2, 2, document.frames[0].get_pixel(2, 2))
	document.end_change()
	expect(document.undo_stack.is_empty() and document.pending.is_empty(), "No-op stroke creates no history and releases snapshot")
	var rng := RandomNumberGenerator.new()
	rng.seed = 19091
	var exact: bool = true
	for trial in 40:
		var size := Vector2i(1 if trial == 0 else 23, 1 if trial == 1 else 19)
		document.reset(size.x, size.y)
		for y in size.y:
			for x in size.x:
				var value: int = rng.randi_range(0, 4)
				document.frames[0].set_pixel(x, y, Color8(value * 50, value * 20, 255 - value * 30, 50 + value * 40))
		var reference: Image = document.frames[0].duplicate()
		var point := Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))
		var color := Color8(3, 71, 194, 127)
		reference_fill(reference, point, color)
		document.flood(point, color)
		exact = exact and reference.get_data() == document.frames[0].get_data()
	expect(exact, "Scanline fill is exact against reference on 40 fragmented RGBA fixtures, including single-row/column images")
	var before := document.frames[0].get_data()
	document.flood(Vector2i(-1, 0), Color.RED)
	document.flood(Vector2i(document.width, 0), Color.RED)
	expect(document.frames[0].get_data() == before, "Out-of-bounds fill is harmless")
	var source := Image.create(640, 320, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var second := source.duplicate()
	var frames: Array[Image] = [source, second]
	var cache := FrameCache.new()
	cache.sync(frames)
	var thumb := cache.thumbnail(0)
	var full := cache.texture(0)
	expect(thumb.get_size() == Vector2(64, 32), "Timeline uses bounded aspect-preserving thumbnails")
	expect(cache.thumbnail(0) == thumb and cache.texture(0) == full, "Repeated cache reads reuse textures")
	var other := cache.texture(1)
	source.set_pixel(0, 0, Color.BLUE)
	cache.invalidate(0)
	expect(cache.entries[second.get_instance_id()].texture_dirty == false, "Single-frame edit leaves other preview textures clean")
	expect(cache.texture(0) == full and cache.thumbnail(0) == thumb and cache.texture(1) == other, "Refreshing an edited frame updates existing GPU resources")
	frames.assign([second])
	cache.sync(frames)
	expect(cache.entries.size() == 1 and not cache.entries.has(source.get_instance_id()), "Removed frames release cache entries")
	var selection := Selection.new()
	source.fill(Color.TRANSPARENT)
	source.set_pixel(2, 2, Color.RED)
	source.set_pixel(20, 20, Color.GREEN)
	selection.rectangle(source, Vector2i(2, 2), Vector2i(4, 4))
	selection.begin_move()
	selection.set_offset(Vector2i(4, 4))
	var first_preview := selection.preview()
	selection.set_offset(Vector2i(8, 8))
	var next_preview := selection.preview()
	expect(first_preview == next_preview, "Selection preview image is reused across drag updates")
	expect(next_preview.get_pixel(6, 6).a == 0 and next_preview.get_pixel(10, 10) == Color.RED and next_preview.get_pixel(20, 20) == Color.GREEN, "Incremental selection restores old preview location and preserves unrelated pixels")
	selection.set_offset(Vector2i.ZERO)
	expect(selection.preview().get_data() == source.get_data(), "Returning drag to origin exactly restores source preview")
	var destination := DIR + "atomic.png"
	expect(AtomicFile.save_png(source, destination) == OK, "Atomic PNG export succeeds")
	var saved := FileAccess.get_file_as_bytes(destination)
	expect(AtomicFile.commit(DIR + "nonexistent.tmp", destination) != OK and FileAccess.get_file_as_bytes(destination) == saved, "Failed commit cannot overwrite an existing PNG")
	expect(not FileAccess.file_exists(destination + ".tmp"), "Successful PNG export leaves no temporary file")
	var backup_left: bool = false
	for filename in DirAccess.get_files_at(DIR):
		backup_left = backup_left or filename.begins_with("atomic.png.tmp-backup-")
	expect(not backup_left, "Successful file replacement cleans its recovery backup")
	var studio := Studio.new()
	root.add_child(studio)
	studio.set_process(false)
	root.size = Vector2i(1200, 800)
	studio.size = Vector2(1200, 800)
	await process_frame
	expect(studio.frame_actions.undo.disabled and studio.frame_actions.redo.disabled and studio.frame_actions.delete.disabled, "Native history and delete controls reflect empty history and single-frame limit")
	studio.select_tool("Eraser")
	var erase := InputEventMouseButton.new()
	erase.pressed = true
	erase.button_index = MOUSE_BUTTON_LEFT
	erase.position = studio.canvas.canvas_rect().position + Vector2(2.5, 2.5) * studio.canvas.pixel_scale()
	studio.canvas._gui_input(erase)
	studio.canvas.finish_stroke()
	expect(studio.document.undo_stack.is_empty() and not studio.document.dirty, "Erasing transparent canvas through actual input remains a no-op")
	studio.select_tool("Pencil")
	studio.document.reset(16, 16)
	studio.document.add_frame()
	studio.document.add_frame()
	studio.document.current = 0
	studio.refresh()
	expect(studio.frame_actions.left.disabled and not studio.frame_actions.right.disabled and not studio.frame_actions.delete.disabled, "Frame controls track selection bounds")
	studio.preview_index = 0
	studio.elapsed = 0
	studio.document.fps = 8
	studio.loop_toggle.button_pressed = true
	studio._process(0.14)
	expect(studio.preview_index == 1 and is_equal_approx(studio.elapsed, 0.015), "Preview preserves fractional frame timing")
	studio._process(0.3)
	expect(studio.preview_index == 0 and is_equal_approx(studio.elapsed, 0.065), "Preview catches up correctly after a slow frame")
	var frame_texture := studio.preview.image_texture
	studio._process(3.0 / 8.0)
	expect(studio.preview.image_texture == frame_texture, "A complete animation cycle reuses its frame texture")
	studio.inspector_tabs.current_tab = 1
	var index: int = studio.preview_index
	studio._process(1.0)
	expect(studio.preview_index == index, "Hidden preview performs no playback work")
	studio.inspector_tabs.current_tab = 0
	studio.elapsed = 0
	studio.preview_index = 1
	studio.loop_toggle.button_pressed = false
	studio._process(0.13)
	expect(studio.preview_index == 2 and not studio.playing and not studio.play_button.button_pressed, "Non-looping preview stops at last frame and updates play control")
	studio.play_button.button_pressed = true
	expect(studio.playing and studio.preview_index == 0 and studio.elapsed == 0, "Play after completion restarts from first frame")
	var swatch: Control = studio.palette_panel.grids[0].get_child(0)
	var section_id: int = studio.palette_panel.sections.get_child(0).get_instance_id()
	studio.palette_panel.choose_swatch(0, 0, false)
	studio.palette_panel.choose_swatch(0, 1, true)
	expect(studio.palette_panel.grids[0].get_child(0) == swatch and studio.palette_panel.sections.get_child(0).get_instance_id() == section_id, "Color picking retains palette controls instead of rebuilding them")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	swatch._gui_input(click)
	expect(swatch.has_focus(), "Palette picking preserves keyboard focus")
	expect(studio.inspector_tabs.get_tab_control(0) is ScrollContainer and studio.brush_controls is HFlowContainer, "Inspector scrolls and brush controls wrap using native Godot containers")
	studio.document.current = 1
	studio.refresh()
	studio.canvas.onion = true
	var red_ghost: ImageTexture = studio.canvas.ghost
	var blue_ghost: ImageTexture = studio.canvas.next_ghost
	studio.document.begin_change(true)
	studio.document.frames[1].set_pixel(0, 0, Color.MAGENTA)
	studio.document.end_change()
	expect(studio.canvas.ghost == red_ghost and studio.canvas.next_ghost == blue_ghost, "Editing current frame reuses unchanged neighboring onion guides")
	expect(studio.canvas.texture == studio.frame_cache.texture(1), "Canvas and preview share the current frame GPU resource")
	if "--save-preview" in OS.get_cmdline_user_args():
		root.size = Vector2i(960, 640)
		studio.size = Vector2(960, 640)
		studio.inspector_tabs.current_tab = 0
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		expect(studio.size.x <= 960 and studio.size.y <= 640, "Native workbench fits a smaller demo window")
		root.get_texture().get_image().save_png(DIR + "compact.png")
	studio.free()
	print("Demo readiness: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
