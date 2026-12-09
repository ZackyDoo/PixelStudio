@tool
extends RefCounted
## Reuse GPU textures; thumbnails never upload full-resolution animation frames.
const THUMBNAIL_SIZE = 64
var frames: Array[Image] = []
var entries: Dictionary = {}

func sync(images: Array[Image]) -> void:
	frames.assign(images)
	var retained: Dictionary = {}
	for image in frames:
		var key := image.get_instance_id()
		retained[key] = entries.get(key, {"thumbnail": null, "texture": null, "thumb_dirty": true, "texture_dirty": true})
	entries = retained

func invalidate(index: int = -1) -> void:
	if index >= 0 and index < frames.size():
		var entry: Dictionary = entries[frames[index].get_instance_id()]
		entry.thumb_dirty = true
		entry.texture_dirty = true
	else:
		for entry in entries.values():
			entry.thumb_dirty = true
			entry.texture_dirty = true

static func upload(existing: ImageTexture, image: Image) -> ImageTexture:
	if existing == null or existing.get_size() != Vector2(image.get_size()):
		return ImageTexture.create_from_image(image)
	existing.update(image)
	return existing

func thumbnail(index: int) -> ImageTexture:
	var image: Image = frames[index]
	var entry: Dictionary = entries[image.get_instance_id()]
	if entry.thumb_dirty:
		var small: Image = image.duplicate()
		var factor: float = minf(1.0, float(THUMBNAIL_SIZE) / maxi(image.get_width(), image.get_height()))
		if factor < 1.0:
			small.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_NEAREST)
		entry.thumbnail = upload(entry.thumbnail, small)
		entry.thumb_dirty = false
	return entry.thumbnail

func texture(index: int) -> ImageTexture:
	var image: Image = frames[index]
	var entry: Dictionary = entries[image.get_instance_id()]
	if entry.texture_dirty:
		entry.texture = upload(entry.texture, image)
		entry.texture_dirty = false
	return entry.texture
