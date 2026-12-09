extends SceneTree

const Document = preload("res://addons/pixel_studio/document.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
const OUTPUT = "res://.godot/scaled-export-test.png"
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
	DirAccess.make_dir_recursive_absolute("res://.godot")
	var doc := Document.new()
	doc.reset(2, 3)
	doc.frames[0].set_pixel(0, 0, Color.RED)
	doc.frames[0].set_pixel(1, 1, Color(0.1, 0.5, 0.8, 0.5))
	doc.add_frame(true)
	doc.frames[1].set_pixel(0, 0, Color.BLUE)
	var original := doc.frames[1].get_data()
	var history_size := doc.undo_stack.size()
	expect(doc.export_png(OUTPUT, false, 8) == OK, "Export enlarged current frame")
	var enlarged := Image.load_from_file(OUTPUT)
	expect(enlarged.get_size() == Vector2i(16, 24), "8x multiplies both output dimensions")
	var exact: bool = true
	for y in enlarged.get_height():
		for x in enlarged.get_width():
			if enlarged.get_pixel(x, y) != doc.frames[1].get_pixel(x / 8, y / 8):
				exact = false
	expect(exact, "Every output pixel matches nearest-neighbor source including alpha")
	expect(doc.frames[1].get_data() == original and doc.width == 2 and doc.height == 3, "Enlargement never resizes source artwork")
	expect(doc.undo_stack.size() == history_size, "Export does not create artwork history")
	expect(doc.dirty, "Single-frame export preserves multi-frame unexported indicator")
	expect(doc.export_png(OUTPUT, true, 4) == OK, "Export enlarged sprite sheet")
	var sheet := Image.load_from_file(OUTPUT)
	expect(sheet.get_size() == Vector2i(16, 12), "Sheet dimensions include frame count and scale")
	expect(sheet.get_pixel(0, 0) == Color.RED and sheet.get_pixel(8, 0) == Color.BLUE, "Scaled sheet preserves frame order and crisp boundaries")
	expect(doc.dirty, "Scaled sharing export keeps original-resolution artwork marked unexported")
	expect(doc.export_png(OUTPUT, false) == OK and Image.load_from_file(OUTPUT).get_size() == Vector2i(2, 3), "Default 1x keeps native export compatibility")
	var saved_bytes := FileAccess.get_file_as_bytes(OUTPUT)
	expect(doc.export_png(OUTPUT, false, 0) == ERR_PARAMETER_RANGE_ERROR and doc.export_png(OUTPUT, false, 33) == ERR_PARAMETER_RANGE_ERROR, "Out-of-range scales are rejected")
	expect(FileAccess.get_file_as_bytes(OUTPUT) == saved_bytes, "Rejected exports preserve existing file")
	doc.width = 2048
	doc.height = 2048
	expect(doc.png_export_error(false, 32) == ERR_OUT_OF_MEMORY, "Oversized export is rejected before allocation")
	var studio := Studio.new()
	root.add_child(studio)
	studio.document.reset(32, 32)
	studio.choose_file("png")
	expect(studio.png_dialog.visible and not studio.file_dialog.visible, "All PNG entry points show export options before choosing file")
	studio.png_mode.select(0)
	studio.png_scale.value = 8
	expect(studio.png_size_label.text == "Output: 256 × 256 pixels", "Output dimensions update live for sharing scale")
	if "--save-preview" in OS.get_cmdline_user_args():
		root.size = Vector2i(1200, 800)
		studio.size = Vector2(1200, 800)
		studio.png_dialog.popup_centered()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/png-export-preview.png")
	studio.png_dialog.hide()
	studio.file_action = "png"
	studio.file_selected(OUTPUT)
	expect(Image.load_from_file(OUTPUT).get_size() == Vector2i(256, 256), "Studio passes selected scale to real PNG export")
	expect(studio.document.width == 32 and studio.document.height == 32, "Studio export preserves working canvas size")
	expect(studio.document.source_path.is_empty(), "A scaled PNG does not rename working artwork")
	studio.document.add_frame(true)
	studio.png_scale.value = 1
	studio.file_selected(OUTPUT)
	expect(studio.document.source_path.is_empty(), "Exporting one animation frame does not rename working artwork")
	studio.png_mode.select(1)
	studio.file_selected(OUTPUT)
	expect(studio.document.source_path == OUTPUT and not studio.document.dirty, "Full-size sheet export names and saves the working artwork")
	studio.document.width = 2048
	studio.document.height = 2048
	studio.png_scale.value = 32
	expect(studio.png_dialog.get_ok_button().disabled and "Too large" in studio.png_size_label.text, "UI prevents oversized exports and explains how to reduce size")
	studio.free()
	DirAccess.remove_absolute(OUTPUT)
	print("PNG scale: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
