extends SceneTree
const Document = preload("res://addons/pixel_studio/document.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
const Recovery = preload("res://addons/pixel_studio/recovery_store.gd")
var checks := 0
var failures := 0
func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var doc := Document.new()
	var image := Image.create(8192, 4096, false, Image.FORMAT_RGBA8)
	image.set_pixel(8191, 4095, Color.RED)
	expect(doc.import_image(image, 512, 512) == OK, "8192x4096 sheet exceeds old budget and imports")
	expect(doc.frames.size() == 128 and doc.frames[-1].get_pixel(511, 511) == Color.RED, "Large-sheet cells retain exact row-major order and pixels")
	doc.frames.clear()
	image = Image.create(512, 1, false, Image.FORMAT_RGBA8)
	doc = Document.new()
	expect(doc.import_image(image, 1, 1) == OK and doc.frames.size() == 512, "512-frame sheet is supported")
	expect(doc.import_image(Image.create(513, 1, false, Image.FORMAT_RGBA8), 1, 1) != OK and doc.frames.size() == 512, "Over-limit import preserves artwork")
	doc = Document.new()
	image = Image.create(4096, 1, false, Image.FORMAT_RGBA8)
	image.set_pixel(4095, 0, Color.BLUE)
	expect(doc.import_image(image, 4096, 1) == OK, "4096px frame side is supported")
	expect(Recovery.MAX_SIZE == Document.MAX_SIZE and Recovery.MAX_FRAMES == Document.MAX_FRAMES and Recovery.MAX_PIXELS == Document.MAX_DOCUMENT_PIXELS, "Recovery and editing limits agree")
	var recovery := Recovery.new()
	recovery.path = "res://.godot/large-sheet-recovery-tests"
	recovery.clear()
	expect(recovery.save(doc, {"animation_name":"wide", "loop":true, "autoplay":true}) == OK, "Expanded frame size is recoverable")
	expect(recovery.load_session().state.frames[0].get_pixel(4095, 0) == Color.BLUE, "Expanded frame recovery is pixel exact")
	recovery.clear()
	var studio := Studio.new()
	root.add_child(studio)
	root.size = Vector2i(1200, 800)
	studio.size = Vector2(1200, 800)
	await process_frame
	await process_frame
	var old_height: float = studio.canvas.size.y
	var original := studio.document.frames[0].get_data()
	studio.frames_toggle.button_pressed = false
	await process_frame
	await process_frame
	expect(not studio.frames_panel.visible and studio.canvas.size.y > old_height, "Hiding Frames gives its space to the drawing canvas")
	expect(studio.document.frames[0].get_data() == original and not studio.document.dirty, "Panel visibility does not change artwork or undo state")
	studio.frames_toggle.button_pressed = true
	await process_frame
	await process_frame
	expect(studio.frames_panel.visible and studio.frame_list.item_count == 1, "Frames panel can be restored with all content intact")
	studio.free()
	print("Large sheets/workspace: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
