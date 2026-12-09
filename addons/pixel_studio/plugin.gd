@tool
extends EditorPlugin

const Studio = preload("res://addons/pixel_studio/studio.gd")
const SpriteUpdate = preload("res://addons/pixel_studio/sprite_update.gd")
var studio: Control

func _enter_tree() -> void:
	studio = Studio.new()
	studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	studio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	EditorInterface.get_editor_main_screen().add_child(studio)
	studio.add_to_scene_requested.connect(_add_animated_sprite)
	SpriteUpdate.install(self, studio)
	studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	studio.hide()
	studio.horizontal_split.dragged.connect(func(_offset): queue_save_layout())
	studio.vertical_split.dragged.connect(func(_offset): queue_save_layout())
	studio.inspector_tabs.tab_changed.connect(func(_tab): queue_save_layout())

func _exit_tree() -> void:
	remove_tool_menu_item(SpriteUpdate.MENU_ITEM)
	if is_instance_valid(studio):
		studio.queue_free()

func _has_main_screen() -> bool:
	return true

func _make_visible(value: bool) -> void:
	if is_instance_valid(studio):
		studio.visible = value

func _get_plugin_name() -> String:
	return "Pixel Studio"

func _get_unsaved_status(for_scene: String) -> String:
	if not for_scene.is_empty() or not is_instance_valid(studio):
		return ""
	if studio.document.dirty or studio.canvas.drawing:
		return "Pixel Studio has unexported artwork. Save a local PNG recovery copy before closing?"
	return ""

func _save_external_data() -> void:
	if is_instance_valid(studio):
		studio.flush_recovery()

func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_base_control().get_theme_icon("ImageTexture", "EditorIcons")

func _get_window_layout(configuration: ConfigFile) -> void:
	if is_instance_valid(studio):
		configuration.set_value("pixel_studio", "inspector_tab", studio.inspector_tabs.current_tab)
		configuration.set_value("pixel_studio", "horizontal_split", studio.horizontal_split.split_offset)
		configuration.set_value("pixel_studio", "vertical_split", studio.vertical_split.split_offset)

func _set_window_layout(configuration: ConfigFile) -> void:
	if is_instance_valid(studio):
		studio.inspector_tabs.current_tab = clampi(int(configuration.get_value("pixel_studio", "inspector_tab", 0)), 0, studio.inspector_tabs.get_tab_count() - 1)
		studio.horizontal_split.split_offset = clampi(int(configuration.get_value("pixel_studio", "horizontal_split", 0)), -10000, 10000)
		studio.vertical_split.split_offset = clampi(int(configuration.get_value("pixel_studio", "vertical_split", studio.vertical_split.split_offset)), -10000, 10000)

func _add_animated_sprite(sprite: AnimatedSprite2D) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		sprite.free()
		studio.status.text = "  Create or open a scene first, then Add to scene."
		return
	var undo := get_undo_redo()
	undo.create_action("Add pixel art AnimatedSprite2D", UndoRedo.MERGE_DISABLE, root)
	undo.add_do_method(root, "add_child", sprite, true)
	undo.add_do_method(sprite, "set_owner", root)
	undo.add_do_reference(sprite)
	undo.add_undo_method(root, "remove_child", sprite)
	undo.commit_action()
	studio.scene_history_active = true
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(sprite)
	studio.status.text = "  Added %s / %d frames at %d FPS. Save the scene to keep it." % [sprite.name, sprite.sprite_frames.get_frame_count(sprite.animation), int(sprite.sprite_frames.get_animation_speed(sprite.animation))]
