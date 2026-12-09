@tool
extends VBoxContainer

signal color_selected(color: Color)
signal secondary_selected(color: Color)
const Store = preload("res://addons/pixel_studio/palette_store.gd")
const Swatch = preload("res://addons/pixel_studio/palette_swatch.gd")
const Builder = preload("res://addons/pixel_studio/palette_builder.gd")
var builder: Builder
var builder_button: Button
var store := Store.new()
var ink_picker: ColorPickerButton
var secondary_picker: ColorPickerButton
var selector: OptionButton
var actions: MenuButton
var swatches: GridContainer
var sections: VBoxContainer
var grids: Array[GridContainer] = []
var highlighted: Control
var hint: Label
var add_color: Button
var add_secondary: Button
var edit_color: Button
var remove_color: Button
var name_dialog: ConfirmationDialog
var name_field: LineEdit
var name_error: Label
var color_dialog: ConfirmationDialog
var color_picker: ColorPicker
var delete_dialog: ConfirmationDialog
var selected_palette: int = 0
var selected_color: int = -1
var name_action: int = 0
var selected_secondary: bool = false

func _ready() -> void:
	store.load_palettes()
	var row := HBoxContainer.new()
	add_child(row)
	selector = OptionButton.new()
	selector.fit_to_longest_item = false
	selector.clip_text = true
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(selector)
	selector.item_selected.connect(select_palette)
	actions = MenuButton.new()
	actions.text = "Manage"
	row.add_child(actions)
	for item in ["New Palette…", "Duplicate Palette…", "Rename Palette…", "Delete Palette…"]:
		actions.get_popup().add_item(item)
	actions.get_popup().id_pressed.connect(manage)
	builder_button = make_button(self, "Smart Palette Builder…", open_builder)
	builder = Builder.new()
	add_child(builder)
	builder.create_palette.connect(save_generated_palette)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 120
	add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sections = VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sections)
	var add_row := HBoxContainer.new()
	add_child(add_row)
	add_color = make_button(add_row, "Add Left Color", append_current_color)
	add_secondary = make_button(add_row, "Add Right Color", func(): append_current_color(true))
	var edit_row := HBoxContainer.new()
	add_child(edit_row)
	edit_color = make_button(edit_row, "Edit Color…", func(): color_picker.color = colors()[selected_color]; color_dialog.popup_centered())
	remove_color = make_button(edit_row, "Remove Color", remove_selected_color)
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	name_dialog = ConfirmationDialog.new()
	name_dialog.dialog_hide_on_ok = false
	add_child(name_dialog)
	var fields := VBoxContainer.new()
	name_dialog.add_child(fields)
	name_field = LineEdit.new()
	name_field.max_length = 64
	name_field.custom_minimum_size.x = 280
	fields.add_child(name_field)
	name_error = Label.new()
	fields.add_child(name_error)
	name_dialog.confirmed.connect(confirm_name)
	name_field.text_submitted.connect(func(_text): confirm_name())
	color_dialog = ConfirmationDialog.new()
	color_dialog.title = "Edit Palette Color"
	add_child(color_dialog)
	color_picker = ColorPicker.new()
	color_dialog.add_child(color_picker)
	color_dialog.confirmed.connect(func(): replace_selected_color(color_picker.color))
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = "Delete Palette"
	add_child(delete_dialog)
	delete_dialog.confirmed.connect(delete_selected_palette)
	refresh()

func make_button(parent: Node, text: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = text
	control.pressed.connect(action)
	parent.add_child(control)
	return control

func colors() -> Array:
	return Store.labs_colors() if selected_palette == 0 else store.palettes[selected_palette - 1].colors

func refresh() -> void:
	selector.clear()
	selector.add_item("Full Sail Labs")
	for entry in store.palettes:
		selector.add_item(entry.name)
	selector.select(selected_palette)
	for child in sections.get_children():
		sections.remove_child(child)
		child.queue_free()
	grids.clear()
	highlighted = null
	for palette_index in store.palettes.size() + 1:
		var header := make_button(sections, selector.get_item_text(palette_index), select_palette.bind(palette_index))
		header.clip_text = true
		header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		header.tooltip_text = selector.get_item_text(palette_index) + "\nSelect palette to manage or add colors"
		var grid := GridContainer.new()
		grid.columns = 6
		sections.add_child(grid)
		grids.append(grid)
		var palette_colors: Array = Store.labs_colors() if palette_index == 0 else store.palettes[palette_index - 1].colors
		for index in palette_colors.size():
			var swatch := Swatch.new()
			swatch.color = palette_colors[index]
			swatch.selected = selected_palette == palette_index and selected_color == index
			swatch.chosen.connect(func(right): choose_swatch(palette_index, index, right))
			swatch.tooltip_text = "#%s\nLeft-click: left color · Right-click: right color" % swatch.color.to_html()
			grid.add_child(swatch)
	update_controls()

func update_controls() -> void:
	selector.select(selected_palette)
	selector.tooltip_text = selector.get_item_text(selected_palette)
	swatches = grids[selected_palette]
	if is_instance_valid(highlighted):
		highlighted.selected = false
		highlighted.queue_redraw()
	highlighted = null
	if selected_color >= 0 and selected_color < swatches.get_child_count():
		highlighted = swatches.get_child(selected_color)
		highlighted.selected = true
		highlighted.queue_redraw()
	var entries := colors()
	var editable: bool = selected_palette > 0 and store.load_error == OK
	builder_button.disabled = store.load_error != OK
	add_color.disabled = not editable or entries.size() >= 256
	add_secondary.disabled = add_color.disabled
	edit_color.disabled = not editable or selected_color < 0
	remove_color.disabled = edit_color.disabled
	for index in 4:
		actions.get_popup().set_item_disabled(index, store.load_error != OK or (index >= 2 and not editable))
	hint.text = "Built-in palette. Duplicate it to customize." if selected_palette == 0 else "Saved automatically in this project."
	if entries.is_empty():
		hint.text = "Add your left or right drawing color. Changes save automatically."
	if store.load_error != OK:
		hint.text = "Could not load project palettes (%s). Check %s; the file has been preserved." % [error_string(store.load_error), store.path]

func select_palette(index: int) -> void:
	selected_palette = index
	selected_color = -1
	update_controls()

func select_color(index: int) -> void:
	choose_swatch(selected_palette, index, false)

func choose_swatch(palette_index: int, index: int, right: bool) -> void:
	selected_palette = palette_index
	selected_color = index
	selected_secondary = right
	if right:
		secondary_selected.emit(colors()[index])
	else:
		color_selected.emit(colors()[index])
	update_controls()

func save(entries: Array, palette_index: int, color_index: int = -1) -> bool:
	var error := store.save_palettes(entries)
	if error != OK:
		hint.text = "Palette was not saved: %s. Previous palette kept." % error_string(error)
		return false
	selected_palette = palette_index
	selected_color = color_index
	refresh()
	return true

func manage(action: int) -> void:
	if action == 3:
		delete_dialog.dialog_text = "Delete '%s' from this project?" % selector.get_item_text(selected_palette)
		delete_dialog.popup_centered()
		return
	name_action = action
	name_dialog.title = ["New Palette", "Duplicate Palette", "Rename Palette"][action]
	name_field.text = selector.get_item_text(selected_palette) if action == 2 else ""
	name_field.placeholder_text = "Palette name"
	name_error.text = ""
	name_dialog.popup_centered()
	name_field.grab_focus()
	name_field.select_all()

func confirm_name() -> void:
	var name_value := name_field.text.strip_edges()
	var entries := store.palettes.duplicate(true)
	var target: int = selected_palette if name_action == 2 else entries.size() + 1
	if name_action == 2:
		entries[target - 1].name = name_value
	else:
		entries.append({"name": name_value, "colors": colors().duplicate() if name_action == 1 else []})
	if not Store.valid(entries):
		name_error.text = "Use a unique name (1–64 characters)."
		return
	if save(entries, target):
		name_dialog.hide()
	else:
		name_error.text = "Could not save palette. Check project write access."

func append_current_color(right: bool = false) -> void:
	var picker := secondary_picker if right else ink_picker
	if selected_palette == 0 or picker == null:
		return
	var entries := store.palettes.duplicate(true)
	entries[selected_palette - 1].colors.append(picker.color)
	if save(entries, selected_palette, entries[selected_palette - 1].colors.size() - 1):
		selected_secondary = right

func replace_selected_color(color: Color) -> void:
	if selected_palette == 0 or selected_color < 0:
		return
	var entries := store.palettes.duplicate(true)
	entries[selected_palette - 1].colors[selected_color] = color
	if save(entries, selected_palette, selected_color):
		if selected_secondary:
			secondary_selected.emit(color)
		else:
			color_selected.emit(color)

func remove_selected_color() -> void:
	if selected_palette == 0 or selected_color < 0:
		return
	var entries := store.palettes.duplicate(true)
	entries[selected_palette - 1].colors.remove_at(selected_color)
	save(entries, selected_palette)

func delete_selected_palette() -> void:
	if selected_palette == 0:
		return
	var entries := store.palettes.duplicate(true)
	entries.remove_at(selected_palette - 1)
	save(entries, 0)

func has_open_dialog() -> bool:
	return name_dialog.visible or color_dialog.visible or delete_dialog.visible or builder.visible

func open_builder() -> void:
	var suggested := "Color Study"
	var suffix: int = 2
	var names: Array = []
	for entry in store.palettes:
		names.append(entry.name.to_lower())
	while suggested.to_lower() in names:
		suggested = "Color Study %d" % suffix
		suffix += 1
	builder.open(ink_picker.color if ink_picker != null else Color("1ba8e0"), suggested)

func save_generated_palette(palette_name: String, generated: Array) -> void:
	var entries := store.palettes.duplicate(true)
	entries.append({"name": palette_name, "colors": generated.duplicate()})
	if not Store.valid(entries):
		builder.message.text = "Use a unique name (1–64 characters). Maximum 128 palettes."
		return
	if save(entries, entries.size()):
		builder.hide()
	else:
		builder.message.text = "Could not save palette. Check project write access."
