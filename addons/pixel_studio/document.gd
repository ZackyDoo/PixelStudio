@tool
extends RefCounted
## Images are always RGBA8. History owns copies so strokes never alias older states.

signal changed
signal pixels_changed(frame_index: int)
const Gif = preload("res://addons/pixel_studio/gif_encoder.gd")
const AtomicFile = preload("res://addons/pixel_studio/atomic_file.gd")
var width: int = 32
var height: int = 32
var frames: Array[Image] = []
var current: int = 0
var fps: int = 8
var animation_name: String = "pixel_art"
var loop: bool = true
var autoplay: bool = true
var source_path: String = ""
var document_id: int = 0
var next_document_id: int = 0
var revision: int = 0
var next_revision: int = 0
var saved_revision: int = 0
var dirty: bool = false
var undo_stack: Array = []
var redo_stack: Array = []
var pending: Dictionary = {}
var pending_frame: int = -1
const MAX_SIZE = 4096
const MAX_FRAMES = 512
const HISTORY_LIMIT = 32
const MAX_DOCUMENT_PIXELS = 67108864
const MAX_HISTORY_BYTES = 134217728
const MAX_EXPORT_PIXELS = 67108864

func _init() -> void:
	frames.append(blank())

func blank() -> Image:
	return Image.create(width, height, false, Image.FORMAT_RGBA8)

func snapshot() -> Dictionary:
	var copies: Array[Image] = []
	for frame in frames:
		copies.append(frame.duplicate())
	return {"width": width, "height": height, "frames": copies, "current": current, "fps": fps, "animation_name": animation_name, "loop": loop, "autoplay": autoplay, "source_path": source_path, "document_id": document_id, "revision": revision}

func begin_change(frame_only: bool = false) -> void:
	if pending.is_empty():
		pending = snapshot()
		pending_frame = current if frame_only else -1

func end_change() -> void:
	if pending.is_empty():
		return
	if pending_frame >= 0 and current == pending.current and width == pending.width and height == pending.height and frames.size() == pending.frames.size() and fps == pending.fps and frames[current].get_data() == pending.frames[current].get_data():
		pending = {}
		pending_frame = -1
		return
	var edited_frame := pending_frame
	var group: String = pending.get("edit_group", "")
	if group.is_empty() or undo_stack.is_empty() or not redo_stack.is_empty() or undo_stack[-1].get("edit_group", "") != group:
		undo_stack.append(pending)
	var reverted_group: bool = edited_frame == -2 and not group.is_empty() and undo_stack[-1].animation_name == animation_name and undo_stack[-1].loop == loop and undo_stack[-1].autoplay == autoplay
	if reverted_group:
		revision = undo_stack.pop_back().revision
	else:
		next_revision += 1
		revision = next_revision
	if undo_stack.size() > HISTORY_LIMIT:
		undo_stack.pop_front()
	pending = {}
	pending_frame = -1
	redo_stack.clear()
	trim_history()
	dirty = revision != saved_revision
	if edited_frame != -2:
		pixels_changed.emit(edited_frame)
	changed.emit()

func set_animation_settings(value: String, looping: bool, automatic: bool, edit_group: String = "") -> void:
	if animation_name == value and loop == looping and autoplay == automatic:
		return
	if not pending.is_empty():
		animation_name = value
		loop = looping
		autoplay = automatic
		pending_frame = -1
		return
	if not edit_group.is_empty() and pending.is_empty() and redo_stack.is_empty() and not undo_stack.is_empty() and undo_stack[-1].get("edit_group", "") == edit_group:
		# A focused name edit already owns its pre-edit snapshot. Additional
		# characters need no repeated copies of every animation frame.
		animation_name = value
		loop = looping
		autoplay = automatic
		if undo_stack[-1].animation_name == value and undo_stack[-1].loop == looping and undo_stack[-1].autoplay == automatic:
			revision = undo_stack.pop_back().revision
		else:
			next_revision += 1
			revision = next_revision
		dirty = revision != saved_revision
		changed.emit()
		return
	begin_change()
	pending_frame = -2
	pending.edit_group = edit_group
	animation_name = value
	loop = looping
	autoplay = automatic
	end_change()

func set_fps(value: int) -> void:
	value = clampi(value, 1, 30)
	if fps == value:
		return
	if not pending.is_empty():
		fps = value
		pending_frame = -1
		return
	begin_change()
	pending_frame = -2
	fps = value
	end_change()

func set_source_path(value: String) -> void:
	source_path = value
	# Save As changes this asset's filename, including its edit history, while
	# undoing New/Import still restores the identity of the previous asset.
	for state in undo_stack + redo_stack:
		if state.get("document_id", 0) == document_id:
			state.source_path = value

func mark_exported() -> void:
	saved_revision = revision
	dirty = false
	changed.emit()

func restore(state: Dictionary) -> void:
	width = state.width
	height = state.height
	frames.assign(state.frames)
	current = state.current
	fps = state.fps
	animation_name = state.get("animation_name", "pixel_art")
	loop = state.get("loop", true)
	autoplay = state.get("autoplay", true)
	source_path = state.get("source_path", "")
	document_id = state.get("document_id", 0)
	revision = state.get("revision", 0)
	dirty = revision != saved_revision
	pixels_changed.emit(-1)
	changed.emit()

func undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(snapshot())
	restore(undo_stack.pop_back())
	trim_history()

func redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(snapshot())
	restore(redo_stack.pop_back())
	trim_history()

func trim_history(byte_limit: int = MAX_HISTORY_BYTES) -> void:
	var bytes := 0
	for state in undo_stack + redo_stack:
		bytes += int(state.width) * int(state.height) * state.frames.size() * 4
	while bytes > byte_limit or undo_stack.size() + redo_stack.size() > HISTORY_LIMIT:
		var discarded: Dictionary
		if undo_stack.size() > 1:
			discarded = undo_stack.pop_front()
		elif redo_stack.size() > 1:
			discarded = redo_stack.pop_front()
		else:
			break
		bytes -= int(discarded.width) * int(discarded.height) * discarded.frames.size() * 4

func reset(w: int, h: int) -> void:
	begin_change()
	next_document_id += 1
	document_id = next_document_id
	source_path = ""
	width = clampi(w, 1, MAX_SIZE)
	height = clampi(h, 1, MAX_SIZE)
	frames = [blank()]
	current = 0
	end_change()

func add_frame(copy: bool = false) -> void:
	if frames.size() >= MAX_FRAMES or width * height * (frames.size() + 1) > MAX_DOCUMENT_PIXELS:
		return
	begin_change()
	frames.insert(current + 1, frames[current].duplicate() if copy else blank())
	current += 1
	end_change()

func resize_artwork(w: int, h: int, scale_art: bool, anchor: Vector2i = Vector2i.ONE) -> Error:
	if w < 1 or h < 1 or w > MAX_SIZE or h > MAX_SIZE:
		return ERR_PARAMETER_RANGE_ERROR
	if w * h * frames.size() > MAX_DOCUMENT_PIXELS:
		return ERR_OUT_OF_MEMORY
	if w == width and h == height:
		return OK
	var resized: Array[Image] = []
	var alignment := anchor.clamp(Vector2i.ZERO, Vector2i(2, 2))
	var offset := Vector2i(floori(float(w - width) * alignment.x / 2.0), floori(float(h - height) * alignment.y / 2.0))
	for frame in frames:
		if scale_art:
			var scaled: Image = frame.duplicate()
			scaled.resize(w, h, Image.INTERPOLATE_NEAREST)
			resized.append(scaled)
		else:
			var padded := Image.create(w, h, false, Image.FORMAT_RGBA8)
			padded.blit_rect(frame, Rect2i(0, 0, width, height), offset)
			resized.append(padded)
	begin_change()
	width = w
	height = h
	frames = resized
	end_change()
	return OK

func delete_frame() -> void:
	if frames.size() == 1:
		return
	begin_change()
	frames.remove_at(current)
	current = mini(current, frames.size() - 1)
	end_change()

func flood(point: Vector2i, color: Color) -> void:
	if point.x < 0 or point.y < 0 or point.x >= width or point.y >= height:
		return
	var img := frames[current]
	var old := img.get_pixelv(point)
	# Quantize before comparing: Image RGBA8 rounds floating point colors.
	var swatch := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	swatch.set_pixel(0, 0, color)
	color = swatch.get_pixel(0, 0)
	if old == color or (old.a == 0 and color.a == 0):
		return
	var data := img.get_data()
	var old_value: int = data.decode_u32((point.y * width + point.x) * 4)
	var replacement: int = swatch.get_data().decode_u32(0)
	# Packed RGBA comparison and horizontal spans avoid millions of Image
	# get/set calls and keep the pending stack proportional to region spans.
	var todo: Array[Vector2i] = [point]
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if data.decode_u32((p.y * width + p.x) * 4) != old_value:
			continue
		var left := p.x
		var right := p.x
		while left > 0 and data.decode_u32((p.y * width + left - 1) * 4) == old_value:
			left -= 1
		while right + 1 < width and data.decode_u32((p.y * width + right + 1) * 4) == old_value:
			right += 1
		for x in range(left, right + 1):
			var offset: int = (p.y * width + x) * 4
			data.encode_u32(offset, replacement)
		for y in [p.y - 1, p.y + 1]:
			if y < 0 or y >= height:
				continue
			var run: bool = false
			for x in range(left, right + 1):
				var matches: bool = data.decode_u32((y * width + x) * 4) == old_value
				if matches and not run:
					todo.append(Vector2i(x, y))
				run = matches
	img.set_data(width, height, false, Image.FORMAT_RGBA8, data)

func png_dimensions(all_frames: bool, scale_factor: int = 1) -> Vector2i:
	return Vector2i(width * (frames.size() if all_frames else 1) * scale_factor, height * scale_factor)

func png_export_error(all_frames: bool, scale_factor: int) -> Error:
	if scale_factor < 1 or scale_factor > 32:
		return ERR_PARAMETER_RANGE_ERROR
	var dimensions := png_dimensions(all_frames, scale_factor)
	if dimensions.x * dimensions.y > MAX_EXPORT_PIXELS:
		return ERR_OUT_OF_MEMORY
	return OK

func export_png(path: String, all_frames: bool = true, scale_factor: int = 1) -> Error:
	var validation := png_export_error(all_frames, scale_factor)
	if validation != OK:
		return validation
	var output: Image = sheet() if all_frames else frames[current].duplicate()
	if scale_factor > 1:
		var dimensions := png_dimensions(all_frames, scale_factor)
		output.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_NEAREST)
	var error := AtomicFile.save_png(output, path)
	if error == OK and scale_factor == 1 and (all_frames or frames.size() == 1):
		mark_exported()
	return error

static func inspect_png(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": FileAccess.get_open_error()}
	if file.get_length() < 24 or file.get_length() > 536870912:
		return {"error": ERR_FILE_CORRUPT}
	var header := file.get_buffer(24)
	if header.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) or header.slice(12, 16).get_string_from_ascii() != "IHDR":
		return {"error": ERR_FILE_CORRUPT}
	var w: int = (int(header[16]) << 24) | (int(header[17]) << 16) | (int(header[18]) << 8) | int(header[19])
	var h: int = (int(header[20]) << 24) | (int(header[21]) << 16) | (int(header[22]) << 8) | int(header[23])
	if w < 1 or h < 1 or w > MAX_DOCUMENT_PIXELS or h > MAX_DOCUMENT_PIXELS or w * h > MAX_DOCUMENT_PIXELS:
		return {"error": ERR_OUT_OF_MEMORY}
	return {"error": OK, "width": w, "height": h}

func import_image(image: Image, frame_width: int, frame_height: int, imported_path: String = "") -> Error:
	if image == null or image.is_empty() or frame_width < 1 or frame_height < 1:
		return ERR_INVALID_PARAMETER
	if frame_width > MAX_SIZE or frame_height > MAX_SIZE:
		return ERR_PARAMETER_RANGE_ERROR
	if image.get_width() % frame_width != 0 or image.get_height() % frame_height != 0:
		return ERR_INVALID_PARAMETER
	var columns: int = image.get_width() / frame_width
	var rows: int = image.get_height() / frame_height
	if columns * rows > MAX_FRAMES:
		return ERR_PARAMETER_RANGE_ERROR
	if frame_width * frame_height * columns * rows > MAX_DOCUMENT_PIXELS:
		return ERR_OUT_OF_MEMORY
	var source: Image = image.duplicate()
	source.convert(Image.FORMAT_RGBA8)
	var imported: Array[Image] = []
	for y in rows:
		for x in columns:
			imported.append(source.get_region(Rect2i(x * frame_width, y * frame_height, frame_width, frame_height)))
	begin_change()
	next_document_id += 1
	document_id = next_document_id
	source_path = imported_path
	width = frame_width
	height = frame_height
	frames = imported
	current = 0
	end_change()
	return OK

func import_regions(image: Image, regions: Array[Rect2i], imported_path: String = "") -> Error:
	if image == null or image.is_empty() or regions.is_empty():
		return ERR_INVALID_PARAMETER
	var cell: Vector2i = regions[0].size
	if cell.x < 1 or cell.y < 1 or cell.x > MAX_SIZE or cell.y > MAX_SIZE or regions.size() > MAX_FRAMES:
		return ERR_PARAMETER_RANGE_ERROR
	if cell.x * cell.y * regions.size() > MAX_DOCUMENT_PIXELS:
		return ERR_OUT_OF_MEMORY
	var bounds := Rect2i(Vector2i.ZERO, image.get_size())
	for region in regions:
		if region.size != cell or not bounds.encloses(region):
			return ERR_INVALID_PARAMETER
	var imported: Array[Image] = []
	for region in regions:
		var frame: Image = image.get_region(region)
		frame.convert(Image.FORMAT_RGBA8)
		imported.append(frame)
	begin_change()
	next_document_id += 1
	document_id = next_document_id
	source_path = imported_path
	width = cell.x
	height = cell.y
	frames = imported
	current = 0
	end_change()
	return OK

func export_gif(path: String, loop: bool = true, scale_factor: int = 1) -> Error:
	# GIF is a sharing copy: reduced colors/alpha cannot preserve the source.
	return Gif.write(path, frames, fps, loop, scale_factor)

func animated_sprite(animation_name: StringName = &"pixel_art", loop: bool = true, autoplay: bool = true) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.name = "PixelArt"
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var library := SpriteFrames.new()
	library.clear_all()
	if str(animation_name).strip_edges().is_empty():
		animation_name = &"pixel_art"
	library.add_animation(animation_name)
	library.set_animation_speed(animation_name, fps)
	library.set_animation_loop(animation_name, loop)
	for frame in frames:
		# Embed independent images: the scene stays portable and needs no import wait.
		library.add_frame(animation_name, ImageTexture.create_from_image(frame.duplicate()))
	sprite.sprite_frames = library
	sprite.animation = animation_name
	if autoplay:
		sprite.autoplay = animation_name
	return sprite

func export_animated_scene(path: String, animation_name: StringName, loop: bool, autoplay: bool) -> Error:
	var sprite := animated_sprite(animation_name, loop, autoplay)
	var packed := PackedScene.new()
	var error := packed.pack(sprite)
	if error == OK:
		var final_path := ProjectSettings.localize_path(path)
		var old_uid: int = ResourceLoader.get_resource_uid(path) if FileAccess.file_exists(path) else ResourceUID.INVALID_ID
		var temporary := AtomicFile.temporary_path(path, ".tscn")
		error = ResourceSaver.save(packed, temporary)
		var temporary_uid: int = ResourceLoader.get_resource_uid(temporary) if error == OK else ResourceUID.INVALID_ID
		var final_uid: int = old_uid if old_uid != ResourceUID.INVALID_ID else temporary_uid
		if error == OK and old_uid != ResourceUID.INVALID_ID and temporary_uid != old_uid:
			error = ResourceSaver.set_uid(temporary, old_uid)
		if error == OK:
			error = AtomicFile.commit(temporary, path)
		else:
			DirAccess.remove_absolute(temporary)
		if temporary_uid != final_uid and ResourceUID.has_id(temporary_uid):
			ResourceUID.remove_id(temporary_uid)
		if error == OK and final_uid != ResourceUID.INVALID_ID:
			register_scene_uid(final_uid, final_path)
		elif error != OK:
			if temporary_uid != ResourceUID.INVALID_ID and temporary_uid != old_uid and ResourceUID.has_id(temporary_uid):
				ResourceUID.remove_id(temporary_uid)
			if old_uid != ResourceUID.INVALID_ID:
				register_scene_uid(old_uid, final_path)
	sprite.free()
	if error == OK:
		mark_exported()
	return error

static func register_scene_uid(uid: int, path: String) -> void:
	if ResourceUID.has_id(uid):
		ResourceUID.set_id(uid, path)
	else:
		ResourceUID.add_id(uid, path)

func sheet() -> Image:
	var result := Image.create(width * frames.size(), height, false, Image.FORMAT_RGBA8)
	for i in frames.size():
		result.blit_rect(frames[i], Rect2i(0, 0, width, height), Vector2i(i * width, 0))
	return result
