extends RefCounted
## Route guidance, speed limits, color palettes, and the screen safety net.

const Palette = preload("res://ui/palette.gd")
const Screen = preload("res://ui/screen.gd")

var game
var t


func run(harness) -> void:
	t = harness
	_scaling()
	game = await t.launch()
	if not game:
		return
	_directions()
	await _driving()
	await _palettes()
	_window()
	await t.close(game)


func setting(key: String, value: int) -> void:
	game.change_setting(key, value - game.profile.settings[key])


func _scaling() -> void:
	t._check(Screen.next_scale(1.0, 1.0, 25.0, 24.0, 16.7, 0) < 0.95, "a slow picture lowers the scale")
	t._check(Screen.next_scale(1.0, 1.0, 25.0, 6.0, 16.7, 0) == 1.0, "but not when the graphics card is idle")
	t._check(Screen.next_scale(0.7, 1.0, 16.7, 8.0, 16.7, 5) > 0.7 and Screen.next_scale(0.7, 1.0, 16.7, 8.0, 16.7, 1) == 0.7, "it climbs back after a calm while")
	t._check(Screen.next_scale(0.5, 1.0, 90.0, 80.0, 16.7, 0) == 0.5 and Screen.next_scale(0.8, 0.8, 5.0, 2.0, 16.7, 9) == 0.8, "within its limits")
	# A card that needs 30 ms at full size settles instead of swinging.
	var scale := 1.0
	var calm := 0
	var seen := []
	for i in 80:
		var gpu := 4.0 + 26.0 * scale * scale
		var next := Screen.next_scale(scale, 1.0, maxf(gpu, 16.7), gpu, 16.7, calm)
		calm = 0 if next != scale else calm + 1
		scale = next
		if i > 40: seen.append(scale)
	t._check(seen.max() - seen.min() < 0.06 and scale > 0.55 and scale < 0.8, "and settles at %.2f" % scale)


func _directions() -> void:
	var guide = game.module("guide")
	var north := Vector2(0, -100)
	guide.look(Vector2.ZERO, 0.0, PackedVector2Array([Vector2.ZERO, north, north + Vector2(80, 0)]))
	t._check(guide.turn == 1 and absf(guide.distance - 100.0) < 1.0, "a right turn in 100 m")
	guide.look(Vector2.ZERO, 0.0, PackedVector2Array([Vector2.ZERO, north, north + Vector2(-80, 0)]))
	t._check(guide.turn == -1 and guide.instruction().contains("left in 100 m"), "a left turn: " + guide.instruction())
	guide.look(Vector2.ZERO, 0.0, PackedVector2Array([Vector2.ZERO, north, north * 2.0]))
	t._check(guide.turn == 0, "straight on")
	guide.look(Vector2.ZERO, PI, PackedVector2Array([Vector2.ZERO, north, north * 2.0]))
	t._check(guide.turn == 2, "turn around when facing away")


func _driving() -> void:
	game.start_mode("free")
	var screen = game.module("screen")
	var view: Viewport = game.get_viewport()
	setting("dynamic", 1)
	var top := view.scaling_3d_scale
	for i in 10: screen.frame(1.0 / 30.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top), "desktop resolution still waits for a half-second window")
	for i in 10: screen.frame(1.0 / 30.0)
	t._check(is_equal_approx(view.scaling_3d_scale, top - 0.1), "desktop still takes the original full step")
	setting("dynamic", 0)
	t._check(is_equal_approx(view.scaling_3d_scale, top) and not screen._active, "disabling dynamic scale restores the desktop preset")
	var roads = game.roads
	t._check(roads.road_name(roads.segment_at(Vector2(80, 0))) == "Central Avenue" and roads.road_name(roads.segment_at(Vector2(0, 80))) == "Crown Street", "streets of the original city have names")
	var guide = game.module("guide")
	var state := {"mph": false, "info": "GPS"}
	guide.hud(state)
	t._check(not state.has("guide") and state.limit > 0, "without a destination only the speed limit shows (%d)" % state.limit)
	var metric: int = state.limit
	state = {"mph": true, "info": ""}
	guide.hud(state)
	t._check(state.limit < metric and state.limit % 5 == 0, "in miles too (%d)" % state.limit)
	var home: Vector2 = game.player.pos
	var yaw: float = game.player.yaw
	game.player.teleport(Vector2(1700, 760), 0.0)
	state = {"mph": false}
	guide.hud(state)
	t._check(not state.has("limit"), "a race circuit has no speed limit")
	game.player.teleport(home, yaw)
	# Drive a real route by hand from corner to corner and count the calls.
	var sound = game.effects._sound
	var start: Vector2 = game.player.pos
	game.nav.navigate(start + Vector2(260, -330))
	game.nav.refresh(start)
	var route: PackedVector2Array = game.nav.route.duplicate()
	t._check(route.size() > 2 and game.nav.target.is_finite(), "a route with corners")
	state = {"mph": false, "info": "GPS"}
	guide.drive_step(0.2)
	guide.hud(state)
	t._check(state.get("guide", "").contains("min") and state.info == "", "the guidance line: " + state.get("guide", ""))
	setting("guidance", 2)
	setting("subtitles", 1)
	var tones := 0
	var spoken := 0
	var corners := 0
	game.player.speed = 50.0
	var heading := (route[1] - route[0]).normalized()
	for i in range(1, route.size()):
		var leg := route[i] - route[i - 1]
		if leg.length() < 1.0: continue
		if absf(heading.angle_to(leg)) > 0.7: corners += 1
		heading = leg.normalized()
		var steps := ceili(leg.length() / 3.0)
		for k in steps:
			game.player.pos = route[i - 1] + leg * k / steps
			game.player.yaw = -Vector2.UP.angle_to(leg)
			game.nav.route = PackedVector2Array([game.player.pos]) + route.slice(i)
			var voice: int = sound._voice_index
			var before: Dictionary = game.module("career")._subtitle
			guide.drive_step(0.2)
			if sound._voice_index != voice: tones += 1
			if not is_same(game.module("career")._subtitle, before): spoken += 1
	t._check(corners > 0 and tones == corners and spoken == corners, "one call per corner (%d corners, %d tones, %d lines)" % [corners, tones, spoken])
	var peaks := [sound._samples.left.data, sound._samples.right.data]
	t._check(peaks[0] != peaks[1], "left and right sound different")
	setting("guidance", 0)
	guide._said = 0
	var silent: int = sound._voice_index
	guide.drive_step(0.2)
	t._check(sound._voice_index == silent, "guidance can be switched off")
	setting("guidance", 2)
	await t.process_frame


## Colors as a person without red or green cones roughly sees them (Vienot 1999).
func _seen_by(tint: Color, kind: int) -> Vector3:
	var c := tint.srgb_to_linear()
	if kind == 0: # deuteranopia
		var rg := 0.29275 * c.r + 0.70725 * c.g
		return Vector3(rg, rg, -0.02234 * c.r + 0.02234 * c.g + c.b)
	var p := 0.11238 * c.r + 0.88762 * c.g # protanopia
	return Vector3(p, p, 0.00401 * c.r - 0.00401 * c.g + c.b)


func _palettes() -> void:
	for kind in 2:
		var ice := _seen_by(Palette.SAFE.ice[0], kind)
		var gold := _seen_by(Palette.SAFE.gold[0], kind)
		var red := _seen_by(Palette.SAFE.red[0], kind)
		var least := minf(ice.distance_to(gold), minf(ice.distance_to(red), gold.distance_to(red)))
		t._check(least > 0.3, "gates stay apart for red-green blindness (%.2f)" % least)
	var tints := []
	for choice in 3:
		setting("colors", choice)
		game.start_mode("sprint")
		await t.process_frame
		var arch: MeshInstance3D = game.activity._markers._arch
		var used := {}
		for c: Color in arch.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]: used[c.to_html(false)] = true
		tints.append(used)
		game.back_to_menu()
	t._check(tints[1].has("63b3ff") and tints[2].has("8ff0a4") and not tints[0].has("63b3ff"), "gates follow the palette")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.profile.settings))
	t._check(int(saved.colors) == 2, "the palette is a saved setting")
	setting("colors", 0)
	t._check(Palette.choice == 0, "and can be switched back")


func _window() -> void:
	var screen = game.module("screen")
	var ui = game.interface
	screen.frame(0.0)
	game.command("settings")
	var before: int = game.profile.settings.fullscreen
	setting("fullscreen", 1)
	screen.frame(0.1)
	t._check(ui.dialog_open(), "a new window mode asks to be kept")
	for i in 100: screen.frame(0.1)
	t._check(ui.dialog_open() and game.profile.settings.fullscreen == 1, "it waits ten seconds")
	for i in 60: screen.frame(0.1)
	t._check(not ui.dialog_open() and game.profile.settings.fullscreen == before, "and goes back after fifteen")
	setting("fullscreen", 1)
	screen.frame(0.1)
	ui._close_dialog(true)
	for i in 200: screen.frame(0.1)
	t._check(game.profile.settings.fullscreen == 1, "a confirmed mode stays")
	setting("resolution", 2)
	screen.frame(0.1)
	ui._close_dialog(false)
	screen.frame(0.1)
	t._check(game.profile.settings.resolution == 0 and game.profile.settings.fullscreen == 1, "cancel restores the size only")
	setting("fullscreen", 2)
	screen.frame(0.1)
	game.back_to_menu()
	screen.frame(0.1)
	t._check(game.profile.settings.fullscreen == 1 and not ui.dialog_open(), "leaving the page restores the mode")
	setting("fullscreen", 0)
	screen.frame(0.1)
	t._check(game.profile.settings.fullscreen == 0 and not ui.dialog_open(), "outside the page a change applies at once")
