extends SceneTree

const Store = preload("res://addons/pixel_studio/palette_store.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
const PalettePanel = preload("res://addons/pixel_studio/palette_panel.gd")
const FIXTURE = "res://.godot/palette-tests/palettes.cfg"
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.godot/palette-tests")
	for suffix in ["", ".tmp", ".other"]:
		if FileAccess.file_exists(FIXTURE + suffix):
			DirAccess.remove_absolute(FIXTURE + suffix)
	var studio := Studio.new()
	root.add_child(studio)
	studio.size = Vector2(1400, 900)
	var panel := PalettePanel.new()
	panel.store.path = FIXTURE
	panel.ink_picker = studio.primary
	panel.secondary_picker = studio.secondary
	panel.color_selected.connect(func(color): studio.primary.color = color; studio.canvas.ink = color)
	panel.secondary_selected.connect(func(color): studio.secondary.color = color; studio.canvas.secondary = color)
	root.add_child(panel)
	expect(panel.selector.selected == 0 and panel.colors() == Store.labs_colors(), "Labs remains the default palette")
	expect(panel.add_color.disabled and panel.edit_color.disabled and panel.remove_color.disabled, "Built-in palette cannot be edited")
	panel.select_color(2)
	expect(studio.canvas.ink == Color("147ea8") and studio.primary.color == studio.canvas.ink, "Swatch selects actual drawing ink")
	expect(not studio.document.dirty, "Palette selection does not dirty artwork")
	panel.manage(0)
	panel.name_field.text = "My Game"
	panel.confirm_name()
	expect(panel.selected_palette == 1 and panel.colors().is_empty() and FileAccess.file_exists(FIXTURE), "Create and immediately persist an empty custom palette")
	studio.primary.color = Color(0.2, 0.4, 0.8, 0.5)
	panel.add_color.pressed.emit()
	expect(panel.colors().size() == 1 and panel.selected_color == 0, "Add current drawing color through native UI")
	var reopened := Store.new()
	reopened.path = FIXTURE
	expect(reopened.load_palettes() == OK and reopened.palettes[0].colors[0].is_equal_approx(studio.primary.color), "Project reload preserves exact RGBA colors")
	studio.secondary.color = Color.MAGENTA
	panel.add_secondary.pressed.emit()
	reopened.load_palettes()
	expect(reopened.palettes[0].colors[1] == Color.MAGENTA, "Add Right Color saves the secondary color instead of primary")
	expect(panel.sections.get_child_count() == 4, "Labs and custom palette sections are displayed together")
	var right_click := InputEventMouseButton.new()
	right_click.button_index = MOUSE_BUTTON_RIGHT
	right_click.pressed = true
	panel.swatches.get_child(0)._gui_input(right_click)
	expect(studio.secondary.color.is_equal_approx(panel.colors()[0]) and studio.canvas.secondary.is_equal_approx(panel.colors()[0]), "Right-click swatch selects secondary drawing ink")
	expect(panel.selected_secondary and panel.selected_color == 0, "Right-click selects swatch for editing")
	panel.replace_selected_color(Color.YELLOW)
	expect(studio.secondary.color == Color.YELLOW and studio.primary.color != Color.YELLOW, "Editing right-selected swatch updates secondary only")
	panel.choose_swatch(1, 1, false)
	panel.remove_selected_color()
	panel.select_color(0)
	panel.replace_selected_color(Color.GREEN)
	reopened.load_palettes()
	expect(reopened.palettes[0].colors == [Color.GREEN] and studio.canvas.ink == Color.GREEN, "Editing a swatch saves it and selects edited ink")
	panel.manage(2)
	panel.name_field.text = "Forest"
	panel.confirm_name()
	reopened.load_palettes()
	expect(reopened.palettes[0].name == "Forest", "Renaming survives reopening")
	panel.manage(1)
	panel.name_field.text = "Forest Night"
	panel.confirm_name()
	expect(panel.selected_palette == 2 and panel.colors() == [Color.GREEN], "Duplicate custom palette retains colors")
	panel.select_color(0)
	panel.replace_selected_color(Color.BLUE)
	expect(panel.store.palettes[0].colors == [Color.GREEN], "Duplicated palettes do not share color arrays")
	panel.remove_color.pressed.emit()
	reopened.load_palettes()
	expect(reopened.palettes[1].colors.is_empty() and panel.edit_color.disabled, "Removing final color persists and clears selection")
	panel.selector.item_selected.emit(0)
	panel.manage(1)
	panel.name_field.text = "Labs Remix"
	panel.confirm_name()
	expect(panel.selected_palette == 3 and panel.colors() == Store.labs_colors(), "Labs can be duplicated into an editable palette")
	panel.manage(2)
	panel.name_field.text = "forest"
	panel.confirm_name()
	expect(panel.store.palettes[2].name == "Labs Remix", "Duplicate names are rejected case-insensitively")
	panel.name_dialog.hide()
	panel.delete_selected_palette()
	reopened.load_palettes()
	expect(panel.selected_palette == 0 and reopened.palettes.size() == 2, "Delete persists and returns to Labs")
	panel.delete_selected_palette()
	expect(panel.store.palettes.size() == 2, "Built-in deletion is also guarded in code")
	var other_project := Store.new()
	other_project.path = FIXTURE + ".other"
	expect(other_project.load_palettes() == OK and other_project.palettes.is_empty(), "Separate projects do not inherit custom palettes")
	var original := FileAccess.get_file_as_bytes(FIXTURE)
	expect(reopened.save_palettes([{"name": "Invalid", "colors": ["red"]}]) == ERR_INVALID_DATA, "Invalid palette data cannot be saved")
	expect(FileAccess.get_file_as_bytes(FIXTURE) == original, "Rejected changes preserve the saved file")
	var before := reopened.palettes.duplicate(true)
	reopened.path = "res://.godot/palette-tests/missing/invalid.cfg"
	expect(reopened.save_palettes([]) != OK and reopened.palettes == before, "Failed writes preserve in-memory palettes")
	var file := FileAccess.open(FIXTURE + ".other", FileAccess.WRITE)
	file.store_string("not a palette config [")
	file.close()
	var damaged := FileAccess.get_file_as_bytes(FIXTURE + ".other")
	expect(other_project.load_palettes() != OK and other_project.save_palettes([]) != OK, "Malformed project files block overwriting")
	expect(FileAccess.get_file_as_bytes(FIXTURE + ".other") == damaged, "Malformed project files are preserved")
	expect(not FileAccess.file_exists(FIXTURE + ".tmp"), "Successful atomic saves leave no temporary file")
	if "--save-preview" in OS.get_cmdline_user_args():
		panel.hide()
		studio.palette_panel.store = panel.store
		studio.palette_panel.selected_palette = 0
		studio.palette_panel.refresh()
		studio.inspector_tabs.current_tab = 1
		root.size = Vector2i(1400, 900)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var first_swatch: Control = studio.palette_panel.swatches.get_child(0)
		var center := Vector2i(first_swatch.get_global_rect().get_center())
		var before_selection := root.get_texture().get_image()
		var normal_color := before_selection.get_pixelv(center)
		expect(normal_color.is_equal_approx(Color("1ba8e0")), "GPU swatch interior displays the exact stored color")
		studio.palette_panel.choose_swatch(0, 0, false)
		await process_frame
		await RenderingServer.frame_post_draw
		var selected_image := root.get_texture().get_image()
		expect(selected_image.get_pixelv(center) == normal_color, "Selection cannot tint the rendered color")
		expect(selected_image.get_pixelv(center + Vector2i(6, 6)) == before_selection.get_pixelv(center + Vector2i(6, 6)), "Selection border stays outside the color area")
		selected_image.save_png("res://.godot/palette-tests/preview.png")
	panel.free()
	studio.free()
	for suffix in ["", ".tmp", ".other"]:
		if FileAccess.file_exists(FIXTURE + suffix):
			DirAccess.remove_absolute(FIXTURE + suffix)
	print("Project palettes: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
