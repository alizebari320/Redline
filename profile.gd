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
## Upgradeable parts, each with three stages, and the price of every stage.
const PARTS = {"engine": [1200, 2400, 4200], "tires": [1200, 2400, 4200], "nitro": [1200, 2400, 4200],
	"brakes": [900, 1800, 3200], "suspension": [900, 1800, 3200], "weight": [1500, 3200, 6000], "turbo": [2200, 4400, 7800]}

static var NAMES: Array:
	get: return Catalog.DATA.map(func(d): return d.title)
static var STYLES: Array:
	get: return Catalog.DATA.map(func(d): return d.style)
static var PRICES: Array:
	get: return Catalog.DATA.map(func(d): return d.price)

var file = FILE
var slot = 0
var credits = 9000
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

func _init():
	for i in Catalog.size(): cars.append(_new_car(i))

static func _new_car(i: int) -> Dictionary:
	var car = {"owned": i == 0 or Catalog.preview(i), "paint": Catalog.DATA[i].get("paint", i % SWATCHES.size()) if i > 4 else [0, 1, 5, 3, 2][i],
		"wheel": 0, "wing": false, "custom": {}, "tuning": {}, "fuel": 1.0, "wear": {}, "km": 0.0}
	for part in PARTS: car[part] = 0
	return car

## Garage spaces, achievements and collection bonuses count the same cars.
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

static func money(n: int) -> String:
	var text = str(n)
	var pos = text.length() - 3
	while pos > 0:
		text = text.insert(pos, ",")
		pos -= 3
	return text + " CR"

func paint(id: int) -> Color:
	var rgb = cars[id].custom.get("paint", "")
	return Color(rgb) if rgb is String and rgb.is_valid_html_color() else Color(SWATCHES[cars[id].paint])

func buy_or_select(id: int) -> bool:
	if id < 0 or id >= NAMES.size(): return false
	if not cars[id].owned:
		if credits < PRICES[id]: return false
		credits -= PRICES[id]
		cars[id].owned = true
	active = id
	save()
	return true

func price(id: int, part: String) -> int:
	var stage: int = cars[id][part]
	return 0 if stage >= 3 else PARTS[part][stage]

func tune(id: int, part: String) -> bool:
	if id < 0 or id >= cars.size() or not cars[id].owned or part not in PARTS: return false
	var cost = price(id, part)
	if cost <= 0 or credits < cost: return false
	credits -= cost
	cars[id][part] += 1
	save()
	return true

func award(mode: String, success: bool, payout: int, seconds: float, contract: bool) -> int:
	var bonus = 0
	if success:
		wins += 1
		if seconds > 0 and seconds < best.get(mode, INF): best[mode] = seconds
		if contract and career < TOURS.size() and mode == TOURS[career]:
			career += 1
			bonus = 12500 if career == TOURS.size() else 3500
	credits += maxi(0, payout) + bonus
	save()
	return bonus

func _number(v: Variant, low: float, high: float, fallback: float = 0.0) -> float:
	if (v is int or v is float) and is_finite(v): return clampf(v, low, high)
	return fallback

func _point(v: Variant) -> Vector2:
	if v is Array and v.size() == 2:
		var pt = Vector2(_number(v[0], -20000, 20000, INF), _number(v[1], -20000, 20000, INF))
		if pt.is_finite(): return pt
	return Vector2.INF

## Returns the file upgraded to the current format, or {} if it is unusable.
func _read(path: String) -> Dictionary:
	var f = FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 4194304: return {}
	var parser = JSON.new()
	if parser.parse(f.get_as_text()) != OK or not parser.data is Dictionary: return {}
	return Migrations.upgrade(parser.data)

func select_slot(index: int) -> void:
	slot = clampi(index, 0, SLOTS - 1)
	file = FILE if slot == 0 else "user://driver-%d.json" % (slot + 1)

static func last_slot() -> int:
	return clampi(FileAccess.get_file_as_string(SLOT_FILE).to_int(), 0, SLOTS - 1) if FileAccess.file_exists(SLOT_FILE) else 0

func remember_slot() -> void:
	var f = FileAccess.open(SLOT_FILE, FileAccess.WRITE)
	if f: f.store_string(str(slot))

func restore() -> void:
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
	credits = int(_number(d.credits, 0, 999999999))
	for i in cars.size():
		var item = d.cars.get(Catalog.DATA[i].id)
		if item is Dictionary: _restore_car(cars[i], item, i)
	active = maxi(0, Catalog.index_of(str(d.get("active", ""))))
	if not cars[active].owned: active = 0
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

func _restore_car(car: Dictionary, item: Dictionary, i: int) -> void:
	car.owned = item.get("owned") == true or i == 0 or Catalog.preview(i)
	car.paint = int(_number(item.get("paint"), 0, SWATCHES.size()-1, car.paint))
	car.wheel = int(_number(item.get("wheel"), 0, 63))
	car.wing = item.get("wing") == true
	car.fuel = _number(item.get("fuel"), 0, 1, 1.0)
	car.km = _number(item.get("km"), 0, 1e9)
	for part in PARTS: car[part] = int(_number(item.get(part), 0, 3))
	for group in ["custom", "tuning", "wear"]:
		if item.get(group) is Dictionary: car[group] = item[group]

func save() -> bool:
	if read_only: return false
	var garage = {}
	for i in cars.size(): garage[Catalog.DATA[i].id] = cars[i]
	var data = {"version":Migrations.CURRENT, "credits":credits, "active":Catalog.DATA[active].id, "cars":garage, "settings":settings,
		"distance":distance, "wins":wins, "career":career, "max_speed":max_speed, "best":best, "xp":xp, "reputation":reputation,
		"pos":[saved_pos.x,saved_pos.y] if saved_pos.is_finite() else [], "yaw":saved_yaw,
		"waypoint":[waypoint.x,waypoint.y] if waypoint.is_finite() else [], "records":records}
	var out = FileAccess.open(file + ".new", FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify(data))
		out.flush()
		out.close()
	if not out or _read(file + ".new").is_empty(): return _failed()
	var dir = DirAccess.open("user://")
	if _migrated_from > 0:
		# Keep the original file of the older version for good, whichever generation it came from.
		var keep = "%s.v%d" % [file, _migrated_from]
		if not FileAccess.file_exists(keep) and dir.copy(file + (".bak" if recovering else ""), keep) != OK: return _failed()
		_migrated_from = 0
	if not recovering:
		var previous = file if FileAccess.file_exists(file) else file + ".new"
		if dir.copy(previous, file + ".backup-new") != OK: return _failed()
		if dir.rename(file + ".backup-new", file + ".bak") != OK: return _failed()
	if dir.rename(file + ".new", file) != OK: return _failed()
	recovering = false
	warning = ""
	return true

func _failed() -> bool:
	warning = "Could not save. Check available disk space."
	return false
