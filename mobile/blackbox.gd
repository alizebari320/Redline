extends RefCounted
## Remembers how far the game got, so that a crash explains itself at the next start.
## Every step goes to disk at once; the file is removed whenever the game ends or goes to
## the background properly, because Android may end it there without a word.

const FILE := "user://running.txt"

static var last := "" # where the game before this one stopped, or ""
static var _file: FileAccess
static var _wanted := false


## Read what the game before left behind and begin a new record.
static func open() -> void:
	_wanted = true
	last = ""
	if FileAccess.file_exists(FILE):
		var lines := FileAccess.get_file_as_string(FILE).strip_edges().split("\n", false)
		if not lines.is_empty(): last = lines[-1].left(120)
	resume()


static func resume() -> void:
	if not _wanted: return
	_file = FileAccess.open(FILE, FileAccess.WRITE)


static func mark(step: String) -> void:
	if _file == null: return
	_file.store_line(step)
	_file.flush()


static func close() -> void:
	if _file == null: return
	_file = null
	DirAccess.remove_absolute(FILE)


## The last session ended while driving, or while a drive was being prepared.
static func failed_driving() -> bool:
	return last.begins_with("drive")


## One line a player can read out or photograph.
static func report() -> String:
	return "%s  •  %s  •  %s" % [last, OS.get_model_name(), RenderingServer.get_video_adapter_name()]
