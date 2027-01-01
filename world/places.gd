extends RefCounted
## Public places for the map page and the satnav: {title, kind, road, side}, in the
## form of vehicles/service_stops.gd. Properties, landmarks and tags have their own lists.

const LIST := [
	{"title": "Linden Motors", "kind": "dealer", "road": Vector2(1160, 0), "side": Vector2(0, -1)},
	{"title": "Eastgate Motors", "kind": "dealer", "road": Vector2(715, -320), "side": Vector2(0, -1)},
	{"title": "Coral Motors", "kind": "dealer", "road": Vector2(-300, 2250), "side": Vector2(1, 0)},
	{"title": "Azure Arena", "kind": "poi", "road": Vector2(520, -160), "side": Vector2.ZERO},
	{"title": "Linden Mall", "kind": "poi", "road": Vector2(1010, 160), "side": Vector2(0, 1)},
	{"title": "Linden School", "kind": "poi", "road": Vector2(1552, 0), "side": Vector2(0, 1)},
	{"title": "Container Terminal", "kind": "poi", "road": Vector2(-1180, 1150), "side": Vector2.ZERO},
	{"title": "Coral Pier", "kind": "poi", "road": Vector2(-1000, 2300), "side": Vector2(-1, 0)},
	{"title": "Sands Marina", "kind": "poi", "road": Vector2(-880, 2640), "side": Vector2(0, 1)},
	{"title": "Airport Terminal", "kind": "poi", "road": Vector2(1110, 1720), "side": Vector2(0, 1)},
	{"title": "Vale Circuit", "kind": "poi", "road": Vector2(1560, 1000), "side": Vector2.ZERO},
	{"title": "Greenfield Windmill", "kind": "poi", "road": Vector2(2472, 383), "side": Vector2(-1, 0)},
	{"title": "Redrock Arch", "kind": "poi", "road": Vector2(3997, 309), "side": Vector2.ZERO},
	{"title": "Corvus Observatory", "kind": "poi", "road": Vector2(1880, -1930), "side": Vector2(1, 0)},
	{"title": "Cape Lookout", "kind": "poi", "road": Vector2(-800, -1160), "side": Vector2(-1, 0)},
	{"title": "بازاڕێ بەھدینان", "kind": "poi", "road": Vector2(3110, 2020), "side": Vector2.ZERO},
	# More of Badinan Coast
	{"title": "Great Mosque", "kind": "poi", "road": Vector2(3032, 2020), "side": Vector2(0, -1)},
	{"title": "Covered Bazaar", "kind": "poi", "road": Vector2(3187, 2020), "side": Vector2(0, 1)},
	{"title": "Delal Bridge", "kind": "poi", "road": Vector2(3568, 2020), "side": Vector2.ZERO},
	{"title": "Bahdinan Castle", "kind": "poi", "road": Vector2(3854, 2135), "side": Vector2(0, 1)},
	{"title": "Khabur Dam", "kind": "poi", "road": Vector2(3600, 1470), "side": Vector2.ZERO},
	{"title": "Mount Zawa", "kind": "poi", "road": Vector2(3090, 1290), "side": Vector2(0, 1)},
	{"title": "Sulav Gorge", "kind": "poi", "road": Vector2(3630, 1660), "side": Vector2.ZERO},
	{"title": "Fishermen's Harbour", "kind": "poi", "road": Vector2(3848, 2728), "side": Vector2.ZERO},
	{"title": "Headland Lighthouse", "kind": "poi", "road": Vector2(4238, 2960), "side": Vector2.ZERO},
	{"title": "Nizarke Bazaar", "kind": "poi", "road": Vector2(4765, 2530), "side": Vector2.ZERO},
	{"title": "Malta Quarter", "kind": "poi", "road": Vector2(4765, 2200), "side": Vector2.ZERO},
	{"title": "Mount Gara", "kind": "poi", "road": Vector2(4500, 1655), "side": Vector2(0.33, 0.944)},
]
