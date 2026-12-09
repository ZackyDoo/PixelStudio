@tool
extends Control

signal chosen(secondary: bool)
var color := Color.WHITE
var selected: bool = false

func _ready() -> void:
	var scale: float = EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	custom_minimum_size = Vector2(32, 32) * scale
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		if event.pressed:
			grab_focus()
			chosen.emit(event.button_index == MOUSE_BUTTON_RIGHT)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_SPACE]:
		accept_event()
		chosen.emit(event.shift_pressed)

func _draw() -> void:
	# Paint color ourselves so the theme cannot tint pressed/hovered icons.
	var inset := Vector2(5, 5)
	var rect := Rect2(inset, size - inset * 2)
	draw_rect(rect, Color(0.35, 0.35, 0.35))
	var half := rect.size / 2
	draw_rect(Rect2(rect.position, half), Color(0.65, 0.65, 0.65))
	draw_rect(Rect2(rect.position + half, half), Color(0.65, 0.65, 0.65))
	draw_rect(rect, color)
	if selected or has_focus() or Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()):
		var accent := get_theme_color("accent_color", "Editor") if has_theme_color("accent_color", "Editor") else Color(0.5, 0.75, 1)
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), accent, false, 2)
