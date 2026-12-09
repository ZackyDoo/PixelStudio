@tool
extends Control
const Checker = preload("res://addons/pixel_studio/checker.gd")
var checker: Texture2D

var image_texture: Texture2D:
	set(value):
		image_texture = value
		queue_redraw()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	clip_contents = true
	custom_minimum_size = Vector2(176, 176)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		checker = null
		queue_redraw()

func _draw() -> void:
	if checker == null:
		checker = Checker.texture_for(self)
	Checker.draw_background(self, checker, Rect2(Vector2.ZERO, size))
	if image_texture != null:
		var source := image_texture.get_size()
		var scale_factor := minf(size.x / source.x, size.y / source.y)
		var extent := source * (floorf(scale_factor) if scale_factor >= 1 else scale_factor)
		draw_texture_rect(image_texture, Rect2((size - extent) / 2, extent), false)
