extends RefCounted
## What stands where on Badinan Coast. world/lots.gd reads this after the older map has
## its plots, so nothing there moves. Read-only once the map is planned.

const Plan = preload("res://world/plan.gd")
const Signs = preload("res://world/signs.gd")

## Kind, middle, half size, heading in degrees (local +Z), and a level where the
## ground under it does not decide. Heading 0 looks south, 180 north, -90 west, 90 east.
const PLACES := [
	# The town
	["great_mosque", Vector2(3032, 1963), Vector2(36, 40), 0.0],
	["qaysari", Vector2(3187, 2071), Vector2(44, 33), 180.0],
	["market", Vector2(3187, 2141), Vector2(58, 26), 0.0],
	["khan", Vector2(3187, 2223), Vector2(40, 32), 0.0],
	["bus_station", Vector2(2765, 1950), Vector2(27, 20), 90.0],
	["sports_field", Vector2(2761, 1850), Vector2(40, 24), 90.0],
	["town_hall", Vector2(3032, 1868), Vector2(38, 24), 180.0],
	["town_school", Vector2(3030, 1787), Vector2(38, 20), 180.0],
	["town_hospital", Vector2(3187, 1787), Vector2(36, 20), 180.0],
	# Along the river, between the bridges
	["corniche", Vector2(3522, 1938), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 1984), Vector2(23, 20), -90.0],
	["corniche_tea", Vector2(3522, 2062), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 2108), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 2154), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 2200), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 2312), Vector2(23, 20), -90.0],
	["corniche_tea", Vector2(3522, 2358), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 2404), Vector2(23, 20), -90.0],
	["corniche", Vector2(3522, 2450), Vector2(23, 20), -90.0],
	["mill", Vector2(3616, 2062), Vector2(13, 11), 90.0],
	# The old town on its rock
	["castle", Vector2(3852, 2163), Vector2(34, 18), 180.0],
	["old_mosque", Vector2(3854, 2068), Vector2(14, 16), 90.0],
	["spring_square", Vector2(3854, 2034), Vector2(10, 9), 90.0],
	["tea_house", Vector2(3854, 2101), Vector2(10, 10), 0.0],
	# Mountain, dam and gorge
	["view_zawa", Vector2(3091, 1361), Vector2(12, 10), 180.0],
	["view_dam", Vector2(3762, 1418), Vector2(12, 9), -235.0],
	["view_gorge", Vector2(3604.5, 1634), Vector2(8, 8), 90.0],
	["intake", Vector2(3588, 1442), Vector2(5, 5), 0.0, 60.0],
	["reservoir", Vector2(3630, 1360), Vector2(4, 4), 0.0, 60.0],
	["dam", Vector2(3615.8, 1534.7), Vector2(95, 57), 191.6, 65.7],
	# The sea front
	["promenade", Vector2(2872, 2592), Vector2(24, 11), 180.0],
	["promenade", Vector2(2924, 2592), Vector2(24, 11), 180.0],
	["promenade", Vector2(2976, 2592), Vector2(24, 11), 180.0],
	["promenade", Vector2(3028, 2592), Vector2(24, 11), 180.0],
	["promenade", Vector2(3080, 2591), Vector2(24, 11), 180.0],
	["promenade", Vector2(3132, 2590), Vector2(24, 11), 180.0],
	["promenade", Vector2(3184, 2589), Vector2(24, 11), 180.0],
	["promenade", Vector2(3236, 2588), Vector2(24, 11), 180.0],
	["promenade", Vector2(3288, 2587), Vector2(24, 11), 180.0],
	["beach", Vector2(2950, 2632), Vector2(38, 22), 180.0],
	["beach", Vector2(3160, 2626), Vector2(38, 22), 180.0],
	["fishing_quay", Vector2(3860, 2813), Vector2(34, 22), 200.0, -1.6],
	["town_school", Vector2(4702.5, 2230.5), Vector2(38, 20), 180.0],
	["promenade", Vector2(4674, 2663), Vector2(24, 11), 180.0],
	["promenade", Vector2(4726, 2663), Vector2(24, 11), 180.0],
	["promenade", Vector2(4778, 2663), Vector2(24, 11), 180.0],
	["promenade", Vector2(4830, 2663), Vector2(24, 11), 180.0],
	["promenade", Vector2(4882, 2663), Vector2(24, 11), 180.0],
	["view_gara", Vector2(4523.5, 1722), Vector2(12, 10), -160.7],
	["fish_hall", Vector2(3905, 2728), Vector2(15, 9), -30.0],
	["lighthouse", Vector2(4240, 3040), Vector2(8, 8), 0.0],
	# The welcome arches: a post with the beam, then the post it rests on
	["welcome_arch", Vector2(2772, 2002), Vector2(1.4, 1.4), 0.0],
	["welcome_post", Vector2(2772, 2038), Vector2(1.4, 1.4), 0.0],
	["welcome_stone", Vector2(2908, 2042.6), Vector2(5, 1.4), -90.0],
	["gate_arch", Vector2(3938, 1986), Vector2(3.0, 3.0), 0.0],
	["gate_tower", Vector2(3938, 2010.5), Vector2(3.0, 3.0), 180.0],
]

## Boards over the right-hand verge: a point on the road, the way a driver goes past it,
## and up to three rows of [text, arrow] (-1 left, 0 ahead, 1 right, 2 no arrow).
const SIGNS := [
	[Vector2(2640, 1700), Vector2(0, 1), [["welcome", 2], ["centre", 0]]],
	[Vector2(2660, 1990), Vector2(0, 1), [["centre", 0], ["bazaar", 0], ["beach", 1]]],
	[Vector2(2640, 1830), Vector2(0, -1), [["airport", 0], ["goodbye", 2]]],
	[Vector2(3062, 2020), Vector2(1, 0), [["delal", 0], ["zawa", -1], ["beach", 1]]],
	[Vector2(3165, 2020), Vector2(-1, 0), [["airport", 0], ["zawa", 1], ["beach", -1]]],
	[Vector2(3380, 2020), Vector2(1, 0), [["delal", 0], ["old_town", 0], ["harbour", 1]]],
	[Vector2(3110, 1880), Vector2(0, -1), [["zawa", 0], ["dam", 0], ["akre", 1]]],
	[Vector2(3110, 1700), Vector2(0, -1), [["zawa", 0], ["slow", 2]]],
	[Vector2(3060, 1599), Vector2(-1, 0), [["bend", 2], ["slow", 2]]],
	[Vector2(2900, 1596), Vector2(1, 0), [["semel", 0], ["centre", 0]]],
	[Vector2(3090, 1492), Vector2(1, 0), [["rocks", 2]]],
	[Vector2(3100, 1408), Vector2(-1, 0), [["bend", 2]]],
	[Vector2(3000, 1305), Vector2(1, 0), [["zawa", 0], ["view", 1]]],
	[Vector2(3330, 1262), Vector2(1, 0), [["dam", 0], ["amedi", 0]]],
	[Vector2(3492, 1492), Vector2(1, 0), [["dam", 2]]],
	[Vector2(3722, 1450), Vector2(1, 0), [["amedi", 1], ["bamarni", 1]]],
	[Vector2(3874, 1740), Vector2(0, 1), [["old_town", 1], ["zakho", 1]]],
	[Vector2(3645, 2050), Vector2(0, -1), [["delal", -1], ["sulav", 0], ["centre", -1]]],
	[Vector2(3646, 1960), Vector2(0, -1), [["sulav", 0], ["rocks", 2]]],
	[Vector2(3490, 2283), Vector2(0, -1), [["delal", 1], ["bazaar", -1]]],
	[Vector2(3420, 2552), Vector2(1, 0), [["harbour", 0], ["lighthouse", 0], ["old_town", 0]]],
	[Vector2(2960, 2556), Vector2(1, 0), [["beach", 1], ["harbour", 0]]],
	[Vector2(3340, 2553), Vector2(-1, 0), [["duhok", 0], ["centre", 1]]],
	[Vector2(3760, 2540), Vector2(1, 1), [["lighthouse", 0], ["harbour", 1]]],
	[Vector2(4160, 2790), Vector2(1, 1), [["lighthouse", 1], ["akre", 0]]],
	[Vector2(4000, 2140), Vector2(0, -1), [["castle", -1], ["old_town", -1], ["shiladze", 0]]],
	[Vector2(3880, 2410), Vector2(1, -1), [["old_town", 0], ["castle", 0]]],
	[Vector2(3230, 1830), Vector2(1, 0), [["children_go", 2], ["slow", 2]]],
	[Vector2(2722, 1810), Vector2(0, 1), [["batifa", 0], ["centre", -1]]],
	[Vector2(2850, 1745), Vector2(1, 0), [["zawa", -1], ["dam", -1]]],
	# The eastern loop
	[Vector2(4328, 2734), Vector2(50, -160), [["nizarke", 1], ["old_town", 0]]],
	[Vector2(4358, 2638), Vector2(-50, 160), [["nizarke", -1], ["lighthouse", 0]]],
	[Vector2(4480, 2648), Vector2(100, -85), [["nizarke", 0], ["malta", 0], ["gara", 0]]],
	[Vector2(4730, 2530), Vector2(-1, 0), [["lighthouse", 0], ["harbour", 0]]],
	[Vector2(4765, 2375), Vector2(0, -1), [["malta", 0], ["gara", 0]]],
	[Vector2(4782, 2040), Vector2(0, -1), [["gara", 0], ["bend", 2]]],
	[Vector2(4430, 1680), Vector2(200, -70), [["view", 1], ["malta", 0]]],
	[Vector2(3940, 1721), Vector2(-1, 0), [["dam", 1], ["old_town", -1]]],
]

## Rows along the roads: kind, half width, half depth, metres from the road edge, gap to
## the next, weight. As in world/lots.gd.
const TOWN := [["arcade", 10.0, 9.0, 3.2, 0.4, 9.0], ["arcade_wide", 15.0, 9.5, 3.2, 0.4, 6.0], ["bureau", 12.0, 11.0, 3.6, 2.0, 1.5],
	["tea_house", 10.0, 10.0, 3.2, 1.0, 1.5], ["spring_square", 9.0, 9.0, 3.2, 1.0, 1.0]]
const SIDE := [["stone_house", 8.0, 10.0, 3.3, 0.4, 7.0], ["stone_house_wide", 11.0, 10.0, 3.3, 0.4, 5.0], ["arcade", 10.0, 9.0, 3.2, 0.6, 3.0],
	["workshop", 11.0, 10.0, 3.3, 1.5, 2.2], ["spring_square", 9.0, 9.0, 3.3, 1.0, 0.6]]
const HILL := [["stone_house", 8.0, 10.0, 3.3, 0.6, 8.0], ["stone_house_wide", 11.0, 10.0, 3.3, 0.6, 6.0], ["terraces", 13.0, 10.0, 4.0, 1.0, 1.0], ["tea_house", 10.0, 10.0, 3.3, 1.0, 0.6]]
const SHORE := [["shore_flats", 12.0, 12.0, 3.3, 4.0, 5.0], ["stone_house_wide", 11.0, 10.0, 3.3, 1.5, 4.0], ["tea_house", 10.0, 10.0, 3.3, 1.5, 2.5], ["arcade", 10.0, 9.0, 3.2, 1.0, 1.5]]
# The newer, denser bazaar and the gardens above it
const NEW_TOWN := [["shop_tower", 11.0, 10.0, 3.2, 0.3, 9.0], ["gallery", 16.0, 11.0, 3.2, 0.5, 3.0], ["arcade_wide", 15.0, 9.5, 3.2, 0.4, 3.0], ["corner_flats", 9.0, 10.0, 3.2, 0.3, 5.0],
	["bureau", 12.0, 11.0, 3.6, 1.5, 1.5], ["tea_house", 10.0, 10.0, 3.2, 0.8, 1.0], ["spring_square", 9.0, 9.0, 3.2, 0.8, 0.8]]
const GARDENS := [["garden_house", 9.5, 11.0, 3.3, 1.0, 9.0], ["stone_house_wide", 11.0, 10.0, 3.3, 1.0, 4.0], ["stone_house", 8.0, 10.0, 3.3, 0.8, 3.0], ["spring_square", 9.0, 9.0, 3.3, 1.0, 0.5]]
const ROCK := [["lane_house", 7.0, 6.5, 3.2, 0.2, 9.0], ["lane_house", 5.6, 6.0, 3.2, 0.2, 5.0]]
const WILD := [["hill_farm", 13.0, 11.0, 7.0, 150.0, 3.0], ["terraces", 15.0, 11.0, 7.0, 60.0, 4.0], ["orchard", 20.0, 16.0, 8.0, 90.0, 1.5], ["thicket", 13.0, 12.0, 6.5, 24.0, 7.0]]


## What lines a road at this point, and how steep its plots may be.
static func rows(p: Vector2, style: int) -> Array:
	if p.x > 4560.0 and style in [Plan.MARKET, Plan.SUBURB]:
		return NEW_TOWN if style == Plan.MARKET else GARDENS
	if p.x > 3700.0 and style == Plan.MARKET:
		return ROCK
	match style:
		Plan.MARKET:
			# Shops in the middle, homes and workshops in the outer streets.
			return TOWN if absf(p.x - 3110.0) < 190.0 or absf(p.y - 2020.0) < 60.0 or p.x > 3440.0 else SIDE
		Plan.SUBURB: return HILL
		Plan.BEACH: return SHORE
		Plan.FARM: return WILD
	return []


static var _boards: Dictionary[Vector2i, Array] = {}


## Remember the texts of a board, by its plot.
static func post(p: Vector2, rows_of: Array) -> void:
	_boards[Vector2i((p * 10.0).round())] = rows_of


static func board_at(p: Vector2) -> Array:
	return _boards.get(Vector2i((p * 10.0).round()), [])


## The sign text that shows a street's own name, or "".
static func plate(title: String) -> String:
	for key: String in Signs.TABLE:
		if key.begins_with("st_") and Signs.TABLE[key][0] == title:
			return key
	return ""
