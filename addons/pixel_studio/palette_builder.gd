@tool
extends ConfirmationDialog

signal create_palette(palette_name: String, colors: Array)
const Swatch = preload("res://addons/pixel_studio/palette_swatch.gd")
const PRESET_NAMES = ["Handheld Greens · 4 colors", "Pocket Grays · 4 colors", "Micro Brights · 4 colors", "Arcade Mix · 16 colors"]
const PRESETS = [
	["152d21", "386948", "83ad65", "d5e8a0"],
	["20232b", "626779", "a9afbd", "edf0f4"],
	["182439", "df548c", "53d2d4", "f9eabd"],
	["171c2e", "393e63", "74789b", "e6e7e4", "56336b", "ad4b7b", "ed8a9b", "f8c9b1", "8b4538", "df7842", "f5bc59", "f8e8a5", "285c59", "62a76b", "3883b7", "81cce0"]
]
var source: OptionButton
var base_picker: ColorPickerButton
var harmony: OptionButton
var palette_name: LineEdit
var preview_grid: GridContainer
var message: Label
var generated: Array = []
var roles: Array = []
var form: VBoxContainer
var body_scroll: ScrollContainer
var ui_scale: float = 1.0
var layout_queued: bool = false
var preview_custom: bool = true

static func generate(base: Color, accents: bool = true) -> Array:
	base.a = 1.0
	var cool := Color.from_hsv(fposmod(base.h + 0.06, 1.0), base.s, base.v)
	var warm := Color.from_hsv(fposmod(base.h - 0.04, 1.0), base.s, base.v)
	var shadow := base.lerp(cool, 0.2)
	var light := base.lerp(warm, 0.15)
	var result: Array = [shadow.darkened(0.75), shadow.darkened(0.45), base, light.lerp(Color.WHITE, 0.45), light.lerp(Color.WHITE, 0.8)]
	if accents:
		var opposite := Color.from_hsv(fposmod(base.h + 0.5, 1.0) if base.s > 0.01 else 0.58, maxf(base.s, 0.35), maxf(base.v, 0.55))
		result.append_array([opposite.darkened(0.45), opposite, opposite.lerp(Color.WHITE, 0.6)])
	return result

static func preset(index: int) -> Array:
	var result: Array = []
	for hex in PRESETS[index]:
		result.append(Color(hex))
	return result

func _ready() -> void:
	title = "Smart Palette Builder"
	ok_button_text = "Create Palette"
	dialog_hide_on_ok = false
	ui_scale = EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	body_scroll = ScrollContainer.new()
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.follow_focus = true
	add_child(body_scroll)
	form = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(form)
	source = OptionButton.new()
	source.add_item("Generate from Base Color")
	for preset_name in PRESET_NAMES:
		source.add_item(preset_name)
	form.add_child(source)
	var settings := HFlowContainer.new()
	form.add_child(settings)
	var base_settings := HBoxContainer.new()
	settings.add_child(base_settings)
	var base_label := Label.new()
	base_label.text = "Base Color"
	base_settings.add_child(base_label)
	base_picker = ColorPickerButton.new()
	base_picker.edit_alpha = false
	base_picker.custom_minimum_size.x = 70
	base_settings.add_child(base_picker)
	harmony = OptionButton.new()
	harmony.add_item("Shading + Complementary Accents")
	harmony.add_item("Shading Ramp Only")
	settings.add_child(harmony)
	palette_name = LineEdit.new()
	palette_name.placeholder_text = "Palette name"
	palette_name.max_length = 64
	form.add_child(palette_name)
	preview_grid = GridContainer.new()
	preview_grid.columns = 4
	form.add_child(preview_grid)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = "Shadows add depth; lighter tones suggest light.\nComplementary accents use the opposite hue for contrast.\nNeutral bases use blue accents; midtones give more shading range.\nRetro presets explore small color counts. Every color stays editable."
	form.add_child(help)
	message = Label.new()
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(message)
	message.minimum_size_changed.connect(queue_fit)
	palette_name.text_changed.connect(func(_text): message.text = "")
	source.item_selected.connect(func(_index): update_preview())
	base_picker.color_changed.connect(func(_color): update_preview())
	harmony.item_selected.connect(func(_index): update_preview())
	confirmed.connect(func(): create_palette.emit(palette_name.text.strip_edges(), generated.duplicate()))
	get_parent().get_viewport().size_changed.connect(queue_fit)
	update_preview()

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		queue_fit()

func open(base: Color, suggested_name: String) -> void:
	base.a = 1.0
	base_picker.color = base
	source.select(0)
	palette_name.text = suggested_name
	message.text = ""
	update_preview()
	fit_dialog()
	popup_centered_clamped()
	queue_fit()
	palette_name.grab_focus()
	palette_name.select_all()

func queue_fit() -> void:
	if not visible or layout_queued:
		return
	layout_queued = true
	call_deferred("fit_visible_dialog")

func fit_visible_dialog() -> void:
	layout_queued = false
	if visible:
		fit_dialog()
		move_to_center()

func fit_dialog() -> void:
	# A fixed action row stays outside this scrolling body. Fit to the host
	# viewport rather than the art workspace, including embedded editor popups.
	var available: Vector2 = get_parent().get_viewport().get_visible_rect().size
	var width: float = minf(520 * ui_scale, maxf(240, available.x - 48 * ui_scale))
	var height: float = maxf(100, available.y - 112 * ui_scale)
	body_scroll.custom_minimum_size.x = width
	preview_grid.columns = clampi(floori(width / (114 * ui_scale)), 1, 4)
	body_scroll.custom_minimum_size.y = minf(height, maxf(100, form.get_combined_minimum_size().y))
	reset_size()

func update_preview() -> void:
	var custom: bool = source.selected == 0
	base_picker.disabled = not custom
	harmony.disabled = not custom
	if custom:
		generated = generate(base_picker.color, harmony.selected == 0)
		roles = ["Deep Shadow", "Shadow", "Midtone / Base", "Light", "Highlight", "Accent Shadow", "Complement", "Accent Light"]
	else:
		generated = preset(source.selected - 1)
		roles = []
	var structure_changed: bool = preview_grid.get_child_count() != generated.size() or preview_custom != custom
	preview_custom = custom
	if structure_changed:
		for child in preview_grid.get_children():
			preview_grid.remove_child(child)
			child.queue_free()
		for index in generated.size():
			var column := VBoxContainer.new()
			column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			column.custom_minimum_size.x = 110 * ui_scale
			preview_grid.add_child(column)
			var swatch := Swatch.new()
			column.add_child(swatch)
			# These are a preview, not ink-selection buttons. Keep Tab navigation
			# on the generator inputs and Create/Cancel actions.
			swatch.focus_mode = Control.FOCUS_NONE
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			swatch.mouse_default_cursor_shape = Control.CURSOR_ARROW
			var role := Label.new()
			role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(role)
	for index in generated.size():
		var column: VBoxContainer = preview_grid.get_child(index)
		var swatch: Control = column.get_child(0)
		var role: Label = column.get_child(1)
		swatch.color = generated[index]
		swatch.queue_redraw()
		column.tooltip_text = "#" + generated[index].to_html(false)
		role.text = roles[index] if custom else "Color %d" % (index + 1)
	if structure_changed:
		queue_fit()
