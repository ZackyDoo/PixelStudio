@tool
extends RefCounted
## Standard PNG recovery generations. A generation becomes visible only after
## every frame and its checksummed manifest have been written successfully.
const AtomicFile = preload("res://addons/pixel_studio/atomic_file.gd")
const DEFAULT_PATH = "res://.godot/pixel_studio/recovery"
const VERSION = 1
const MAX_SIZE = 4096
const MAX_FRAMES = 512
const MAX_PIXELS = 67108864
const MAX_PNG_BYTES = 134217728
const MAX_MANIFEST_BYTES = 262144
const MAX_SEQUENCE = 9000000000000000000
var path: String = DEFAULT_PATH
var last_cleanup_error: Error = OK
var _last_good_generation: String = ""

func exists() -> bool:
	for generation in _generations():
		if FileAccess.file_exists(path.path_join(generation).path_join("manifest.cfg")):
			return true
	return false

func save(document: RefCounted, settings: Dictionary) -> Error:
	if not document.dirty:
		return OK
	var state := {"width": document.width, "height": document.height, "current": document.current, "fps": document.fps, "count": document.frames.size()}
	if not _valid_state(state) or not _valid_settings(settings):
		return ERR_INVALID_DATA
	for frame in document.frames:
		if not frame is Image or frame.is_empty() or frame.get_format() != Image.FORMAT_RGBA8 or frame.get_size() != Vector2i(state.width, state.height):
			return ERR_INVALID_DATA
	var error := DirAccess.make_dir_recursive_absolute(path)
	if error != OK:
		return error
	var old_generations := _generations()
	var sequence: int = 1 if old_generations.is_empty() else old_generations[0].substr(2, 20).to_int() + 1
	if sequence < 1 or sequence > MAX_SEQUENCE:
		return ERR_CANT_CREATE
	var generation := "g_%020d_%08x" % [sequence, randi()]
	var directory := path.path_join(generation)
	while DirAccess.dir_exists_absolute(directory):
		generation = "g_%020d_%08x" % [sequence, randi()]
		directory = path.path_join(generation)
	error = DirAccess.make_dir_absolute(directory)
	if error != OK:
		return error
	var checksums := PackedStringArray()
	for index in document.frames.size():
		var filename := directory.path_join(_frame_name(index))
		error = _write_png(document.frames[index], filename)
		if error != OK:
			_remove_generation(generation)
			return error
		if not _valid_png_header(filename, state.width, state.height):
			_remove_generation(generation)
			return ERR_FILE_CORRUPT
		var checksum := FileAccess.get_sha256(filename)
		if checksum.length() != 64:
			_remove_generation(generation)
			return ERR_FILE_CANT_READ
		checksums.append(checksum)
	var manifest := ConfigFile.new()
	manifest.set_value("session", "version", VERSION)
	for key in state:
		manifest.set_value("session", key, state[key])
	for key in ["animation_name", "loop", "autoplay"]:
		manifest.set_value("settings", key, settings[key])
	manifest.set_value("settings", "source_path", settings.get("source_path", ""))
	manifest.set_value("frames", "sha256", checksums)
	var temporary := directory.path_join("manifest.cfg.tmp")
	error = manifest.save(temporary)
	if error == OK:
		error = _commit_manifest(temporary, directory.path_join("manifest.cfg"))
	if error != OK:
		_remove_generation(generation)
		return error
	# A previous complete generation remains until the new one is committed.
	var previous := _last_good_generation
	if not previous in old_generations or _read_generation(previous, false).error != OK:
		previous = ""
	if previous.is_empty():
		for candidate in old_generations:
			if _read_generation(candidate, false).error == OK:
				previous = candidate
				break
	_last_good_generation = generation
	last_cleanup_error = OK
	for candidate in old_generations:
		if candidate != previous:
			var cleanup := _remove_generation(candidate)
			if cleanup != OK:
				last_cleanup_error = cleanup
	return OK

func load_session() -> Dictionary:
	var candidates := _generations()
	var attempted: int = 0
	for generation in candidates:
		if not FileAccess.file_exists(path.path_join(generation).path_join("manifest.cfg")):
			continue
		var result := _read_generation(generation, true)
		if result.error == OK:
			_last_good_generation = generation
			result.recovered_previous = attempted > 0
			return result
		attempted += 1
	return {"error": ERR_FILE_CORRUPT if attempted > 0 else ERR_FILE_NOT_FOUND}

func clear() -> Error:
	var first_error: Error = OK
	for generation in _generations():
		var error := _remove_generation(generation)
		if first_error == OK and error != OK:
			first_error = error
	if first_error == OK:
		_last_good_generation = ""
	return first_error

func _read_generation(generation: String, decode_images: bool) -> Dictionary:
	if not _valid_generation_name(generation):
		return {"error": ERR_FILE_CORRUPT}
	var root := DirAccess.open(path)
	if root == null or root.is_link(generation):
		return {"error": ERR_FILE_CORRUPT}
	var directory := path.path_join(generation)
	var access := DirAccess.open(directory)
	if access == null or access.is_link("manifest.cfg"):
		return {"error": ERR_FILE_CORRUPT}
	var manifest_file := FileAccess.open(directory.path_join("manifest.cfg"), FileAccess.READ)
	if manifest_file == null or manifest_file.get_length() > MAX_MANIFEST_BYTES:
		return {"error": ERR_FILE_CORRUPT}
	manifest_file.close()
	var manifest := ConfigFile.new()
	if manifest.load(directory.path_join("manifest.cfg")) != OK:
		return {"error": ERR_FILE_CORRUPT}
	var version: Variant = manifest.get_value("session", "version", null)
	if not version is int or version != VERSION:
		return {"error": ERR_FILE_CORRUPT}
	var state: Dictionary = {}
	for key in ["width", "height", "current", "fps", "count"]:
		state[key] = manifest.get_value("session", key, null)
	var settings: Dictionary = {}
	for key in ["animation_name", "loop", "autoplay"]:
		settings[key] = manifest.get_value("settings", key, null)
	settings.source_path = manifest.get_value("settings", "source_path", "")
	if not _valid_state(state) or not _valid_settings(settings):
		return {"error": ERR_FILE_CORRUPT}
	var checksums: Variant = manifest.get_value("frames", "sha256", null)
	if not checksums is PackedStringArray or checksums.size() != state.count:
		return {"error": ERR_FILE_CORRUPT}
	var images: Array[Image] = []
	for index in state.count:
		var filename := _frame_name(index)
		var absolute := directory.path_join(filename)
		if access.is_link(filename) or not _valid_png_header(absolute, state.width, state.height) or checksums[index].length() != 64 or FileAccess.get_sha256(absolute) != checksums[index]:
			return {"error": ERR_FILE_CORRUPT}
		if decode_images:
			var image := Image.load_from_file(absolute)
			if image == null or image.is_empty() or image.get_size() != Vector2i(state.width, state.height):
				return {"error": ERR_FILE_CORRUPT}
			image.convert(Image.FORMAT_RGBA8)
			images.append(image)
	state.erase("count")
	if decode_images:
		state.frames = images
	return {"error": OK, "state": state, "settings": settings, "generation": generation}

static func _valid_state(state: Dictionary) -> bool:
	for key in ["width", "height", "current", "fps", "count"]:
		if not state.get(key) is int:
			return false
	return state.width >= 1 and state.width <= MAX_SIZE and state.height >= 1 and state.height <= MAX_SIZE and state.count >= 1 and state.count <= MAX_FRAMES and state.width * state.height * state.count <= MAX_PIXELS and state.current >= 0 and state.current < state.count and state.fps >= 1 and state.fps <= 30

static func _valid_settings(settings: Dictionary) -> bool:
	var source: Variant = settings.get("source_path", "")
	return settings.get("animation_name") is String and settings.animation_name.length() <= 64 and settings.get("loop") is bool and settings.get("autoplay") is bool and source is String and source.length() <= 4096

static func _valid_png_header(filename: String, width: int, height: int) -> bool:
	var file := FileAccess.open(filename, FileAccess.READ)
	if file == null or file.get_length() < 36 or file.get_length() > MAX_PNG_BYTES:
		return false
	var header := file.get_buffer(24)
	if header.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) or header.slice(12, 16).get_string_from_ascii() != "IHDR":
		return false
	var stored_width: int = (int(header[16]) << 24) | (int(header[17]) << 16) | (int(header[18]) << 8) | int(header[19])
	var stored_height: int = (int(header[20]) << 24) | (int(header[21]) << 16) | (int(header[22]) << 8) | int(header[23])
	# Godot's PNG writer terminates with the zero-length IEND chunk and its
	# fixed CRC. Reject interrupted writes even if a writer returned success.
	file.seek(file.get_length() - 12)
	var ending := file.get_buffer(12)
	return stored_width == width and stored_height == height and ending == PackedByteArray([0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130])

func _generations() -> Array[String]:
	var result: Array[String] = []
	var access := DirAccess.open(path)
	if access == null:
		return result
	for directory in access.get_directories():
		if _valid_generation_name(directory):
			result.append(directory)
	result.sort()
	result.reverse()
	return result

func _remove_generation(generation: String) -> Error:
	if not _valid_generation_name(generation):
		return ERR_UNAUTHORIZED
	var root := DirAccess.open(path)
	if root == null:
		return ERR_FILE_CANT_OPEN
	if root.is_link(generation):
		return ERR_UNAUTHORIZED
	var directory := path.path_join(generation)
	var access := DirAccess.open(directory)
	if access == null:
		return ERR_FILE_CANT_OPEN
	if not access.get_directories().is_empty():
		return ERR_UNAUTHORIZED
	var filenames := access.get_files()
	# Remove only files this store creates; never recursively delete a path
	# taken from a manifest or touch unrelated files in the recovery folder.
	for filename in filenames:
		var owned: bool = filename in ["manifest.cfg", "manifest.cfg.tmp"]
		if not owned:
			for index in MAX_FRAMES:
				if filename == _frame_name(index):
					owned = true
					break
		if not owned or access.is_link(filename):
			return ERR_UNAUTHORIZED
	for filename in filenames:
		var error := DirAccess.remove_absolute(directory.path_join(filename))
		if error != OK:
			return error
	return DirAccess.remove_absolute(directory)

static func _frame_name(index: int) -> String:
	return "frame_%03d.png" % index

static func _valid_generation_name(generation: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^g_[0-9]{20}_[0-9a-f]{8}$")
	if pattern.search(generation) == null:
		return false
	var sequence := generation.substr(2, 20)
	return sequence <= "09000000000000000000" and sequence.to_int() >= 1

func _write_png(image: Image, filename: String) -> Error:
	return image.save_png(filename)

func _commit_manifest(temporary: String, destination: String) -> Error:
	return AtomicFile.commit(temporary, destination)
