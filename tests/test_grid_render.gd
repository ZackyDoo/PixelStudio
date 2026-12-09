extends SceneTree
## Run with a rendering driver, without --headless.
const Document = preload("res://addons/pixel_studio/document.gd")
const Canvas = preload("res://addons/pixel_studio/canvas.gd")
var failures := 0
var checks := 0
var canvas: Canvas
var viewport: SubViewport

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run")

func pixels() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func contrast(on: Image, off: Image, boundary: Vector2i) -> float:
	var difference := 0.0
	for dx in range(-2, 3):
		var a := on.get_pixelv(boundary + Vector2i(dx, 0))
		var b := off.get_pixelv(boundary + Vector2i(dx, 0))
		difference = maxf(difference, absf(a.r - b.r))
	return difference

func run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(400, 400)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas = Canvas.new()
	var doc := Document.new()
	doc.reset(32, 32)
	canvas.document = doc
	viewport.add_child(canvas)
	canvas.size = Vector2(400, 400)
	var preview := Image.create(800, 1200, false, Image.FORMAT_RGBA8)
	var row := 0
	for background in [Color.BLACK, Color.WHITE, Color.TRANSPARENT]:
		doc.frames[0].fill(background)
		canvas.refresh()
		canvas.show_grid = false
		canvas.queue_redraw()
		var off: Image = await pixels()
		canvas.show_grid = true
		canvas.queue_redraw()
		var on: Image = await pixels()
		var rect := canvas.canvas_rect()
		var unit := canvas.pixel_scale()
		var minor := Vector2i(rect.position + Vector2(7 * unit, 6.5 * unit))
		var major := Vector2i(rect.position + Vector2(8 * unit, 6.5 * unit))
		var center := Vector2i(rect.position + Vector2(7.5 * unit, 6.5 * unit))
		expect(contrast(on, off, minor) > 0.25, "Minor grid contrasts against background %s" % background)
		expect(contrast(on, off, major) > 0.25, "Major grid contrasts against background %s" % background)
		if background.a > 0:
			expect(on.get_pixelv(center) == off.get_pixelv(center), "Grid leaves opaque pixel centers unchanged")
		else:
			expect(on.get_pixelv(center) == on.get_pixelv(center + Vector2i(4, 4)), "Grid uses a uniform transparency backing without checker interference")
		var count := 0
		for dx in range(-3, 4):
			if on.get_pixelv(minor + Vector2i(dx, 0)) != on.get_pixelv(center):
				count += 1
		expect(count == 1, "Each grid line occupies exactly one screen pixel")
		expect(on.get_pixelv(minor) == on.get_pixelv(major), "Grid lines have uniform weight without periodic guide bands")
		expect(doc.frames[0].get_pixel(7, 6) == background, "Grid does not modify source artwork")
		preview.blit_rect(off, Rect2i(0, 0, 400, 400), Vector2i(0, row * 400))
		preview.blit_rect(on, Rect2i(0, 0, 400, 400), Vector2i(400, row * 400))
		canvas.show_grid = false
		canvas.queue_redraw()
		var restored: Image = await pixels()
		expect(restored.get_pixelv(minor) == off.get_pixelv(minor), "Grid toggle restores the original canvas")
		row += 1
	# Optional renderer comparison saved inside the project's generated-data folder.
	if OS.get_cmdline_user_args().has("--save-preview"):
		DirAccess.make_dir_recursive_absolute("res://.godot")
		preview.save_png("res://.godot/grid-render-preview.png")
		preview.get_region(Rect2i(400, 800, 400, 400)).save_png("res://.godot/grid-clean-preview.png")
	print("Pixel Studio rendered grid: %d checks, %d failures" % [checks, failures])
	viewport.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
