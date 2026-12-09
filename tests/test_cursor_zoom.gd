extends SceneTree
const Document = preload("res://addons/pixel_studio/document.gd")
const Canvas = preload("res://addons/pixel_studio/canvas.gd")
const Checker = preload("res://addons/pixel_studio/checker.gd")
var checks := 0
var failures := 0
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

func wheel(at: Vector2, up: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	event.pressed = true
	canvas._gui_input(event)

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
	canvas.refresh()
	canvas.fit_view()
	var initial: Image = await pixels()
	var fit := canvas.canvas_rect()
	var anchor := fit.position + Vector2(4.5, 6.5) * canvas.pixel_scale()
	var original_pixel := canvas.to_pixel(anchor)
	wheel(anchor, true)
	var enlarged: Image = await pixels()
	expect(canvas.to_pixel(anchor) == original_pixel, "Wheel zoom keeps the original artwork pixel under the cursor")
	expect(canvas.canvas_rect().get_center().distance_to(canvas.size / 2) > 1, "Off-center cursor zoom targets that area instead of the image center")
	var anchored_position := (anchor - canvas.canvas_rect().position) / canvas.pixel_scale()
	expect(anchored_position.distance_to(Vector2(4.5, 6.5)) < 1.5 / canvas.pixel_scale(), "Subpixel anchor drift stays within screen-pixel snapping tolerance")
	expect(initial.get_region(Rect2i(180, 160, 80, 80)).get_data() == enlarged.get_region(Rect2i(180, 160, 80, 80)).get_data(), "Checkerboard remains screen-anchored during cursor zoom")
	wheel(anchor, false)
	expect(canvas.canvas_rect() == fit and canvas.zoom_offset == Vector2.ZERO, "Zoom-out to Fit recenters the artwork")
	anchor = fit.position + Vector2(27.5, 25.5) * canvas.pixel_scale()
	original_pixel = canvas.to_pixel(anchor)
	wheel(anchor, true)
	expect(canvas.to_pixel(anchor) == original_pixel, "A different cursor location zooms into a different part of the art")
	var before_drag := canvas.canvas_rect()
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_MIDDLE
	drag.pressed = true
	drag.position = anchor
	canvas._gui_input(drag)
	var motion := InputEventMouseMotion.new()
	motion.position = anchor + Vector2(2000, -2000)
	motion.relative = Vector2(2000, -2000)
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	canvas._gui_input(motion)
	drag.pressed = false
	canvas._gui_input(drag)
	expect(canvas.canvas_rect() == before_drag, "Cursor zoom does not reintroduce drag-panning")
	for target in [Vector2(1, 1), Vector2(399, 399), Vector2(12, 280), Vector2(800, 800)]:
		canvas.fit_view()
		canvas.change_zoom(2.0, target)
		var rect := canvas.canvas_rect()
		var usable := canvas.usable_rect()
		expect(rect.position.x <= usable.position.x and rect.end.x >= floorf(usable.end.x) and rect.position.y <= usable.position.y and rect.end.y >= floorf(usable.end.y), "Edge-targeted zoom cannot push artwork off the usable view")
	for i in 40:
		wheel(anchor, false)
	expect(canvas.zoom == 1 and canvas.canvas_rect() == fit, "Repeated zoom-out stops at Fit with the full image visible")
	var tile := Checker.texture_for(canvas).get_image()
	var first := tile.get_pixel(2, 2)
	var second := tile.get_pixel(10, 2)
	var contrast := absf(first.get_luminance() - second.get_luminance())
	expect(contrast > 0 and contrast <= 0.03, "Checkerboard contrast is faint but still discernible")
	expect(tile.get_size() == Vector2i(16, 16), "Checkerboard keeps its existing fixed tile size")
	print("Pixel Studio cursor zoom: %d checks, %d failures" % [checks, failures])
	viewport.queue_free()
	await process_frame
	quit(1 if failures else 0)
