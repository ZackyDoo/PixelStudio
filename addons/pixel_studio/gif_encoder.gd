@tool
extends RefCounted
const AtomicFile = preload("res://addons/pixel_studio/atomic_file.gd")
## Original GIF89a encoder. No executables or third-party runtime required.
## Full-frame disposal prevents transparent pixels leaving previous-frame trails.

const MAX_PIXELS = 67108864

class Bits:
	var data := PackedByteArray()
	var buffer: int = 0
	var count: int = 0
	func code(value: int) -> void:
		buffer |= value << count
		count += 9
		while count >= 8:
			data.append(buffer & 255)
			buffer >>= 8
			count -= 8
	func finish() -> PackedByteArray:
		if count > 0:
			data.append(buffer & 255)
		return data

static func validate(width: int, height: int, count: int, scale_factor: int) -> Error:
	if width < 1 or height < 1 or count < 1 or scale_factor < 1 or scale_factor > 32:
		return ERR_PARAMETER_RANGE_ERROR
	if width * scale_factor > 65535 or height * scale_factor > 65535:
		return ERR_PARAMETER_RANGE_ERROR
	if width * height * count * scale_factor * scale_factor > MAX_PIXELS:
		return ERR_OUT_OF_MEMORY
	return OK

static func indexed(image: Image, scale_factor: int) -> Dictionary:
	var rgba := image.get_data()
	var lookup: Dictionary = {}
	var palette := PackedByteArray()
	palette.resize(768)
	var quantized: bool = false
	for offset in range(0, rgba.size(), 4):
		if rgba[offset + 3] < 128:
			continue
		var key: int = (int(rgba[offset]) << 16) | (int(rgba[offset + 1]) << 8) | int(rgba[offset + 2])
		if not lookup.has(key):
			if lookup.size() == 255:
				quantized = true
				break
			var index: int = lookup.size() + 1
			lookup[key] = index
			for channel in 3:
				palette[index * 3 + channel] = rgba[offset + channel]
	if quantized:
		# 252 evenly spaced colors plus transparent index zero; no dithering.
		for red in 6:
			for green in 7:
				for blue in 6:
					var index: int = 1 + red * 42 + green * 6 + blue
					palette[index * 3] = roundi(red * 255.0 / 5)
					palette[index * 3 + 1] = roundi(green * 255.0 / 6)
					palette[index * 3 + 2] = roundi(blue * 255.0 / 5)
	var result := PackedByteArray()
	for y in image.get_height():
		var row := PackedByteArray()
		for x in image.get_width():
			var offset: int = (y * image.get_width() + x) * 4
			var index: int = 0
			if rgba[offset + 3] >= 128:
				if quantized:
					index = 1 + roundi(rgba[offset] * 5.0 / 255) * 42 + roundi(rgba[offset + 1] * 6.0 / 255) * 6 + roundi(rgba[offset + 2] * 5.0 / 255)
				else:
					var key: int = (int(rgba[offset]) << 16) | (int(rgba[offset + 1]) << 8) | int(rgba[offset + 2])
					index = lookup[key]
			for repeat_x in scale_factor:
				row.append(index)
		for repeat_y in scale_factor:
			result.append_array(row)
	return {"palette": palette, "pixels": result, "quantized": quantized}

static func lzw(pixels: PackedByteArray) -> PackedByteArray:
	var bits := Bits.new()
	var dictionary: Dictionary = {}
	var next_code: int = 258
	bits.code(256)
	var prefix: int = pixels[0]
	for index in range(1, pixels.size()):
		var value: int = pixels[index]
		var key: int = (prefix << 8) | value
		if dictionary.has(key):
			prefix = dictionary[key]
		else:
			bits.code(prefix)
			dictionary[key] = next_code
			next_code += 1
			# Early clear is legal GIF LZW and keeps every code at nine bits.
			# Bounded tables avoid width-transition ambiguity across decoders.
			if next_code == 500:
				bits.code(256)
				dictionary.clear()
				next_code = 258
			prefix = value
	bits.code(prefix)
	bits.code(257)
	return bits.finish()

static func write(path: String, frames: Array[Image], fps: int, loop: bool, scale_factor: int = 1) -> Error:
	if frames.is_empty() or fps < 1 or fps > 100:
		return ERR_INVALID_PARAMETER
	var width: int = frames[0].get_width()
	var height: int = frames[0].get_height()
	var validation := validate(width, height, frames.size(), scale_factor)
	if validation != OK:
		return validation
	for frame in frames:
		if frame.get_size() != Vector2i(width, height) or frame.get_format() != Image.FORMAT_RGBA8:
			return ERR_INVALID_PARAMETER
	var temporary := AtomicFile.temporary_path(path)
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer("GIF89a".to_ascii_buffer())
	file.store_16(width * scale_factor)
	file.store_16(height * scale_factor)
	# Two global entries, background/transparent index zero.
	file.store_buffer(PackedByteArray([0xf0, 0, 0, 0, 0, 0, 0, 0, 0]))
	if loop:
		file.store_buffer(PackedByteArray([0x21, 0xff, 11]))
		file.store_buffer("NETSCAPE2.0".to_ascii_buffer())
		file.store_buffer(PackedByteArray([3, 1, 0, 0, 0]))
	for index in frames.size():
		var data := indexed(frames[index], scale_factor)
		var delay: int = roundi((index + 1) * 100.0 / fps) - roundi(index * 100.0 / fps)
		file.store_buffer(PackedByteArray([0x21, 0xf9, 4, 9]))
		file.store_16(maxi(1, delay))
		file.store_buffer(PackedByteArray([0, 0, 0x2c]))
		file.store_16(0)
		file.store_16(0)
		file.store_16(width * scale_factor)
		file.store_16(height * scale_factor)
		file.store_8(0x87)
		file.store_buffer(data.palette)
		file.store_8(8)
		var compressed := lzw(data.pixels)
		for offset in range(0, compressed.size(), 255):
			var block := compressed.slice(offset, mini(offset + 255, compressed.size()))
			file.store_8(block.size())
			file.store_buffer(block)
		file.store_8(0)
	file.store_8(0x3b)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = AtomicFile.commit(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error
