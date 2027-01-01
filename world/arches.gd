extends RefCounted
## Stone bridges: a humped road on arches of cut limestone, after the old bridge of
## Zakho. Drawn once for the whole bridge, by the square that holds its first span.

const Network = preload("res://world/network.gd")
const U := Vector3.UP
const LIME := Color("c9b68f")
const PALE := Color("d8c8a2")
const SHADE := Color("94835f")
const SETTS := Color("8f8571") # the paving
const PARAPET := 0.95
const SIDE := 0.55 # thickness of the parapet
const STEP := 1.6

var net: Network
var terrain
var stone
var _link: Network.Link
var _from := 0.0
var _to := 0.0


## True for the first segment of a bridge on this link.
static func begins(network: Network, i: int) -> bool:
	var link := network.links[network.owner[i]]
	return network.decks[i] == Network.BRIDGE and (i == link.first or network.decks[i - 1] != Network.BRIDGE)


func _init(network: Network, ground, batch) -> void:
	net = network
	terrain = ground
	stone = batch


func build(i: int, fine: bool) -> void:
	_link = net.links[net.owner[i]]
	_from = net.stations[i]
	var last := i
	while last + 1 < _link.first + _link.count - 1 and net.decks[last + 1] == Network.BRIDGE:
		last += 1
	_to = net.stations[last] + net.lens[last]
	var w := _link.half + SIDE
	# One great arch over the stream, smaller ones towards the banks.
	var mid := (_from + _to) * 0.5
	var openings := [[mid, 10.5]]
	for s: float in [-1.0, 1.0]:
		var at := mid + s * (10.5 + 3.0 + 5.4)
		for r: float in [5.4, 3.9, 2.8, 2.0]:
			if absf(at - mid) + r + 1.5 > (_to - _from) * 0.5:
				break
			openings.append([at, r])
			at += s * (r + 2.6 + r * 0.72)
	var step := STEP if fine else 4.0
	var n := maxi(4, ceili((_to - _from) / step))
	var low_last := _floor(_from, openings)
	for k in n:
		var a := lerpf(_from, _to, float(k) / n)
		var b := lerpf(_from, _to, float(k + 1) / n)
		var la := low_last
		var lb := _floor(b, openings)
		low_last = lb
		for s: float in [-1.0, 1.0]:
			var p := _at(a, s * w)
			var q := _at(b, s * w)
			# Spandrel from the arch or the river bed to the parapet.
			_face(Vector3(p.x, la, p.z), Vector3(q.x, lb, q.z), q + U * PARAPET, p + U * PARAPET, s, LIME if (k / 2) % 2 == 0 else LIME.darkened(0.035))
			if fine:
				var i0 := _at(a, s * _link.half)
				var i1 := _at(b, s * _link.half)
				_face(i0 - U * 0.1, i1 - U * 0.1, i1 + U * PARAPET, i0 + U * PARAPET, -s, PALE.darkened(0.08))
				stone.top(i0 + U * PARAPET, p + U * PARAPET, q + U * PARAPET, i1 + U * PARAPET, PALE)
				# A string course under the road.
				var o0 := _at(a, s * (w + 0.14)) - U * 0.25
				var o1 := _at(b, s * (w + 0.14)) - U * 0.25
				_face(o0 - U * 0.28, o1 - U * 0.28, o1, o0, s, PALE)
				stone.top(_at(a, s * w) - U * 0.25, o0, o1, _at(b, s * w) - U * 0.25, PALE)
		var left := _at(a, -w)
		var right := _at(a, w)
		var left2 := _at(b, -w)
		var right2 := _at(b, w)
		stone.quad(Vector3(left.x, la, left.z), Vector3(right.x, la, right.z), Vector3(right2.x, lb, right2.z), Vector3(left2.x, lb, left2.z), SHADE)
	if not fine:
		return
	# Cutwaters, and rings of pale voussoirs round the openings.
	for opening: Array in openings:
		for s: float in [-1.0, 1.0]:
			for k in 12:
				var t0 := -1.0 + k / 6.0
				var t1 := -1.0 + (k + 1) / 6.0
				var a: float = opening[0] + t0 * opening[1]
				var b: float = opening[0] + t1 * opening[1]
				var p := _at(a, s * (w + 0.07))
				var q := _at(b, s * (w + 0.07))
				var ya := _crown(a, opening)
				var yb := _crown(b, opening)
				var ring := 0.9 if opening[1] > 8.0 else 0.6
				_face(Vector3(p.x, ya, p.z), Vector3(q.x, yb, q.z), Vector3(q.x, yb + ring, q.z), Vector3(p.x, ya + ring, p.z), s, PALE if k % 2 else PALE.darkened(0.09))


## Height of the stone's underside at this station: an arch, or the bed of the river.
func _floor(s: float, openings: Array) -> float:
	for opening: Array in openings:
		if absf(s - opening[0]) < opening[1]:
			return _crown(s, opening)
	var p := _at(s, 0.0)
	return minf(terrain.height(Vector2(p.x, p.z)) - 1.5, -2.0)


func _crown(s: float, opening: Array) -> float:
	var r: float = opening[1]
	var t := clampf((s - opening[0]) / r, -1.0, 1.0)
	var top: float = _at(opening[0], 0.0).y - 1.3
	# Springing from just above the water, or lower for the small openings' sake.
	var foot := maxf(-1.2, top - r * 1.25)
	return foot + (top - foot) * pow(maxf(0.0, 1.0 - pow(absf(t), 1.9)), 0.56)


func _at(s: float, offset: float) -> Vector3:
	var place := net.along(_link, s)
	var side: Vector2 = net.sides[place[2]].normalized() * offset
	return Vector3(place[0].x + side.x, place[0].y, place[0].z + side.y)


## A wall between two stations, seen from the side "s" of the road.
func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, s: float, tint: Color) -> void:
	if s > 0.0: stone.quad(a, b, c, d, tint)
	else: stone.quad(b, a, d, c, tint)
