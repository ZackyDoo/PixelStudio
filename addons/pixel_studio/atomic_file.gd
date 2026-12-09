@tool
extends RefCounted
## Commit only complete exports, preserving an existing file on write failures.
static func temporary_path(destination: String, suffix: String = ".tmp") -> String:
	var candidate := destination + ".pixel-studio-%d-%08x" % [Time.get_ticks_usec(), randi()] + suffix
	while FileAccess.file_exists(candidate) or DirAccess.dir_exists_absolute(candidate):
		candidate = destination + ".pixel-studio-%d-%08x" % [Time.get_ticks_usec(), randi()] + suffix
	return candidate

static func commit(temporary: String, destination: String) -> Error:
	# Some platforms remove an existing destination before attempting rename.
	# Validate the source first and retain a recovery copy until replacement
	# succeeds, including on filesystems without atomic overwrite semantics.
	if not FileAccess.file_exists(temporary):
		return ERR_FILE_NOT_FOUND
	if DirAccess.dir_exists_absolute(destination):
		DirAccess.remove_absolute(temporary)
		return ERR_ALREADY_EXISTS
	var backup: String = ""
	if FileAccess.file_exists(destination):
		backup = destination + ".tmp-backup-%d" % Time.get_ticks_usec()
		while FileAccess.file_exists(backup):
			backup += "_"
		var copied := DirAccess.copy_absolute(destination, backup)
		if copied != OK:
			DirAccess.remove_absolute(temporary)
			return copied
	var error := DirAccess.rename_absolute(temporary, destination)
	if error != OK:
		if not backup.is_empty():
			DirAccess.copy_absolute(backup, destination)
		DirAccess.remove_absolute(temporary)
	elif not backup.is_empty():
		DirAccess.remove_absolute(backup)
	return error

static func save_png(image: Image, destination: String) -> Error:
	var temporary := temporary_path(destination)
	var error := image.save_png(temporary)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	return commit(temporary, destination)
