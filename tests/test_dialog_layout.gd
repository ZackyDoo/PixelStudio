extends SceneTree

const Studio = preload("res://addons/pixel_studio/studio.gd")
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	for frame in 5:
		await process_frame

func is_inside(dialog: Window) -> bool:
	var viewport_size := Vector2i(root.get_visible_rect().size)
	return dialog.position.x >= 0 and dialog.position.y >= 0 and dialog.position.x + dialog.size.x <= viewport_size.x and dialog.position.y + dialog.size.y <= viewport_size.y

func run() -> void:
	var studio := Studio.new()
	root.add_child(studio)
	studio.set_process(false)
	root.size = Vector2i(960, 640)
	studio.size = Vector2(960, 640)
	await settle()
	var builder: Window = studio.palette_panel.builder
	var source_bytes := studio.document.frames[0].get_data()
	builder.open(Color("1ba8e0"), "Layout Study")
	await settle()
	expect(is_inside(builder), "Generated palette dialog fits compact viewport")
	expect(builder.preview_grid.get_child_count() == 8, "Generated palette preview shows every shading and accent color")
	expect(builder.palette_name.has_focus(), "Builder opens with editable name focused")
	builder.source.select(4)
	builder.source.item_selected.emit(4)
	await settle()
	expect(builder.preview_grid.get_child_count() == 16, "Arcade preset shows all sixteen colors")
	expect(is_inside(builder), "Switching from eight to sixteen colors recenters within the host viewport")
	expect(builder.body_scroll is ScrollContainer and builder.body_scroll.follow_focus, "Builder uses native scrolling with keyboard focus tracking")
	builder.message.text = "Use a unique palette name. ".repeat(24)
	await settle()
	expect(is_inside(builder), "Long validation feedback stays within viewport bounds")
	expect(builder.body_scroll.size.y < builder.form.get_combined_minimum_size().y, "Long feedback scrolls the body while action buttons remain outside it")
	expect(builder.get_ok_button().get_parent() != builder.form and builder.get_cancel_button().get_parent() != builder.form, "Create and Cancel remain in the fixed native dialog action row")
	root.size = Vector2i(640, 480)
	await settle()
	expect(is_inside(builder), "Open dialog refits when the host viewport shrinks")
	root.size = Vector2i(960, 640)
	await settle()
	builder.message.text = ""
	builder.source.select(0)
	builder.source.item_selected.emit(0)
	await settle()
	builder.position += Vector2i(12, 7)
	var position_before: Vector2i = builder.position
	var size_before: Vector2i = builder.size
	var first_card: Control = builder.preview_grid.get_child(0)
	var first_swatch: Control = first_card.get_child(0)
	for index in 50:
		builder.base_picker.color = Color.from_hsv(index / 50.0, 0.8, 0.7)
		builder.base_picker.color_changed.emit(builder.base_picker.color)
	await settle()
	expect(builder.preview_grid.get_child(0) == first_card and builder.preview_grid.get_child(0).get_child(0) == first_swatch, "Color drags reuse preview cards instead of rebuilding controls")
	expect(builder.position == position_before and builder.size == size_before, "Color drags preserve the user's dialog position and size")
	expect(first_swatch.focus_mode == Control.FOCUS_NONE and first_swatch.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Preview-only colors are excluded from keyboard action navigation")
	builder.hide()
	root.size = Vector2i(480, 360)
	await settle()
	builder.open(Color("1ba8e0"), "Small Window")
	builder.source.select(4)
	builder.source.item_selected.emit(4)
	await settle()
	expect(is_inside(builder), "Preset dialog remains usable in a very small host viewport")
	expect(builder.preview_grid.columns < 4, "Preview columns adapt to available width")
	expect(builder.body_scroll.size.y < builder.form.get_combined_minimum_size().y, "Small host scrolls the palette body instead of clipping actions")
	builder.hide()
	root.size = Vector2i(960, 640)
	builder.ui_scale = 2.0
	var large_theme := Theme.new()
	large_theme.default_font_size = 30
	builder.theme = large_theme
	await settle()
	builder.open(Color("1ba8e0"), "Large Editor Scale")
	builder.source.select(4)
	builder.source.item_selected.emit(4)
	await settle()
	expect(is_inside(builder), "Large editor scale and font keep the dialog bounded")
	expect(builder.preview_grid.get_child_count() == 16 and builder.preview_grid.columns < 4, "High-scale preview retains colors while reducing column count")
	expect(studio.document.frames[0].get_data() == source_bytes and not studio.document.dirty, "Dialog layout and preview changes never touch artwork")
	if "--save-preview" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/dialog-layout-preview.png")
	studio.free()
	print("Palette dialog layout: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
