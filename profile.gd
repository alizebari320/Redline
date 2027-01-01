extends RefCounted
## The driver's progress. Lives outside the executable, including in portable
## builds. See persistence/migrations.gd for the file format and its history.

const Catalog = preload("res://vehicles/catalog.gd")
const Settings = preload("res://core/settings.gd")
const Migrations = preload("res://persistence/migrations.gd")
const FILE = "user://driver.json"
const SLOT_FILE = "user://slot"
const SLOTS = 4
const SWATCHES = ["f53527", "2366f5", "eba526", "22cfbd", "f1f2ef", "202938", "bd4aff", "ff487a", "67e548", "92abc9"]
const PAINT_NAMES = ["Signal red", "Cobalt", "Saffron", "Lagoon", "Porcelain", "Carbon", "Iris", "Peony", "Lime", "Titanium"]
const TOURS = ["drag", "race", "drift", "time", "pursuit"]
## Highest stage available for each garage upgrade.
const PARTS = {"engine": 3, "tires": 3, "nitro": 3, "brakes": 3, "suspension": 3, "weight": 3, "turbo": 3}

static var NAMES: Array:
	get: return Catalog.DATA.map(func(d): return d.title)
static var STYLES: Array:
	get: return Catalog.DATA.map(func(d): return d.style)

var file = FILE
var slot = 0
var credits = 0 # Preserve the legacy value for older versions of the game only.
var active = 0
## One entry per catalog vehicle, in catalog order.
var cars: Array = []
var settings = Settings.defaults()
var distance = 0.0
var max_speed = 0.0
var wins = 0
var best = {}
var career = 0
var waypoint = Vector2.INF
var saved_pos = Vector2.INF
var saved_yaw = 0.0
var xp = 0
var reputation = 0
## Named counters and dictionaries owned by other systems: career, achievements,
## discoveries, bindings, statistics. JSON-safe values only.
var records = {}
var warning = ""
var read_only = false
var recovering = false
## The file still holds an older format; keep a copy before replacing it.
var _migrated_from = 0
var _writing = -1 # task of save_soon()
var _outcome = {"ok": true}

func _init():
	for i in Catalog.size(): cars.append(_new_car(i))

static func _new_car(i: int) -> Dictionary:
	var car = {"owned": true, "paint": Catalog.DATA[i].get("paint", i % SWATCHES.size()) if i > 4 else [0, 1, 5, 3, 2][i],
		"wheel": 0, "wing": false, "custom": {}, "tuning": {}, "fuel": 1.0, "wear": {}, "km": 0.0}
	for part in PARTS: car[part] = 0
	return car

## Preview models are drivable, but do not count towards collection milestones.
func collection() -> Array[int]:
	var out: Array[int] = []
	for i in Catalog.collection_size():
		if cars[i].owned: out.append(i)
	return out

func record(section: String) -> Dictionary:
	if not records.get(section) is Dictionary: records[section] = {}
	return records[section]

func level() -> int:
	# Level n to n+1 takes n * 500 XP.
	return 1 + floori((sqrt(1.0 + 8.0 * xp / 500.0) - 1.0) * 0.5) if xp > 0 else 1

func paint(id: int) -> Color:
	var rgb = cars[id].custom.get("paint", "")
	return Color(rgb) if rgb is String and rgb.is_valid_html_color() else Color(SWATCHES[cars[id].paint])

func select_car(id: int) -> bool:
	if id < 0 or id >= cars.size(): return false
	active = id
	save()
	return true

func tune(id: int, part: String) -> bool:
	if id < 0 or id >= cars.size() or part not in PARTS or cars[id][part] >= PARTS[part]: return false
	cars[id][part] += 1
	save()
	return true

## True only when this win advanced the original five-event tour.
func award(mode: String, success: bool, seconds: float, contract: bool) -> bool:
	var previous = career
	if success:
		wins += 1
		if seconds > 0 and seconds < best.get(mode, INF): best[mode] = seconds
		if contract and career < TOURS.size() and mode == TOURS[career]:
			career += 1
	save()
	return career > previous

func _number(v: Variant, low: float, high: float, fallback: float = 0.0) -> float:
	if (v is int or v is float) and is_finite(v): return clampf(v, low, high)
	return fallback

func _point(v: Variant) -> Vector2:
	if v is Array and v.size() == 2:
		var pt = Vector2(_number(v[0], -20000, 20000, INF), _number(v[1], -20000, 20000, INF))
		if pt.is_finite(): return pt
	return Vector2.INF

## Returns the file upgraded to the current format, or {} if it is unusable.
static func _read(path: String) -> Dictionary:
	var f = FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 4194304: return {}
	var parser = JSON.new()
	if parser.parse(f.get_as_text()) != OK or not parser.data is Dictionary: return {}
	return Migrations.upgrade(parser.data)

func select_slot(index: int) -> void:
	_settle()
	slot = clampi(index, 0, SLOTS - 1)
	file = FILE if slot == 0 else "user://driver-%d.json" % (slot + 1)

static func last_slot() -> int:
	return clampi(FileAccess.get_file_as_string(SLOT_FILE).to_int(), 0, SLOTS - 1) if FileAccess.file_exists(SLOT_FILE) else 0

func remember_slot() -> void:
	var f = FileAccess.open(SLOT_FILE, FileAccess.WRITE)
	if f: f.store_string(str(slot))

func restore() -> void:
	_settle()
	if not FileAccess.file_exists(file) and not FileAccess.file_exists(file + ".bak"): return
	var d = _read(file)
	if d.get("version", 0) > Migrations.CURRENT:
		read_only = true
		warning = "This profile is from a newer version. Progress is in memory only."
		return
	if d.is_empty():
		d = _read(file + ".bak")
		if d.is_empty() or d.version > Migrations.CURRENT:
			read_only = true
			warning = "Damaged profile preserved. Progress is in memory only."
			return
		recovering = true
		warning = "Recovered the previous driver profile."
	_migrated_from = d.get("migrated_from", 0)
	credits = int(_number(d.get("credits"), 0, 999999999))
	for i in cars.size():
		var item = d.cars.get(Catalog.DATA[i].id)
		if item is Dictionary: _restore_car(cars[i], item)
	active = maxi(0, Catalog.index_of(str(d.get("active", ""))))
	for k in settings: settings[k] = int(_number(d.settings.get(k), 0, Settings.limit(k), Settings.TABLE[k][2]))
	distance = _number(d.get("distance"), 0, 1e12)
	max_speed = _number(d.get("max_speed"), 0, 650)
	wins = int(_number(d.get("wins"), 0, 1000000))
	career = int(_number(d.get("career"), 0, TOURS.size()))
	xp = int(_number(d.get("xp"), 0, 1e9))
	reputation = int(_number(d.get("reputation"), 0, 1e9))
	if d.get("best") is Dictionary:
		for mode in d.best:
			var elapsed = _number(d.best[mode], 0, 99999)
			if elapsed > 0: best[mode] = elapsed
	if d.get("records") is Dictionary: records = d.records
	saved_pos = _point(d.get("pos"))
	saved_yaw = _number(d.get("yaw"), -1e7, 1e7)
	waypoint = _point(d.get("waypoint"))

func _restore_car(car: Dictionary, item: Dictionary) -> void:
	car.owned = true
	car.paint = int(_number(item.get("paint"), 0, SWATCHES.size()-1, car.paint))
	car.wheel = int(_number(item.get("wheel"), 0, 63))
	car.wing = item.get("wing") == true
	car.fuel = _number(item.get("fuel"), 0, 1, 1.0)
	car.km = _number(item.get("km"), 0, 1e9)
	for part in PARTS: car[part] = int(_number(item.get(part), 0, PARTS[part]))
	for group in ["custom", "tuning", "wear"]:
		if item.get(group) is Dictionary: car[group] = item[group]

func _data() -> Dictionary:
	var garage = {}
	for i in cars.size(): garage[Catalog.DATA[i].id] = cars[i]
	return {"version":Migrations.CURRENT, "credits":credits, "active":Catalog.DATA[active].id, "cars":garage, "settings":settings,
		"distance":distance, "wins":wins, "career":career, "max_speed":max_speed, "best":best, "xp":xp, "reputation":reputation,
		"pos":[saved_pos.x,saved_pos.y] if saved_pos.is_finite() else [], "yaw":saved_yaw,
		"waypoint":[waypoint.x,waypoint.y] if waypoint.is_finite() else [], "records":records}

## Save on another thread, for use while driving: writing, checking and copying the file
## takes a phone longer than a picture lasts. The result of it is known at the next save.
func save_soon() -> bool:
	if read_only: return false
	# The first save of an older or repaired profile keeps copies; that is done properly.
	if recovering or _migrated_from > 0 or not FileAccess.file_exists(file): return save()
	if _writing >= 0 and not WorkerThreadPool.is_task_completed(_writing): return true # the next one is soon
	var fine = _settle()
	_outcome = {"ok": true}
	_writing = WorkerThreadPool.add_task(_replace.bind(_data().duplicate(true), file, _outcome), true, "save") # before the songs and squares that are also made on those threads
	return fine or _failed()

## Wait for a save on the other thread. False when it went wrong.
func _settle() -> bool:
	if _writing < 0: return true
	WorkerThreadPool.wait_for_task_completion(_writing)
	_writing = -1
	return _outcome.ok

static func _replace(data: Dictionary, path: String, outcome: Dictionary) -> void:
	outcome.ok = _store(data, path) and _swap(path)

## Write beside the old file and read it back.
static func _store(data: Dictionary, path: String) -> bool:
	var out = FileAccess.open(path + ".new", FileAccess.WRITE)
	if not out: return false
	out.store_string(JSON.stringify(data))
	out.flush()
	out.close()
	return not _read(path + ".new").is_empty()

## The old file becomes the backup, the new one takes its place.
static func _swap(path: String, backup := true) -> bool:
	var dir = DirAccess.open("user://")
	if backup:
		var previous = path if FileAccess.file_exists(path) else path + ".new"
		if dir.copy(previous, path + ".backup-new") != OK: return false
		if dir.rename(path + ".backup-new", path + ".bak") != OK: return false
	return dir.rename(path + ".new", path) == OK

func save() -> bool:
	if read_only: return false
	_settle()
	if not _store(_data(), file): return _failed()
	var dir = DirAccess.open("user://")
	if _migrated_from > 0:
		# Keep the original file of the older version for good, whichever generation it came from.
		var keep = "%s.v%d" % [file, _migrated_from]
		if not FileAccess.file_exists(keep) and dir.copy(file + (".bak" if recovering else ""), keep) != OK: return _failed()
		_migrated_from = 0
	if not _swap(file, not recovering): return _failed()
	recovering = false
	warning = ""
	return true

func _failed() -> bool:
	warning = "Could not save. Check available disk space."
	return false
