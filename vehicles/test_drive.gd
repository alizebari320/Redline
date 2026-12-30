extends RefCounted
## Ninety seconds in a dealer's car: free drive without police, where everything
## the drive would earn, wear out or record is put back afterwards.

const LIMIT := 90.0
const START := Vector2(3.5, 400)

var car := -1
var clock := 0.0

var _game
var _before := {}


func begin(game, id: int) -> void:
	_game = game
	car = id
	clock = 0.0
	_before = _picture(game.profile)
	game.start_mode("free")
	# Free drive would remember this place as the player's own.
	game.free_restore = false
	game.nav.navigate(Vector2.INF)
	game._prepare_car(id)
	game.player.teleport(START, 0.0)
	game.traffic.set_enforcement(false)
	game.traffic.reset()
	for module in game.modules.values():
		if module != game.module("showroom"): module.reset_drive()
	game.camera.snap()
	game.toast("Test drive   /   %d seconds" % int(LIMIT), 3.0)


## Returns false when the time is up.
func step(dt: float) -> bool:
	clock += dt
	# Cheap every step; the rest waits for a save or the end. The distance stays
	# clear of the next 500 m reward.
	var p = _game.profile
	p.credits = _before.credits
	p.max_speed = _before.max_speed
	p.distance = floorf(_before.distance / 500.0) * 500.0 + 1.0
	return clock < LIMIT


func finish() -> void:
	put_back()
	car = -1
	_before = {}


## Restores in place: other systems keep references to these dictionaries.
func put_back() -> void:
	if _before.is_empty(): return
	var p = _game.profile
	for key in ["credits", "max_speed", "xp", "reputation", "distance", "wins", "waypoint", "saved_pos", "saved_yaw"]: p.set(key, _before[key])
	for i in p.cars.size():
		for key in ["fuel", "km"]: p.cars[i][key] = _before.cars[i][key]
		p.cars[i].wear = _before.cars[i].wear.duplicate(true)
	for section in p.records:
		if p.records[section] is Dictionary: _revert(p.records[section], _before.records.get(section, {}))


static func _picture(p) -> Dictionary:
	var out := {"cars": p.cars.duplicate(true), "records": p.records.duplicate(true)}
	for key in ["credits", "max_speed", "xp", "reputation", "distance", "wins", "waypoint", "saved_pos", "saved_yaw"]: out[key] = p.get(key)
	return out


static func _revert(now: Dictionary, was: Dictionary) -> void:
	for key in now.keys():
		if not was.has(key): now.erase(key)
	for key in was:
		if was[key] is Dictionary and now.get(key) is Dictionary: _revert(now[key], was[key])
		elif was[key] is Dictionary or was[key] is Array: now[key] = was[key].duplicate(true)
		else: now[key] = was[key]
