extends RefCounted
## Stopwatch for scripts/benchmark-routes.py, which adds calls to it to its own copy of the
## game. Never part of the game itself.
##
## It counts microseconds the calling thread spent working: time in which the system let
## another program run on its processor is taken off for the large parts (physics, drawing
## and loading), so a busy machine changes the figures little. With REDLINE_BENCH_ALLOC it
## counts memory allocations of the main thread instead (scripts/meter_alloc.c).

const FAR := 5000
static var sums := {} # label -> amount in this frame
static var allocations := false
static var _stat: FileAccess
static var _count: FileAccess


static func open() -> void:
	_stat = FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	var path := OS.get_environment("REDLINE_BENCH_ALLOC")
	allocations = path != ""
	if allocations: _count = FileAccess.open(path, FileAccess.READ)


## Nanoseconds the thread has waited for a processor so far, or 0 where Linux does not say.
static func _waited() -> int:
	if _stat == null: return 0
	_stat.seek(FAR) # or the C library answers from its buffer
	_stat.seek(0)
	return _stat.get_line().get_slice(" ", 1).to_int()


static func _allocated() -> int:
	_count.seek(FAR)
	_count.seek(0)
	return _count.get_64()


static func begin() -> int:
	return _allocated() if allocations else Time.get_ticks_usec()


static func end(label: String, began: int) -> void:
	sums[label] = sums.get(label, 0) + begin() - began


## The same without the time spent waiting for a processor. Costs a few microseconds.
static func begin_exact() -> int:
	return _allocated() if allocations else Time.get_ticks_usec() - _waited() / 1000


static func end_exact(label: String, began: int) -> void:
	sums[label] = sums.get(label, 0) + begin_exact() - began


static func drive(module: Node, dt: float) -> void:
	var began := begin()
	module.drive_step(dt)
	end("step " + module.name, began)


static func frame(module: Node, dt: float) -> void:
	var exact: bool = module.name == &"streamer"
	var began := begin_exact() if exact else begin()
	module.frame(dt)
	if exact: end_exact("frame streamer", began)
	else: end("frame " + module.name, began)


static func hud(module: Node, state: Dictionary) -> void:
	var began := begin()
	module.hud(state)
	end("hud " + module.name, began)
