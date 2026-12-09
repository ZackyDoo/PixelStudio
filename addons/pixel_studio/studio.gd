@tool
extends PanelContainer

signal add_to_scene_requested(sprite: AnimatedSprite2D)
const Document = preload("res://addons/pixel_studio/document.gd")
const Canvas = preload("res://addons/pixel_studio/canvas.gd")
const SheetSlicer = preload("res://addons/pixel_studio/sheet_slicer.gd")
const SheetPicker = preload("res://addons/pixel_studio/sheet_picker.gd")
const Preview = preload("res://addons/pixel_studio/preview.gd")
const PalettePanel = preload("res://addons/pixel_studio/palette_panel.gd")
const FrameCache = preload("res://addons/pixel_studio/frame_cache.gd")
const RecoveryStore = preload("res://addons/pixel_studio/recovery_store.gd")
var recovery_store := RecoveryStore.new()
var recovery_enabled: bool = Engine.is_editor_hint()
var recovery_timer: Timer
var recovery_pending: bool = false
var recovery_checked: bool = false
var recovery_dialog: ConfirmationDialog
var recovery_discard_button: Button
var recovery_discard: ConfirmationDialog
var recovery_notice: HBoxContainer
var recovery_label: Label
var name_edit_session: int = 0
var recovery_saved_revision: int = -1
var recovery_saved_current: int = -1
var recovery_saved_path: String = ""
var frame_cache := FrameCache.new()
var play_button: Button
var inspector_tabs: TabContainer
var scene_export_actions: VBoxContainer
var horizontal_split: HSplitContainer
var vertical_split: VSplitContainer
var frame_actions: Dictionary = {}
var scene_history_active: bool = false
var frames_panel: VBoxContainer
var frames_toggle: CheckButton
var displayed_frame: Image
var palette_panel: PalettePanel
var document := Document.new()
var canvas: Canvas
var frame_list: ItemList
var preview: Preview
var title_label: Label
var status: Label
var frame_count: Label
var primary: ColorPickerButton
var secondary: ColorPickerButton
var fps_spin: SpinBox
var file_dialog: FileDialog
var new_dialog: ConfirmationDialog
var discard_dialog: ConfirmationDialog
var import_dialog: ConfirmationDialog
var import_info: Label
var import_width: SpinBox
var import_height: SpinBox
var import_columns: SpinBox
var import_rows: SpinBox
var import_picker: SheetPicker
var import_zoom_label: Label
var import_settings: VBoxContainer
var import_settings_toggle: Button
var import_clear: Button
var import_auto_slice: Button
var import_slice_job: SheetSlicer
var import_slice_task: int = -1
var import_order: OptionButton
var import_select_all: Button
var import_gap_x: SpinBox
var import_gap_y: SpinBox
var import_offset_x: SpinBox
var import_offset_y: SpinBox
var import_sync: bool = false
var import_grid_error: bool = false
var import_source: Image
var import_mode: OptionButton
var import_hint: Label
var width_spin: SpinBox
var height_spin: SpinBox
var png_mode: OptionButton
var png_dialog: ConfirmationDialog
var png_scale: SpinBox
var png_size_label: Label
var png_format_hint: Label
var animation_name: LineEdit
var loop_toggle: CheckBox
var autoplay_toggle: CheckBox
var tool_buttons: Dictionary = {}
var path: String:
	get: return document.source_path
	set(value):
		document.set_source_path(value)
		if is_instance_valid(recovery_timer):
			schedule_recovery()
var file_action: String = ""
var playing: bool = true
var preview_index: int = 0
var elapsed: float = 0
var pending_action: Callable
var rebuilding: bool = false
var image_export_path: String = ""
var ui_scale: float = 1.0
var icon_bindings: Array[Dictionary] = []
var zoom_label: Label
var onion_button: Button
var brush_spin: SpinBox
var brush_shape: OptionButton
var right_click_mode: OptionButton
var perfect_toggle: CheckBox
var brush_controls: HFlowContainer
var selection_controls: HBoxContainer
var resize_dialog: ConfirmationDialog
var resize_width: SpinBox
var resize_height: SpinBox
var resize_mode: OptionButton
var resize_anchor: OptionButton
var resize_lock: CheckBox
var resize_preset: OptionButton
var resize_hint: Label
var resize_ratio := Vector2.ONE
var resize_sync: bool = false
const TOOL_ICONS = {"Pencil": "Edit", "Eraser": "Eraser", "Fill": "Bucket", "Picker": "ColorPick", "Select": "ToolSelect", "Lasso": "Polygon2D"}

func _ready() -> void:
	# Inherit the actual editor theme, including its font, scale, colors and styles.
	if Engine.is_editor_hint():
		ui_scale = EditorInterface.get_editor_scale()
	var root := VBoxContainer.new()
	add_child(root)
	build_header(root)
	build_recovery(root)
	var horizontal := HSplitContainer.new()
	horizontal_split = horizontal
	horizontal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(horizontal)
	var workspace := VSplitContainer.new()
	vertical_split = workspace
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	horizontal.add_child(workspace)
	build_canvas(workspace)
	build_frames(workspace)
	set_frames_visible(frames_toggle.button_pressed)
	workspace.split_offset = int(540 * ui_scale)
	build_inspector(horizontal)
	status = label("")
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root.add_child(status)
	build_dialogs()
	primary.color_changed.connect(func(c): canvas.ink = c)
	secondary.color_changed.connect(func(c): canvas.secondary = c)
	canvas.picked.connect(func(c): primary.color = c; canvas.ink = c)
	canvas.hovered.connect(func(p):
		if canvas.inside(p):
			status.text = "%d × %d px | Frame %d of %d | Position: %d, %d" % [document.width, document.height, document.current + 1, document.frames.size(), p.x, p.y])
	canvas.view_changed.connect(update_zoom)
	document.pixels_changed.connect(func(index): frame_cache.invalidate(index))
	document.changed.connect(func():
		scene_history_active = false
		refresh(false)
		schedule_recovery())
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			scene_history_active = false
			canvas.finish_stroke())
	select_tool("Pencil")
	refresh()
	visibility_changed.connect(func():
		if is_visible_in_tree():
			call_deferred("offer_recovery"))
	call_deferred("offer_recovery")

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		call_deferred("refresh_editor_icons")

func refresh_editor_icons() -> void:
	for binding in icon_bindings:
		if is_instance_valid(binding.control):
			binding.control.icon = editor_icon(binding.name)

func editor_icon(key: String) -> Texture2D:
	return get_theme_icon(key, "EditorIcons") if has_theme_icon(key, "EditorIcons") else null

func sync_animation_settings(edit_group: String = "") -> void:
	if rebuilding or animation_name == null or loop_toggle == null or autoplay_toggle == null:
		return
	document.set_animation_settings(animation_name.text, loop_toggle.button_pressed, autoplay_toggle.button_pressed, edit_group)

func apply_focused_spin(control: SpinBox) -> void:
	if control.get_line_edit().has_focus():
		control.apply()

func build_recovery(root: VBoxContainer) -> void:
	recovery_notice = HBoxContainer.new()
	root.add_child(recovery_notice)
	recovery_label = label("A previous Pixel Studio session is available.")
	recovery_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recovery_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	recovery_notice.add_child(recovery_label)
	button(recovery_notice, "Review Recovery…", show_recovery)
	recovery_notice.hide()
	recovery_timer = Timer.new()
	recovery_timer.one_shot = true
	recovery_timer.wait_time = 1.5
	recovery_timer.timeout.connect(func(): flush_recovery(false))
	add_child(recovery_timer)
	recovery_dialog = ConfirmationDialog.new()
	recovery_dialog.title = "Recover Pixel Studio Session"
	recovery_dialog.ok_button_text = "Recover"
	recovery_dialog.cancel_button_text = "Cancel"
	recovery_dialog.canceled.connect(func():
		if recovery_pending and Engine.is_editor_hint():
			EditorInterface.call_deferred("set_main_screen_editor", "2D"))
	recovery_discard_button = recovery_dialog.add_button("Discard Recovery…", false, "discard")
	recovery_dialog.custom_action.connect(func(_action): recovery_dialog.hide(); recovery_discard.popup_centered())
	recovery_dialog.confirmed.connect(func(): recovery_dialog.hide(); guard(restore_recovery))
	add_child(recovery_dialog)
	recovery_discard = ConfirmationDialog.new()
	recovery_discard.title = "Discard Recovery Copy"
	recovery_discard.dialog_text = "Delete the previous recovery copy? Your current artwork and exported files stay unchanged."
	recovery_discard.ok_button_text = "Discard Recovery"
	recovery_discard.canceled.connect(func(): call_deferred("show_recovery"))
	recovery_discard.confirmed.connect(func():
		var error: Error = recovery_store.clear()
		if error == OK:
			recovery_saved_revision = -1
			recovery_pending = false
			recovery_notice.hide()
			recovery_dialog.hide()
			schedule_recovery()
		else:
			status.text = "  Recovery copy was preserved: " + error_string(error)
			call_deferred("show_recovery"))
	add_child(recovery_discard)

func offer_recovery() -> void:
	if not recovery_enabled or not is_visible_in_tree():
		return
	if recovery_pending:
		show_recovery()
		return
	if recovery_checked:
		return
	recovery_checked = true
	if recovery_store.exists():
		recovery_pending = true
		recovery_notice.show()
		show_recovery()

func show_recovery() -> void:
	if not recovery_enabled:
		status.text = "  Recovery is available in the Godot editor."
		return
	var session: Dictionary = recovery_store.load_session()
	recovery_discard_button.disabled = not recovery_pending
	if session.error == OK:
		if recovery_pending:
			recovery_notice.show()
		recovery_dialog.get_ok_button().disabled = false
		recovery_dialog.dialog_text = "Restore %d frames at %d × %d pixels (%d FPS)?\nRecovery is a local safety copy; use Export to save artwork normally.\nCancel returns to 2D and keeps this copy for later." % [session.state.frames.size(), session.state.width, session.state.height, session.state.fps]
		if session.recovered_previous:
			recovery_dialog.dialog_text += "\nThe newest copy was incomplete; an earlier valid copy is available."
	else:
		recovery_dialog.get_ok_button().disabled = true
		recovery_dialog.dialog_text = "No readable recovery session was found.\nExisting recovery files have been preserved."
	recovery_dialog.popup_centered()

func restore_recovery() -> void:
	var session: Dictionary = recovery_store.load_session()
	if session.error != OK:
		status.text = "  Could not recover: " + error_string(session.error)
		if recovery_pending:
			call_deferred("show_recovery")
		return
	canvas.finish_stroke()
	recovery_pending = false
	recovery_notice.hide()
	document.begin_change()
	document.width = session.state.width
	document.height = session.state.height
	document.frames.assign(session.state.frames)
	document.current = session.state.current
	document.fps = session.state.fps
	document.animation_name = session.settings.animation_name
	document.loop = session.settings.loop
	document.autoplay = session.settings.autoplay
	document.source_path = session.settings.get("source_path", "")
	document.next_document_id += 1
	document.document_id = document.next_document_id
	document.end_change()
	fit_canvas()
	status.text = "  Recovered session. Export a PNG sheet or Godot scene to keep it."

func schedule_recovery() -> void:
	if not recovery_enabled or recovery_pending or not is_inside_tree():
		return
	if document.dirty:
		recovery_timer.start()
	else:
		recovery_timer.stop()
		recovery_saved_revision = -1
		var error: Error = recovery_store.clear()
		if error != OK:
			status.text = "  Artwork exported; recovery cleanup failed: " + error_string(error)

func flush_recovery(finish_gesture: bool = true) -> Error:
	if not recovery_enabled or recovery_pending:
		return OK
	if not finish_gesture and (canvas.drawing or canvas.selecting or canvas.selection.moving):
		recovery_timer.start(0.5)
		return OK
	if finish_gesture:
		canvas.finish_stroke()
		sync_animation_settings()
	if document.dirty and recovery_saved_revision == document.revision and recovery_saved_current == document.current and recovery_saved_path == document.source_path and recovery_store.exists():
		return OK
	var error: Error = recovery_store.save(document, {"animation_name": document.animation_name, "loop": document.loop, "autoplay": document.autoplay, "source_path": document.source_path}) if document.dirty else recovery_store.clear()
	if error != OK and is_instance_valid(status):
		status.text = "  Recovery could not be saved: %s. Export your artwork before closing." % error_string(error)
	elif error == OK:
		recovery_saved_revision = document.revision if document.dirty else -1
		recovery_saved_current = document.current
		recovery_saved_path = document.source_path
	return error

func build_header(root: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	root.add_child(header)
	var menu := MenuButton.new()
	menu.text = "Sprite"
	header.add_child(menu)
	var popup := menu.get_popup()
	for item in ["New Sprite…", "Import PNG…", "Export Image / Animation…", "Export AnimatedSprite2D Scene…", "Resize…", "Recover Session…"]:
		popup.add_item(item)
	popup.id_pressed.connect(func(id):
		match id:
			0: guard(func(): new_dialog.popup_centered())
			1: guard(func(): choose_file("import"))
			2: choose_file("png")
			3: choose_file("scene")
			4: show_resize()
			5: show_recovery()
	)
	header.add_child(VSeparator.new())
	title_label = label("Untitled")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(title_label)
	frames_toggle = CheckButton.new()
	frames_toggle.text = "Frames"
	frames_toggle.tooltip_text = "Show the animation frame strip. Hide it for more drawing space."
	frames_toggle.button_pressed = bool(EditorInterface.get_editor_settings().get_project_metadata("pixel_studio", "show_frames", true)) if Engine.is_editor_hint() else true
	frames_toggle.toggled.connect(set_frames_visible)
	header.add_child(frames_toggle)
	button(header, "Resize…", show_resize)
	icon_button(header, "New", "New sprite", func(): guard(func(): new_dialog.popup_centered()))
	icon_button(header, "Load", "Import PNG", func(): guard(func(): choose_file("import")))
	icon_button(header, "Save", "Export image / animation (Ctrl+S)", func(): choose_file("png"))

func build_canvas(parent: Node) -> void:
	var viewport := VBoxContainer.new()
	viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(viewport)
	var tools := HBoxContainer.new()
	viewport.add_child(tools)
	for entry in [["Pencil", "B"], ["Eraser", "E"], ["Fill", "F"], ["Picker", "I"], ["Select", "M"], ["Lasso", "L"]]:
		var tool_name: String = entry[0]
		var tool_label: String = "Rectangle Selection" if tool_name == "Select" else ("Lasso Selection" if tool_name == "Lasso" else tool_name)
		var b := icon_button(tools, TOOL_ICONS[tool_name], "%s (%s)" % [tool_label, entry[1]], func(): select_tool(tool_name); canvas.grab_focus())
		b.toggle_mode = true
		tool_buttons[tool_name] = b
	tools.add_child(VSeparator.new())
	primary = ColorPickerButton.new()
	primary.color = Color.WHITE
	primary.custom_minimum_size = Vector2(32, 26) * ui_scale
	primary.tooltip_text = "Primary color (left mouse button)"
	tools.add_child(primary)
	secondary = ColorPickerButton.new()
	secondary.color = Color.BLACK
	secondary.custom_minimum_size = Vector2(32, 26) * ui_scale
	secondary.tooltip_text = "Secondary color (right mouse button)"
	tools.add_child(secondary)
	icon_button(tools, "Reload", "Swap colors (X)", swap_colors)
	tools.add_child(VSeparator.new())
	canvas = Canvas.new()
	canvas.document = document
	canvas.ink = primary.color
	canvas.secondary = secondary.color
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var grid := icon_button(tools, "Grid", "Show clean pixel grid on a plain transparency background (600% zoom and above).", func(): pass)
	grid.toggle_mode = true
	grid.button_pressed = false
	grid.toggled.connect(func(value): canvas.show_grid = value; canvas.queue_redraw())
	onion_button = icon_button(tools, "Onion", "Onion skin: previous frame in red, next frame in blue. Guides also show over opaque artwork.", func(): pass)
	onion_button.toggle_mode = true
	onion_button.toggled.connect(func(value): canvas.onion = value)
	var mirror := icon_button(tools, "MirrorX", "Mirror drawing horizontally", func(): pass)
	mirror.toggle_mode = true
	mirror.toggled.connect(func(value): canvas.mirror = value)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(spacer)
	icon_button(tools, "ZoomLess", "Zoom out (stops at Fit)", func(): canvas.change_zoom(0.8))
	zoom_label = label("100%")
	zoom_label.custom_minimum_size.x = 48 * ui_scale
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tools.add_child(zoom_label)
	icon_button(tools, "ZoomMore", "Zoom in (mouse wheel zooms at the cursor)", func(): canvas.change_zoom(1.25))
	icon_button(tools, "ZoomReset", "Fit canvas", fit_canvas)
	brush_controls = HFlowContainer.new()
	viewport.add_child(brush_controls)
	brush_controls.add_child(label("Brush Size"))
	brush_spin = spin(brush_controls, 1, 32, 1)
	brush_spin.custom_minimum_size.x = 72 * ui_scale
	brush_spin.tooltip_text = "Size in artwork pixels. [ decreases, ] increases."
	brush_spin.value_changed.connect(func(value):
		canvas.finish_stroke()
		canvas.brush_size = int(value)
		if is_instance_valid(perfect_toggle):
			perfect_toggle.disabled = int(value) != 1 or canvas.tool != "Pencil")
	brush_controls.add_child(label("px"))
	brush_shape = OptionButton.new()
	brush_shape.add_item("Square")
	brush_shape.add_item("Round")
	brush_shape.item_selected.connect(func(index): canvas.finish_stroke(); canvas.round_brush = index == 1)
	brush_controls.add_child(brush_shape)
	perfect_toggle = check(brush_controls, "Pixel Perfect (1 px)", false, func(value):
		canvas.finish_stroke()
		canvas.pixel_perfect = value
		if Engine.is_editor_hint():
			EditorInterface.get_editor_settings().set_project_metadata("pixel_studio", "pixel_perfect", value))
	if Engine.is_editor_hint():
		perfect_toggle.button_pressed = EditorInterface.get_editor_settings().get_project_metadata("pixel_studio", "pixel_perfect", false)
	perfect_toggle.tooltip_text = "For the 1 px pencil: removes extra corner pixels in stair-step strokes. Larger brushes, eraser, and fill keep their normal behavior."
	var right_controls := HBoxContainer.new()
	brush_controls.add_child(right_controls)
	right_controls.add_child(label("Right Click"))
	right_click_mode = OptionButton.new()
	right_click_mode.add_item("Secondary Color")
	right_click_mode.add_item("Eraser")
	if Engine.is_editor_hint():
		right_click_mode.select(1 if EditorInterface.get_editor_settings().get_project_metadata("pixel_studio", "right_click_eraser", false) else 0)
	canvas.right_click_eraser = right_click_mode.selected == 1
	if canvas.right_click_eraser:
		secondary.tooltip_text = "Stored secondary color (right-click currently erases)"
	right_click_mode.item_selected.connect(func(index):
		canvas.finish_stroke()
		canvas.right_click_eraser = index == 1
		secondary.tooltip_text = "Stored secondary color (right-click currently erases)" if index == 1 else "Secondary color (right mouse button)"
		if Engine.is_editor_hint():
			EditorInterface.get_editor_settings().set_project_metadata("pixel_studio", "right_click_eraser", index == 1))
	right_controls.add_child(right_click_mode)
	selection_controls = HBoxContainer.new()
	viewport.add_child(selection_controls)
	var selection_hint := label("Select, then drag inside to move. Arrows nudge. Esc cancels.")
	selection_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selection_hint.tooltip_text = selection_hint.text
	selection_controls.add_child(selection_hint)
	button(selection_controls, "Deselect", func(): canvas.clear_selection(); canvas.grab_focus())
	selection_controls.hide()
	viewport.add_child(canvas)

func build_frames(parent: Node) -> void:
	var dock := VBoxContainer.new()
	frames_panel = dock
	dock.custom_minimum_size.y = 150 * ui_scale
	parent.add_child(dock)
	var toolbar := HBoxContainer.new()
	dock.add_child(toolbar)
	frame_count = label("Frames")
	frame_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(frame_count)
	frame_actions.add = icon_button(toolbar, "Add", "Add blank frame", func(): canvas.finish_stroke(); document.add_frame())
	frame_actions.duplicate = icon_button(toolbar, "Duplicate", "Duplicate frame", func(): canvas.finish_stroke(); document.add_frame(true))
	frame_actions.delete = icon_button(toolbar, "Remove", "Delete frame", func(): canvas.finish_stroke(); document.delete_frame())
	toolbar.add_child(VSeparator.new())
	frame_actions.left = icon_button(toolbar, "MoveLeft", "Move frame left", func(): move_frame(-1))
	frame_actions.right = icon_button(toolbar, "MoveRight", "Move frame right", func(): move_frame(1))
	toolbar.add_child(VSeparator.new())
	frame_actions.undo = icon_button(toolbar, "UndoRedo", "Undo canvas change (Ctrl+Z)", artwork_history.bind(false))
	frame_actions.redo = icon_button(toolbar, "Redo", "Redo canvas change (Ctrl+Y)", artwork_history.bind(true))
	frame_list = ItemList.new()
	frame_list.max_columns = 0
	frame_list.icon_mode = ItemList.ICON_MODE_TOP
	frame_list.fixed_icon_size = Vector2i(Vector2(64, 64) * ui_scale)
	frame_list.fixed_column_width = int(86 * ui_scale)
	frame_list.same_column_width = true
	frame_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame_list.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame_list.item_selected.connect(func(index):
		canvas.finish_stroke()
		document.current = index
		refresh(false))
	dock.add_child(frame_list)

func set_frames_visible(value: bool) -> void:
	if frames_panel != null:
		frames_panel.visible = value
	if frames_toggle != null:
		frames_toggle.set_pressed_no_signal(value)
	if Engine.is_editor_hint():
		EditorInterface.get_editor_settings().set_project_metadata("pixel_studio", "show_frames", value)

func tab(parent: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return column

func build_inspector(parent: Node) -> void:
	var tabs := TabContainer.new()
	inspector_tabs = tabs
	tabs.custom_minimum_size.x = 264 * ui_scale
	parent.add_child(tabs)
	var animation := tab(tabs, "Animation")
	preview = Preview.new()
	preview.custom_minimum_size = Vector2(180, 180) * ui_scale
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	animation.add_child(preview)
	var playback := HBoxContainer.new()
	animation.add_child(playback)
	play_button = icon_button(playback, "Pause", "Pause preview", func(): pass)
	play_button.toggle_mode = true
	play_button.button_pressed = true
	play_button.toggled.connect(func(value):
		playing = value
		elapsed = 0
		if playing and preview_index == document.frames.size() - 1:
			preview_index = 0
			preview.image_texture = frame_cache.texture(preview_index)
		update_play_button())
	playback.add_child(label("Preview"))
	animation.add_child(HSeparator.new())
	var properties := GridContainer.new()
	properties.columns = 2
	animation.add_child(properties)
	properties.add_child(label("Animation"))
	animation_name = LineEdit.new()
	animation_name.max_length = 64
	animation_name.text = "pixel_art"
	animation_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	properties.add_child(animation_name)
	animation_name.focus_entered.connect(func(): name_edit_session += 1)
	animation_name.text_changed.connect(func(_text):
		if not rebuilding:
			sync_animation_settings("name:%d" % name_edit_session if animation_name.has_focus() else ""))
	properties.add_child(label("Speed (FPS)"))
	fps_spin = spin(properties, 1, 30, 8)
	fps_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_spin.value_changed.connect(func(value):
		if not rebuilding and int(value) != document.fps:
			canvas.finish_stroke()
			document.set_fps(int(value)))
	loop_toggle = check(animation, "Loop", true, func(_value): sync_animation_settings())
	autoplay_toggle = check(animation, "Autoplay on scene start", true, func(_value): sync_animation_settings())
	animation.add_child(HSeparator.new())
	animation.add_child(label("Transform Frame"))
	var transform := HBoxContainer.new()
	animation.add_child(transform)
	icon_button(transform, "MirrorX", "Flip frame horizontally", func(): transform_frame(true))
	icon_button(transform, "MirrorY", "Flip frame vertically", func(): transform_frame(false))
	icon_button(transform, "Remove", "Clear frame", func():
		canvas.finish_stroke()
		document.begin_change(true)
		document.frames[document.current].fill(Color.TRANSPARENT)
		document.end_change())
	var palette := tab(tabs, "Palette")
	palette_panel = PalettePanel.new()
	palette_panel.ink_picker = primary
	palette_panel.secondary_picker = secondary
	palette_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_panel.color_selected.connect(func(color): primary.color = color; canvas.ink = color)
	palette_panel.secondary_selected.connect(func(color): secondary.color = color; canvas.secondary = color)
	palette.add_child(palette_panel)
	var export_tab := tab(tabs, "Export")
	export_tab.add_child(label("Image / Animation"))
	button(export_tab, "Export Current Frame PNG…", func(): png_mode.select(0); choose_file("png"))
	button(export_tab, "Export Sprite Sheet PNG…", func(): png_mode.select(1); choose_file("png"))
	button(export_tab, "Export Animated GIF…", func(): png_mode.select(2); choose_file("png"))
	var png_hint := label("Choose frame and export scale before saving. Use 8× or 16× for a larger image to share.")
	png_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	export_tab.add_child(png_hint)
	export_tab.add_child(HSeparator.new())
	export_tab.add_child(label("AnimatedSprite2D"))
	scene_export_actions = VBoxContainer.new()
	export_tab.add_child(scene_export_actions)
	button(scene_export_actions, "Add to Scene", request_scene_node)
	button(scene_export_actions, "Export Scene…", func(): choose_file("scene"))

func label(text: String, _font_size: int = 0) -> Label:
	var result := Label.new()
	result.text = text
	return result

func button(parent: Node, text: String, action: Callable) -> Button:
	var result := Button.new()
	result.text = text
	result.pressed.connect(action)
	parent.add_child(result)
	return result

func icon_button(parent: Node, icon_name: String, tip: String, action: Callable) -> Button:
	var result := button(parent, "", action)
	result.theme_type_variation = &"FlatButton"
	result.icon = editor_icon(icon_name)
	result.custom_minimum_size = Vector2(26, 26) * ui_scale
	result.tooltip_text = tip
	result.focus_mode = Control.FOCUS_NONE
	icon_bindings.append({"control": result, "name": icon_name})
	return result

func check(parent: Node, text: String, value: bool, action: Callable) -> CheckBox:
	var result := CheckBox.new()
	result.text = text
	result.button_pressed = value
	result.toggled.connect(action)
	parent.add_child(result)
	return result

func update_zoom() -> void:
	if is_instance_valid(zoom_label):
		zoom_label.text = "%d%%" % roundi(canvas.pixel_scale() * 100)

func spin(parent: Node, low: int, high: int, value: int) -> SpinBox:
	var result := SpinBox.new()
	result.min_value = low
	result.max_value = high
	result.value = value
	parent.add_child(result)
	return result

func select_tool(value: String) -> void:
	canvas.finish_stroke()
	if canvas.tool != value:
		canvas.clear_selection()
	canvas.tool = value
	var selecting: bool = value in ["Select", "Lasso"]
	brush_controls.visible = not selecting
	selection_controls.visible = selecting
	brush_spin.editable = value in ["Pencil", "Eraser"]
	brush_shape.disabled = not brush_spin.editable
	perfect_toggle.disabled = value != "Pencil" or canvas.brush_size != 1
	for key in tool_buttons:
		tool_buttons[key].button_pressed = key == value

func activate_tool(value: String) -> void:
	select_tool(value)
	canvas.grab_focus()

func swap_colors() -> void:
	var old := primary.color
	primary.color = secondary.color
	secondary.color = old
	canvas.ink = primary.color
	canvas.secondary = secondary.color

func refresh(force_textures: bool = true) -> void:
	if canvas == null:
		return
	rebuilding = true
	var keep_playback: bool = not force_textures and displayed_frame == document.frames[document.current] and frame_cache.frames.size() == document.frames.size()
	displayed_frame = document.frames[document.current]
	frame_cache.sync(document.frames)
	if force_textures:
		frame_cache.invalidate()
		canvas.invalidate_onion()
	canvas.use_frame_texture(frame_cache.texture(document.current))
	title_label.text = "%s%s - %d × %d" % [path.get_file() if not path.is_empty() else "Untitled", " (*)" if document.dirty else "", document.width, document.height]
	fps_spin.value = document.fps
	if animation_name.text != document.animation_name:
		animation_name.text = document.animation_name
	loop_toggle.set_pressed_no_signal(document.loop)
	autoplay_toggle.set_pressed_no_signal(document.autoplay)
	frame_count.text = "Frames (%d)" % document.frames.size()
	if frame_list.item_count != document.frames.size():
		frame_list.clear()
		for i in document.frames.size():
			frame_list.add_item(str(i + 1))
	for i in document.frames.size():
		var thumbnail := frame_cache.thumbnail(i)
		if frame_list.get_item_icon(i) != thumbnail:
			frame_list.set_item_icon(i, thumbnail)
	frame_list.queue_redraw()
	frame_list.select(document.current)
	frame_list.ensure_current_is_visible()
	if not keep_playback:
		preview_index = document.current
		elapsed = 0
	preview.image_texture = frame_cache.texture(preview_index)
	status.text = "%d × %d px | %d frames | B: Pencil  E: Eraser  F: Fill  I: Color Picker" % [document.width, document.height, document.frames.size()]
	update_zoom()
	refresh_frame_actions()
	rebuilding = false

func refresh_frame_actions() -> void:
	var count: int = document.frames.size()
	var at_limit: bool = count >= Document.MAX_FRAMES or document.width * document.height * (count + 1) > Document.MAX_DOCUMENT_PIXELS
	frame_actions.add.disabled = at_limit
	frame_actions.duplicate.disabled = at_limit
	frame_actions.delete.disabled = count == 1
	frame_actions.left.disabled = document.current == 0
	frame_actions.right.disabled = document.current == count - 1
	frame_actions.undo.disabled = document.undo_stack.is_empty()
	frame_actions.redo.disabled = document.redo_stack.is_empty()

func _process(delta: float) -> void:
	poll_import_slice()
	if not is_visible_in_tree() or preview == null or not preview.is_visible_in_tree() or not playing or document.frames.size() < 2:
		return
	elapsed += delta
	var steps: int = floori(elapsed * document.fps)
	if steps > 0:
		elapsed -= float(steps) / document.fps
		if loop_toggle.button_pressed:
			preview_index = (preview_index + steps) % document.frames.size()
		else:
			preview_index = mini(preview_index + steps, document.frames.size() - 1)
			if preview_index == document.frames.size() - 1:
				playing = false
				play_button.set_pressed_no_signal(false)
				update_play_button()
		preview.image_texture = frame_cache.texture(preview_index)

func update_play_button() -> void:
	var key: String = "Pause" if playing else "Play"
	for binding in icon_bindings:
		if binding.control == play_button:
			binding.name = key
	play_button.icon = editor_icon(key)
	play_button.tooltip_text = "Pause preview" if playing else "Play preview"

func move_frame(direction: int) -> void:
	canvas.finish_stroke()
	var destination := document.current + direction
	if destination < 0 or destination >= document.frames.size():
		return
	document.begin_change()
	var frame: Image = document.frames.pop_at(document.current)
	document.frames.insert(destination, frame)
	document.current = destination
	document.end_change()

func transform_frame(horizontal: bool) -> void:
	canvas.finish_stroke()
	document.begin_change(true)
	if horizontal:
		document.frames[document.current].flip_x()
	else:
		document.frames[document.current].flip_y()
	document.end_change()

func build_dialogs() -> void:
	file_dialog = FileDialog.new()
	file_dialog.size = Vector2i(850, 560)
	file_dialog.file_selected.connect(file_selected)
	add_child(file_dialog)
	png_dialog = ConfirmationDialog.new()
	png_dialog.title = "Export Image / Animation"
	png_dialog.ok_button_text = "Choose File…"
	add_child(png_dialog)
	var png_options := VBoxContainer.new()
	png_options.custom_minimum_size.x = 340 * ui_scale
	png_dialog.add_child(png_options)
	png_options.add_child(label("Image"))
	png_mode = OptionButton.new()
	png_mode.add_item("Current Frame PNG")
	png_mode.add_item("Sprite Sheet PNG (All Frames)")
	png_mode.add_item("Animated GIF (All Frames)")
	png_mode.selected = 1
	png_options.add_child(png_mode)
	png_options.add_child(label("Export Scale"))
	png_scale = spin(png_options, 1, 32, 1)
	png_scale.suffix = "×"
	var scale_presets := HBoxContainer.new()
	png_options.add_child(scale_presets)
	for factor in [1, 4, 8, 16]:
		button(scale_presets, "%d×" % factor, func(): png_scale.value = factor)
	png_size_label = label("")
	png_options.add_child(png_size_label)
	png_options.add_child(label("1×: original size · 8× / 16×: larger for sharing\nCrisp pixel edges. Working artwork stays unchanged."))
	png_format_hint = label("")
	png_options.add_child(png_format_hint)
	png_scale.value_changed.connect(func(_value): update_png_options())
	png_mode.item_selected.connect(func(_index): update_png_options())
	png_dialog.confirmed.connect(func(): png_dialog.hide(); choose_file("png", true))
	new_dialog = ConfirmationDialog.new()
	new_dialog.title = "New pixel artwork"
	var dimensions := VBoxContainer.new()
	new_dialog.add_child(dimensions)
	dimensions.add_child(label("Width / pixels", 12))
	width_spin = spin(dimensions, 1, Document.MAX_SIZE, 32)
	dimensions.add_child(label("Height / pixels", 12))
	height_spin = spin(dimensions, 1, Document.MAX_SIZE, 32)
	new_dialog.confirmed.connect(func():
		canvas.finish_stroke()
		apply_focused_spin(width_spin)
		apply_focused_spin(height_spin)
		image_export_path = ""
		document.reset(int(width_spin.value), int(height_spin.value))
		fit_canvas())
	add_child(new_dialog)
	discard_dialog = ConfirmationDialog.new()
	discard_dialog.title = "Unexported changes"
	discard_dialog.dialog_text = "Continue without exporting? You can undo the replacement while this editor stays open."
	discard_dialog.ok_button_text = "Continue"
	discard_dialog.confirmed.connect(func(): discard_dialog.hide(); pending_action.call())
	discard_dialog.canceled.connect(func():
		if recovery_pending:
			call_deferred("show_recovery"))
	add_child(discard_dialog)
	build_import_dialog()
	build_resize_dialog()

func build_import_dialog() -> void:
	import_dialog = ConfirmationDialog.new()
	import_dialog.title = "Import PNG"
	import_dialog.unresizable = false
	import_dialog.dialog_hide_on_ok = false
	import_dialog.min_size = Vector2i(660, 460) * ui_scale
	var fields := VBoxContainer.new()
	import_dialog.add_child(fields)
	# Keep the filename in the window title, as in other native editor dialogs.
	import_info = label("")
	import_info.hide()
	fields.add_child(import_info)
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	fields.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(left)
	var toolbar := HBoxContainer.new()
	left.add_child(toolbar)
	toolbar.add_child(label("Frame Order"))
	import_order = OptionButton.new()
	import_order.custom_minimum_size.x = 180 * ui_scale
	for title in ["As Selected", "By Row", "By Column"]:
		import_order.add_item(title)
	import_order.tooltip_text = "Frame order"
	import_order.item_selected.connect(func(index): import_picker.display_order = index; import_picker.queue_redraw())
	toolbar.add_child(import_order)
	import_select_all = button(toolbar, "Select All", func(): import_picker.select_all())
	import_clear = button(toolbar, "Select None", func(): import_picker.select_none())
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	toolbar.add_child(spacer)
	import_settings_toggle = icon_button(toolbar, "Forward", "Hide Settings", toggle_import_settings)
	if not Engine.is_editor_hint(): import_settings_toggle.text = "›"
	var preview_area := Control.new()
	preview_area.custom_minimum_size = Vector2(240, 180) * ui_scale
	preview_area.size_flags_vertical = SIZE_EXPAND_FILL
	preview_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(preview_area)
	import_picker = SheetPicker.new()
	preview_area.add_child(import_picker)
	import_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Float the compact zoom controls over the preview, like SpriteFrames.
	var zoom_bar := HBoxContainer.new()
	zoom_bar.position = Vector2(6, 6) * ui_scale
	preview_area.add_child(zoom_bar)
	icon_button(zoom_bar, "ZoomLess", "Zoom Out", func(): import_picker.zoom(0.8)).text = "−" if not Engine.is_editor_hint() else ""
	import_zoom_label = label("100.0 %")
	import_zoom_label.custom_minimum_size.x = 76 * ui_scale
	import_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	import_zoom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_bar.add_child(import_zoom_label)
	icon_button(zoom_bar, "ZoomMore", "Zoom In", func(): import_picker.zoom(1.25)).text = "+" if not Engine.is_editor_hint() else ""
	var fit_icon: String = "CenterView" if has_theme_icon("CenterView", "EditorIcons") else "ZoomReset"
	icon_button(zoom_bar, fit_icon, "Fit Sheet", func(): import_picker.fit()).text = "Fit" if not Engine.is_editor_hint() else ""
	import_picker.view_changed.connect(func(): import_zoom_label.text = "%.1f %%" % (import_picker.scale_factor * 100))
	import_settings = VBoxContainer.new()
	body.add_child(import_settings)
	var controls := GridContainer.new()
	controls.columns = 2
	import_settings.add_child(controls)
	controls.add_child(label("Horizontal"))
	import_columns = import_spin(controls, 1, Document.MAX_FRAMES, 1)
	controls.add_child(label("Vertical"))
	import_rows = import_spin(controls, 1, Document.MAX_FRAMES, 1)
	var size_label := label("Size")
	size_label.size_flags_vertical = SIZE_SHRINK_BEGIN
	controls.add_child(size_label)
	var dimensions := VBoxContainer.new()
	controls.add_child(dimensions)
	import_width = import_spin(dimensions, 1, Document.MAX_SIZE, 32, "Width")
	import_height = import_spin(dimensions, 1, Document.MAX_SIZE, 32, "Height")
	var separation_label := label("Separation")
	separation_label.size_flags_vertical = SIZE_SHRINK_BEGIN
	controls.add_child(separation_label)
	var separation := VBoxContainer.new()
	controls.add_child(separation)
	import_gap_x = import_spin(separation, 0, Document.MAX_SIZE, 0, "Horizontal separation")
	import_gap_y = import_spin(separation, 0, Document.MAX_SIZE, 0, "Vertical separation")
	var offset_label := label("Offset")
	offset_label.size_flags_vertical = SIZE_SHRINK_BEGIN
	controls.add_child(offset_label)
	var offset := VBoxContainer.new()
	controls.add_child(offset)
	import_offset_x = import_spin(offset, 0, Document.MAX_SIZE, 0, "Horizontal offset")
	import_offset_y = import_spin(offset, 0, Document.MAX_SIZE, 0, "Vertical offset")
	import_auto_slice = button(import_settings, "Auto Slice", auto_slice_import)
	import_auto_slice.tooltip_text = "Estimate a regular grid from background gaps, then select the frames to import."
	# The addon-specific mode lives with settings, leaving the native selection row clear.
	import_settings.add_child(HSeparator.new())
	import_mode = OptionButton.new()
	import_mode.add_item("Single Image")
	import_mode.add_item("Sprite Sheet")
	import_mode.tooltip_text = "Import mode"
	import_settings.add_child(import_mode)
	import_hint = label("")
	import_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	import_hint.hide()
	fields.add_child(import_hint)
	for control in [import_width, import_height, import_gap_x, import_gap_y, import_offset_x, import_offset_y]:
		control.value_changed.connect(func(_value): update_import_mode())
	import_columns.value_changed.connect(func(_value): update_import_grid())
	import_rows.value_changed.connect(func(_value): update_import_grid())
	import_mode.item_selected.connect(func(_index): update_import_mode())
	import_picker.selection_changed.connect(func(): cancel_import_slice(); update_import_selection())
	import_dialog.visibility_changed.connect(func():
		if not import_dialog.visible: cancel_import_slice())
	import_dialog.confirmed.connect(confirm_import)
	add_child(import_dialog)

func import_spin(parent: Node, low: int, high: int, value: int, tip: String = "") -> SpinBox:
	var control: SpinBox = spin(parent, low, high, value)
	control.custom_minimum_size.x = 88 * ui_scale
	control.select_all_on_focus = true
	if not tip.is_empty():
		control.suffix = "px"
		control.tooltip_text = tip
	return control

func toggle_import_settings() -> void:
	import_settings.visible = not import_settings.visible
	var key: String = "Forward" if import_settings.visible else "Back"
	import_settings_toggle.tooltip_text = "Hide Settings" if import_settings.visible else "Show Settings"
	for binding in icon_bindings:
		if binding.control == import_settings_toggle:
			binding.name = key
	import_settings_toggle.icon = editor_icon(key)
	if not Engine.is_editor_hint(): import_settings_toggle.text = "›" if import_settings.visible else "‹"

func set_import_hint(text: String) -> void:
	import_hint.text = text
	import_hint.visible = not text.is_empty()

func update_import_mode() -> void:
	if import_sync or import_source == null:
		return
	cancel_import_slice()
	import_sync = true
	var split: bool = import_mode.selected == 1
	for control in [import_width, import_height, import_columns, import_rows, import_gap_x, import_gap_y, import_offset_x, import_offset_y]:
		control.editable = split
	import_order.disabled = not split
	import_clear.disabled = not split
	import_dialog.title = ("Select Frames" if split else "Import Image") + " — " + image_export_path.get_file()
	var cell := Vector2i(int(import_width.value), int(import_height.value)) if split else import_source.get_size()
	var gap := Vector2i(int(import_gap_x.value), int(import_gap_y.value)) if split else Vector2i.ZERO
	var start := Vector2i(int(import_offset_x.value), int(import_offset_y.value)) if split else Vector2i.ZERO
	var available := import_source.get_size() - start + gap
	var grid := Vector2i(available.x / (cell.x + gap.x), available.y / (cell.y + gap.y))
	import_grid_error = grid.x < 1 or grid.y < 1 or grid.x > Document.MAX_FRAMES or grid.y > Document.MAX_FRAMES or cell.x > Document.MAX_SIZE or cell.y > Document.MAX_SIZE
	import_columns.value = maxi(1, grid.x)
	import_rows.value = maxi(1, grid.y)
	import_picker.configure(cell, Vector2i(maxi(1, grid.x), maxi(1, grid.y)), gap, start, split and not import_grid_error)
	import_sync = false
	update_import_selection()

func update_import_selection() -> void:
	if import_sync or import_source == null:
		return
	var split: bool = import_mode.selected == 1
	import_auto_slice.disabled = not split or import_slice_task != -1
	var count: int = import_picker.selected.size() if split else 1
	var pixels: int = import_picker.cell.x * import_picker.cell.y * count
	var valid: bool = not import_grid_error and count > 0 and pixels <= Document.MAX_DOCUMENT_PIXELS
	import_dialog.get_ok_button().disabled = not valid
	import_dialog.ok_button_text = ("Import %d Frames" % count if count > 0 else "No Frames Selected") if split else "Import Image"
	import_select_all.disabled = not split or import_grid_error or import_picker.counts.x * import_picker.counts.y > Document.MAX_FRAMES
	set_import_hint("Cells exceed the image or frame size limit." if import_grid_error else ("Selection exceeds 64 million pixels." if pixels > Document.MAX_DOCUMENT_PIXELS else ""))

func update_import_grid() -> void:
	if import_sync or import_source == null or import_mode.selected != 1:
		return
	cancel_import_slice()
	var grid := Vector2i(int(import_columns.value), int(import_rows.value))
	var gap := Vector2i(int(import_gap_x.value), int(import_gap_y.value))
	var available := import_source.get_size() - Vector2i(int(import_offset_x.value), int(import_offset_y.value)) - (grid - Vector2i.ONE) * gap
	if available.x < grid.x or available.y < grid.y or available.x % grid.x != 0 or available.y % grid.y != 0 or available.x / grid.x > Document.MAX_SIZE or available.y / grid.y > Document.MAX_SIZE:
		import_grid_error = true
		update_import_selection()
		return
	import_sync = true
	import_width.value = available.x / grid.x
	import_height.value = available.y / grid.y
	import_sync = false
	update_import_mode()

func cancel_import_slice() -> void:
	if import_slice_job != null:
		import_slice_job.cancel()

func auto_slice_import() -> void:
	if import_source == null or import_mode.selected != 1 or import_slice_task != -1:
		return
	for control in [import_width, import_height, import_columns, import_rows, import_gap_x, import_gap_y, import_offset_x, import_offset_y]:
		apply_focused_spin(control)
	import_slice_job = SheetSlicer.new()
	import_slice_job.source = import_source
	import_auto_slice.disabled = true
	import_auto_slice.text = "Slicing…"
	set_import_hint("")
	import_slice_task = WorkerThreadPool.add_task(import_slice_job.run, false, "Pixel Studio Auto Slice")

func poll_import_slice() -> void:
	if import_slice_task == -1 or not WorkerThreadPool.is_task_completed(import_slice_task):
		return
	WorkerThreadPool.wait_for_task_completion(import_slice_task)
	var job: SheetSlicer = import_slice_job
	import_slice_task = -1
	import_slice_job = null
	import_auto_slice.text = "Auto Slice"
	update_import_selection()
	if job.is_cancelled() or job.source != import_source or not import_dialog.visible or import_mode.selected != 1:
		return
	var grid: Vector2i = job.counts
	if grid.x < 1 or grid.y < 1:
		set_import_hint("No separate sprites detected. Set the grid manually.")
		return
	var size: Vector2i = import_source.get_size()
	if grid.x > Document.MAX_FRAMES or grid.y > Document.MAX_FRAMES or size.x % grid.x != 0 or size.y % grid.y != 0 or size.x / grid.x > Document.MAX_SIZE or size.y / grid.y > Document.MAX_SIZE:
		set_import_hint("No supported uniform grid detected. Set the grid manually.")
		return
	import_sync = true
	import_width.value = size.x / grid.x
	import_height.value = size.y / grid.y
	for control in [import_gap_x, import_gap_y, import_offset_x, import_offset_y]:
		control.value = 0
	import_sync = false
	update_import_mode()
	# Always clear, even if the detected grid matches the current layout.
	import_picker.select_none()

func build_resize_dialog() -> void:
	resize_dialog = ConfirmationDialog.new()
	resize_dialog.title = "Resize Sprite"
	resize_dialog.ok_button_text = "Resize"
	resize_dialog.dialog_hide_on_ok = false
	var fields := VBoxContainer.new()
	resize_dialog.add_child(fields)
	resize_mode = OptionButton.new()
	resize_mode.add_item("Scale Artwork (Nearest Neighbor)")
	resize_mode.add_item("Canvas Bounds (Crop / Pad)")
	fields.add_child(resize_mode)
	var dimensions := GridContainer.new()
	dimensions.columns = 2
	fields.add_child(dimensions)
	dimensions.add_child(label("Preset"))
	resize_preset = OptionButton.new()
	for text in ["Custom", "16 × 16", "32 × 32", "64 × 64", "128 × 128", "256 × 256", "512 × 512", "1024 × 1024", "2048 × 2048", "4096 × 4096"]:
		resize_preset.add_item(text)
	dimensions.add_child(resize_preset)
	dimensions.add_child(label("Width (px)"))
	resize_width = spin(dimensions, 1, Document.MAX_SIZE, 32)
	dimensions.add_child(label("Height (px)"))
	resize_height = spin(dimensions, 1, Document.MAX_SIZE, 32)
	resize_lock = check(fields, "Keep Aspect Ratio", true, func(value):
		if value:
			resize_ratio = Vector2(resize_width.value, resize_height.value))
	dimensions.add_child(label("Anchor"))
	resize_anchor = OptionButton.new()
	for text in ["Top Left", "Top Center", "Top Right", "Center Left", "Center", "Center Right", "Bottom Left", "Bottom Center", "Bottom Right"]:
		resize_anchor.add_item(text)
	resize_anchor.selected = 4
	resize_anchor.disabled = true
	dimensions.add_child(resize_anchor)
	resize_anchor.tooltip_text = "Where the existing pixels stay when canvas bounds change."
	resize_hint = label("")
	fields.add_child(resize_hint)
	resize_mode.item_selected.connect(func(index): resize_anchor.disabled = index == 0; update_resize_hint())
	resize_width.value_changed.connect(func(value): resize_dimension_changed(value, true))
	resize_height.value_changed.connect(func(value): resize_dimension_changed(value, false))
	resize_preset.item_selected.connect(func(index):
		if index > 0:
			var value: int = [16, 32, 64, 128, 256, 512, 1024, 2048, 4096][index - 1]
			resize_sync = true
			resize_width.value = value
			resize_height.value = value
			resize_ratio = Vector2.ONE
			resize_sync = false
			update_resize_hint())
	resize_dialog.confirmed.connect(apply_resize)
	add_child(resize_dialog)

func show_resize() -> void:
	canvas.finish_stroke()
	resize_sync = true
	resize_width.value = document.width
	resize_height.value = document.height
	resize_ratio = Vector2(document.width, document.height)
	resize_preset.selected = 0
	resize_sync = false
	update_resize_hint()
	resize_dialog.popup_centered()

func resize_dimension_changed(value: float, horizontal: bool) -> void:
	if resize_sync:
		return
	resize_sync = true
	if resize_lock.button_pressed:
		if horizontal:
			var height := roundi(value * resize_ratio.y / resize_ratio.x)
			resize_height.value = clampi(height, 1, Document.MAX_SIZE)
			if height != int(resize_height.value):
				resize_width.value = clampi(roundi(resize_height.value * resize_ratio.x / resize_ratio.y), 1, Document.MAX_SIZE)
		else:
			var width := roundi(value * resize_ratio.x / resize_ratio.y)
			resize_width.value = clampi(width, 1, Document.MAX_SIZE)
			if width != int(resize_width.value):
				resize_height.value = clampi(roundi(resize_width.value * resize_ratio.y / resize_ratio.x), 1, Document.MAX_SIZE)
	resize_preset.selected = 0
	resize_sync = false
	update_resize_hint()

func update_resize_hint() -> void:
	if resize_mode.selected == 0:
		resize_hint.text = "Applies to all %d frames. Keeps pixel edges sharp." % document.frames.size()
	else:
		resize_hint.text = "Applies to all %d frames. Adds transparent space or crops edges.\nExisting pixels keep their original size." % document.frames.size()

func apply_resize() -> void:
	canvas.finish_stroke()
	apply_focused_spin(resize_width)
	apply_focused_spin(resize_height)
	var anchor := Vector2i(resize_anchor.selected % 3, resize_anchor.selected / 3)
	var error := document.resize_artwork(int(resize_width.value), int(resize_height.value), resize_mode.selected == 0, anchor)
	if error == OK:
		fit_canvas()
		resize_dialog.hide()
	else:
		resize_hint.text = "Requested size exceeds the 64-million-pixel animation limit.\nUse smaller dimensions or fewer frames." if error == ERR_OUT_OF_MEMORY else "Could not resize: " + error_string(error)

func fit_canvas() -> void:
	canvas.fit_view()

func guard(action: Callable) -> void:
	canvas.finish_stroke()
	sync_animation_settings()
	if document.dirty:
		pending_action = action
		discard_dialog.popup_centered()
	else:
		action.call()

func update_png_options() -> void:
	var dimensions := document.png_dimensions(png_mode.selected == 1, int(png_scale.value))
	var gif: bool = png_mode.selected == 2
	var valid: bool = document.Gif.validate(document.width, document.height, document.frames.size(), int(png_scale.value)) == OK if gif else document.png_export_error(png_mode.selected == 1, int(png_scale.value)) == OK
	png_size_label.text = "Output: %d × %d pixels" % [dimensions.x, dimensions.y]
	png_format_hint.text = "Full color and alpha preserved."
	if gif:
		png_size_label.text += "\n%d frames · %d FPS · %s" % [document.frames.size(), document.fps, "Loop" if loop_toggle.button_pressed else "Play once"]
		png_format_hint.text = "GIF: 255 colors per frame; extra colors are reduced.\nTransparency is on/off (50% alpha cutoff).\nUses Animation FPS and Loop; timing rounds to 0.01 s."
	elif png_mode.selected == 1:
		png_format_hint.text += "\nHorizontal sheet: %d frames, each %d × %d pixels." % [document.frames.size(), document.width * int(png_scale.value), document.height * int(png_scale.value)]
	if not valid:
		png_size_label.text += "\nToo large. Reduce scale or export the current frame."
	png_dialog.get_ok_button().disabled = not valid

func choose_file(action: String, png_confirmed: bool = false) -> void:
	canvas.finish_stroke()
	sync_animation_settings()
	if action == "png" and not png_confirmed:
		update_png_options()
		png_dialog.reset_size()
		png_dialog.popup_centered()
		return
	if action == "png":
		apply_focused_spin(png_scale)
		update_png_options()
		if png_dialog.get_ok_button().disabled:
			png_dialog.call_deferred("popup_centered")
			return
	if action == "png" and png_mode.selected == 2:
		action = "gif"
	file_action = action
	file_dialog.access = FileDialog.ACCESS_RESOURCES if action == "scene" else FileDialog.ACCESS_FILESYSTEM
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if action == "import" else FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.filters = PackedStringArray(["*.tscn ; Godot AnimatedSprite2D scene"]) if action == "scene" else PackedStringArray(["*.png ; PNG image"])
	if action == "gif":
		file_dialog.filters = PackedStringArray(["*.gif ; Animated GIF"])
	file_dialog.title = {"import": "Import PNG image or sprite sheet", "png": "Export PNG image", "gif": "Export Animated GIF", "scene": "Export AnimatedSprite2D scene"}[action]
	file_dialog.current_file = "pixel_art.tscn" if action == "scene" else ("animation.gif" if action == "gif" else "sprite.png")
	file_dialog.popup_centered()

func file_selected(selected: String) -> void:
	sync_animation_settings()
	var error: Error = OK
	match file_action:
		"import":
			var info := Document.inspect_png(selected)
			if info.error != OK:
				status.text = "  PNG is unreadable or exceeds the 64-million-pixel limit. Artwork was preserved."
				return
			cancel_import_slice()
			import_source = Image.load_from_file(selected)
			if import_source == null or import_source.is_empty():
				status.text = "  Could not read PNG. Artwork was preserved."
				return
			image_export_path = selected
			import_sync = true
			import_mode.select(0)
			if not import_settings.visible: toggle_import_settings()
			import_order.select(0)
			import_picker.display_order = 0
			for control in [import_gap_x, import_gap_y, import_offset_x, import_offset_y]:
				control.value = 0
			import_picker.set_source(import_source)
			import_info.text = "%s / %d × %d pixels" % [selected.get_file(), import_source.get_width(), import_source.get_height()]
			import_info.tooltip_text = import_info.text
			import_width.value = mini(import_source.get_width(), Document.MAX_SIZE)
			import_height.value = mini(import_source.get_height(), Document.MAX_SIZE)
			import_sync = false
			update_import_mode()
			import_dialog.popup_centered_clamped(Vector2i(1200, 700) * ui_scale, 0.9)
			return
		"png":
			var all_frames: bool = png_mode.selected == 1
			var scale_factor := int(png_scale.value)
			error = document.export_png(selected, all_frames, scale_factor)
			if error == OK and scale_factor == 1 and (all_frames or document.frames.size() == 1):
				path = selected
		"scene":
			error = document.export_animated_scene(selected, animation_key(), loop_toggle.button_pressed, autoplay_toggle.button_pressed)
		"gif":
			error = document.export_gif(selected, loop_toggle.button_pressed, int(png_scale.value))
	if error == OK:
		refresh()
		status.text = "  Exported: " + selected
		if Engine.is_editor_hint() and ProjectSettings.localize_path(selected).begins_with("res://"):
			EditorInterface.get_resource_filesystem().scan()
	else:
		status.text = "  Export failed: " + error_string(error)

func confirm_import() -> void:
	for control in [import_columns, import_rows, import_width, import_height, import_gap_x, import_gap_y, import_offset_x, import_offset_y]:
		apply_focused_spin(control)
	if import_grid_error or import_dialog.get_ok_button().disabled:
		return
	var error: Error
	if import_mode.selected == 0:
		error = document.import_image(import_source, import_source.get_width(), import_source.get_height(), image_export_path)
	else:
		error = document.import_regions(import_source, import_picker.selected_regions(import_order.selected), image_export_path)
	if error == OK:
		fit_canvas()
		import_dialog.hide()
		status.text = "  Imported %d × %d as one image." % [document.width, document.height] if import_mode.selected == 0 else "  Imported %d frames. Set playback FPS on the right." % document.frames.size()
	else:
		import_info.text = "Import could not be completed: " + error_string(error)
		set_import_hint("Import failed: " + error_string(error))

func animation_key() -> StringName:
	var key := animation_name.text.strip_edges()
	return StringName(key if not key.is_empty() else "pixel_art")

func request_scene_node() -> void:
	canvas.finish_stroke()
	sync_animation_settings()
	if not Engine.is_editor_hint():
		status.text = "  Add to scene is available inside the Godot editor."
		return
	add_to_scene_requested.emit(document.animated_sprite(animation_key(), loop_toggle.button_pressed, autoplay_toggle.button_pressed))

func _exit_tree() -> void:
	cancel_import_slice()
	if import_slice_task != -1:
		WorkerThreadPool.wait_for_task_completion(import_slice_task)
		import_slice_task = -1
	if is_instance_valid(canvas):
		canvas.finish_stroke()
	if recovery_enabled:
		flush_recovery()

func shortcuts_blocked(allow_text_history: bool = false) -> bool:
	if not is_visible_in_tree():
		return true
	for child in get_children():
		if child is Window and child.visible:
			return true
	if primary.get_popup().visible or secondary.get_popup().visible or palette_panel.has_open_dialog():
		return true
	var focus := get_viewport().gui_get_focus_owner()
	return not allow_text_history and (focus is LineEdit or focus is TextEdit)

func _input(event: InputEvent) -> void:
	if scene_history_active and event is InputEventMouseButton and event.pressed and not shortcuts_blocked(true):
		var pointer: InputEventMouseButton = make_input_local(event)
		if Rect2(Vector2.ZERO, size).has_point(pointer.position):
			scene_history_active = false
	# Handle history before Godot's GUI/menu shortcuts can undo scene actions.
	if not event is InputEventKey or not event.pressed or event.alt_pressed:
		return
	if not (event.ctrl_pressed or event.meta_pressed) or event.keycode not in [KEY_Z, KEY_Y]:
		return
	if shortcuts_blocked(true):
		return
	var focus := get_viewport().gui_get_focus_owner()
	var text_has_focus := focus is LineEdit or focus is TextEdit
	if scene_history_active and not text_has_focus:
		return
	# Consume even empty history and key repeats: neither may fall through to
	# scene undo/redo while this workspace owns the history shortcuts.
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	var redo: bool = event.keycode == KEY_Y or event.shift_pressed
	if text_has_focus:
		# Keep the native control's own edit history, but consume empty text
		# history as well so it cannot fall through into scene history.
		if focus is LineEdit:
			focus.menu_option(LineEdit.MENU_REDO if redo else LineEdit.MENU_UNDO)
		elif redo:
			focus.redo()
		else:
			focus.undo()
		return
	artwork_history(redo)

func artwork_history(redo: bool = false) -> void:
	scene_history_active = false
	if canvas.cancel_selection_gesture():
		return
	canvas.finish_stroke()
	if redo:
		document.redo()
	else:
		document.undo()

func _shortcut_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or shortcuts_blocked():
		return
	if event.ctrl_pressed or event.meta_pressed:
		match event.keycode:
			KEY_S:
				choose_file("png")
			KEY_D:
				canvas.clear_selection()
			_:
				return
	else:
		if canvas.tool in ["Select", "Lasso"]:
			var direction := Vector2i.ZERO
			match event.keycode:
				KEY_ESCAPE: canvas.clear_selection()
				KEY_LEFT: direction = Vector2i.LEFT
				KEY_RIGHT: direction = Vector2i.RIGHT
				KEY_UP: direction = Vector2i.UP
				KEY_DOWN: direction = Vector2i.DOWN
			if direction != Vector2i.ZERO:
				canvas.nudge_selection(direction * (10 if event.shift_pressed else 1))
			if direction != Vector2i.ZERO or event.keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				return
		match event.keycode:
			KEY_B: activate_tool("Pencil")
			KEY_E: activate_tool("Eraser")
			KEY_F: activate_tool("Fill")
			KEY_I: activate_tool("Picker")
			KEY_M: activate_tool("Select")
			KEY_L: activate_tool("Lasso")
			KEY_X: swap_colors()
			KEY_BRACKETLEFT: brush_spin.value = maxi(1, int(brush_spin.value) - 1)
			KEY_BRACKETRIGHT: brush_spin.value = mini(32, int(brush_spin.value) + 1)
			_: return
	get_viewport().set_input_as_handled()
