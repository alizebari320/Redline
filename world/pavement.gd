extends RefCounted
## Road surfaces, markings, kerbs, barriers, bridges and tunnels for one chunk,
## built from the segments of world/network.gd. Slip roads, car parks and
## roundabout arms lie 3 cm lower, so the road they join covers their markings.

const Batch = preload("res://road_mesh.gd")
const Network = preload("res://world/network.gd")
const Terrain = preload("res://world/terrain.gd")
const Plan = preload("res://world/plan.gd")
const Arches = preload("res://world/arches.gd")
const U := Vector3.UP
const TAR := Color("575e70")
const RUBBER := Color("535a6b")
const GUTTER := Color("414958")
const WHITE := Color("e1e6e5")
const GOLD := Color("ffc355")
const STONE := Color("8c95a5")
const KERB := Color("bec2c8")
const STEEL := Color("8897ac")
const CONCRETE := Color("a3a7ab")
const DARK := Color("384457")
const DIRT := Color("8b7355")
const RUT := Color("7a6449")
const EARTH := Color("6d6a55")
const TIMBER := Color("8a6d50")
const WALK := 3.0
const LIP := 0.16

var net: Network
var terrain: Terrain
var asphalt := Batch.new()
var stone := Batch.new()
var paint := Batch.new()
var lamps := Batch.new()
var lenses: Array[Batch] = [Batch.new(), Batch.new(), Batch.new(), Batch.new()]
## Street lamp positions as [Vector3, yaw], for the caller's instances.
var posts := []

static var _bands: Dictionary[String, Array] = {}


## Paving across a road from the left edge to the right, as [from, to, colour].
static func bands(kind: int, half: float) -> Array:
	var key := "%d:%.1f" % [kind, half]
	if _bands.has(key):
		return _bands[key]
	var base := TAR
	var worn := RUBBER
	var centers := []
	match kind:
		Plan.DIRT:
			base = DIRT
			worn = RUT
		Plan.CIRCUIT:
			base = Color("484d5c")
			worn = Color("3f4452")
		Plan.COUNTRY, Plan.MOUNTAIN:
			base = Color("626875")
			worn = Color("5c6270")
	var data: Array = Plan.KINDS[kind]
	if kind != Plan.LOT and kind != Plan.CIRCUIT:
		for lane in (1 if half < 14.0 and kind == Plan.AVENUE else data[1]):
			var c: float = data[2] + data[3] * lane
			if kind == Plan.HIGHWAY or kind == Plan.RAMP or kind == Plan.ROUNDABOUT:
				centers.append(c)
			else:
				centers.append(c)
				centers.append(-c)
	centers.sort()
	var cuts := []
	for c: float in centers:
		cuts.append([c - 1.33, c - 0.58])
		cuts.append([c + 0.58, c + 1.33])
	var edge := half - (0.44 if kind in [Plan.STREET, Plan.AVENUE, Plan.ROUNDABOUT] else 0.0)
	var out := []
	if edge < half:
		out.append([-half, -edge, GUTTER])
	var x := -edge
	for cut: Array in cuts:
		if cut[0] > x + 0.01:
			out.append([x, cut[0], base])
		out.append([maxf(x, cut[0]), cut[1], worn])
		x = cut[1]
	out.append([x, edge, base])
	if edge < half:
		out.append([edge, half, GUTTER])
	_bands[key] = out
	return out


## Lines along the road: [offset, width, colour, dash on, period] (period 0: solid).
static func lines(kind: int, half: float) -> Array:
	match kind:
		Plan.STREET:
			return [[0.0, 0.16, WHITE, 3.0, 9.0], [4.55, 0.1, WHITE, 5.4, 6.2], [-4.55, 0.1, WHITE, 5.4, 6.2]]
		Plan.AVENUE:
			if half < 14.0:
				return [[-0.2, 0.17, GOLD, 0, 0], [0.2, 0.17, GOLD, 0, 0]]
			return [[-0.2, 0.17, GOLD, 0, 0], [0.2, 0.17, GOLD, 0, 0], [7.0, 0.22, WHITE, 4.7, 12.0],
				[-7.0, 0.22, WHITE, 4.7, 12.0], [13.24, 0.2, WHITE, 0, 0], [-13.24, 0.2, WHITE, 0, 0]]
		Plan.HIGHWAY:
			return [[-7.7, 0.22, GOLD, 0, 0], [-3.0, 0.2, WHITE, 5.0, 14.0], [1.6, 0.2, WHITE, 5.0, 14.0], [6.3, 0.24, WHITE, 0, 0]]
		Plan.RAMP:
			return [[-half + 0.7, 0.2, GOLD, 0, 0], [half - 0.7, 0.2, WHITE, 0, 0]]
		Plan.COUNTRY, Plan.SERVICE:
			return [[0.0, 0.15, GOLD, 3.5, 9.0], [half - 0.6, 0.15, WHITE, 0, 0], [-half + 0.6, 0.15, WHITE, 0, 0]]
		Plan.MOUNTAIN:
			return [[-0.16, 0.13, GOLD, 0, 0], [0.16, 0.13, GOLD, 0, 0], [half - 0.6, 0.15, WHITE, 0, 0], [-half + 0.6, 0.15, WHITE, 0, 0]]
		Plan.CIRCUIT:
			return [[half - 0.3, 0.22, WHITE, 0, 0], [-half + 0.3, 0.22, WHITE, 0, 0]]
	return []


func _p(i: int, t: float, offset: float, lift := 0.0) -> Vector3:
	var p := net.points[i].lerp(net.points[i + 1], t)
	var s := net.sides[i].lerp(net.sides[i + 1], t)
	return Vector3(p.x + s.x * offset, lerpf(net.heights[i], net.heights[i + 1], t) + lift, p.y + s.y * offset)


func _strip(batch: Batch, i: int, t0: float, t1: float, near: float, far: float, lift: float, tint: Color) -> void:
	batch.top(_p(i, t0, near, lift), _p(i, t0, far, lift), _p(i, t1, far, lift), _p(i, t1, near, lift), tint)


static func sunken(link: Network.Link, network: Network) -> bool:
	return link.kind in [Plan.RAMP, Plan.LOT] or network.joints[link.a].kind == Network.CIRCLE and link.kind != Plan.ROUNDABOUT \
		or network.joints[link.b].kind == Network.CIRCLE and link.kind != Plan.ROUNDABOUT


func segment(i: int) -> void:
	var link := net.links[net.owner[i]]
	var from := net.stations[i]
	var span := net.lens[i]
	var t0 := clampf((link.trim_a - from) / span, 0.0, 1.0)
	var t1 := clampf((link.length - link.trim_b - from) / span, 0.0, 1.0)
	if t1 - t0 < 0.001:
		return
	if link.kind == Plan.LOT:
		return
	var lift := -0.03 if sunken(link, net) else 0.0
	for band: Array in bands(link.kind, link.half):
		_strip(asphalt, i, t0, t1, band[0], band[1], lift, band[2] if not link.stone else Arches.SETTS.darkened(0.1 if band[2] == RUBBER else 0.0))
	if not link.stone:
		_markings(i, link, from, span, t0, t1, lift)
	var deck := net.decks[i]
	for side: float in [-1.0, 1.0]:
		_edge(i, link, side, t0, t1, deck)
	if deck == Network.BRIDGE and link.stone:
		if Arches.begins(net, i): Arches.new(net, terrain, stone).build(i, true)
	elif deck == Network.BRIDGE:
		_deck(i, link, t0, t1)
	elif deck == Network.FRAME:
		_under(i, link, t0, t1)
	elif deck == Network.TUNNEL:
		_tube(i, link)
	if deck != Network.TUNNEL and link.kind == Plan.HIGHWAY or link.kind == Plan.RAMP:
		# Studs that catch the headlights.
		var station := ceilf(from / 24.0) * 24.0
		while station < from + span:
			var q := _p(i, (station - from) / span, link.half - 0.45, lift + 0.05)
			lamps.box(q, Vector3(0.16, 0.05, 0.16), Color("ff9a52"))
			station += 24.0


func _markings(i: int, link: Network.Link, from: float, span: float, t0: float, t1: float, lift: float) -> void:
	for line: Array in lines(link.kind, link.half):
		var a: float = line[0] - line[1] * 0.5
		var b: float = line[0] + line[1] * 0.5
		var on: float = line[3]
		var period: float = line[4]
		if period == 0.0 and link.kind == Plan.HIGHWAY and line[0] > 5.0 and net.alone[i] == 0:
			# Broken where a slip road joins.
			var q := _p(i, (t0 + t1) * 0.5, link.half + 1.5)
			if net.clearance(Vector2(q.x, q.z), link.id, q.y) < 0.0:
				on = 3.0
				period = 6.0
		if period == 0.0:
			_strip(paint, i, t0, t1, a, b, lift + 0.02, line[2])
			continue
		if absf(line[0]) > 4.0 and link.kind == Plan.STREET and (from < link.trim_a + 8.0 or from + span > link.length - link.trim_b - 8.0):
			continue # no parking at the corner
		var station := floorf((from + t0 * span) / period) * period
		while station < from + t1 * span:
			var u := maxf((station - from) / span, t0)
			var v := minf((station + on - from) / span, t1)
			if v > u + 0.002:
				_strip(paint, i, u, v, a, b, lift + 0.02, line[2])
			station += period
	if link.kind == Plan.CIRCUIT and i > link.first:
		# Red and white kerbs on both sides of a bend.
		if absf(net.dirs[i - 1].angle_to(net.dirs[i])) > 0.02:
			for side: float in [-1.0, 1.0]:
				_strip(paint, i, t0, t1, side * link.half, side * (link.half + 1.1), 0.05, Color("e0463c") if i % 2 == 0 else WHITE)


## What stands along the edge of a road, piece by piece: another road may join.
func _edge(i: int, link: Network.Link, side: float, t0: float, t1: float, deck: int) -> void:
	var span := net.lens[i]
	var pieces := 1 if net.alone[i] == 1 and span < 33.0 else maxi(1, ceili(span * (t1 - t0) / 5.0))
	for k in pieces:
		var u := lerpf(t0, t1, float(k) / pieces)
		var v := lerpf(t0, t1, float(k + 1) / pieces)
		var room := 9.0
		if net.alone[i] == 0:
			var q := _p(i, (u + v) * 0.5, side * (link.half + 0.7))
			room = net.clearance(Vector2(q.x, q.z), link.id, q.y) + 0.7
			if room < 1.0:
				continue
		_side(i, link, side, u, v, deck, room)


func _side(i: int, link: Network.Link, side: float, u: float, v: float, deck: int, room: float) -> void:
	var h := link.half * side
	if deck == Network.TUNNEL:
		return
	if link.stone:
		if deck == Network.GROUND: # low walls lead up to a stone bridge
			_wall(i, u, v, side, link.half, Arches.SIDE, -0.3, Arches.PARAPET, Arches.PALE)
		return
	if deck == Network.BRIDGE or deck == Network.FRAME:
		_wall(i, u, v, side, link.half + 0.02, 0.34, 0.0, 0.92, CONCRETE)
		_strip(lamps, i, u, v, side * (link.half + 0.08), side * (link.half + 0.26), 0.935, Color("9fd8e8"))
		return
	match link.kind:
		Plan.STREET, Plan.AVENUE, Plan.ROUNDABOUT:
			var wide := minf(WALK, room - 0.05)
			_walk(i, link, side, u, v, wide)
			return
		Plan.HIGHWAY:
			if side < 0.0:
				_wall(i, u, v, side, link.half + 0.25, 0.5, -0.1, 0.86, CONCRETE)
				_strip(stone, i, u, v, h, side * (link.half + 2.4), -0.05, EARTH)
				return
			_verge(i, u, v, side, link.half, room)
			_rail(i, u, v, side, link.half + 0.5, STEEL)
		Plan.RAMP, Plan.MOUNTAIN:
			_verge(i, u, v, side, link.half, room)
			_rail(i, u, v, side, link.half + 0.5, STEEL)
		Plan.CIRCUIT:
			_verge(i, u, v, side, link.half, room)
			_wall(i, u, v, side, link.half + 1.3, 0.3, -0.3, 0.8, Color("d5d8dc") if (i >> 1) % 2 == 0 else Color("cf4a3f"))
		Plan.COUNTRY:
			_verge(i, u, v, side, link.half, room)
			_wall(i, u, v, side, link.half + 0.75, 0.45, -0.3, 0.72, Color("8d8a84") if (i / 5 + int(side)) % 3 else Color("7f7b74"))
		Plan.SERVICE:
			_verge(i, u, v, side, link.half, room)
			_fence(i, u, v, side, link.half + 0.6, Color("8b98a5"), 2.0)
		Plan.DIRT:
			_verge(i, u, v, side, link.half, room)
			_fence(i, u, v, side, link.half + 0.6, TIMBER, 1.05)


func _wall(i: int, u: float, v: float, side: float, near: float, thick: float, low: float, high: float, tint: Color) -> void:
	var a := side * near
	var b := side * (near + thick)
	stone.quad(_p(i, u, a, low), _p(i, v, a, low), _p(i, v, a, high), _p(i, u, a, high), tint)
	stone.quad(_p(i, u, b, low - 0.4), _p(i, v, b, low - 0.4), _p(i, v, b, high), _p(i, u, b, high), tint.darkened(0.1))
	_strip(stone, i, u, v, a, b, high, tint.lightened(0.1))
	for t: float in [u, v]:
		stone.quad(_p(i, t, a, low), _p(i, t, b, low), _p(i, t, b, high), _p(i, t, a, high), tint)


func _walk(i: int, link: Network.Link, side: float, u: float, v: float, wide: float) -> void:
	var a := side * link.half
	var b := side * (link.half + 0.3)
	var c := side * (link.half + wide)
	stone.quad(_p(i, u, a, -0.05), _p(i, v, a, -0.05), _p(i, v, a, LIP), _p(i, u, a, LIP), KERB)
	_strip(stone, i, u, v, a, b, LIP, KERB)
	var steps := maxi(1, roundi((v - u) * net.lens[i] / 4.0))
	for k in steps:
		_strip(stone, i, lerpf(u, v, float(k) / steps), lerpf(u, v, float(k + 1) / steps), b, c, LIP,
			STONE if k % 2 == 0 else Color("8991a1"))
	stone.quad(_p(i, u, c, LIP), _p(i, v, c, LIP), _p(i, v, c, -0.9), _p(i, u, c, -0.9), STONE)
	# Lamps every 32 m, on alternate sides.
	var station := ceilf((net.stations[i] + u * net.lens[i]) / 32.0) * 32.0
	while station < net.stations[i] + v * net.lens[i] - 0.01:
		if (int(station / 32.0) % 2 == 0) == (side > 0.0) and wide > 2.0 and station > link.trim_a + 6.0 and station < link.length - link.trim_b - 6.0:
			var q := _p(i, (station - net.stations[i]) / net.lens[i], side * (link.half + 0.75), LIP - 0.05)
			var into := net.sides[i] * -side
			posts.append([q, atan2(into.x, into.y)])
		station += 32.0


func _verge(i: int, u: float, v: float, side: float, half: float, room: float) -> void:
	var out := minf(4.4, room - 0.1)
	var mid := minf(1.3, out)
	_strip(stone, i, u, v, side * half, side * (half + mid), -0.05, EARTH)
	if out <= mid:
		return
	var p := _p(i, u, side * (half + out))
	var tint := terrain.tint(Vector2(p.x, p.z), p.y, 1.0, Plan.style(Vector2(p.x, p.z)))
	stone.top(_p(i, u, side * (half + mid), -0.05), _p(i, u, side * (half + out), -0.75),
		_p(i, v, side * (half + out), -0.75), _p(i, v, side * (half + mid), -0.05), tint)


func _rail(i: int, u: float, v: float, side: float, near: float, tint: Color) -> void:
	var a := side * near
	stone.quad(_p(i, u, a, 0.42), _p(i, v, a, 0.42), _p(i, v, a, 0.8), _p(i, u, a, 0.8), tint)
	_strip(stone, i, u, v, a, side * (near + 0.14), 0.8, tint.lightened(0.2))
	var length := (v - u) * net.lens[i]
	for k in maxi(1, roundi(length / 6.0)):
		var q := _p(i, lerpf(u, v, (k + 0.5) / maxi(1, roundi(length / 6.0))), side * (near + 0.12), 0.25)
		stone.box(q, Vector3(0.14, 1.2, 0.14), DARK)
		if k % 2 == 0:
			lamps.box(q + U * 0.6, Vector3(0.12, 0.12, 0.12), Color("ffb45e"))


func _fence(i: int, u: float, v: float, side: float, near: float, tint: Color, high: float) -> void:
	var a := side * near
	for level: float in ([0.45, 0.95] if high < 1.5 else [0.1, 0.7, 1.3, 1.95]):
		stone.quad(_p(i, u, a, level - 0.06), _p(i, v, a, level - 0.06), _p(i, v, a, level + 0.06), _p(i, u, a, level + 0.06), tint)
	var length := (v - u) * net.lens[i]
	var count := maxi(1, roundi(length / 5.0))
	for k in count:
		stone.box(_p(i, lerpf(u, v, (k + 0.5) / count), a, high * 0.5 - 0.2), Vector3(0.14, high + 0.4, 0.14), tint.darkened(0.15))


# --- Structures ------------------------------------------------------------

func _deck(i: int, link: Network.Link, t0: float, t1: float) -> void:
	var w := link.half + 0.36
	for side: float in [-1.0, 1.0]:
		stone.quad(_p(i, t0, side * w, 0.0), _p(i, t1, side * w, 0.0), _p(i, t1, side * w, -1.0), _p(i, t0, side * w, -1.0), STEEL)
		stone.quad(_p(i, t0, side * w, -1.0), _p(i, t1, side * w, -1.0), _p(i, t1, side * w * 0.5, -1.7), _p(i, t0, side * w * 0.5, -1.7), DARK)
	stone.quad(_p(i, t0, -w * 0.5, -1.7), _p(i, t1, -w * 0.5, -1.7), _p(i, t1, w * 0.5, -1.7), _p(i, t0, w * 0.5, -1.7), DARK)
	for end in 2:
		# An abutment where the bridge lands on its bank.
		var j := i - 1 if end == 0 else i + 1
		if j >= link.first and j < link.first + link.count - 1 and net.decks[j] == Network.GROUND:
			var face := _p(i, float(end), 0.0, -0.2)
			var over := Vector3(net.sides[i].x, 0, net.sides[i].y).normalized() * (w + 0.4)
			stone.beam(face - over - U * 3.0, face + over - U * 3.0, 6.0, 1.6, CONCRETE)
	var station := ceilf(net.stations[i] / 36.0) * 36.0
	if station >= net.stations[i] + net.lens[i]:
		return
	var p := _p(i, (station - net.stations[i]) / net.lens[i], 0.0)
	var flat := Vector2(p.x, p.z)
	var ground := terrain.height(flat)
	if p.y - ground < 3.6:
		return
	for j in net.near(flat):
		if net.owner[j] == link.id: continue
		var q := net.points[j] + net.dirs[j] * clampf((flat - net.points[j]).dot(net.dirs[j]), 0.0, net.lens[j])
		if q.distance_to(flat) - net.halves[j] < 2.6 and net.height_at(j, flat) < p.y - 3.0:
			return
	var s := Vector3(net.sides[i].x, 0, net.sides[i].y).normalized()
	var top := p - U * 1.6
	for side: float in [-1.0, 1.0]:
		var foot := p + s * (link.half * 0.42 * side)
		stone.beam(Vector3(foot.x, ground - 1.5, foot.z), Vector3(foot.x, top.y - 0.4, foot.z), 1.7, 1.7, CONCRETE)
	stone.beam(top - s * link.half * 0.8 - U * 0.5, top + s * link.half * 0.8 - U * 0.5, 2.1, 1.3, CONCRETE)


func _tube(i: int, link: Network.Link) -> void:
	var w := link.half + 0.5
	var pale := Color("c3c9c8")
	for side: float in [-1.0, 1.0]:
		_strip(stone, i, 0.0, 1.0, side * link.half, side * w, 0.2, KERB)
		stone.quad(_p(i, 0, side * link.half, 0.0), _p(i, 1, side * link.half, 0.0), _p(i, 1, side * link.half, 0.2), _p(i, 0, side * link.half, 0.2), KERB)
		stone.quad(_p(i, 0, side * w, 0.0), _p(i, 1, side * w, 0.0), _p(i, 1, side * w, 1.1), _p(i, 0, side * w, 1.1), Color("4c6a80"))
		stone.quad(_p(i, 0, side * w, 1.1), _p(i, 1, side * w, 1.1), _p(i, 1, side * w, 4.1), _p(i, 0, side * w, 4.1), pale)
		stone.quad(_p(i, 0, side * w, 4.1), _p(i, 1, side * w, 4.1), _p(i, 1, side * w * 0.6, 6.1), _p(i, 0, side * w * 0.6, 6.1), Color("8e959a"))
		lamps.quad(_p(i, 0.08, side * w * 0.86, 4.72), _p(i, 0.92, side * w * 0.86, 4.72), _p(i, 0.92, side * w * 0.79, 5.08), _p(i, 0.08, side * w * 0.79, 5.08), Color("ffe2ab"))
		lamps.quad(_p(i, 0.0, side * (w - 0.03), 1.1), _p(i, 1.0, side * (w - 0.03), 1.1), _p(i, 1.0, side * (w - 0.03), 1.2), _p(i, 0.0, side * (w - 0.03), 1.2), Color("7fd8ff"))
	stone.quad(_p(i, 0, -w * 0.6, 6.1), _p(i, 1, -w * 0.6, 6.1), _p(i, 1, w * 0.6, 6.1), _p(i, 0, w * 0.6, 6.1), Color("767d83"))
	for end in 2:
		var j := i - 1 if end == 0 else i + 1
		if j >= link.first and j < link.first + link.count - 1 and net.decks[j] != Network.TUNNEL:
			_portal(i, float(end), link)


func _portal(i: int, t: float, link: Network.Link) -> void:
	var base := _p(i, t, 0.0)
	var s := Vector3(net.sides[i].x, 0, net.sides[i].y).normalized()
	var out := Vector3(net.dirs[i].x, 0, net.dirs[i].y) * (1.0 if t > 0.5 else -1.0)
	var w := link.half + 0.5
	var front := base + out * 1.5
	var back := base - out * 17.0
	var face := Color("9a9ea3")
	for side: float in [-1.0, 1.0]:
		# The median side stops at the middle of the pair.
		var far := w + (9.0 if side > 0.0 else 1.75)
		var a := s * side * w
		var b := s * side * far
		stone.quad(front + a - U, front + b - U, front + b + U * 11.0, front + a + U * 11.0, face)
		stone.quad(front + a - U, back + a - U, back + a + U * 6.4, front + a + U * 6.4, face.darkened(0.2))
		stone.quad(front + b - U, back + b - U, back + b + U * 11.0, front + b + U * 11.0, face)
		stone.top(front + s * -side * 0.0 + U * 11.0, front + b + U * 11.0, back + b + U * 11.0, back + U * 11.0, face)
	stone.quad(front - s * w + U * 6.1, front + s * w + U * 6.1, front + s * w + U * 11.0, front - s * w + U * 11.0, face)
	lamps.quad(front - s * w + U * 6.3 + out * 0.05, front + s * w + U * 6.3 + out * 0.05, front + s * w + U * 6.6 + out * 0.05,
		front - s * w + U * 6.6 + out * 0.05, Color("ffb45e"))


# --- Junctions -------------------------------------------------------------

func joint(joint: Network.Joint) -> void:
	if joint.kind != Network.CROSSING:
		return
	var arms := []
	for arm: Array in joint.arms:
		if net.links[arm[0]].kind != Plan.LOT:
			arms.append(arm)
	var n := arms.size()
	if n < 2:
		return
	var center := Vector3(joint.pos.x, joint.height, joint.pos.y)
	var rim := PackedVector3Array()
	var dirt := true
	for arm: Array in arms:
		dirt = dirt and net.links[arm[0]].kind == Plan.DIRT
	for i in n:
		var d := _out(arms[i])
		var r := Vector3(-d.z, 0, d.x)
		var link := net.links[arms[i][0]]
		var trim: float = link.trim_b if arms[i][1] else link.trim_a
		# Most arms are level here; on the coast some leave with a slope.
		var level := _level(arms[i], trim)
		var rise := U * (level - center.y)
		rim.append(center + d * trim - r * link.half + rise)
		rim.append(center + d * trim + r * link.half + rise)
		var next: Array = arms[(i + 1) % n]
		var corner := _corner(center, arms[i], next, 0.0)
		if corner.is_finite():
			rim.append(corner + (rise + U * (_level(next, net.links[next[0]].trim_b if next[1] else net.links[next[0]].trim_a) - center.y)) * 0.5)
		_kerb(center, arms[i], next, trim)
		var grade := (_level(arms[i], trim + 8.0) - level) / 8.0
		_approach(center + U * (level - center.y - grade * trim), joint, arms[i], d + U * grade, r, trim)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		if a.distance_squared_to(b) > 0.0001:
			_up(asphalt, center, a, b, TAR if not dirt else DIRT)


func _up(batch: Batch, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	if (b - a).cross(c - a).y < 0.0:
		batch.triangle(a, c, b, tint)
	else:
		batch.triangle(a, b, c, tint)


## Height of the road this far along an arm. Only on the coast do arms slope.
func _level(arm: Array, far: float) -> float:
	var link := net.links[arm[0]]
	if not link.coast:
		return net.joints[link.b if arm[1] else link.a].height
	return net.along(link, link.length - far if arm[1] else far)[0].y


func _out(arm: Array) -> Vector3:
	var d := net.bearing(arm)
	return Vector3(d.x, 0, d.y)


## Where the edges of two neighbouring arms meet, moved out by "grow".
func _corner(center: Vector3, a: Array, b: Array, grow: float) -> Vector3:
	var da := _out(a)
	var db := _out(b)
	var angle := fposmod(Vector2(da.x, da.z).angle_to(Vector2(db.x, db.z)), TAU)
	if absf(angle - PI) < 0.14 or angle < 0.3 or angle > TAU - 0.3:
		return Vector3.INF
	var wa := net.links[a[0]].half + grow
	var wb := net.links[b[0]].half + grow
	return center + da * ((wb + wa * cos(angle)) / sin(angle)) + Vector3(-da.z, 0, da.x) * wa


func _paved(arm: Array) -> bool:
	return net.links[arm[0]].kind in [Plan.STREET, Plan.AVENUE]


## Pavement or verge around the corner between two arms.
func _kerb(center: Vector3, a: Array, b: Array, trim: float) -> void:
	var la := net.links[a[0]]
	var lb := net.links[b[0]]
	var da := _out(a)
	var db := _out(b)
	var trim_b: float = lb.trim_b if b[1] else lb.trim_a
	var walk := _paved(a) and _paved(b)
	var reach := WALK if walk else 4.4
	var inner: Array[Vector3] = [center + da * trim + Vector3(-da.z, 0, da.x) * la.half]
	var outer: Array[Vector3] = [center + da * trim + Vector3(-da.z, 0, da.x) * (la.half + reach)]
	var c0 := _corner(center, a, b, 0.0)
	var c1 := _corner(center, a, b, reach)
	if c0.is_finite():
		inner.append(c0)
		outer.append(c1)
	inner.append(center + db * trim_b - Vector3(-db.z, 0, db.x) * lb.half)
	outer.append(center + db * trim_b - Vector3(-db.z, 0, db.x) * (lb.half + reach))
	var from := _level(a, trim) - center.y
	var to := _level(b, trim_b) - center.y
	if absf(from) + absf(to) > 0.001:
		for k in inner.size():
			var rise := U * lerpf(from, to, float(k) / (inner.size() - 1))
			inner[k] += rise
			outer[k] += rise
	for k in inner.size() - 1:
		var p := inner[k]
		var q := inner[k + 1]
		if p.distance_squared_to(q) < 0.01 and outer[k].distance_squared_to(outer[k + 1]) < 0.01:
			continue
		if walk:
			stone.quad(p - U * 0.05, q - U * 0.05, q + U * LIP, p + U * LIP, KERB)
			stone.top(p + U * LIP, q + U * LIP, outer[k + 1] + U * LIP, outer[k] + U * LIP, STONE)
			stone.quad(outer[k] + U * LIP, outer[k + 1] + U * LIP, outer[k + 1] - U * 0.9, outer[k] - U * 0.9, STONE)
		else:
			stone.top(p - U * 0.05, q - U * 0.05, outer[k + 1] - U * 0.75, outer[k] - U * 0.75, EARTH)


func _bar(at: Vector3, d: Vector3, r: Vector3, length: float, width: float, tint: Color) -> void:
	paint.top(at - d * length * 0.5 - r * width * 0.5, at + d * length * 0.5 - r * width * 0.5,
		at + d * length * 0.5 + r * width * 0.5, at - d * length * 0.5 + r * width * 0.5, tint)


## Crossing, stop line and the light or sign of one arm.
func _approach(center: Vector3, joint: Network.Joint, arm: Array, d: Vector3, r: Vector3, trim: float) -> void:
	var link := net.links[arm[0]]
	if link.length < trim + 14.0 or link.kind == Plan.DIRT:
		return
	var arrives: bool = not link.one_way or arm[1]
	var line := trim + 1.0
	if _paved(arm) and joint.arms.size() > 2:
		var count := int(link.half / 0.95)
		for k in count:
			_bar(center + d * (trim + 2.9) + r * ((k - (count - 1) * 0.5) * 1.88) + U * 0.022, d, r, 3.0, 0.9, WHITE)
		line = trim + 5.4
	if not arrives:
		return
	var inner := 0.4 if not link.one_way else -link.half + 0.8
	var near_side := -(inner + link.half - 0.6) * 0.5 if not link.one_way else 0.0
	var wide := link.half - 1.0 if not link.one_way else link.half * 2.0 - 1.6
	var foot := center + d * (trim + 1.2) - r * (link.half + 1.0) + U * 0.1
	if joint.signal_on:
		_bar(center + d * line + r * near_side + U * 0.022, d, r, 0.45, wide, WHITE)
		_signal(foot, d, r, link.half + 0.6)
		return
	var top := 0
	for other: Array in joint.arms:
		top = maxi(top, net.links[other[0]].priority)
	if link.priority >= top and joint.arms.size() == 3:
		return
	if link.id in joint.halt:
		_bar(center + d * line + r * near_side + U * 0.022, d, r, 0.5, wide, WHITE)
		stone.box(foot + U * 1.2, Vector3(0.1, 2.6, 0.1), STEEL)
		_octagon(foot + U * 2.6 + d * 0.08, r, 0.62, WHITE)
		_octagon(foot + U * 2.6 + d * 0.1, r, 0.56, Color("c5302b"))
		_letters(foot + U * 2.6 + d * 0.12, r, 0.92)
		return
	# Give way: a dashed line and a triangular sign.
	var teeth := maxi(2, int(wide / 1.2))
	for k in teeth:
		_bar(center + d * line + r * (near_side + ((k + 0.5) / teeth - 0.5) * wide) + U * 0.022, d, r, 0.5, 0.65, WHITE)
	stone.box(foot + U * 1.2, Vector3(0.1, 2.6, 0.1), STEEL)
	var mid := foot + U * 2.7 + d * 0.08
	paint.triangle(mid + r * 0.55 + U * 0.4, mid - r * 0.55 + U * 0.4, mid - U * 0.55, Color("e0463c"))
	paint.triangle(mid + r * 0.34 + U * 0.28 + d * 0.02, mid - r * 0.34 + U * 0.28 + d * 0.02, mid - U * 0.3 + d * 0.02, WHITE)


func _octagon(mid: Vector3, r: Vector3, radius: float, tint: Color) -> void:
	for k in 8:
		var a := (k + 0.5) * TAU / 8.0
		var b := a + TAU / 8.0
		var p := mid + r * cos(a) * radius + U * sin(a) * radius
		var q := mid + r * cos(b) * radius + U * sin(b) * radius
		paint.triangle(mid, q, p, tint)


## STOP, drawn from bars on a 3 x 5 grid.
func _letters(mid: Vector3, r: Vector3, width: float) -> void:
	const BARS := [
		# x, y, width and height in cells, from the lower left corner of the word
		[0, 0, 3, 1], [0, 2, 3, 1], [0, 4, 3, 1], [0, 3, 1, 1], [2, 1, 1, 1],
		[4, 4, 3, 1], [5, 0, 1, 4],
		[8, 0, 3, 1], [8, 4, 3, 1], [8, 1, 1, 3], [10, 1, 1, 3],
		[12, 0, 1, 5], [13, 4, 2, 1], [13, 2, 2, 1], [14, 3, 1, 1],
	]
	var cell := width / 15.0
	# Seen by somebody arriving, left is towards +r.
	var from := mid + r * width * 0.5 - U * cell * 2.5
	for bar: Array in BARS:
		var a: Vector3 = from - r * cell * bar[0] + U * cell * bar[1]
		var b: Vector3 = a - r * cell * bar[2]
		var up: Vector3 = U * cell * bar[3]
		paint.quad(a, a + up, b + up, b, WHITE)


func _signal(foot: Vector3, f: Vector3, s: Vector3, reach: float) -> void:
	var pole := foot + U * 6.4
	var lens := pole + s * reach - U * 0.77
	stone.box(foot + U * 0.5, Vector3(0.44, 1.0, 0.44), Color("344050"))
	stone.box(foot + U * 3.7, Vector3(0.2, 5.6, 0.2), Color("69788d"))
	stone.beam(pole, pole + s * (reach + 0.5), 0.2, 0.2, Color("344050"))
	stone.beam(lens - U * 0.85, lens + U * 0.85, 0.74, 0.42, Color("344050"))
	var axis := 0 if absf(f.z) > absf(f.x) else 1
	var face := lens + f * 0.42
	for i in 2:
		var at := face + U * (0.45 if i == 0 else -0.45)
		var w := s * 0.2
		lenses[axis * 2 + i].quad(at - w - U * 0.16, at - w + U * 0.16, at + w + U * 0.16, at + w - U * 0.16,
			Color("ff472b") if i == 0 else Color("54f3ba"))


## The island of a roundabout and the give-way lines of its arms.
func circle(info: Dictionary) -> void:
	var center := Vector3(info.pos.x, info.height, info.pos.y)
	var radius: float = info.radius - 7.0
	var steps := 24
	for i in steps:
		var u := Vector3(cos(TAU * i / steps), 0, sin(TAU * i / steps))
		var v := Vector3(cos(TAU * (i + 1) / steps), 0, sin(TAU * (i + 1) / steps))
		stone.quad(center + u * radius - U * 0.05, center + v * radius - U * 0.05, center + v * radius + U * 0.22, center + u * radius + U * 0.22, KERB)
		stone.top(center + u * radius + U * 0.22, center + v * radius + U * 0.22, center + v * (radius - 1.6) + U * 0.24, center + u * (radius - 1.6) + U * 0.24, Color("a9907e"))
		stone.top(center + u * (radius - 1.6) + U * 0.24, center + v * (radius - 1.6) + U * 0.24,
			center + v * radius * 0.35 + U * 1.5, center + u * radius * 0.35 + U * 1.5, Color("5d9a5b"))
		_up(stone, center + U * 1.6, center + u * radius * 0.35 + U * 1.5, center + v * radius * 0.35 + U * 1.5, Color("68a463"))
	for joint in net.joints:
		if joint.kind != Network.CIRCLE or joint.key != info.key:
			continue
		for arm: Array in joint.arms:
			var link := net.links[arm[0]]
			if link.kind == Plan.ROUNDABOUT or link.one_way and not arm[1]:
				continue
			var d := _out(arm)
			var r := Vector3(-d.z, 0, d.x)
			var wide := link.half - 1.0 if not link.one_way else link.half * 2.0 - 1.6
			var mid := -link.half * 0.5 if not link.one_way else 0.0
			var teeth := maxi(2, int(wide / 1.3))
			var from := Vector3(joint.pos.x, joint.height, joint.pos.y) + d * 8.2
			for k in teeth:
				_bar(from + r * (mid + ((k + 0.5) / teeth - 0.5) * wide) + U * 0.0, d, r, 0.55, 0.7, WHITE)


## A car park: paving, bays and a kerb all round, over a rectangle.
func lot(link: Network.Link) -> void:
	var a := net.points[link.first]
	var b := net.points[link.first + link.count - 1]
	var h := net.heights[link.first]
	var f2 := net.dirs[link.first + link.count - 2]
	var f := Vector3(f2.x, 0, f2.y)
	var s := Vector3(-f.z, 0, f.x)
	var mid2 := (a + b) * 0.5
	var mid := Vector3(mid2.x, h - 0.03, mid2.y)
	# The capsule's round ends are squared off with planted corners.
	var long := a.distance_to(b) * 0.5 + link.half
	var w := link.half
	for k in 6:
		var u := lerpf(-long, long, k / 6.0)
		var v := lerpf(-long, long, (k + 1) / 6.0)
		asphalt.top(mid + f * u - s * w, mid + f * u + s * w, mid + f * v + s * w, mid + f * v - s * w, TAR if k % 2 == 0 else Color("545b6c"))
	var straight := a.distance_to(b) * 0.5
	for ex: float in [-1.0, 1.0]:
		for ez: float in [-1.0, 1.0]:
			# Fill outside the arc of the capsule: that corner cannot be driven on.
			var hub := mid + f * straight * ex
			var last := hub + s * w * ez
			var corner := mid + f * long * ex + s * w * ez
			for k in 6:
				var angle := (k + 1) * PI / 12.0
				var next := hub + s * (w * cos(angle) * ez) + f * (w * sin(angle) * ex)
				_up(stone, corner + U * 0.3, last + U * 0.3, next + U * 0.3, Color("6f9a62"))
				stone.quad(last - U * 0.1, next - U * 0.1, next + U * 0.3, last + U * 0.3, KERB)
				last = next
	var rows := int((w * 2.0 - 8.0) / 17.0)
	for row in rows:
		var offset := (row - (rows - 1) * 0.5) * 17.0
		var bays := int((straight * 2.0 + w * 0.9) / 2.8)
		for k in bays + 1:
			var along := (k - bays * 0.5) * 2.8
			_bar(mid + f * along + s * offset + U * 0.03, f, s, 0.12, 10.4, WHITE)
		_bar(mid + s * offset + U * 0.03, f, s, bays * 2.8, 0.12, WHITE)
	for ex: float in [-1.0, 1.0]:
		posts.append([mid + f * straight * 0.8 * ex + s * (w - 0.4) - U * 0.1, atan2(-s.x, -s.z)])
		posts.append([mid + f * straight * 0.8 * ex - s * (w - 0.4) - U * 0.1, atan2(s.x, s.z)])


## The thin underside of a ramp in a building.
func _under(i: int, link: Network.Link, t0: float, t1: float) -> void:
	var w := link.half + 0.36
	stone.quad(_p(i, t0, -w, -0.4), _p(i, t1, -w, -0.4), _p(i, t1, w, -0.4), _p(i, t0, w, -0.4), Color("8f9499"))
	for side: float in [-1.0, 1.0]:
		stone.quad(_p(i, t0, side * w, 0.0), _p(i, t1, side * w, 0.0), _p(i, t1, side * w, -0.4), _p(i, t0, side * w, -0.4), CONCRETE)


## One floor of a multi-storey car park: slab, parapets, bays, columns and lights.
func storey(link: Network.Link) -> void:
	var a := net.points[link.first]
	var b := net.points[link.first + link.count - 1]
	var h := net.heights[link.first]
	var f2 := a.direction_to(b)
	var f := Vector3(f2.x, 0, f2.y)
	var s := Vector3(-f.z, 0, f.x)
	var straight := a.distance_to(b) * 0.5
	var w := link.half
	var long := straight + w
	var mid := Vector3((a.x + b.x) * 0.5, h, (a.y + b.y) * 0.5)
	var rise: float = Plan.GARAGES[0].rise
	var code: Color = [GOLD, Color("48c7b8"), Color("e8674a"), Color("5b9be0")][link.garage % 4]
	for k in 8:
		var u := lerpf(-long, long, k / 8.0)
		var v := lerpf(-long, long, (k + 1) / 8.0)
		asphalt.top(mid + f * u - s * w - U * 0.03, mid + f * u + s * w - U * 0.03, mid + f * v + s * w - U * 0.03, mid + f * v - s * w - U * 0.03, TAR if k % 2 == 0 else Color("545b6c"))
		if link.garage > 0:
			stone.quad(mid + f * u - s * w - U * 0.45, mid + f * v - s * w - U * 0.45, mid + f * v + s * w - U * 0.45, mid + f * u + s * w - U * 0.45, Color("8f9499"))
	for side: float in [-1.0, 1.0]:
		# Long parapets, with the colour of the floor on their inside.
		var near := mid + s * side * (w + 0.02)
		stone.box(near + s * side * 0.17 + U * 0.27, Vector3(absf(s.x) * 0.34 + absf(f.x) * long * 2.0, 1.44, absf(s.z) * 0.34 + absf(f.z) * long * 2.0), CONCRETE)
		paint.quad(near - f * straight - s * side * 0.03 + U * 0.62, near + f * straight - s * side * 0.03 + U * 0.62, near + f * straight - s * side * 0.03 + U * 0.86, near - f * straight - s * side * 0.03 + U * 0.86, code)
		for k in 7:
			var foot := mid + f * (k - 3) * (straight / 3.0 + 4.0) + s * side * (w + 0.7)
			if link.roofed:
				stone.beam(foot + U * rise * 0.5, foot + U * rise * 0.5 + f * 0.01, 0.8, rise + 0.2, CONCRETE)
				if side > 0.0:
					# The outer row carries the ramps.
					var outer := foot + s * (Network.RAMP_HALF * 2.0 + 2.9)
					stone.beam(outer + U * rise * 0.5, outer + U * rise * 0.5 + f * 0.01, 0.7, rise + 0.2, CONCRETE)
		# Bays along both sides, leaving a wide aisle.
		var bays := int(straight * 2.0 / 2.8)
		for k in bays + 1:
			_bar(mid + f * (k - bays * 0.5) * 2.8 + s * side * (w - 2.9) + U * 0.03, f, s, 0.12, 5.2, WHITE)
	for ex: float in [-1.0, 1.0]:
		var hub := mid + f * straight * ex
		# The street comes in below, ramps above; the last floor has no way up.
		var open := 5.2 if ex > 0.0 and link.garage < Plan.GARAGES[0].levels - 1 or ex < 0.0 and link.garage > 0 else (7.4 if ex < 0.0 else 0.0)
		var limit := acos(open / w)
		for ez: float in [-1.0, 1.0]:
			var corner := mid + f * long * ex + s * w * ez
			var last := hub + s * w * ez
			for k in 6:
				var angle := limit * (k + 1) / 6.0
				var next := hub + s * (w * cos(angle) * ez) + f * (w * sin(angle) * ex)
				_up(stone, corner + U, last + U, next + U, CONCRETE.lightened(0.06))
				stone.quad(last - U * 0.1, next - U * 0.1, next + U, last + U, CONCRETE)
				last = next
			var end := hub + f * w * ex + s * open * ez
			_up(stone, corner + U, last + U, end + U, CONCRETE.lightened(0.06))
			stone.quad(last - U * 0.1, end - U * 0.1, end + U, last + U, CONCRETE)
			stone.quad(corner - U * 0.45, end - U * 0.45, end + U, corner + U, CONCRETE.darkened(0.06))
	# Arrows to the way up, and light from the floor above.
	for k in 3:
		var tip := mid + f * (k - 1) * straight * 0.6 + s * 3.0 + U * 0.03
		paint.triangle(tip + f * 1.6, tip - f * 0.6 + s * 0.8, tip - f * 0.6 - s * 0.8, code)
		_bar(tip - f * 1.8, f, s, 2.4, 0.3, code)
	if link.roofed:
		for k in 5:
			for side: float in [-1.0, 1.0]:
				lamps.box(mid + f * (k - 2) * straight * 0.5 + s * side * 6.5 + U * (rise - 0.55), Vector3(absf(f.x) * 3.0 + 0.3, 0.1, absf(f.z) * 3.0 + 0.3), Color("ffe9c4"))
	else:
		for ex: float in [-0.7, 0.7]:
			posts.append([mid + f * straight * ex + s * (w - 0.1) - U * 0.1, atan2(-s.x, -s.z)])


## One plain ribbon per segment, for chunks in the distance.
func far(i: int) -> void:
	var link := net.links[net.owner[i]]
	if net.decks[i] == Network.TUNNEL:
		return
	var tint := DIRT if link.kind == Plan.DIRT else TAR
	var w := link.half
	stone.top(_p(i, 0, -w, 0.1), _p(i, 0, w, 0.1), _p(i, 1, w, 0.1), _p(i, 1, -w, 0.1), tint)
	if link.kind in [Plan.STREET, Plan.AVENUE]:
		for side: float in [-1.0, 1.0]:
			_strip(stone, i, 0, 1, side * w, side * (w + WALK), 0.16, STONE)
	if link.stone and net.decks[i] == Network.BRIDGE:
		if Arches.begins(net, i): Arches.new(net, terrain, stone).build(i, false)
	elif net.decks[i] in [Network.BRIDGE, Network.FRAME]:
		for side: float in [-1.0, 1.0]:
			stone.quad(_p(i, 0, side * w, 1.0), _p(i, 1, side * w, 1.0), _p(i, 1, side * w, -1.7), _p(i, 0, side * w, -1.7), CONCRETE)
		if i % 2 == 0 and net.decks[i] == Network.BRIDGE:
			var p := _p(i, 0, 0)
			var ground := terrain.height(Vector2(p.x, p.z))
			if p.y - ground > 5.0 and net.clearance(Vector2(p.x, p.z), link.id) > 3.0:
				stone.beam(Vector3(p.x, ground - 1, p.z), p - U, 5.0, 1.7, CONCRETE)
