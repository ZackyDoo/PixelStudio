extends SceneTree

const Builder = preload("res://addons/pixel_studio/palette_builder.gd")
const Store = preload("res://addons/pixel_studio/palette_store.gd")
const Studio = preload("res://addons/pixel_studio/studio.gd")
const FIXTURE = "res://.godot/palette-builder-tests.cfg"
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
	DirAccess.make_dir_recursive_absolute("res://.godot")
	for suffix in ["", ".tmp"]:
		if FileAccess.file_exists(FIXTURE + suffix):
			DirAccess.remove_absolute(FIXTURE + suffix)
	var base := Color("1ba8e0")
	var colors := Builder.generate(base)
	expect(colors.size() == 8 and colors[2].is_equal_approx(base), "Generated palette retains exact base as midtone")
	expect(colors[0].get_luminance() < colors[1].get_luminance() and colors[1].get_luminance() < colors[2].get_luminance() and colors[2].get_luminance() < colors[3].get_luminance() and colors[3].get_luminance() < colors[4].get_luminance(), "Shading ramp progresses from deep shadow to highlight")
	expect(absf(fposmod(colors[6].h - base.h, 1.0) - 0.5) < 0.001, "Complement is opposite base hue")
	expect(colors[5].get_luminance() < colors[6].get_luminance() and colors[6].get_luminance() < colors[7].get_luminance(), "Complementary accents have shadow, midtone, and light")
	expect(Builder.generate(base, false).size() == 5, "Ramp-only option excludes accents")
	var edge_valid: bool = true
	for value in [Color.BLACK, Color.WHITE, Color(0.5, 0.5, 0.5), Color(1, 0, 0, 0)]:
		edge_valid = edge_valid and Store.valid([{"name": "Test", "colors": Builder.generate(value)}])
		for color in Builder.generate(value):
			edge_valid = edge_valid and color.a == 1.0
	expect(edge_valid, "Neutral, black, white, and transparent bases generate valid opaque colors")
	var samples_valid: bool = true
	for hue in 36:
		var ramp := Builder.generate(Color.from_hsv(hue / 36.0, 0.8, 0.7), false)
		for index in 4:
			samples_valid = samples_valid and ramp[index].get_luminance() < ramp[index + 1].get_luminance()
	expect(samples_valid, "Shading luminance remains ordered around the hue wheel")
	for index in 4:
		expect(Builder.preset(index).size() == (16 if index == 3 else 4), "Retro preset %d honors its color count" % index)
	var copy := Builder.preset(0)
	copy[0] = Color.RED
	expect(Builder.preset(0)[0] != Color.RED, "Retro preset edits cannot modify the template")
	var studio := Studio.new()
	root.add_child(studio)
	root.size = Vector2i(1400, 900)
	studio.size = Vector2(1400, 900)
	await process_frame
	var panel: Control = studio.palette_panel
	panel.store.path = FIXTURE
	panel.store.load_palettes()
	panel.refresh()
	studio.primary.color = base
	var pixels := studio.document.frames[0].get_data()
	var original_ink: Color = studio.canvas.ink
	panel.builder_button.pressed.emit()
	expect(panel.builder.visible and panel.builder.generated[2].is_equal_approx(base), "Builder opens using current left drawing color")
	expect(studio.shortcuts_blocked(), "Artwork shortcuts are blocked during palette building")
	panel.builder.hide()
	expect(not FileAccess.file_exists(FIXTURE), "Canceling preview writes no palette file")
	panel.open_builder()
	panel.builder.base_picker.color = Color("e08040")
	panel.builder.base_picker.color_changed.emit(panel.builder.base_picker.color)
	expect(panel.builder.generated[2].is_equal_approx(Color("e08040")) and panel.builder.preview_grid.get_child_count() == 8, "Base-color changes update labeled preview")
	panel.builder.harmony.select(1)
	panel.builder.harmony.item_selected.emit(1)
	expect(panel.builder.generated.size() == 5 and panel.builder.preview_grid.get_child_count() == 5, "Native harmony option updates preview size")
	panel.builder.palette_name.text = "Warm Study"
	var expected: Array = panel.builder.generated.duplicate()
	panel.builder.confirmed.emit()
	expect(not panel.builder.visible and panel.selected_palette == 1, "Create adds editable palette and closes builder")
	var reopened := Store.new()
	reopened.path = FIXTURE
	expect(reopened.load_palettes() == OK and reopened.palettes[0].name == "Warm Study" and reopened.palettes[0].colors == expected, "Generated colors and name persist across project reload")
	panel.open_builder()
	panel.builder.source.select(4)
	panel.builder.source.item_selected.emit(4)
	expect(panel.builder.generated.size() == 16 and panel.builder.base_picker.disabled, "Retro preset selection previews limited colors and disables base generator")
	panel.builder.palette_name.text = "Arcade Study"
	panel.builder.confirmed.emit()
	expect(panel.store.palettes.size() == 2 and panel.colors() == Builder.preset(3), "Retro preset saves as an editable project palette")
	panel.select_color(0)
	panel.replace_selected_color(Color.GREEN)
	expect(panel.colors()[0] == Color.GREEN and Builder.preset(3)[0] != Color.GREEN, "Saved retro colors remain individually editable")
	panel.open_builder()
	panel.builder.palette_name.text = "Full Sail Labs"
	panel.builder.confirmed.emit()
	expect(panel.builder.visible and panel.store.palettes.size() == 2 and not panel.builder.message.text.is_empty(), "Invalid name keeps builder open without overwriting palettes")
	panel.builder.harmony.select(0)
	panel.builder.harmony.item_selected.emit(0)
	panel.builder.palette_name.text = "Color Study"
	if "--save-preview" in OS.get_cmdline_user_args():
		panel.builder.reset_size()
		panel.builder.popup_centered()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/palette-builder-preview.png")
	expect(studio.document.frames[0].get_data() == pixels and not studio.document.dirty, "Palette creation never draws or dirties artwork")
	# Editing a selected palette color intentionally changes ink; previewing never does.
	studio.canvas.ink = original_ink
	panel.builder.base_picker.color_changed.emit(Color.BLUE)
	expect(studio.canvas.ink == original_ink, "Preview changes leave drawing ink alone")
	studio.free()
	for suffix in ["", ".tmp"]:
		if FileAccess.file_exists(FIXTURE + suffix):
			DirAccess.remove_absolute(FIXTURE + suffix)
	print("Palette builder: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
