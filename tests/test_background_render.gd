extends SceneTree
## GPU checks for centered zoom-only navigation and stationary checker tiles.
const Document = preload("res://addons/pixel_studio/document.gd")
const Canvas = preload("res://addons/pixel_studio/canvas.gd")
const Preview = preload("res://addons/pixel_studio/preview.gd")
var failures := 0
var checks := 0
var viewport: SubViewport
var canvas: Canvas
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
func tile_region(image: Image) -> PackedByteArray:
	return image.get_region(Rect2i(180, 160, 80, 80)).get_data()
func run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 640)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas = Canvas.new()
	var doc := Document.new()
	doc.reset(16, 16)
	canvas.document = doc
	viewport.add_child(canvas)
	canvas.size = Vector2(400, 400)
	canvas.refresh()
	var before: Image = await pixels()
	var original_scale := canvas.pixel_scale()
	canvas.size = Vector2(480, 460)
	var resized: Image = await pixels()
	expect(canvas.pixel_scale() == original_scale, "Resizing workspace preserves zoom")
	expect(tile_region(resized) == tile_region(before), "Checker tiles remain fixed across workspace resizing")
	var start_rect := canvas.canvas_rect()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_MIDDLE
	press.pressed = true
	press.position = Vector2(200, 200)
	canvas._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(5200, -4800)
	motion.relative = Vector2(5000, -5000)
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	canvas._gui_input(motion)
	press.pressed = false
	canvas._gui_input(press)
	expect(canvas.canvas_rect() == start_rect, "Middle-button drag cannot pan artwork")
	expect(canvas.canvas_rect().get_center().distance_to(canvas.size / 2) < 1, "Artwork stays centered")
	canvas.change_zoom(1.25)
	var zoomed: Image = await pixels()
	expect(canvas.pixel_scale() > original_scale, "Zoom-in still works")
	expect(tile_region(zoomed) == tile_region(before), "Checker tiles do not slide or scale when zooming")
	for i in 40:
		canvas.change_zoom(0.8)
	expect(canvas.pixel_scale() == original_scale, "Zoom-out stops at Fit rather than shrinking art away")
	expect(canvas.canvas_rect().get_center().distance_to(canvas.size / 2) < 1, "Zoom limits preserve centered artwork")
	canvas.size = Vector2(560, 540)
	canvas.fit_view()
	await pixels()
	expect(canvas.pixel_scale() == 29, "Fit fills the available view")
	var current := canvas.pixel_scale()
	canvas.hide()
	canvas.show()
	await pixels()
	expect(canvas.pixel_scale() == current, "Returning to the tab preserves zoom")
	# At high zoom, art uses the full viewport, with no artificial inner window.
	doc.frames[0].fill(Color.RED)
	canvas.refresh()
	canvas.change_zoom(2.0)
	var full: Image = await pixels()
	expect(full.get_pixel(ceili(canvas.ruler_width()) + 2, 120).r > 0.98, "Zoomed artwork is not clipped by an inner canvas window")
	expect(full.get_pixel(530, 200).r > 0.98, "Artwork can use the full visible workspace")
	canvas.fit_view()
	var fitted: Image = await pixels()
	var dark := canvas.Checker.background(canvas)
	expect(absf(fitted.get_pixel(ceili(canvas.ruler_width()) + 2, 120).r - dark.r) < 0.01, "Dark surround returns outside the actual fitted artwork")
	var preview := Preview.new()
	viewport.add_child(preview)
	preview.size = Vector2(300, 300)
	canvas.hide()
	var preview_before: Image = await pixels()
	preview.size = Vector2(360, 320)
	var preview_after: Image = await pixels()
	expect(tile_region(preview_before) == tile_region(preview_after), "Animation preview keeps fixed checker tiles")
	print("Pixel Studio centered navigation: %d checks, %d failures" % [checks, failures])
	viewport.queue_free()
	await process_frame
	quit(1 if failures else 0)
