extends SceneTree
const Studio = preload("res://addons/pixel_studio/studio.gd")
var checks := 0
var failures := 0
func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/sheet-ruler-tests")
	var path := "res://.godot/sheet-ruler-tests/input.png"
	var image := Image.create(384, 256, false, Image.FORMAT_RGBA8)
	for index in 7:
		image.fill_rect(Rect2i((index % 4) * 96 + 10, (index / 4) * 128 + 20, 4, 4), Color.from_hsv(index / 8.0, 1, 1))
	image.save_png(path)
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1200, 800)
	await process_frame
	studio.file_action = "import"
	studio.file_selected(path)
	expect(studio.import_mode.selected == 0, "Import begins as whole image")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_columns.value = 4
	studio.import_rows.value = 2
	expect(studio.import_width.value == 96 and studio.import_height.value == 128, "Grid entry computes rectangular cell sizes")
	expect(studio.import_picker.counts == Vector2i(4, 2) and studio.import_dialog.get_ok_button().disabled, "Grid preview is configured and requires explicit selection")
	if studio.import_mode.selected == 1 and not studio.import_grid_error:
		studio.import_picker.select_all()
	studio.confirm_import()
	expect(studio.document.frames.size() == 8, "Four by two sheet imports eight frames")
	var exact := true
	for index in 8:
		exact = exact and studio.document.frames[index].get_data() == image.get_region(Rect2i((index % 4) * 96, (index / 4) * 128, 96, 128)).get_data()
	expect(exact, "All cells match exact source pixels in row-major order, including transparent last cell")
	studio.document.undo()
	expect(studio.document.width == 32, "Sheet import undoes as one action")
	studio.document.redo()
	expect(studio.document.frames.size() == 8, "Sheet import redo retains all frames")
	studio.file_selected(path)
	expect(studio.import_mode.selected == 0, "Repeat import resets to Single Image")
	studio.import_mode.select(1)
	studio.update_import_mode()
	studio.import_columns.value = 5
	expect(studio.import_dialog.get_ok_button().disabled, "Non-divisible grid is blocked")
	if studio.import_mode.selected == 1 and not studio.import_grid_error:
		studio.import_picker.select_all()
	studio.confirm_import()
	expect(studio.document.frames.size() == 8, "Invalid grid leaves artwork intact")
	studio.import_columns.value = 4
	studio.import_width.value = 48
	studio.import_height.value = 64
	expect(studio.import_columns.value == 8 and studio.import_rows.value == 4 and studio.import_picker.counts == Vector2i(8, 4), "Cell edits update grid and live summary")
	studio.import_dialog.hide()
	for unit in [0.03125, 0.25, 0.5, 1.0, 8.0, 32.0]:
		var step: int = studio.canvas.ruler_step(unit, 64)
		expect(step * unit >= 64 and step >= 1, "Ruler spacing stays readable at scale %s" % unit)
	if "--save-preview" in OS.get_cmdline_user_args():
		root.size = Vector2i(1200, 800)
		studio.document.reset(1536, 1024)
		studio.document.frames[0].fill(Color.WHITE)
		studio.refresh()
		studio.frames_toggle.button_pressed = false
		await process_frame
		await process_frame
		studio.canvas.fit_view()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/sheet-ruler-tests/preview.png")
	studio.free()
	print("Sheet import/rulers: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
