extends RefCounted

# Game state lives outside the executable, including in portable builds.
const FILE = "user://driver.json"
const NAMES = ["Kairo S1", "Tempest RS", "Vanta GT", "Mistral X", "Solstice R"]
const STYLES = ["SPORT COUPE", "RALLY HATCH", "MUSCLE", "STREET TUNER", "HYPERCAR"]
const PRICES = [0, 8500, 15500, 24500, 37500]
const SWATCHES = ["f53527", "2366f5", "eba526", "22cfbd", "f1f2ef", "202938", "bd4aff", "ff487a", "67e548", "92abc9"]
const PAINT_NAMES = ["Signal red", "Cobalt", "Saffron", "Lagoon", "Porcelain", "Carbon", "Iris", "Peony", "Lime", "Titanium"]
const BASE_COLOR = [0, 1, 5, 3, 2]
const TOURS = ["drag", "race", "drift", "time", "pursuit"]
const SETTINGS = {
	"time": 0, "weather": 0, "graphics": 1, "traffic": 2, "sound": 7,
	"camera": 0, "fps": 0, "shake": 1, "steering": 2, "fullscreen": 0,
}
const LIMITS = {"time": 4, "weather": 2, "graphics": 3, "traffic": 3, "sound": 10,
	"camera": 3, "fps": 1, "shake": 1, "steering": 4, "fullscreen": 1}
var credits = 9000
var active = 0
var cars: Array = []
var settings = SETTINGS.duplicate()
var distance = 0.0
var max_speed = 0.0
var wins = 0
var best = {}
var career = 0
var waypoint = Vector2.INF
var saved_pos = Vector2.INF
var saved_yaw = 0.0
var warning = ""
var read_only = false
var recovering = false

func _init():
	for i in range(NAMES.size()):
		cars.append({"owned": i == 0, "paint": BASE_COLOR[i], "wheel": 0, "wing": false,
			"engine": 0, "tires": 0, "nitro": 0})

static func money(n: int) -> String:
	var text = str(n)
	var pos = text.length() - 3
	while pos > 0:
		text = text.insert(pos, ",")
		pos -= 3
	return text + " CR"

func paint(id: int) -> Color:
	return Color(SWATCHES[cars[id].paint])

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
	var level: int = cars[id][part]
	return 0 if level >= 3 else [1200, 2400, 4200][level]

func tune(id: int, part: String) -> bool:
	if id < 0 or id >= cars.size() or not cars[id].owned or part not in ["engine", "nitro", "tires"]: return false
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
		var pt = Vector2(_number(v[0], -510, 510, INF), _number(v[1], -1400, 510, INF))
		if pt.is_finite(): return pt
	return Vector2.INF

func _read(path: String) -> Dictionary:
	var f = FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 262144: return {}
	var parser = JSON.new()
	if parser.parse(f.get_as_text()) != OK: return {}
	var data = parser.data
	if not data is Dictionary or data.get("version") != 1 or not data.get("cars") is Array: return {}
	if data.cars.size() != NAMES.size() or not data.get("settings") is Dictionary: return {}
	for car in data.cars:
		if not car is Dictionary or not car.get("owned") is bool: return {}
	if not data.cars[0].owned or not (data.get("credits") is int or data.get("credits") is float): return {}
	return data

func restore() -> void:
	if not FileAccess.file_exists(FILE) and not FileAccess.file_exists(FILE + ".bak"): return
	var d = _read(FILE)
	if d.is_empty():
		d = _read(FILE + ".bak")
		if d.is_empty():
			read_only = true
			warning = "Damaged profile preserved. Progress is in memory only."
			return
		recovering = true
		warning = "Recovered the previous driver profile."
	credits = int(_number(d.credits, 0, 999999999))
	for i in range(cars.size()):
		var item = d.cars[i]
		cars[i].owned = item.owned
		cars[i].paint = int(_number(item.get("paint"), 0, SWATCHES.size()-1, BASE_COLOR[i]))
		cars[i].wheel = int(_number(item.get("wheel"), 0, 3))
		cars[i].wing = item.get("wing") == true
		for part in ["engine", "tires", "nitro"]: cars[i][part] = int(_number(item.get(part), 0, 3))
	active = int(_number(d.get("active"), 0, cars.size()-1))
	if not cars[active].owned: active = 0
	for k in SETTINGS: settings[k] = int(_number(d.settings.get(k), 0, LIMITS[k], SETTINGS[k]))
	distance = _number(d.get("distance"), 0, 1e12)
	max_speed = _number(d.get("max_speed"), 0, 650)
	wins = int(_number(d.get("wins"), 0, 1000000))
	career = int(_number(d.get("career"), 0, TOURS.size()))
	if d.get("best") is Dictionary:
		for mode in TOURS:
			var elapsed = _number(d.best.get(mode), 0, 99999)
			if elapsed > 0: best[mode] = elapsed
	saved_pos = _point(d.get("pos"))
	saved_yaw = _number(d.get("yaw"), -1e7, 1e7)
	waypoint = _point(d.get("waypoint"))

func save() -> bool:
	if read_only: return false
	var data = {"version":1, "credits":credits, "active":active, "cars":cars, "settings":settings,
		"distance":distance, "wins":wins, "career":career, "max_speed":max_speed, "best":best,
		"pos":[saved_pos.x,saved_pos.y] if saved_pos.is_finite() else [], "yaw":saved_yaw,
		"waypoint":[waypoint.x,waypoint.y] if waypoint.is_finite() else []}
	var file = FileAccess.open(FILE + ".new", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))
		file.flush()
		file.close()
	if not file or _read(FILE + ".new").is_empty(): return _failed()
	var dir = DirAccess.open("user://")
	if not recovering:
		var previous = FILE if FileAccess.file_exists(FILE) else FILE + ".new"
		if dir.copy(previous, FILE + ".backup-new") != OK: return _failed()
		if dir.rename(FILE + ".backup-new", FILE + ".bak") != OK: return _failed()
	if dir.rename(FILE + ".new", FILE) != OK: return _failed()
	recovering = false
	warning = ""
	return true

func _failed() -> bool:
	warning = "Could not save. Check available disk space."
	return false
