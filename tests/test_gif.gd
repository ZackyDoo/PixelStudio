extends SceneTree

const Document = preload("res://addons/pixel_studio/document.gd")
const Gif = preload("res://addons/pixel_studio/gif_encoder.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
const DIR = "res://.godot/gif-tests/"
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
	var doc := Document.new()
	doc.reset(8, 8)
	doc.frames[0].set_pixel(0, 0, Color.RED)
	doc.add_frame(false)
	doc.frames[1].set_pixel(7, 7, Color.BLUE)
	doc.add_frame(false)
	doc.frames[2].set_pixel(3, 3, Color(0.2, 0.6, 0.9, 0.4))
	doc.frames[2].set_pixel(4, 4, Color(0.7, 0.1, 0.4, 0.8))
	doc.add_frame(false)
	doc.fps = 8
	var sources: Array = []
	for index in doc.frames.size():
		doc.frames[index].save_png(DIR + "frame%d.png" % index)
		sources.append(doc.frames[index].get_data())
	var history := doc.undo_stack.size()
	expect(doc.export_gif(DIR + "loop.gif", true, 4) == OK, "Animated GIF export succeeds")
	expect(doc.dirty, "Sharing GIF preserves original-artwork export indicator")
	expect(FileAccess.get_file_as_bytes(DIR + "loop.gif").slice(0, 6).get_string_from_ascii() == "GIF89a", "Output uses GIF89a header")
	var preserved: bool = true
	for index in doc.frames.size():
		preserved = preserved and doc.frames[index].get_data() == sources[index]
	expect(preserved and doc.width == 8 and doc.height == 8 and doc.undo_stack.size() == history, "GIF leaves original pixels, dimensions, and history unchanged")
	expect(doc.export_gif(DIR + "once.gif", false, 1) == OK, "Play-once export succeeds")
	expect(doc.export_png(DIR + "sheet.png", true, 4) == OK, "Same animation exports as scaled PNG sheet")
	var noise := Document.new()
	noise.reset(96, 80)
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	for y in 80:
		for x in 96:
			var value: int = rng.randi_range(0, 249)
			noise.frames[0].set_pixel(x, y, Color8((value * 13) % 256, (value * 67) % 256, (value * 107) % 256))
	noise.frames[0].save_png(DIR + "noise.png")
	expect(noise.export_gif(DIR + "noise.gif", true, 1) == OK, "Noisy color data exercises dictionary resets and sub-blocks")
	var gradient := Document.new()
	gradient.reset(32, 32)
	for y in 32:
		for x in 32:
			gradient.frames[0].set_pixel(x, y, Color8(x * 8, y * 8, ((x + y) * 7) % 256))
	var indexed := Gif.indexed(gradient.frames[0], 1)
	expect(indexed.quantized and indexed.pixels.size() == 1024, "More than 255 opaque colors are reduced deterministically")
	gradient.frames[0].save_png(DIR + "gradient.png")
	expect(gradient.export_gif(DIR + "gradient.gif") == OK, "High-color image exports with reduced palette")
	expect(Gif.validate(2048, 2048, 128, 32) != OK and Gif.validate(2048, 1, 1, 32) != OK, "Invalid GIF dimensions and excessive animation allocation rejected")
	doc.dirty = true
	expect(doc.export_gif(DIR + "missing/out.gif") != OK and doc.dirty, "Failed file write preserves unexported indicator")
	var old := FileAccess.get_file_as_bytes(DIR + "loop.gif")
	expect(doc.export_gif(DIR + "loop.gif", true, 0) != OK and FileAccess.get_file_as_bytes(DIR + "loop.gif") == old, "Invalid export cannot overwrite existing GIF")
	var studio := Studio.new()
	root.add_child(studio)
	root.size = Vector2i(1400, 900)
	studio.size = Vector2(1400, 900)
	await process_frame
	studio.png_mode.select(2)
	studio.png_scale.value = 4
	studio.fps_spin.value = 12
	studio.loop_toggle.button_pressed = false
	studio.choose_file("png")
	expect(studio.png_dialog.visible and "12 FPS" in studio.png_size_label.text and "Play once" in studio.png_size_label.text, "GIF options show playback settings and dimensions")
	if "--save-preview" in OS.get_cmdline_user_args():
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(DIR + "dialog.png")
	studio.png_dialog.hide()
	studio.choose_file("png", true)
	expect(studio.file_action == "gif" and studio.file_dialog.current_file == "animation.gif" and "*.gif" in studio.file_dialog.filters[0], "Native file dialog routes GIF extension and format")
	studio.file_dialog.hide()
	studio.file_selected(DIR + "studio.gif")
	expect(FileAccess.file_exists(DIR + "studio.gif"), "Studio writes a real GIF via export UI")
	studio.free()
	print("GIF export: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
