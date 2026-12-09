@tool
extends RefCounted
## A quiet transparency tile using colors derived from the editor theme.
static func texture_for(control: Control) -> Texture2D:
	var base := background(control)
	var light_theme := base.get_luminance() > 0.5
	var first := base.darkened(0.04) if light_theme else base.lightened(0.06)
	var second := first.darkened(0.025) if light_theme else first.lightened(0.025)
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(first)
	image.fill_rect(Rect2i(0, 0, 8, 8), second)
	image.fill_rect(Rect2i(8, 8, 8, 8), second)
	return ImageTexture.create_from_image(image)

static func background(control: Control) -> Color:
	return control.get_theme_color("dark_color_2", "Editor") if control.has_theme_color("dark_color_2", "Editor") else Color(0.16, 0.16, 0.16)

static func draw_background(control: Control, texture: Texture2D, bounds: Rect2) -> void:
	# One texture pixel per screen pixel, anchored to the control rather than art.
	# Source and destination coordinates match, so moving/resizing bounds merely
	# reveals more of the same stationary tile pattern instead of restarting it.
	control.draw_texture_rect_region(texture, bounds, bounds, Color.WHITE, false, false)
