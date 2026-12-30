extends SceneTree
## Long unattended play in accelerated game time. Start it with stress.py.
## One round visits everything; memory and object counts are compared at the end of each
## round, in the same place, so a steady rise is a leak and not the scenery of the moment.

const Registry = preload("res://missions/registry.gd")
const Settings = preload("res://core/settings.gd")
const DT := 1.0 / 60.0

var game
var random := RandomNumberGenerator.new()
var limit := 0.0 # seconds of game time
var clock := 0.0
var problems: Array[String] = []
var rounds: Array[Dictionary] = []
var hits := 0
var began := 0
var counts := {}
var held := {}
var _damage := 0.0
var _bad := false


func _initialize() -> void:
	if not OS.has_environment("REDLINE_STRESS"):
		printerr("Run scripts/stress.py to isolate user data.")
		quit(1)
		return
	_run.call_deferred()


func hold(action: String, strength: float) -> void:
	if held.get(action, 0.0) == strength:
		return
	held[action] = strength
	if strength > 0.0: Input.action_press(action, strength)
	else: Input.action_release(action)


func release() -> void:
	for action: String in held.keys(): hold(action, 0.0)


func tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)


func problem(text: String) -> void:
	if problems.size() < 40 and text not in problems:
		problems.append(text)
		print("STRESS PROBLEM at %.1f min in %s/%s: %s" % [clock / 60.0, game.mode, game.game_state, text])


func seconds(amount: float, driving: bool = false) -> void:
	for i in roundi(amount / DT):
		if driving: _drive(i)
		await physics_frame
		clock += DT
		_inspect()
	if driving: release()


## Rough driving: mostly flat out along the objective, with swerves, slides and reversing out of walls.
func _drive(i: int) -> void:
	if i % 6 == 0:
		var player = game.player
		var steer := random.randf_range(-0.2, 0.2)
		var route: PackedVector2Array = game.activity.route if game.activity else game.nav.route
		for p in route:
			if p.distance_to(player.pos) > 12.0:
				steer = clampf((p - player.pos).angle_to(player.sim.forward()) * -2.0, -1.0, 1.0)
				break
		if random.randf() < 0.06: steer = random.randf_range(-1.0, 1.0)
		var stuck: bool = player.speed < 4.0 and i % 240 > 180
		hold("throttle", 0.0 if stuck else 1.0)
		hold("brake", 1.0 if stuck else (0.7 if player.speed > 120.0 and absf(steer) > 0.5 else 0.0))
		hold("steer_right", maxf(0.0, steer))
		hold("steer_left", maxf(0.0, -steer))
		hold("nitro", 1.0 if random.randf() < 0.3 else 0.0)
		hold("handbrake", 1.0 if random.randf() < 0.05 else 0.0)
	if i % 700 == 699: tap(KEY_R)


func _inspect() -> void:
	var sim = game.player.sim
	if not (sim.pos.is_finite() and sim.velocity.is_finite() and is_finite(sim.yaw) and is_finite(sim.rpm)):
		if not _bad: problem("the car state is not finite")
		_bad = true
		return
	if sim.damage > _damage: hits += 1
	_damage = sim.damage
	if game.game_state == "drive" and game.roads.confine(sim.pos).distance_to(sim.pos) > 3.0: problem("the car left the road network")
	if sim.velocity.length() > 160.0: problem("impossible speed")


func count(what: String) -> void:
	counts[what] = counts.get(what, 0) + 1


func choose(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])


# --- One round ------------------------------------------------------------------------

func modes() -> void:
	var ids := Registry.TABLE.keys().filter(func(id): return not Registry.TABLE[id].get("hidden", false))
	for i in range(ids.size() - 1, 0, -1): # the global shuffle would not repeat
		var j := random.randi_range(0, i)
		var kept = ids[i]
		ids[i] = ids[j]
		ids[j] = kept
	for id: String in ids:
		if clock >= limit: return
		game.command(id)
		await seconds(3.2)
		await seconds(9.0, true)
		if game.game_state == "drive":
			game.pause_drive()
			await seconds(0.1)
			if random.randf() < 0.5:
				game.command("restart")
				count("restarts")
				await seconds(4.0)
				await seconds(4.0, true)
			else:
				game.command("resume")
				await seconds(2.0, true)
		count("modes")


func cruise() -> void:
	choose("traffic", Settings.limit("traffic"))
	game.command("free")
	await seconds(1.0)
	for weather in Settings.limit("weather") + 1:
		if clock >= limit: return
		choose("weather", weather)
		choose("time", random.randi_range(0, Settings.limit("time")))
		count("skies")
		for i in 4:
			tap(KEY_C)
			count("cameras")
			await seconds(3.0, true)


func heat() -> void:
	game.command("free")
	await seconds(0.5)
	game.traffic.start_pursuit(5)
	count("pursuits")
	await seconds(25.0, true)
	game.command("pursuit")
	await seconds(15.0, true)


func workshop() -> void:
	game.back_to_menu()
	game.command("garage")
	for i in 6:
		game.command("car", 1)
		await seconds(0.2)
	for key in ["wheel", "paint", "wing"]:
		game.garage_action(key, 1)
		await seconds(0.1)
	game.command("back")
	for page: String in load("res://ui/pages.gd").TABLE:
		if page == "result": continue # only exists after a race
		game.command("page:" + page)
		await seconds(0.1)
		game.back_to_menu()
	count("garages")
	# Save, load, and compare.
	game._save()
	var again = load("res://profile.gd").new()
	again.restore()
	if again.credits != game.profile.credits or again.active != game.profile.active: problem("the saved profile differs")
	count("saves")


func online() -> void:
	var module = game.module("online")
	for i in 3:
		var error: String = module.host("Stress", "", 4, false, 0)
		if error:
			problem(error)
			return
		for k in 200:
			await seconds(DT)
			if game.game_state == "drive": break
			OS.delay_msec(1)
		if game.game_state != "drive": problem("an online game did not start")
		await seconds(4.0, true)
		game.back_to_menu()
		await seconds(0.2)
		if module.connected(): problem("still connected in the menu")
		count("connections")


func look_back() -> void:
	game.command("free")
	await seconds(4.0, true)
	game.pause_drive()
	game.command("page:replay")
	await seconds(2.0)
	game.command("back")
	game.command("photo")
	await seconds(0.5)
	game.command("back")
	count("replays")


func measure() -> void:
	game.back_to_menu()
	game.command("free") # always the same surroundings
	await seconds(0.3)
	game.command("restart")
	await seconds(1.0)
	game.back_to_menu()
	await seconds(0.5)
	var row := {
		"minutes": clock / 60.0, "memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"speed": clock / ((Time.get_ticks_msec() - began) / 1000.0),
	}
	rounds.append(row)
	print("STRESS %6.1f min  memory %7.2f MB  video %6.1f MB  objects %6d  nodes %5d  resources %5d  orphans %3d  %4.1fx real time" % [
		row.minutes, row.memory_mb, row.video_mb, row.objects, row.nodes, row.resources, row.orphans, row.speed])


func _run() -> void:
	limit = OS.get_environment("REDLINE_STRESS").to_float() * 60.0
	random.seed = OS.get_environment("REDLINE_STRESS_SEED").to_int()
	seed(random.seed)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	while not game.world_ready: await process_frame
	game.profile.credits = 1000000
	began = Time.get_ticks_msec()
	while clock < limit:
		for part in [modes, cruise, heat, workshop, online, look_back]:
			if clock >= limit: break
			await part.call()
		await measure()
	judge()
	game.back_to_menu()
	game.effects.set_volume(0.0)
	game.free()
	for i in 5:
		OS.delay_msec(40)
		await process_frame
	quit(1 if problems.size() else 0)


## The first round fills caches; after it nothing may keep growing.
func judge() -> void:
	print("STRESS did ", JSON.stringify(counts), ", ", hits, " impacts")
	if rounds.size() >= 3:
		var from := rounds[1]
		var to := rounds[-1]
		var span := maxi(1, rounds.size() - 2)
		for key: String in {"objects": 0, "nodes": 0, "resources": 0, "orphans": 0}:
			var growth: float = float(to[key] - from[key]) / span
			if growth > {"objects": 60.0, "nodes": 8.0, "resources": 12.0, "orphans": 0.5}[key]:
				problem("%s keep growing: %+.1f each round" % [key, growth])
		# The median slope between all pairs of rounds: a leak raises every pair, a
		# single step (a cache or an allocator page) raises only a few of them.
		var slopes: Array[float] = []
		for i in range(1, rounds.size()):
			for j in range(i + 1, rounds.size()):
				slopes.append((rounds[j].memory_mb - rounds[i].memory_mb) / (j - i))
		slopes.sort()
		var more: float = slopes[slopes.size() / 2]
		print("STRESS memory trend %+.2f MB each round" % more)
		if more > 1.5: problem("memory keeps growing: %+.2f MB each round" % more)
	else:
		print("STRESS too short to judge growth; use --minutes 30")
	print("STRESS_PASS" if problems.is_empty() else "STRESS_FAIL")
