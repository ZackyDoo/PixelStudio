@tool
extends RefCounted
## Pixel-space selection and lossless, bounded cut-and-move operations.

var bounds := Rect2i()
var mask: Image
var image_ref: Image
var polygon := PackedVector2Array()
var moving: bool = false
var offset := Vector2i.ZERO
var background: Image
var patch: Image
var paste_mask: Image
var preview_image: Image
var preview_offset := Vector2i.ZERO

func clear() -> void:
	cancel_move()
	bounds = Rect2i()
	mask = null
	image_ref = null
	polygon.clear()

func valid() -> bool:
	return mask != null and bounds.has_area()

func contains(point: Vector2i) -> bool:
	return valid() and bounds.has_point(point) and mask.get_pixelv(point - bounds.position).a > 0

func rectangle(image: Image, first: Vector2i, last: Vector2i) -> void:
	clear()
	var minimum := first.min(last).clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)
	var maximum := first.max(last).clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)
	bounds = Rect2i(minimum, maximum - minimum + Vector2i.ONE)
	mask = Image.create(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	mask.fill(Color.WHITE)
	image_ref = image

func lasso(image: Image, points: PackedVector2Array) -> void:
	clear()
	if points.size() < 3:
		return
	var minimum := points[0]
	var maximum := minimum
	for point in points:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	var start := Vector2i(minimum.floor()).clamp(Vector2i.ZERO, image.get_size())
	var end := Vector2i(maximum.ceil()).clamp(Vector2i.ZERO, image.get_size())
	bounds = Rect2i(start, end - start)
	if not bounds.has_area():
		return
	mask = Image.create(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	mask.fill(Color.TRANSPARENT)
	# Scanline fill tests source pixel centers. Work scales with polygon edges
	# and covered rows, rather than testing every pixel against every edge.
	var any_pixels: bool = false
	for y in range(start.y, end.y):
		var crossings: Array[float] = []
		var sample_y: float = y + 0.5
		for index in points.size():
			var first := points[index]
			var last := points[(index + 1) % points.size()]
			if (first.y <= sample_y and last.y > sample_y) or (last.y <= sample_y and first.y > sample_y):
				crossings.append(first.x + (sample_y - first.y) * (last.x - first.x) / (last.y - first.y))
		crossings.sort()
		for index in range(0, crossings.size() - 1, 2):
			var left: int = maxi(start.x, ceili(crossings[index] - 0.5))
			var right: int = mini(end.x, ceili(crossings[index + 1] - 0.5))
			if right > left:
				mask.fill_rect(Rect2i(left - start.x, y - start.y, right - left, 1), Color.WHITE)
				any_pixels = true
	if not any_pixels:
		clear()
		return
	image_ref = image
	polygon = points.duplicate()

func begin_move() -> bool:
	if not valid():
		return false
	background = image_ref.duplicate()
	patch = image_ref.get_region(bounds)
	# Transparent source pixels are holes, so moving an ear does not stamp
	# a rectangle of empty pixels over neighboring artwork.
	paste_mask = Image.create(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	paste_mask.blit_rect_mask(patch, mask, Rect2i(Vector2i.ZERO, bounds.size), Vector2i.ZERO)
	var empty := Image.create(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	empty.fill(Color.TRANSPARENT)
	background.blit_rect_mask(empty, paste_mask, Rect2i(Vector2i.ZERO, bounds.size), bounds.position)
	offset = Vector2i.ZERO
	moving = true
	return true

func set_offset(value: Vector2i) -> void:
	if moving:
		offset = value.clamp(-bounds.position, image_ref.get_size() - bounds.end)

func preview() -> Image:
	if not moving:
		return null
	if preview_image == null:
		preview_image = background.duplicate()
	elif preview_offset == offset:
		return preview_image
	else:
		var previous := Rect2i(bounds.position + preview_offset, bounds.size)
		preview_image.blit_rect(background, previous, previous.position)
	preview_image.blit_rect_mask(patch, paste_mask, Rect2i(Vector2i.ZERO, bounds.size), bounds.position + offset)
	preview_offset = offset
	return preview_image

func commit(document: RefCounted) -> bool:
	if not moving or offset == Vector2i.ZERO:
		cancel_move()
		return false
	var result := preview()
	var changed: bool = result.get_data() != image_ref.get_data()
	if changed:
		document.begin_change(true)
		image_ref.blit_rect(result, Rect2i(Vector2i.ZERO, image_ref.get_size()), Vector2i.ZERO)
	bounds.position += offset
	for index in polygon.size():
		polygon[index] += Vector2(offset)
	cancel_move()
	if changed:
		document.end_change()
	return changed

func cancel_move() -> void:
	moving = false
	offset = Vector2i.ZERO
	background = null
	patch = null
	paste_mask = null
	preview_image = null
	preview_offset = Vector2i.ZERO
