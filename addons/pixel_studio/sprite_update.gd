@tool
extends ConfirmationDialog

const MENU_ITEM := "Toggle Pixel Studio Sprite Update"
const PREFERENCE := "show_sprite_update"

var studio: Control
var action: Button
var target: AnimatedSprite2D
var library: SpriteFrames
var choices: OptionButton
var target_label: Label
var hint: Label

static func install(plugin: EditorPlugin, workbench: Control) -> void:
	var dialog := new()
	dialog.studio = workbench
	workbench.add_child(dialog)
	dialog.action = workbench.button(workbench.scene_export_actions, "Update Selected Sprite…", dialog.open)
	workbench.scene_export_actions.move_child(dialog.action, 1)
	dialog.action.tooltip_text = "Replace frames in one animation on the selected AnimatedSprite2D."
	dialog.action.visible = EditorInterface.get_editor_settings().get_project_metadata("pixel_studio", PREFERENCE, true)
	plugin.add_tool_menu_item(MENU_ITEM, dialog.toggle_action)
	EditorInterface.get_selection().selection_changed.connect(dialog.refresh_action)
	workbench.visibility_changed.connect(dialog.refresh_action)
	workbench.inspector_tabs.tab_changed.connect(func(_tab): dialog.refresh_action())
	dialog.refresh_action()

func _ready() -> void:
	title = "Update Selected Sprite"
	ok_button_text = "Replace Frames"
	dialog_hide_on_ok = false
	var fields := VBoxContainer.new()
	fields.custom_minimum_size.x = 320 * studio.ui_scale
	add_child(fields)
	target_label = studio.label("")
	target_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fields.add_child(target_label)
	var row := HBoxContainer.new()
	fields.add_child(row)
	row.add_child(studio.label("Animation"))
	choices = OptionButton.new()
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.fit_to_longest_item = false
	row.add_child(choices)
	hint = studio.label("")
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fields.add_child(hint)
	confirmed.connect(apply_update)

func toggle_action() -> void:
	action.visible = not action.visible
	EditorInterface.get_editor_settings().set_project_metadata("pixel_studio", PREFERENCE, action.visible)

func selected_sprite() -> AnimatedSprite2D:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var root := EditorInterface.get_edited_scene_root()
	if nodes.size() != 1 or root == null:
		return null
	var sprite := nodes[0] as AnimatedSprite2D
	if sprite == null or (sprite != root and sprite.owner != root) or sprite.sprite_frames == null or sprite.sprite_frames.get_animation_names().is_empty():
		return null
	return sprite

func refresh_action() -> void:
	action.disabled = selected_sprite() == null
	action.tooltip_text = "Select one AnimatedSprite2D with an animation in the current scene." if action.disabled else "Replace frames in one animation on the selected AnimatedSprite2D."

func open() -> void:
	target = selected_sprite()
	if target == null:
		refresh_action()
		return
	studio.canvas.finish_stroke()
	library = target.sprite_frames
	var node_path := str(EditorInterface.get_edited_scene_root().get_path_to(target))
	target_label.text = str(target.name) if node_path == "." else node_path
	target_label.tooltip_text = target_label.text
	choices.clear()
	for name in library.get_animation_names():
		choices.add_item(name)
		if name == target.animation:
			choices.select(choices.item_count - 1)
	var count: int = studio.document.frames.size()
	hint.text = "Replace with 1 Pixel Studio frame." if count == 1 else "Replace with %d Pixel Studio frames." % count
	get_ok_button().disabled = false
	popup_centered(Vector2i(360, 160) * studio.ui_scale)

func apply_update() -> void:
	if not is_instance_valid(target) or selected_sprite() != target or target.sprite_frames != library:
		hint.text = "Sprite changed. Reopen to try again."
		get_ok_button().disabled = true
		return
	var animation := StringName(choices.get_item_text(choices.selected))
	if not library.has_animation(animation):
		hint.text = "Animation changed. Reopen to try again."
		get_ok_button().disabled = true
		return
	# Swap in a private library so scenes sharing the original keep their frames.
	var replacement := library.duplicate() as SpriteFrames
	replacement.clear(animation)
	for index in studio.document.frames.size():
		var frame: Image = studio.document.frames[index]
		var duration := library.get_frame_duration(animation, index) if index < library.get_frame_count(animation) else 1.0
		replacement.add_frame(animation, ImageTexture.create_from_image(frame), duration)
	var undo := EditorInterface.get_editor_undo_redo()
	var root := EditorInterface.get_edited_scene_root()
	undo.create_action("Replace Sprite Animation Frames", UndoRedo.MERGE_DISABLE, root)
	undo.add_do_property(target, "sprite_frames", replacement)
	undo.add_undo_property(target, "sprite_frames", library)
	undo.commit_action()
	studio.scene_history_active = true
	hide()
	studio.status.text = "  Updated %s / %s. Save the scene to keep it." % [target.name, animation]
