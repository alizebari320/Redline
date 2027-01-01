extends RefCounted
## Named courses. Stops are places on public streets, snapped and joined through
## the road network at run time, so they survive new roads being added.
## "bridge" is the summit bridge. The first stop is the start.

const TABLE := {
	# Loops
	"downtown": {"title": "Downtown Loop", "loop": true, "stops": [Vector2(-160, 100), Vector2(-160, -160), Vector2(160, -160), Vector2(160, 160), Vector2(-160, 160)]},
	"harbor": {"title": "Harbor Circuit", "loop": true, "stops": [Vector2(-480, 200), Vector2(-480, -160), Vector2(-160, -160), Vector2(-160, 160), Vector2(-320, 160), Vector2(-320, 320), Vector2(-480, 320)]},
	"eastside": {"title": "Eastside Circuit", "loop": true, "stops": [Vector2(480, 200), Vector2(480, -320), Vector2(160, -320), Vector2(160, 0), Vector2(320, 0), Vector2(320, 320), Vector2(480, 320)]},
	"heights": {"title": "Heights Circuit", "loop": true, "stops": [Vector2(-320, -260), Vector2(-320, -480), Vector2(0, -480), Vector2(0, -320), Vector2(160, -320), Vector2(160, -160), Vector2(-320, -160)]},
	"quay": {"title": "Quay Kart Run", "loop": true, "stops": [Vector2(0, 400), Vector2(0, 160), Vector2(160, 160), Vector2(160, 320), Vector2(320, 320), Vector2(320, 480), Vector2(0, 480)]},
	"ring": {"title": "Coastal Ring", "loop": true, "stops": [Vector2(-480, 200), Vector2(-480, -480), Vector2(480, -480), Vector2(480, 480), Vector2(-480, 480)]},
	"grand": {"title": "Grand Tour", "loop": true, "stops": [Vector2(-480, 200), Vector2(-480, -480), "bridge", Vector2(480, -480), Vector2(480, 160), Vector2(0, 160), Vector2(0, 320), Vector2(-480, 320)]},
	"bazaar": {"title": "Bazaar Circuit", "loop": true, "stops": [Vector2(2990, 2020), Vector2(3265, 2020), Vector2(3265, 1906), Vector2(3490, 1906), Vector2(3490, 2257), Vector2(3265, 2270), Vector2(3110, 2270), Vector2(3110, 2134), Vector2(2955, 2134), Vector2(2955, 2020)]},
	# Point to point. The last metres are the braking area after the finish.
	"coast": {"title": "Coast Highway", "stops": [Vector2(-300, 480), Vector2(-480, 480), Vector2(-480, -480), Vector2(140, -480)]},
	"crosstown": {"title": "Crosstown Dash", "stops": [Vector2(-460, 320), Vector2(-160, 320), Vector2(-160, 0), Vector2(160, 0), Vector2(160, -320), Vector2(460, -320)]},
	"boardwalk": {"title": "Boardwalk Sprint", "stops": [Vector2(-480, 60), Vector2(-480, 480), Vector2(320, 480), Vector2(320, 100)]},
	"backstreets": {"title": "Backstreet Zigzag", "stops": [Vector2(320, 460), Vector2(320, 160), Vector2(160, 160), Vector2(160, -160), Vector2(0, -160), Vector2(0, -320), Vector2(-160, -320), Vector2(-160, -470)]},
	"market": {"title": "Market Street", "stops": [Vector2(460, 160), Vector2(0, 160), Vector2(0, -160), Vector2(-320, -160), Vector2(-320, 120)]},
	"descent": {"title": "East Descent", "stops": ["bridge", Vector2(480, -480), Vector2(480, 215)]},
	"west_descent": {"title": "West Descent", "stops": ["bridge", Vector2(-480, -480), Vector2(-480, 215)]},
	"summit": {"title": "Summit Attack", "stops": [Vector2(-480, -200), Vector2(-480, -480), "bridge", Vector2(480, -480), Vector2(480, -330)]},
	"shore": {"title": "Shore Sprint", "stops": [Vector2(3060, 2020), Vector2(2800, 2020), Vector2(2800, 2270), Vector2(3110, 2556), Vector2(3490, 2546), Vector2(3812, 2566), Vector2(4110, 2720), Vector2(4200, 2850), Vector2(4238, 2960)]},
	"zawa": {"title": "Zawa Hill Climb", "stops": [Vector2(3110, 1690), Vector2(3110, 1650), Vector2(2795, 1560), Vector2(3100, 1492), Vector2(3100, 1408), Vector2(2807, 1370), Vector2(3060, 1297), Vector2(3180, 1276)]},
	"gara": {"title": "Gara Run", "stops": [Vector2(4640, 2530), Vector2(4765, 2530), Vector2(4765, 2295), Vector2(4765, 2110), Vector2(4720, 1890), Vector2(4500, 1655), Vector2(4260, 1740), Vector2(3900, 1712)]},
}


static func title(id: String) -> String:
	return TABLE.get(id, {}).get("title", id.capitalize())


static func build(roads, id: String):
	var data: Dictionary = TABLE.get(id, TABLE.downtown)
	return load("res://missions/course.gd").through(roads, data.stops, data.get("loop", false))
