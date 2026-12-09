extends SceneTree
const Slicer = preload("res://addons/pixel_studio/sheet_slicer.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
var checks := 0
var failures := 0
func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func estimate(image: Image) -> Vector2i:
	var job := Slicer.new()
	job.source = image
	job.run()
	return job.counts
func _initialize() -> void: call_deferred("run")
func wait_scan(studio: Control) -> void:
	var timeout: int = Time.get_ticks_msec() + 15000
	while studio.import_slice_task != -1 and Time.get_ticks_msec() < timeout:
		studio.poll_import_slice()
		await process_frame
	expect(studio.import_slice_task == -1, "Background scan completes")
func run() -> void:
	root.size = Vector2i(1200, 800)
	var sheet := Image.create(96, 64, false, Image.FORMAT_RGBA8)
	for i in 6:
		sheet.fill_rect(Rect2i((i % 3) * 32 + 5, (i / 3) * 32 + 4, 22, 24), Color.from_hsv(i / 6.0, 0.8, 0.9))
	expect(estimate(sheet) == Vector2i(3, 2), "Transparent gaps detect a three by two grid")
	var hidden := sheet.duplicate()
	hidden.set_pixel(0, 0, Color(1, 0, 1, 0))
	expect(estimate(hidden) == Vector2i(3, 2), "Hidden transparent RGB does not change grid detection")
	var opaque := Image.create(96, 64, false, Image.FORMAT_RGB8)
	opaque.fill(Color.WHITE)
	for i in 6:
		opaque.fill_rect(Rect2i((i % 3) * 32 + 5, (i / 3) * 32 + 4, 22, 24), Color.BLUE)
	opaque.set_pixel(1, 1, Color(0.99, 0.99, 0.99))
	expect(estimate(opaque) == Vector2i(3, 2), "Flat opaque background and slight color noise are ignored")
	expect(estimate(Image.create(64, 64, false, Image.FORMAT_RGBA8)) == Vector2i.ZERO, "Empty transparent image has no fabricated grid")
	var uniform := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	uniform.fill(Color.RED)
	expect(estimate(uniform) == Vector2i.ZERO, "Uniform opaque image has no fabricated grid")
	var single := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	single.fill_rect(Rect2i(8, 4, 32, 24), Color.GREEN)
	expect(estimate(single) == Vector2i.ONE, "One isolated sprite stays one frame")
	var row := Image.create(96, 32, false, Image.FORMAT_RGBA8)
	row.blit_rect(sheet, Rect2i(0, 0, 96, 32), Vector2i.ZERO)
	expect(estimate(row) == Vector2i(3, 1), "Horizontal strips detect one row")
	var column := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	column.blit_rect(sheet, Rect2i(0, 0, 32, 64), Vector2i.ZERO)
	expect(estimate(column) == Vector2i(1, 2), "Vertical strips detect one column")
	var cancelled := Slicer.new()
	cancelled.source = sheet
	cancelled.cancel()
	cancelled.run()
	expect(cancelled.counts == Vector2i.ZERO, "Cancelled worker does not publish a grid")
	DirAccess.make_dir_recursive_absolute("res://.godot/auto-slice-tests")
	var path := "res://.godot/auto-slice-tests/sheet.png"
	sheet.save_png(path)
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1200, 800)
	await process_frame
	studio.file_action = "import"
	studio.file_selected(path)
	expect(studio.import_auto_slice.disabled, "Auto Slice is disabled for Single Image")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 16
	studio.import_height.value = 16
	studio.import_gap_x.value = 2
	studio.import_offset_x.value = 1
	studio.import_picker.select_all()
	var original: PackedByteArray = studio.document.frames[0].get_data()
	studio.import_auto_slice.pressed.emit()
	expect(studio.import_slice_task != -1 and studio.import_auto_slice.disabled, "Native button starts a background scan and prevents duplicate jobs")
	await wait_scan(studio)
	expect(studio.import_picker.counts == Vector2i(3, 2) and studio.import_width.value == 32 and studio.import_height.value == 32, "Auto Slice updates preview and dimensions together")
	expect(studio.import_gap_x.value == 0 and studio.import_offset_x.value == 0, "Auto Slice resets manual separation and offset")
	expect(studio.import_picker.selected.is_empty() and studio.import_dialog.get_ok_button().disabled, "Detected frames require review and explicit selection")
	expect(studio.document.frames[0].get_data() == original, "Auto Slice never changes artwork or history")
	studio.import_picker.select_all()
	studio.auto_slice_import()
	await wait_scan(studio)
	expect(studio.import_picker.selected.is_empty(), "Repeated Auto Slice clears selection even for unchanged layout")
	studio.import_picker.select_all()
	studio.confirm_import()
	expect(studio.document.frames.size() == 6 and studio.document.width == 32, "Detected grid imports six selected frames")
	var exact := true
	for i in 6:
		exact = exact and studio.document.frames[i].get_data() == sheet.get_region(Rect2i((i % 3) * 32, (i / 3) * 32, 32, 32)).get_data()
	expect(exact, "Auto-sliced import preserves exact cell pixels and padding")
	studio.document.undo()
	expect(studio.document.frames.size() == 1 and studio.document.frames[0].get_data() == original, "Detected-frame import is one undo action")
	studio.file_selected(path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 16
	studio.auto_slice_import()
	studio.import_width.value = 24
	await wait_scan(studio)
	expect(studio.import_width.value == 24, "Manual settings changes invalidate in-flight results")
	studio.auto_slice_import()
	studio.import_dialog.hide()
	await wait_scan(studio)
	expect(studio.document.frames.size() == 1 and not studio.import_dialog.visible, "Closing picker cancels pending automatic changes")
	# A new file invalidates the old worker result, even if it completes quickly.
	studio.file_selected(path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.auto_slice_import()
	studio.file_selected(path)
	await wait_scan(studio)
	expect(studio.import_mode.selected == 0 and not studio.import_picker.show_grid, "New file cannot receive stale Auto Slice results")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 16
	studio.auto_slice_import()
	studio.import_picker.select_all()
	await wait_scan(studio)
	expect(studio.import_width.value == 16 and not studio.import_picker.selected.is_empty(), "Manual selection cancels pending automatic changes")
	# Exercise the background path with an actual 8192-pixel-wide sheet.
	var large := Image.create(8192, 1024, false, Image.FORMAT_RGBA8)
	for i in 32:
		large.fill_rect(Rect2i((i % 16) * 512 + 24, (i / 16) * 512 + 24, 464, 464), Color.BLUE)
	var large_path := "res://.godot/auto-slice-tests/large.png"
	large.save_png(large_path)
	studio.file_selected(large_path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	var start: int = Time.get_ticks_msec()
	studio.auto_slice_import()
	await wait_scan(studio)
	expect(studio.import_picker.counts == Vector2i(16, 2) and studio.import_width.value == 512, "Large source is detected from original pixels rather than reduced preview")
	print("8192 x 1024 Auto Slice elapsed: %d ms" % (Time.get_ticks_msec() - start))
	# Failure keeps manually configured grid and selection, instead of guessing 4x4.
	var blank_path := "res://.godot/auto-slice-tests/blank.png"
	uniform.save_png(blank_path)
	studio.file_selected(blank_path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 16
	studio.import_height.value = 16
	studio.import_picker.select_all()
	var selected: Array[int] = studio.import_picker.selected.duplicate()
	studio.auto_slice_import()
	await wait_scan(studio)
	expect(studio.import_width.value == 16 and studio.import_picker.selected == selected and "No separate sprites" in studio.import_hint.text, "Inconclusive image preserves manual settings and selection")
	var uneven := Image.create(100, 64, false, Image.FORMAT_RGBA8)
	uneven.blit_rect(sheet, Rect2i(0, 0, 96, 64), Vector2i.ZERO)
	var uneven_path := "res://.godot/auto-slice-tests/uneven.png"
	uneven.save_png(uneven_path)
	studio.file_selected(uneven_path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 20
	studio.import_height.value = 16
	studio.import_picker.select_all()
	selected = studio.import_picker.selected.duplicate()
	studio.auto_slice_import()
	await wait_scan(studio)
	expect(studio.import_width.value == 20 and studio.import_picker.selected == selected and "No supported uniform grid" in studio.import_hint.text, "Unequal automatic divisions preserve manual grid instead of clipping cells")
	# Cancellation on unload joins the worker without leaving a task behind.
	studio.auto_slice_import()
	studio.free()
	expect(not is_instance_valid(studio), "Addon unload safely joins outstanding scan")
	print("Auto Slice: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
