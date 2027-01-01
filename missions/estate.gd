extends "res://core/module.gd"
## Garages and businesses to claim, sights and districts to discover, and hidden
## tags to collect. Owned garages are starting points for free drive.
## Kept in profile.record("estate"); names are stored, never positions.

const Panels = preload("res://car_mesh.gd")
const Plan = preload("res://world/plan.gd")

## The first one is home. "at" is snapped to the closest road, and the
## building faces it from the side "side" points to.
const GARAGES := {
	"lockup": {"title": "Harbor Lockup", "at": Vector2(-480, 180), "side": Vector2(1, 0)},
	"eastgate": {"title": "Eastgate Works", "at": Vector2(900, -320), "side": Vector2(0, 1)},
	"linden": {"title": "Linden Park House", "at": Vector2(1550, 160), "side": Vector2(0, 1)},
	"hangar": {"title": "Hangar Nine", "at": Vector2(700, 1580), "side": Vector2(0, -1)},
	"lodge": {"title": "Corvus Lodge", "at": Vector2(1500, -880), "side": Vector2(0, 1)},
}
const BUSINESSES := {
	"fuel": {"title": "Quay Fuel Co.", "at": Vector2(240, 480), "side": Vector2(0, -1)},
	"body": {"title": "Center Bodyworks", "at": Vector2(100, 160), "side": Vector2(0, 1)},
	"sponsor": {"title": "Slipstream Studio", "at": Vector2(240, -160), "side": Vector2(0, 1)},
}
## title, point, how close counts
const SIGHTS := {
	"wheel": ["The Harbor Wheel", Vector2(-480, 105), 60.0],
	"skyline": ["Skyline Bridge", Vector2(0, -760), 160.0],
	"cranes": ["Pier 07 Cranes", Vector2(-480, 396), 50.0],
	"junction": ["Azure Parkway Interchange", Vector2(800, 0), 90.0],
	"mall": ["Linden Mall", Vector2(1010, 62), 70.0],
	"yard": ["Freight Yard", Vector2(-1146, 890), 60.0],
	"promenade": ["South Promenade", Vector2(-540, 2620), 70.0],
	"airfield": ["Azure Airfield", Vector2(1100, 1640), 90.0],
	"circuit": ["Vale Circuit Grid", Vector2(1560, 1000), 70.0],
	"windmills": ["Windmill Track", Vector2(2780, -620), 90.0],
	"barn": ["Greenfield Barn", Vector2(2560, 520), 80.0],
	"tunnel": ["Corvus Tunnel", Vector2(200, -1420), 90.0],
	"lookout": ["Corvus Lookout", Vector2(1860, -1930), 60.0],
	"cape": ["Cape Lookout", Vector2(-780, -1172), 60.0],
	# Badinan Coast
	"coast_mosque": ["Great Mosque", Vector2(3032, 2020), 50.0],
	"coast_bazaar": ["Covered Bazaar", Vector2(3187, 2020), 50.0],
	"coast_bridge": ["Delal Bridge", Vector2(3568, 2020), 45.0],
	"coast_castle": ["Bahdinan Castle", Vector2(3854, 2135), 60.0],
	"coast_dam": ["Khabur Dam", Vector2(3600, 1470), 80.0],
	"coast_summit": ["Mount Zawa", Vector2(3090, 1290), 60.0],
	"coast_gorge": ["Sulav Gorge", Vector2(3630, 1660), 60.0],
	"coast_harbour": ["Fishermen's Harbour", Vector2(3850, 2732), 60.0],
	"coast_light": ["Headland Lighthouse", Vector2(4238, 2960), 60.0],
	"coast_nizarke": ["Nizarke Bazaar", Vector2(4765, 2530), 50.0],
	"coast_gara": ["Mount Gara", Vector2(4500, 1655), 60.0],
}
## Hidden tags, snapped to the closest road.
const TAGS: PackedVector2Array = [
	Vector2(-240, -160), Vector2(80, 320), Vector2(400, -160), Vector2(-160, 80), Vector2(320, 80), Vector2(-400, 0),
	Vector2(1120, -500), Vector2(1700, -80), Vector2(1100, 560), Vector2(1250, 820), Vector2(1960, 640), Vector2(330, 1250),
	Vector2(-800, 760), Vector2(-660, 1150), Vector2(-1190, 1150), Vector2(-1060, 1800), Vector2(-1000, 2620), Vector2(-420, 2400),
	Vector2(0, 2600), Vector2(380, 2540), Vector2(2430, 2100), Vector2(2480, 1430), Vector2(1880, 800), Vector2(2020, 1190),
	Vector2(3180, 260), Vector2(2380, 240), Vector2(3080, -360), Vector2(1950, -900), Vector2(1595, -1180), Vector2(1390, -1730),
	Vector2(1440, -2130), Vector2(700, -1840), Vector2(-120, -2040), Vector2(-380, -1900), Vector2(610, -800), Vector2(-580, -1200),
	# Badinan Coast
	Vector2(2955, 2200), Vector2(3265, 1870), Vector2(2722, 1850), Vector2(3000, 1652), Vector2(3180, 2400), Vector2(3806, 2040),
	Vector2(2900, 1400), Vector2(3440, 1290), Vector2(3640, 1850), Vector2(4370, 2600), Vector2(3820, 2700), Vector2(3880, 1780),
	Vector2(4692, 2475), Vector2(4890, 2230), Vector2(4685, 1825), Vector2(4070, 1750),
]
const SIGHT_XP := 100
const DISTRICT_XP := 60
const TAG_XP := 40
const TAG_REACH := 5.0
const NEAR := 11.0 # metres from the kerb in which a property can be used

var here := "" # property the car is standing at
var _spots := {} # property: {kerb, yaw, road, height}
var _tags := PackedVector3Array()
var _nodes: Array[MeshInstance3D] = []
var _shown := PackedInt32Array()
var _check := 0.0
var _glow: StandardMaterial3D


func setup(owner) -> void:
	game = owner
	_tidy()
	_glow = StandardMaterial3D.new()
	_glow.vertex_color_use_as_albedo = true
	_glow.vertex_color_is_srgb = true
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var solid := _glow.duplicate()
	solid.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var meshes := {}
	for id: String in properties():
		var place := of(id)
		var kind := "garage" if GARAGES.has(id) else "business"
		if not meshes.has(kind): meshes[kind] = _sign(Color("52d8ff") if kind == "garage" else Color("ffc247"), solid)
		var node := MeshInstance3D.new()
		node.mesh = meshes[kind]
		_spots[id] = _spot(place.at, place.side)
		node.position = _spots[id].stand
		node.rotation.y = _spots[id].yaw
		node.visibility_range_end = 380.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	for p in TAGS:
		var on: Vector2 = game.roads.closest(p)
		_tags.append(Vector3(on.x, game.roads.altitude(on), on.y))
	var emblem := _emblem()
	for i in 3:
		var node := MeshInstance3D.new()
		node.mesh = emblem
		node.visible = false
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_nodes.append(node)


## Every property id, garages first.
static func properties() -> Array:
	return GARAGES.keys() + BUSINESSES.keys()


static func of(id: String) -> Dictionary:
	return GARAGES[id] if GARAGES.has(id) else BUSINESSES[id]


func _spot(p: Vector2, side: Vector2) -> Dictionary:
	var road: Vector2 = game.roads.closest(p)
	var id: int = game.roads.segment_at(road)
	var way: Vector2 = game.roads.direction_of(id)
	var out := Vector2(-way.y, way.x)
	if out.dot(side) < 0.0: out = -out
	var kerb: Vector2 = road + out * game.roads.half_width(id)
	var stand := kerb + out * 1.6
	return {"road": road, "kerb": kerb, "way": way, "out": out, "half": game.roads.half_width(id),
		"stand": Vector3(stand.x, game.roads.altitude(road), stand.y), "yaw": atan2(out.x, out.y)}


# --- The record -------------------------------------------------------------

func book() -> Dictionary:
	return game.profile.record("estate")


## Damaged or hand-edited entries are dropped; the rest of the record is kept.
func _tidy() -> void:
	var record := book()
	for list: String in ["owned", "sights", "districts", "tags"]:
		var kept := []
		if record.get(list) is Array:
			for item: Variant in record[list]:
				if item is String and item not in kept: kept.append(item)
		record[list] = kept


func owns(id: String) -> bool:
	return id == "lockup" or id in book().owned


## Claims a property once. "" on success, otherwise the reason.
func claim(id: String) -> String:
	if id not in properties(): return "Unknown property"
	if owns(id): return "Already yours"
	book().owned.append(id)
	_count()
	game.profile.save()
	return ""


## Free drive starts from an owned garage. False while an event or a chase runs.
func travel(id: String) -> bool:
	if not GARAGES.has(id) or not owns(id) or game.mode != "free" or game.traffic.heat > 0:
		return false
	if game.game_state != "drive":
		game.start_mode("free")
	var spot: Dictionary = _spots[id]
	# In the kerb lane, on the side that drives the right way.
	var lane: Vector2 = spot.road + spot.out * (spot.half - 4.0 if spot.half > 8.0 else 2.6)
	var forward := Vector2(spot.out.y, -spot.out.x)
	game.player.teleport(lane, atan2(-forward.x, -forward.y))
	return true


func _count() -> void:
	var stats: Dictionary = game.profile.record("stats")
	stats.properties = book().owned.size()
	stats.sights = book().sights.size()
	stats.tags = book().tags.size()


# --- Discovery --------------------------------------------------------------

func _find(list: String, id: String, title: String, text: String, xp: int) -> void:
	book()[list].append(id)
	_count()
	var career = game.module("career")
	if career:
		career.gain_xp(xp)
		career.notify(title, "%s   +%d XP" % [text, xp], "ice")
	else:
		game.toast("%s   /   %s" % [title, text], 3.0)


static func districts() -> Array:
	var names := ["Port Azure", "Sunset Bay", "North Heights", "Eastside", "South Quay", "Azure Ridge"]
	for entry: Array in Plan.DISTRICTS: names.append(entry[0])
	return names


func reset_drive() -> void:
	here = ""
	_check = 0.0
	for node in _nodes: node.visible = false
	_shown.clear()


func _roaming() -> bool:
	return game.mode == "free" and game.activity == null


func drive_step(dt: float) -> void:
	if not _roaming():
		here = ""
		return
	var p: Vector2 = game.player.pos
	for i in _shown:
		var tag := _tags[i]
		if Vector2(tag.x, tag.z).distance_squared_to(p) < TAG_REACH * TAG_REACH and absf(game.player.position.y - tag.y) < 4.0:
			_collect(i)
			break
	_check -= dt
	if _check > 0.0: return
	_check = 0.2
	here = ""
	if game.player.speed < 25.0:
		for id: String in _spots:
			if _spots[id].kerb.distance_squared_to(p) < NEAR * NEAR: here = id
	var area: String = game.roads.district(p)
	if area not in book().districts and area in districts():
		_find("districts", area, "NEW DISTRICT", area, DISTRICT_XP)
	for id: String in SIGHTS:
		var sight: Array = SIGHTS[id]
		if id not in book().sights and p.distance_squared_to(sight[1]) < sight[2] * sight[2]:
			_find("sights", id, "SIGHT FOUND   %d / %d" % [book().sights.size() + 1, SIGHTS.size()], sight[0], SIGHT_XP)
	_show_tags(p)


func _collect(i: int) -> void:
	var found: int = book().tags.size() + 1
	_find("tags", str(i), "ALPHA GO TAG   %d / %d" % [found, TAGS.size()], "Hidden tag" if found < TAGS.size() else "Every tag in the bay", TAG_XP)
	_check = 0.0
	_show_tags(game.player.pos)


## Only the nearest few exist as nodes.
func _show_tags(p: Vector2) -> void:
	var near := []
	for i in _tags.size():
		var d := Vector2(_tags[i].x, _tags[i].z).distance_squared_to(p)
		if d < 90000.0 and str(i) not in book().tags: near.append([d, i])
	near.sort()
	_shown.clear()
	for k in _nodes.size():
		_nodes[k].visible = k < near.size()
		if k < near.size():
			_shown.append(near[k][1])
			_nodes[k].position = _tags[near[k][1]] + Vector3.UP * 1.5


func frame(dt: float) -> void:
	for node in _nodes:
		if node.visible: node.rotation.y = fmod(node.rotation.y + dt * 1.8, TAU)


func state_changed(state: String) -> void:
	if state == "menu": reset_drive()


# --- HUD, map and the interact key ------------------------------------------

func _wants() -> bool:
	return not here.is_empty() and game.game_state == "drive" and _roaming() and game.traffic.heat == 0 and game.player.speed < 9.0


func action(name: String) -> bool:
	if name != "interact" or not _wants(): return false
	if owns(here):
		if not GARAGES.has(here): return false
		game.pause_drive()
		game.command("garage")
		return true
	var problem := claim(here)
	if problem.is_empty():
		game.effects.cue("notice")
		game.toast(of(here).title + " is yours", 3.0)
	else:
		game.toast(problem)
	return true


func places() -> Array:
	var list := []
	for id: String in _spots:
		list.append({"title": of(id).title, "kind": "garage" if GARAGES.has(id) else "business", "road": _spots[id].kerb, "side": Vector2.ZERO, "owned": owns(id)})
	return list


func hud(state: Dictionary) -> void:
	if _roaming(): state.places = state.get("places", []) + places()
	if not _wants() or not String(state.get("prompt", "")).is_empty(): return
	var place := of(here)
	var key: String = game.interface.action_name("interact")
	if not owns(here): state.prompt = "%s   Claim %s" % [key, place.title]
	elif GARAGES.has(here): state.prompt = "%s   Enter %s" % [key, place.title]


# --- Models -----------------------------------------------------------------

## A post with a lit house sign and a painted bay on the road before it.
func _sign(tint: Color, solid: Material) -> ArrayMesh:
	var s := Panels.new()
	var g := Panels.new()
	s.box(Vector3(0, 0.1, 0.9), Vector3(1.1, 0.2, 1.5), Color("59616f"))
	s.box(Vector3(0, 2.2, 0.9), Vector3(0.2, 4.2, 0.2), Color("c6cdd6"))
	# The board stands across the road's direction, so drivers see its face from both ways.
	s.box(Vector3(0, 4.6, 0.9), Vector3(0.24, 1.5, 2.5), Color("172238"))
	g.box(Vector3(0, 5.41, 0.9), Vector3(0.28, 0.1, 2.5), tint)
	# A roof and door: readable as "garage" from a moving car.
	for x: float in [-0.15, 0.15]:
		g.box(Vector3(x, 4.42, 0.9), Vector3(0.06, 0.62, 1.0), tint)
		g.box(Vector3(x, 4.84, 0.9), Vector3(0.06, 0.14, 1.35), tint)
		g.box(Vector3(x, 4.98, 0.9), Vector3(0.06, 0.14, 0.8), tint)
	var y := Vector3.UP * 0.03
	for x: float in [-3.5, 3.5]:
		g.strip(Vector3(x, 0, -2.0) + y, Vector3(x, 0, -5.4) + y, 0.18, Vector3.UP, tint)
	g.strip(Vector3(-3.5, 0, -2.0) + y, Vector3(3.5, 0, -2.0) + y, 0.18, Vector3.UP, tint)
	var mesh := s.mesh()
	g.add_surface(mesh)
	mesh.surface_set_material(0, solid)
	mesh.surface_set_material(1, _glow)
	return mesh


## Three slanted bars, as in the game's logo.
func _emblem() -> ArrayMesh:
	var g := Panels.new()
	for i in 3:
		var x := (i - 1) * 0.52
		for k in 6: # stacked blocks lean like the logo
			g.box(Vector3(x + (k - 2.5) * 0.09, (k - 2.5) * 0.24, 0), Vector3(0.3, 0.25, 0.14), Color("ff3527") if i < 2 else Color("f4f6fa"))
	var mesh := g.mesh()
	mesh.surface_set_material(0, _glow)
	return mesh
