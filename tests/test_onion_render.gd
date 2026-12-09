extends SceneTree
## Run with a rendering driver, not --headless: verifies actual composited pixels.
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

func sample(image: Image, point: Vector2i) -> Color:
	var position := canvas.canvas_rect().position + (Vector2(point) + Vector2(0.5, 0.5)) * canvas.pixel_scale()
	return image.get_pixelv(Vector2i(position))

func run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(400, 400)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas = Canvas.new()
	var doc := Document.new()
	doc.reset(16, 16)
	var previous := doc.blank()
	previous.set_pixel(2, 2, Color.BLACK)
	var current := doc.blank()
	current.fill(Color.BLACK)
	var following := doc.blank()
	following.set_pixel(10, 10, Color.WHITE)
	doc.frames.assign([previous, current, following])
	doc.current = 1
	canvas.document = doc
	viewport.add_child(canvas)
	canvas.size = Vector2(400, 400)
	canvas.refresh()
	canvas.onion = false
	var off: Image = await pixels()
	canvas.onion = true
	var on: Image = await pixels()
	var red := sample(on, Vector2i(2, 2))
	var blue := sample(on, Vector2i(10, 10))
	expect(red.r > sample(off, Vector2i(2, 2)).r + 0.15 and red.r > red.b, "Previous black ink is visible over opaque black current frame")
	expect(blue.b > sample(off, Vector2i(10, 10)).b + 0.15 and blue.b > blue.r, "Next-frame guide is visible and distinctly blue")
	expect(sample(on, Vector2i(6, 6)) == sample(off, Vector2i(6, 6)), "Transparent ghost pixels leave current artwork unchanged")
	canvas.onion = false
	var off_again: Image = await pixels()
	expect(sample(off_again, Vector2i(2, 2)) == sample(off, Vector2i(2, 2)), "Disabling onion restores the actual rendered artwork")
	expect(current.get_pixel(2, 2) == Color.BLACK and previous.get_pixel(2, 2) == Color.BLACK, "Compositing never mutates source pixels")
	# First frame + an opaque following frame with black ink on white background.
	current.fill(Color.WHITE)
	following.fill(Color.WHITE)
	following.fill_rect(Rect2i(4, 4, 3, 3), Color.BLACK)
	doc.frames.assign([current, following])
	doc.current = 0
	canvas.refresh()
	canvas.onion = true
	var first: Image = await pixels()
	var shape := sample(first, Vector2i(5, 5))
	var background := sample(first, Vector2i(10, 10))
	expect(shape.r < background.r - 0.08 and shape.b > shape.r, "First frame shows black artwork from the opaque next frame with retained contrast")
	doc.frames.assign([current])
	canvas.refresh()
	var single: Image = await pixels()
	expect(sample(single, Vector2i(5, 5)).r > 0.98 and sample(single, Vector2i(5, 5)).g > 0.98, "Single-frame document removes all ghost overlays")
	print("Pixel Studio rendered onion skin: %d checks, %d failures" % [checks, failures])
	viewport.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
