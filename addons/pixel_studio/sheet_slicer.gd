@tool
extends RefCounted

# Only this worker touches its image/data. The UI reads the result after joining.
var source: Image
var counts := Vector2i.ZERO
var mutex := Mutex.new()
var cancelled: bool = false

func cancel() -> void:
	mutex.lock()
	cancelled = true
	mutex.unlock()

func is_cancelled() -> bool:
	mutex.lock()
	var value: bool = cancelled
	mutex.unlock()
	return value

func run() -> void:
	if source == null or source.is_empty() or is_cancelled() or source.is_invisible():
		return
	var image: Image = source
	if image.get_format() != Image.FORMAT_RGBA8:
		image = source.duplicate()
		image.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = image.get_data()
	var width: int = image.get_width()
	var height: int = image.get_height()
	var columns := PackedByteArray()
	var rows := PackedByteArray()
	columns.resize(width)
	rows.resize(height)
	var transparent: bool = data[3] == 0
	var background := Color(data[0], data[1], data[2], data[3])
	for y in height:
		if is_cancelled():
			return
		var row_occupied: bool = false
		for chunk in range(0, width, 4096):
			if is_cancelled():
				return
			for x in range(chunk, mini(width, chunk + 4096)):
				if row_occupied and columns[x] != 0:
					continue
				var pixel: int = (y * width + x) * 4
				var occupied: bool
				if transparent:
					# Ignore RGB hidden beneath fully transparent pixels.
					occupied = data[pixel + 3] != 0
				else:
					var red: float = data[pixel] - background.r
					var green: float = data[pixel + 1] - background.g
					var blue: float = data[pixel + 2] - background.b
					var alpha: float = data[pixel + 3] - background.a
					occupied = red * red + green * green + blue * blue + alpha * alpha >= 2601.0
				if occupied:
					columns[x] = 1
					row_occupied = true
		rows[y] = 1 if row_occupied else 0
	counts = Vector2i(count_runs(columns), count_runs(rows))

func count_runs(lines: PackedByteArray) -> int:
	var result: int = 0
	var previous: int = 0
	for value in lines:
		if value != 0 and previous == 0:
			result += 1
		previous = value
	return result
