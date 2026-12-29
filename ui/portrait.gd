extends RefCounted
## Flat vector portraits for the cast, drawn from a few features each.

## skin, hair, jacket, hair style, extras
const LOOKS := {
	"nova": ["8a5a3c", "1d1622", "2f7fd6", "puffs", ""],
	"dez": ["c98d62", "3a2416", "e79a2b", "cap", ""],
	"ines": ["d9a27c", "5a2f1b", "3f8f5c", "braid", ""],
	"tomas": ["e8c3a3", "b9b4ad", "5b6880", "side", "glasses"],
	"cass": ["f0c9ae", "b13bd6", "3c1f57", "bob", "headset"],
	"bruno": ["dba987", "2a1c16", "a83226", "buzz", "beard"],
	"mika": ["b67a52", "e4572e", "3b4555", "short", "goggles"],
	"yuki": ["f2d3b8", "11131c", "e9edf2", "long", ""],
	"orson": ["edc6a8", "d9d4c7", "9a7a2e", "side", "moustache"],
	"sable": ["9c6b4c", "0c0d13", "15171f", "hood", "visor"],
}


static func draw(ui, id: String, area: Rect2) -> void:
	var look: Array = LOOKS.get(id, ["9aa7b8", "2b3548", "3a4a63", "short", ""])
	var skin := Color(look[0])
	var hair := Color(look[1])
	var jacket := Color(look[2])
	var c := Vector2(area.get_center().x, area.position.y + area.size.y * 0.42)
	var u := area.size.x / 250.0
	# Backdrop: a slanted panel in the jacket color.
	ui.draw_colored_polygon(PackedVector2Array([area.position + Vector2(26 * u, 0), Vector2(area.end.x, area.position.y),
		area.end - Vector2(26 * u, 0), Vector2(area.position.x, area.end.y)]), jacket.darkened(0.55))
	ui.draw_circle(c + Vector2(14, -4) * u, 88 * u, jacket.darkened(0.3), true, -1.0, true)
	if look[3] == "long":
		_blob(ui, c + Vector2(0, 26) * u, Vector2(66, 92) * u, hair)
	if look[3] == "hood":
		_blob(ui, c + Vector2(0, 4) * u, Vector2(74, 88) * u, jacket.lightened(0.12))
	# Shoulders, collar and neck
	var floor_y := area.end.y
	ui.draw_colored_polygon(PackedVector2Array([Vector2(c.x - 96 * u, floor_y), c + Vector2(-78, 98) * u, c + Vector2(-26, 76) * u,
		c + Vector2(26, 76) * u, c + Vector2(78, 98) * u, Vector2(c.x + 96 * u, floor_y)]), jacket)
	ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-20, 40) * u, c + Vector2(20, 40) * u, c + Vector2(24, 82) * u, c + Vector2(0, 104) * u, c + Vector2(-24, 82) * u]), skin.darkened(0.18))
	for side: float in [-1.0, 1.0]:
		ui.draw_colored_polygon(PackedVector2Array([c + Vector2(24 * side, 74) * u, c + Vector2(44 * side, 84) * u, c + Vector2(10 * side, 128) * u, c + Vector2(2 * side, 106) * u]), jacket.lightened(0.22))
	# Head
	for side: float in [-1.0, 1.0]:
		ui.draw_circle(c + Vector2(49 * side, 4) * u, 10 * u, skin.darkened(0.1), true, -1.0, true)
	_blob(ui, c, Vector2(48, 60) * u, skin)
	_hair(ui, look[3], c, u, hair, jacket)
	# Eyes, brows, nose, mouth
	for side: float in [-1.0, 1.0]:
		var eye := c + Vector2(19 * side, 2) * u
		_blob(ui, eye, Vector2(7.5, 4.6) * u, Color("f7f5f0"))
		ui.draw_circle(eye + Vector2(1, 0) * u, 3.6 * u, Color("1a1a24"), true, -1.0, true)
		ui.draw_line(eye + Vector2(-10 * side, -11) * u, eye + Vector2(9 * side, -14) * u, hair.darkened(0.1) if look[3] != "hood" else Color("2a2a30"), 3.6 * u, true)
	ui.draw_polyline(PackedVector2Array([c + Vector2(1, 4) * u, c + Vector2(5, 20) * u, c + Vector2(-2, 22) * u]), skin.darkened(0.28), 2.4 * u, true)
	ui.draw_arc(c + Vector2(1, 28) * u, 12 * u, 0.35, PI - 0.55, 14, skin.darkened(0.5), 3.0 * u, true)
	_extra(ui, look[4], c, u, hair)


static func _blob(ui, c: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 36:
		var a := TAU * i / 36.0
		# Slightly narrower towards the chin.
		points.append(c + Vector2(cos(a) * radius.x * (1.0 - 0.10 * sin(a)), sin(a) * radius.y))
	ui.draw_colored_polygon(points, color)


## The part of an ellipse above a height, used for hair.
static func _cap(ui, c: Vector2, radius: Vector2, cut: float, color: Color) -> void:
	var points := PackedVector2Array()
	var low := asin(clampf(-cut / radius.y, 0.0, 0.95))
	for i in 25:
		var a := lerpf(PI + low, TAU - low, i / 24.0)
		points.append(c + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	points.append(c + Vector2(radius.x * 0.5, cut + radius.y * 0.12))
	points.append(c + Vector2(-radius.x * 0.25, cut - radius.y * 0.05))
	ui.draw_colored_polygon(points, color)


static func _hair(ui, style: String, c: Vector2, u: float, hair: Color, jacket: Color) -> void:
	match style:
		"puffs":
			ui.draw_circle(c + Vector2(-42, -48) * u, 25 * u, hair, true, -1.0, true)
			ui.draw_circle(c + Vector2(42, -48) * u, 25 * u, hair, true, -1.0, true)
			_cap(ui, c, Vector2(51, 65) * u, -22 * u, hair)
		"cap":
			_cap(ui, c + Vector2(0, -4) * u, Vector2(53, 66) * u, -20 * u, jacket.lightened(0.1))
			ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-50, -26) * u, c + Vector2(62, -26) * u, c + Vector2(76, -14) * u, c + Vector2(-30, -17) * u]), jacket.darkened(0.25))
		"braid":
			_cap(ui, c, Vector2(52, 66) * u, -18 * u, hair)
			for i in 5:
				ui.draw_circle(c + Vector2(50 - i * 1.5, 14 + i * 17) * u, (12 - i) * u, hair.lightened(0.08 * (i % 2)), true, -1.0, true)
		"side":
			_cap(ui, c + Vector2(-2, 0) * u, Vector2(52, 66) * u, -26 * u, hair)
			ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-50, -28) * u, c + Vector2(20, -62) * u, c + Vector2(50, -26) * u, c + Vector2(10, -34) * u]), hair.lightened(0.12))
		"bob":
			_cap(ui, c, Vector2(56, 68) * u, -12 * u, hair)
			for side: float in [-1.0, 1.0]:
				ui.draw_colored_polygon(PackedVector2Array([c + Vector2(36 * side, -30) * u, c + Vector2(57 * side, -14) * u, c + Vector2(58 * side, 44) * u, c + Vector2(40 * side, 38) * u]), hair)
		"long":
			_cap(ui, c, Vector2(54, 67) * u, -14 * u, hair)
			for side: float in [-1.0, 1.0]:
				ui.draw_colored_polygon(PackedVector2Array([c + Vector2(34 * side, -34) * u, c + Vector2(56 * side, -14) * u, c + Vector2(62 * side, 78) * u, c + Vector2(42 * side, 70) * u]), hair)
		"buzz":
			_cap(ui, c, Vector2(49, 61) * u, -30 * u, hair.lightened(0.12))
		"hood":
			_cap(ui, c, Vector2(50, 62) * u, -20 * u, hair)
		_:
			_cap(ui, c, Vector2(52, 68) * u, -20 * u, hair)
			for i in 4:
				ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-40 + i * 22, -40) * u, c + Vector2(-26 + i * 22, -78 + absf(i - 1.5) * 6) * u, c + Vector2(-12 + i * 22, -40) * u]), hair)


static func _extra(ui, kind: String, c: Vector2, u: float, hair: Color) -> void:
	match kind:
		"glasses":
			for side: float in [-1.0, 1.0]:
				ui.draw_arc(c + Vector2(19 * side, 2) * u, 13 * u, 0, TAU, 24, Color("1c222c"), 2.6 * u, true)
			ui.draw_line(c + Vector2(-6, 1) * u, c + Vector2(6, 1) * u, Color("1c222c"), 2.6 * u, true)
		"beard":
			var points := PackedVector2Array()
			for i in 19:
				var a := PI * i / 18.0
				points.append(c + Vector2(cos(a) * 47, 8 + sin(a) * 54) * u)
			points.append(c + Vector2(-30, 22) * u)
			points.append(c + Vector2(0, 18) * u)
			points.append(c + Vector2(30, 22) * u)
			ui.draw_colored_polygon(points, hair)
			ui.draw_arc(c + Vector2(1, 30) * u, 10 * u, 0.4, PI - 0.4, 12, Color("c98a78"), 4.0 * u, true)
		"moustache":
			for side: float in [-1.0, 1.0]:
				ui.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 26) * u, c + Vector2(14 * side, 24) * u, c + Vector2(28 * side, 34) * u, c + Vector2(6 * side, 34) * u]), hair)
		"headset":
			ui.draw_arc(c + Vector2(0, -4) * u, 61 * u, PI * 1.03, PI * 1.97, 30, Color("22e0d8"), 6 * u, true)
			for side: float in [-1.0, 1.0]:
				ui.draw_circle(c + Vector2(58 * side, 4) * u, 13 * u, Color("22e0d8"), true, -1.0, true)
			ui.draw_polyline(PackedVector2Array([c + Vector2(-56, 14) * u, c + Vector2(-44, 42) * u, c + Vector2(-20, 44) * u]), Color("22e0d8"), 3.4 * u, true)
		"goggles":
			ui.draw_line(c + Vector2(-50, -34) * u, c + Vector2(50, -34) * u, Color("20262f"), 9 * u, true)
			for side: float in [-1.0, 1.0]:
				ui.draw_circle(c + Vector2(17 * side, -36) * u, 14 * u, Color("20262f"), true, -1.0, true)
				ui.draw_circle(c + Vector2(17 * side, -36) * u, 10 * u, Color("8fd8ea"), true, -1.0, true)
		"visor":
			ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-44, -9) * u, c + Vector2(44, -9) * u, c + Vector2(39, 14) * u, c + Vector2(6, 16) * u, c + Vector2(0, 10) * u, c + Vector2(-6, 16) * u, c + Vector2(-39, 14) * u]), Color("b51f2a"))
			ui.draw_line(c + Vector2(-36, -3) * u, c + Vector2(14, -3) * u, Color("ff8d80"), 2.6 * u, true)
