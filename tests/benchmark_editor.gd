extends SceneTree
## CPU submission timings, not GPU completion timings. No timing thresholds.
const Document = preload("res://addons/pixel_studio/document.gd")
const FrameCache = preload("res://addons/pixel_studio/frame_cache.gd")

func _initialize() -> void:
	call_deferred("run")

func reference_flood(image: Image, point: Vector2i, color: Color) -> void:
	var old := image.get_pixelv(point)
	var todo: Array[Vector2i] = [point]
	image.set_pixelv(point, color)
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		for delta in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p + delta
			if q.x >= 0 and q.y >= 0 and q.x < image.get_width() and q.y < image.get_height() and image.get_pixelv(q) == old:
				image.set_pixelv(q, color)
				todo.append(q)

func run() -> void:
	var original_times: Array[int] = []
	var optimized_times: Array[int] = []
	for iteration in 3:
		var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
		var document := Document.new()
		document.reset(512, 512)
		var started := Time.get_ticks_usec()
		reference_flood(image, Vector2i.ZERO, Color.RED)
		original_times.append(Time.get_ticks_usec() - started)
		started = Time.get_ticks_usec()
		document.flood(Vector2i.ZERO, Color.RED)
		optimized_times.append(Time.get_ticks_usec() - started)
		if image.get_data() != document.frames[0].get_data():
			push_error("Fill benchmark output mismatch")
			quit(1)
			return
	original_times.sort()
	optimized_times.sort()
	print("512x512 fill median: reference %d us, scanline %d us, %.2fx" % [original_times[1], optimized_times[1], float(original_times[1]) / optimized_times[1]])
	var frames: Array[Image] = []
	for index in 8:
		var image := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		image.fill(Color.from_hsv(index / 8.0, 1, 1))
		frames.append(image)
	var cache := FrameCache.new()
	cache.sync(frames)
	for index in 8:
		cache.texture(index)
	var started := Time.get_ticks_usec()
	for tick in 240:
		ImageTexture.create_from_image(frames[tick % 8])
	var allocating_time := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	for tick in 240:
		cache.texture(tick % 8)
	var cached_time := Time.get_ticks_usec() - started
	print("240 playback texture submissions: allocating %d us, cached %d us; 240 allocations become 0 after warm-up" % [allocating_time, cached_time])
	var animation := Document.new()
	animation.reset(32, 32)
	for index in 8:
		if index > 0:
			animation.add_frame()
		animation.frames[index].fill_rect(Rect2i(4 + index, 8, 12, 12), Color("1ba8e0"))
	animation.fps = 8
	DirAccess.make_dir_recursive_absolute("res://.godot/demo-tests")
	started = Time.get_ticks_usec()
	var error := animation.export_gif("res://.godot/demo-tests/benchmark.gif", true, 8)
	print("Eight 32x32 frames, 8x GIF export: %d us, result %s" % [Time.get_ticks_usec() - started, error_string(error)])
	quit()
