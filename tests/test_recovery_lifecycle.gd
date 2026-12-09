extends SceneTree
const Studio = preload("res://addons/pixel_studio/studio.gd")
const Store = preload("res://addons/pixel_studio/recovery_store.gd")
const DIR = "res://.godot/recovery-lifecycle-tests"
var checks: int = 0
var failures: int = 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func new_studio() -> Control:
	var studio := Studio.new()
	studio.recovery_store.path = DIR
	root.add_child(studio)
	studio.recovery_enabled = true
	studio.size = Vector2(1200, 800)
	studio.set_process(false)
	return studio

func run() -> void:
	var store := Store.new()
	store.path = DIR
	store.clear()
	var studio := new_studio()
	studio.document.reset(8, 12)
	studio.document.add_frame()
	studio.document.frames[0].set_pixel(1, 1, Color.RED)
	studio.document.frames[1].set_pixel(2, 2, Color.BLUE)
	studio.document.set_animation_settings("walk", false, false)
	studio.document.fps = 12
	studio.document.set_source_path("res://source.png")
	expect(not studio.recovery_timer.is_stopped(), "Changes schedule idle recovery")
	expect(studio.flush_recovery() == OK and store.exists(), "Recovery flush saves a session")
	var generation: String = store.load_session().generation
	expect(studio.flush_recovery() == OK and store.load_session().generation == generation, "Repeated flush of same revision reuses durable recovery")
	studio.show_recovery()
	studio.recovery_dialog.hide()
	studio.recovery_dialog.confirmed.emit()
	expect(studio.discard_dialog.visible and not studio.recovery_pending, "Reviewing current autosave does not mark it as an unreviewed startup recovery")
	studio.discard_dialog.hide()
	studio.discard_dialog.canceled.emit()
	studio.document.set_animation_settings("still_walking", false, false)
	studio.flush_recovery()
	expect(store.load_session().settings.animation_name == "still_walking", "Canceling manual restore guard leaves autosave active")
	studio.document.set_animation_settings("walk", false, false)
	studio.flush_recovery()
	studio.recovery_enabled = false
	studio.free()
	studio = new_studio()
	studio.offer_recovery()
	expect(studio.recovery_pending and studio.recovery_notice.visible and studio.recovery_dialog.visible, "Reopening offers explicit recovery")
	expect(studio.document.width == 32 and not studio.document.dirty, "Recovery prompt does not silently replace current artwork")
	studio.recovery_dialog.custom_action.emit("discard")
	expect(studio.recovery_discard.visible and not studio.recovery_dialog.visible, "Discard confirmation replaces the first exclusive modal safely")
	studio.recovery_discard.hide()
	studio.recovery_discard.canceled.emit()
	await process_frame
	expect(studio.recovery_dialog.visible and store.exists(), "Canceling discard returns to recovery choice without deleting files")
	studio.recovery_dialog.hide()
	studio.recovery_dialog.canceled.emit()
	expect(store.exists() and studio.recovery_pending, "Cancel preserves recovery files")
	studio.restore_recovery()
	expect(studio.document.width == 8 and studio.document.height == 12 and studio.document.frames.size() == 2 and studio.document.current == 1, "Recovery restores dimensions, frames, and current index")
	expect(studio.document.frames[0].get_pixel(1, 1) == Color.RED and studio.document.frames[1].get_pixel(2, 2) == Color.BLUE, "Recovery restores exact frame pixels")
	expect(studio.animation_name.text == "walk" and not studio.loop_toggle.button_pressed and not studio.autoplay_toggle.button_pressed and studio.fps_spin.value == 12, "Recovery restores native animation controls")
	expect(studio.path == "res://source.png" and studio.document.dirty and not studio.recovery_pending, "Recovered artwork remains unexported with correct identity")
	expect(studio.flush_recovery() == OK, "Recovered session can be durably saved again")
	studio.png_mode.select(1)
	studio.png_scale.value = 8
	studio.file_action = "png"
	studio.file_selected("res://.godot/recovery-share.png")
	expect(studio.document.dirty and store.exists(), "Scaled sharing export does not discard original-resolution recovery")
	studio.png_scale.value = 1
	studio.file_action = "png"
	studio.file_selected("res://.godot/recovery-original.png")
	expect(not studio.document.dirty and not store.exists(), "Complete original-resolution export clears unexported recovery")
	studio.document.set_animation_settings("updated", true, true)
	expect(studio.recovery_timer.time_left > 0, "Metadata-only changes schedule new recovery")
	studio.canvas.drawing = true
	expect(studio.flush_recovery(false) == OK and not store.exists() and not studio.recovery_timer.is_stopped(), "Idle recovery waits for an active stroke to end")
	studio.canvas.drawing = false
	studio.flush_recovery()
	studio.recovery_pending = true
	generation = store.load_session().generation
	studio.document.set_animation_settings("other", false, false)
	studio.flush_recovery()
	expect(store.load_session().generation == generation, "Unreviewed prior recovery cannot be silently overwritten")
	studio.recovery_discard.confirmed.emit()
	expect(not studio.recovery_pending and not store.exists(), "Explicit discard removes old recovery and resumes new-session autosave")
	studio.flush_recovery()
	studio.recovery_timer.stop()
	studio.free()
	expect(store.exists() and store.load_session().settings.animation_name == "other", "Addon shutdown flushes latest unsaved session")
	studio = new_studio()
	studio.recovery_pending = true
	studio.show_recovery()
	var untouched: PackedByteArray = studio.document.frames[0].get_data()
	store.clear()
	studio.recovery_dialog.hide()
	studio.restore_recovery()
	await process_frame
	expect(studio.recovery_dialog.visible and studio.recovery_dialog.get_ok_button().disabled and studio.recovery_pending and studio.document.frames[0].get_data() == untouched, "Unreadable pending recovery returns to a safe choice without exposing an unprotected editing session")
	studio.recovery_enabled = false
	studio.free()
	store.clear()
	print("Recovery lifecycle: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
