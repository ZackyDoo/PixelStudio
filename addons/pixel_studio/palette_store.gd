@tool
extends RefCounted
const AtomicFile = preload("res://addons/pixel_studio/atomic_file.gd")

const LABS = ["1ba8e0", "062945", "147ea8", "084264", "76cbec", "051f34", "fdb02d", "6dc5c0", "e66e1a", "ececec", "a8a8a8", "343434"]
const DEFAULT_PATH = "res://pixel_studio_palettes.cfg"
var path: String = DEFAULT_PATH
var palettes: Array = []
var load_error: Error = OK

static func labs_colors() -> Array:
	var result: Array = []
	for hex in LABS:
		result.append(Color(hex))
	return result

func load_palettes() -> Error:
	palettes = []
	load_error = OK
	if not FileAccess.file_exists(path):
		return OK
	var config := ConfigFile.new()
	load_error = config.load(path)
	if load_error != OK:
		return load_error
	var entries: Variant = config.get_value("palettes", "items", [])
	if config.get_value("palettes", "version", 0) != 1 or not valid(entries):
		load_error = ERR_INVALID_DATA
		return load_error
	palettes = entries.duplicate(true)
	return OK

static func valid(entries: Variant) -> bool:
	if not entries is Array or entries.size() > 128:
		return false
	var names: Array[String] = ["full sail labs"]
	for entry in entries:
		if not entry is Dictionary or not entry.get("name") is String or not entry.get("colors") is Array:
			return false
		var name: String = entry.name.strip_edges()
		if name.is_empty() or name.length() > 64 or name.to_lower() in names or entry.colors.size() > 256:
			return false
		names.append(name.to_lower())
		for color in entry.colors:
			if not color is Color:
				return false
			for component in [color.r, color.g, color.b, color.a]:
				if not is_finite(component) or component < 0.0 or component > 1.0:
					return false
	return true

func save_palettes(entries: Array) -> Error:
	# Preserve both the previous file and in-memory state when saving fails.
	if load_error != OK:
		return load_error
	if not valid(entries):
		return ERR_INVALID_DATA
	var config := ConfigFile.new()
	config.set_value("palettes", "version", 1)
	config.set_value("palettes", "items", entries)
	var temporary := AtomicFile.temporary_path(path)
	var error := config.save(temporary)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	error = AtomicFile.commit(temporary, path)
	if error == OK:
		palettes = entries.duplicate(true)
	return error
