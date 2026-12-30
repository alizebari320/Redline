extends RefCounted
## Server log to standard output and optionally a file. Bounded in rate and in size, so
## nobody can fill the disk by joining and leaving.

const Bucket = preload("res://net/bucket.gd")
const MAX_SIZE := 1048576
const KEEP := 2 # older files next to the current one

var path := ""
var quiet := false # tests

var _file: FileAccess
var _bucket := Bucket.new(5.0, 60.0)
var _dropped := 0


## Returns false when the file cannot be written.
func open(file_path: String) -> bool:
	path = file_path
	if path.is_empty():
		return true
	_file = FileAccess.open(path, FileAccess.READ_WRITE)
	if _file == null:
		_file = FileAccess.open(path, FileAccess.WRITE)
	if _file:
		_file.seek_end()
	return _file != null


func say(text: String, important: bool = false) -> void:
	if not important and not _bucket.take(Time.get_ticks_msec() / 1000.0):
		_dropped += 1
		return
	if _dropped > 0:
		_write("(%d messages left out)" % _dropped)
		_dropped = 0
	_write(text)


func _write(text: String) -> void:
	var line := "%s  %s" % [Time.get_datetime_string_from_system(true).replace("T", " "), text.left(300).replace("\n", " ")]
	if not quiet:
		print(line)
	if _file == null:
		return
	_file.store_line(line)
	_file.flush()
	if _file.get_position() > MAX_SIZE:
		_rotate()


func _rotate() -> void:
	_file.close()
	for i in range(KEEP, 0, -1):
		var from := path if i == 1 else "%s.%d" % [path, i - 1]
		if FileAccess.file_exists(from):
			DirAccess.rename_absolute(from, "%s.%d" % [path, i])
	_file = FileAccess.open(path, FileAccess.WRITE)
