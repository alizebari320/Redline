extends "res://core/module.gd"
## Presents the pursuit: radio lines, sirens, HUD values and the driver's police
## record. The pursuit itself runs in police/force.gd, inside traffic.gd.

const Radio = preload("res://police/radio.gd")
const Job = preload("res://police/unit.gd").Job
const COMPASS := ["north", "east", "south", "west"]
const RECORD := {"pursuits": 0, "escapes": 0, "arrests": 0, "tickets": 0, "fines": 0, "bounty": 0, "top_heat": 0,
	"longest": 0.0, "seconds": 0.0, "wrecked": 0, "roadblocks": 0, "spikes": 0, "best_escape": 0}

var force
var radio := Radio.new()
var record: Dictionary = {}
var _open := false # a pursuit is being recorded
var _driving := false
var _glow: Array[OmniLight3D] = [] # strobes of the nearest units on the street
var _time := 0.0


func setup(owner) -> void:
	super.setup(owner)
	force = game.traffic.police
	add_child(radio)
	radio.setup()
	for i in 2:
		var light := OmniLight3D.new()
		light.omni_range = 15.0
		light.omni_attenuation = 1.3
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_glow.append(light)
	force.reported.connect(_on_report)
	_load()


func _load() -> void:
	record = game.profile.record("police")
	for key: String in RECORD:
		# Saved numbers return from JSON as floats; anything else is not ours.
		if not (record.get(key) is float or record.get(key) is int):
			record[key] = RECORD[key]


func reset_drive() -> void:
	radio.stop()
	radio._quiet = 0.0
	_load()


func state_changed(state: String) -> void:
	_driving = state == "drive"
	if not _driving:
		radio.stop()
		for light in _glow:
			light.visible = false


func settings_changed(settings: Dictionary) -> void:
	force.strictness = settings.get("police", 2)
	# Switching the police off ends a chase in free drive, never the pursuit event.
	if force.strictness == 0 and game.mode == "free" and force.heat > 0:
		force.reset()


func drive_step(dt: float) -> void:
	force.wet = game.climate.wet
	force.murk = [0.0, 0.4, 1.0][clampi(game.climate.weather_mode, 0, 2)]
	radio.tick(dt)
	if force.heat > 0:
		record.seconds += dt
		record.longest = maxf(record.longest, force.pursuit_time)
		record.top_heat = maxi(int(record.top_heat), force.heat)


func frame(dt: float) -> void:
	if not _driving:
		return
	_time += dt
	_light_up()
	var air = force.helicopter if force.helicopter.active else null
	if force.heat == 0 and air == null:
		radio.stop()
		return
	# A search is silent: the player has to look out for the lights.
	radio.mix(force.units if force.state == "chase" else [], air, game.roads.altitude(game.player.pos), game.player.pos)


## Two lamps are enough: the nearest strobes wash over the road and the walls at night.
func _light_up() -> void:
	var night: float = game.climate.night
	var used := 0
	if force.heat > 0 and night > 0.1:
		var here: Vector2 = game.player.pos
		var first = null
		var second = null
		for unit in force.units:
			if not unit.lights or unit.job == Job.WRECK or unit.pos.distance_squared_to(here) > 90.0 * 90.0:
				continue
			if first == null or unit.pos.distance_squared_to(here) < first.pos.distance_squared_to(here):
				second = first
				first = unit
			elif second == null or unit.pos.distance_squared_to(here) < second.pos.distance_squared_to(here):
				second = unit
		for unit in [first, second]:
			if unit == null:
				continue
			var light := _glow[used]
			used += 1
			var beat := fposmod(_time * 2.3 + unit.number * 0.31, 1.0)
			light.position = unit.model.position + Vector3.UP * 2.1
			light.light_color = Color("2f6bff") if beat < 0.5 else Color("ff3326")
			light.light_energy = night * 5.0 * absf(sin(beat * TAU))
	for i in _glow.size():
		_glow[i].visible = i < used


func _on_report(kind: String, detail: Dictionary) -> void:
	match kind:
		"start":
			record.pursuits += 1
			record.top_heat = maxi(int(record.top_heat), detail.heat)
			_say("start" if not str(detail.offence).is_empty() else ("ask" if detail.heat == 1 else "heat%d" % detail.heat), detail.offence, true)
		"heat": _say("heat%d" % detail.heat, "", true)
		"ticket":
			record.tickets += 1
			record.fines += _charge(detail.fine)
			game.toast("Ticket paid   /   -%s   /   Drive safely" % game.Profile.money(detail.fine), 3.0)
		"busted":
			record.arrests += 1
			if game.mode == "free":
				record.fines += mini(detail.fine, game.profile.credits)
				game.player.sim.repair() # towing and tyres are part of the bill
		"escaped":
			record.escapes += 1
			record.best_escape = maxi(int(record.best_escape), detail.heat)
			if game.mode == "free":
				record.bounty += detail.bounty
		"wrecked":
			record.wrecked += 1
			_say(kind)
		"block": _say("spikes" if detail.spikes else "block")
		"block_passed":
			record.roadblocks += 1
			_say(kind)
		"spiked":
			record.spikes += 1
			if not detail.harmless:
				_say(kind, "", true)
		_: _say(kind)


func _charge(amount: int) -> int:
	var paid: int = mini(amount, game.profile.credits)
	game.profile.credits -= paid
	return paid


func _say(kind: String, offence: String = "", urgent: bool = false) -> void:
	# Never talk over a message the player still has to read.
	if game.message_time > 0.4 and not urgent:
		return
	var v: Vector2 = game.player.velocity
	var way: String = COMPASS[posmod(roundi(atan2(v.x, -v.y) / (PI * 0.5)), 4)]
	var text := radio.line(kind, {"place": game.roads.district(game.player.pos), "way": way, "offence": offence}, urgent)
	if not text.is_empty():
		game.toast(text, 2.8)


func hud(state: Dictionary) -> void:
	state.police_state = force.state
	state.search_center = force.search_center
	state.search_radius = force.search_radius
	state.cop_types = force.kinds
	state.helicopter = force.helicopter.pos if force.helicopter.active else Vector2.INF
	state.player_seen = force.player_seen
	state.hidden = force.hidden
	state.police_notice = clampf(force.offences.notice, 0.0, 1.0)
	state.hideouts = force.hideouts.places if force.heat > 0 else PackedVector2Array()
	var closures := PackedVector2Array()
	for block in force.blocks:
		if block.active:
			closures.append(block.center)
	state.roadblocks = closures
	if game.activity == null and force.heat > 0:
		state.info = _advice()


func _advice() -> String:
	if force._asked:
		return "Stop for a ticket, or run"
	if force.capture_progress > 0.0:
		return "Accelerate to break free!"
	if force.hidden:
		return "Hidden. Keep still"
	if force.state == "search":
		var level: Dictionary = force.Units.HEAT[force.heat]
		return "Out of sight   /   %d s" % ceili((1.0 - force.escape_progress) * level.search)
	return "Break the line of sight"
