extends SceneTree

const Recovery = preload("res://addons/pixel_studio/recovery_store.gd")
const Document = preload("res://addons/pixel_studio/document.gd")
const ROOT = "res://.godot/wf_recovery_tests"
const SETTINGS = {"animation_name": "Hero / Idle", "loop": false, "autoplay": true, "source_path": "res://art/hero.png"}
var checks: int = 0
var failures: int = 0

class FailingStore:
	extends Recovery
	var fail_frame: bool = false
	var fail_commit: bool = false
	var truncate_png: bool = false
	func _write_png(image: Image, filename: String) -> Error:
		if fail_frame and filename.get_file() == "frame_001.png":
			return ERR_FILE_CANT_WRITE
		var error := super._write_png(image, filename)
		if error == OK and truncate_png:
			var bytes := FileAccess.get_file_as_bytes(filename)
			var file := FileAccess.open(filename, FileAccess.WRITE)
			file.store_buffer(bytes.slice(0, bytes.size() - 12))
			file.close()
		return error
	func _commit_manifest(temporary: String, destination: String) -> Error:
		if fail_commit:
			return ERR_FILE_CANT_WRITE
		return super._commit_manifest(temporary, destination)

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func fixture() -> Document:
	var document := Document.new()
	document.reset(3, 2)
	document.frames[0].set_pixel(0, 0, Color.RED)
	document.frames[0].set_pixel(1, 1, Color(0.2, 0.4, 0.8, 0.5))
	document.add_frame(true)
	document.frames[1].set_pixel(0, 0, Color.BLUE)
	document.fps = 13
	return document

func run() -> void:
	var store := FailingStore.new()
	store.path = ROOT
	expect(store.clear() == OK, "Recovery fixture cleanup succeeds")
	expect(not store.exists() and store.load_session().error == ERR_FILE_NOT_FOUND, "No recovery is reported for empty storage")
	var document := fixture()
	var original: Array = [document.frames[0].get_data(), document.frames[1].get_data()]
	var history: int = document.undo_stack.size()
	expect(store.save(document, SETTINGS) == OK and store.exists(), "Dirty document saves a complete recovery generation")
	var loaded := store.load_session()
	expect(loaded.error == OK and loaded.state.width == 3 and loaded.state.height == 2 and loaded.state.current == 1 and loaded.state.fps == 13, "Recovery restores dimensions, current frame, and FPS")
	expect(loaded.state.frames.size() == 2 and loaded.state.frames[0].get_data() == original[0] and loaded.state.frames[1].get_data() == original[1], "Recovery PNGs preserve exact RGBA and frame order")
	expect(loaded.settings == SETTINGS, "Recovery restores scene animation name, loop, and autoplay")
	expect(document.dirty and document.undo_stack.size() == history and document.frames[0].get_data() == original[0], "Saving recovery changes neither artwork nor edit history nor exported state")
	var first_generation: String = loaded.generation
	var manifest_path := ROOT.path_join(first_generation).path_join("manifest.cfg")
	var first_manifest := FileAccess.get_file_as_bytes(manifest_path)
	document.dirty = false
	expect(store.save(document, SETTINGS) == OK and store._generations().size() == 1, "Clean documents do not create recovery generations")
	document.dirty = true
	store.fail_frame = true
	document.frames[0].set_pixel(2, 1, Color.GREEN)
	expect(store.save(document, SETTINGS) != OK, "Partial frame-write failure is reported")
	loaded = store.load_session()
	expect(loaded.error == OK and loaded.generation == first_generation and loaded.state.frames[0].get_data() == original[0], "Failed write preserves previous complete recovery")
	expect(FileAccess.get_file_as_bytes(manifest_path) == first_manifest and store._generations().size() == 1, "Failed generation does not overwrite manifest and cleans partial frames")
	store.fail_frame = false
	store.truncate_png = true
	expect(store.save(document, SETTINGS) == ERR_FILE_CORRUPT and store.load_session().generation == first_generation, "A truncated PNG returning success cannot commit or replace a valid recovery")
	store.truncate_png = false
	store.fail_commit = true
	expect(store.save(document, SETTINGS) != OK and store.load_session().generation == first_generation, "Final manifest-commit failure also preserves previous generation")
	store.fail_commit = false
	expect(store.save(document, SETTINGS) == OK, "A later complete generation commits successfully")
	loaded = store.load_session()
	var second_generation: String = loaded.generation
	expect(second_generation != first_generation and store._generations().size() == 2, "Newest complete generation wins while previous valid generation is retained")
	expect(loaded.state.frames[0].get_pixel(2, 1) == Color.GREEN, "Newest recovery contains latest artwork")
	var latest_frame := ROOT.path_join(second_generation).path_join("frame_000.png")
	var corrupted := FileAccess.open(latest_frame, FileAccess.WRITE)
	corrupted.store_string("not a PNG")
	corrupted.close()
	loaded = store.load_session()
	expect(loaded.error == OK and loaded.generation == first_generation and loaded.recovered_previous, "Corrupt latest PNG falls back to previous valid generation")
	expect(loaded.state.frames[0].get_data() == original[0], "Fallback restores intact older pixels")
	store._last_good_generation = second_generation
	expect(store.save(document, SETTINGS) == OK and store._generations().size() == 2, "New save replaces corrupt generation while preserving valid fallback")
	expect(first_generation in store._generations(), "Saving after external corruption revalidates cached last-good generation before pruning")
	loaded = store.load_session()
	var manifest := ConfigFile.new()
	var newest_manifest := ROOT.path_join(loaded.generation).path_join("manifest.cfg")
	manifest.load(newest_manifest)
	manifest.set_value("session", "width", 999999999)
	manifest.save(newest_manifest)
	expect(store.load_session().generation == first_generation, "Invalid dimensions are rejected before image decoding")
	expect(store._read_generation("../outside", true).error != OK and store._remove_generation("../outside") == ERR_UNAUTHORIZED, "Traversal strings cannot be read or removed as generations")
	expect(not Recovery._valid_generation_name("g_99999999999999999999_abcdef01"), "Generation sequence cannot overflow or hide newer saves")
	var invalid_settings := SETTINGS.duplicate()
	invalid_settings.loop = "true"
	expect(store.save(document, invalid_settings) == ERR_INVALID_DATA and store.load_session().generation == first_generation, "Invalid settings cannot alter valid recovery")
	invalid_settings = SETTINGS.duplicate()
	invalid_settings.source_path = {"path": "../secret"}
	expect(store.save(document, invalid_settings) == ERR_INVALID_DATA, "Source provenance is validated as inert bounded text")
	var old_width: int = document.width
	document.width = 3000
	expect(store.save(document, SETTINGS) == ERR_INVALID_DATA, "Invalid document size is rejected before filesystem mutation")
	document.width = old_width
	var original_fps: int = document.fps
	document.fps = 31
	var fps_rejected: bool = store.save(document, SETTINGS) == ERR_INVALID_DATA
	document.fps = original_fps
	invalid_settings = SETTINGS.duplicate()
	invalid_settings.animation_name = "x".repeat(65)
	expect(fps_rejected and store.save(document, invalid_settings) == ERR_INVALID_DATA, "Recovery rejects FPS and names outside native editor limits")
	var unrelated := FileAccess.open(ROOT.path_join("keep.txt"), FileAccess.WRITE)
	unrelated.store_string("unrelated")
	unrelated.close()
	expect(store.clear() == OK and not store.exists(), "Explicit clear removes owned recovery generations")
	expect(FileAccess.get_file_as_string(ROOT.path_join("keep.txt")) == "unrelated", "Clear preserves unrelated files")
	DirAccess.remove_absolute(ROOT.path_join("keep.txt"))
	# Deliberately oversized PNG header must be rejected without decoding it.
	var fake := ROOT.path_join("wf_bad_header.png")
	var fake_file := FileAccess.open(fake, FileAccess.WRITE)
	fake_file.store_buffer(PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 127, 255, 255, 255, 127, 255, 255, 255]))
	fake_file.close()
	expect(not Recovery._valid_png_header(fake, 3, 2), "Oversized PNG header is rejected before allocation")
	DirAccess.remove_absolute(fake)
	print("Recovery store: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
