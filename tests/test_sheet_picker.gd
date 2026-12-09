extends SceneTree
const Studio = preload("res://addons/pixel_studio/studio.gd")
const Document = preload("res://addons/pixel_studio/document.gd")
var checks := 0
var failures := 0
func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func click(picker: Control, index: int) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = picker.origin + Vector2(picker.region(index).get_center()) * picker.scale_factor
	event.pressed = true
	picker._gui_input(event)
	event.pressed = false
	picker._gui_input(event)
func run() -> void:
	root.size = Vector2i(1200, 800)
	DirAccess.make_dir_recursive_absolute("res://.godot/picker-tests")
	var path := "res://.godot/picker-tests/sheet.png"
	var image := Image.create(100, 68, false, Image.FORMAT_RGBA8)
	for i in 6:
		image.fill_rect(Rect2i(2 + (i % 3) * 32, 2 + (i / 3) * 32, 30, 30), Color.from_hsv(i / 6.0, 0.8, 0.9))
	image.save_png(path)
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1200, 800)
	await process_frame
	studio.file_action = "import"
	studio.file_selected(path)
	await process_frame
	var picker = studio.import_picker
	expect(not picker.show_grid and not studio.import_dialog.get_ok_button().disabled, "Single image opens preview without slicing")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 30
	studio.import_height.value = 30
	studio.import_gap_x.value = 2
	studio.import_gap_y.value = 2
	studio.import_offset_x.value = 2
	studio.import_offset_y.value = 2
	await process_frame
	picker.fit()
	expect(picker.counts == Vector2i(3, 2), "Offsets and gaps produce three by two cells")
	expect(studio.import_dialog.get_ok_button().disabled, "Empty selection cannot import")
	var original: PackedByteArray = studio.document.frames[0].get_data()
	studio.confirm_import()
	expect(studio.document.frames[0].get_data() == original, "Empty selection preserves current artwork")
	expect(picker.hit(picker.origin + Vector2(33, 10) * picker.scale_factor) == -1, "Separation cannot be selected")
	expect(picker.hit(picker.origin + Vector2(0, 10) * picker.scale_factor) == -1, "Margin cannot be selected")
	click(picker, 4)
	click(picker, 0)
	click(picker, 2)
	expect(picker.selected == [4, 0, 2], "Clicks retain selection order")
	var regions: Array[Rect2i] = picker.selected_regions()
	expect(regions[0] == Rect2i(34, 34, 30, 30), "Selected crop includes source offset and spacing")
	expect(picker.selected_regions(1)[0] == picker.region(0), "Row ordering sorts by row")
	expect(picker.selected_regions(2) == [picker.region(0), picker.region(4), picker.region(2)], "Column ordering sorts by column")
	click(picker, 0)
	expect(picker.selected == [4, 2], "Clicking a selected cell removes it")
	click(picker, 0)
	studio.confirm_import()
	expect(studio.document.frames.size() == 3 and studio.document.width == 30, "Only selected cells are imported")
	var exact := true
	for i in 3:
		exact = exact and studio.document.frames[i].get_data() == image.get_region(picker.selected_regions()[i]).get_data()
	expect(exact, "Selected frames preserve exact source pixels in requested order")
	studio.document.undo()
	expect(studio.document.frames[0].get_data() == original, "Selection import is one undo action")
	studio.document.redo()
	expect(studio.document.frames.size() == 3, "Selection import redo restores selected frames")
	studio.file_selected(path)
	expect(picker.selected.is_empty() and studio.import_gap_x.value == 0 and studio.import_mode.selected == 0, "New file resets mode, selection and spacing")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_columns.value = 3
	expect(studio.import_grid_error, "Nondivisible count does not silently crop")
	studio.import_width.value = 30
	studio.import_height.value = 30
	picker.select_all()
	expect(picker.selected.size() == 6, "Select All selects current grid")
	studio.import_offset_x.value = 1
	expect(picker.selected.is_empty(), "Layout change clears stale selection")
	var doc := Document.new()
	var invalid: Array[Rect2i] = [Rect2i(99, 0, 30, 30)]
	expect(doc.import_regions(image, invalid) != OK and doc.width == 32, "Out-of-bounds regions are rejected without mutation")
	invalid = [Rect2i(0, 0, 30, 30), Rect2i(0, 0, 10, 10)]
	expect(doc.import_regions(image, invalid) != OK, "Mixed frame dimensions are rejected")
	studio.import_dialog.hide()
	expect(studio.document.frames.size() == 3, "Cancel leaves document unchanged")
	# Dragging paints a selection once per cell and releasing outside stops it.
	picker.select_none()
	picker.visited.clear()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = picker.origin + Vector2(picker.region(0).get_center()) * picker.scale_factor
	picker._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = picker.origin + Vector2(picker.region(1).get_center()) * picker.scale_factor
	picker._gui_input(motion)
	picker._gui_input(motion)
	expect(picker.selected == [0, 1], "Dragging selects each visited cell only once")
	press.pressed = false
	picker._input(press)
	motion.position = picker.origin + Vector2(picker.region(2).get_center()) * picker.scale_factor
	picker._gui_input(motion)
	expect(picker.selected == [0, 1] and not picker.dragging, "Release outside ends frame selection")
	var anchor := Vector2(100, 100)
	var before: Vector2 = (anchor - picker.origin) / picker.scale_factor
	picker.zoom(1.25, anchor)
	expect(before.distance_to((anchor - picker.origin) / picker.scale_factor) < 0.001, "Preview zoom preserves source point beneath cursor")
	picker.configure(Vector2i.ONE, Vector2i(512, 2), Vector2i.ZERO, Vector2i.ZERO, true)
	picker.select_all()
	expect(picker.selected.is_empty(), "Select All guards grids over the 512 frame limit")
	picker.visited.clear()
	picker.drag_add = true
	for i in 513: picker.choose(i)
	expect(picker.selected.size() == 512, "Manual selection enforces frame count limit")
	# Render a representative selection preview with the native dialog layout.
	studio.file_selected(path)
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_width.value = 30
	studio.import_height.value = 30
	studio.import_gap_x.value = 2
	studio.import_gap_y.value = 2
	studio.import_offset_x.value = 2
	studio.import_offset_y.value = 2
	for i in [0, 1, 3]: click(picker, i)
	for frame in 5: await process_frame
	# Native layout: a grouped sidebar and zoom controls over the preview.
	expect(studio.import_width.get_parent() == studio.import_height.get_parent() and studio.import_width.suffix == "px", "Size uses one vertically stacked pixel pair")
	expect(studio.import_gap_x.get_parent() == studio.import_gap_y.get_parent() and studio.import_offset_x.get_parent() == studio.import_offset_y.get_parent(), "Separation and Offset use grouped pairs")
	expect(not studio.import_info.visible and not studio.import_hint.visible, "Normal dialog has no filename or redundant status rows")
	expect(studio.import_dialog.title.begins_with("Select Frames") and "sheet.png" in studio.import_dialog.title, "Native window title identifies operation and file")
	var zoom_bar: Control = studio.import_zoom_label.get_parent()
	expect(zoom_bar.get_parent() == picker.get_parent() and zoom_bar.position.y < 20, "Zoom toolbar floats inside preview")
	picker.zoom(1.25)
	expect(studio.import_zoom_label.text == "%.1f %%" % (picker.scale_factor * 100), "Zoom readout tracks view scale")
	var source_bytes: PackedByteArray = studio.document.frames[0].get_data()
	var chosen: Array[int] = picker.selected.duplicate()
	studio.toggle_import_settings()
	for frame in 3: await process_frame
	expect(not studio.import_settings.visible and studio.import_settings_toggle.tooltip_text == "Show Settings", "Settings can collapse using native toolbar affordance")
	studio.toggle_import_settings()
	for frame in 3: await process_frame
	expect(studio.import_settings.visible and picker.selected == chosen and studio.document.frames[0].get_data() == source_bytes, "Restoring settings preserves frame selection and artwork")
	if "--save-preview" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/picker-tests/preview.png")
	expect(studio.import_dialog.size.x <= 1200 and studio.import_dialog.size.y <= 800, "Picker fits desktop viewport")
	root.size = Vector2i(800, 600)
	studio.import_dialog.popup_centered_clamped(Vector2i(1000, 650), 0.9)
	for frame in 5: await process_frame
	expect(studio.import_dialog.size.x <= 800 and studio.import_dialog.size.y <= 600, "Picker fits compact viewport")
	studio.free()
	print("Visual sheet picker: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
