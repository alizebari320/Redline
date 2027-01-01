extends RefCounted
## The map outside the original city, as data: junctions, roads, interchanges,
## districts, coast and hills. world/network.gd turns it into drivable segments.
## Points are Vector3(x, height, z) in metres. Strings in a road name a junction;
## "~bridge", "~tunnel" and "~ground" change the structure from there on.

enum { STREET, AVENUE, HIGHWAY, RAMP, COUNTRY, MOUNTAIN, DIRT, ROUNDABOUT, SERVICE, LOT, CIRCUIT, BRIDGE, TUNNEL }
const CLASS_NAMES := ["street", "avenue", "highway", "ramp", "country", "mountain", "dirt", "roundabout",
	"service", "lot", "circuit", "bridge", "tunnel"]

## half width, lanes each way, innermost lane centre, lane spacing, limit km/h, grip, rolling resistance, bend radius
const KINDS := {
	STREET: [7.0, 1, 2.3, 0.0, 50.0, 1.0, 0.16, 24.0],
	AVENUE: [14.0, 2, 3.5, 7.0, 70.0, 1.0, 0.16, 60.0],
	HIGHWAY: [8.5, 3, -5.3, 4.6, 120.0, 1.0, 0.16, 320.0],
	RAMP: [5.0, 1, 0.0, 0.0, 70.0, 1.0, 0.16, 70.0],
	COUNTRY: [6.0, 1, 2.6, 0.0, 80.0, 0.98, 0.17, 200.0],
	MOUNTAIN: [6.5, 1, 2.9, 0.0, 60.0, 0.97, 0.17, 34.0],
	DIRT: [5.0, 1, 2.2, 0.0, 50.0, 0.74, 0.5, 110.0],
	ROUNDABOUT: [7.0, 1, 1.0, 0.0, 40.0, 1.0, 0.16, 26.0],
	SERVICE: [6.0, 1, 2.6, 0.0, 50.0, 1.0, 0.16, 40.0],
	LOT: [30.0, 0, 0.0, 0.0, 20.0, 1.0, 0.18, 1.0],
	CIRCUIT: [8.0, 1, 0.0, 0.0, 250.0, 1.04, 0.15, 60.0],
}

## Junctions. See ROUNDABOUTS and SIGNALS for the special ones.
## A fictional Badini-speaking town on the southeast shore. The old airport
## junction connects it to the same navigation graph as the original map.
const BAZAAR := Rect2(2720, 1760, 840, 600)
const START := Vector2(2850, 2023.5)
## This many entries at the end of ROADS belong to it.
const BAZAAR_ROADS := 6
const NODES := {
	"bz_w": Vector3(2800, 7, 2020), "bz_c": Vector3(3110, 7, 2020), "bz_e": Vector3(3420, 7, 2020),
	"bz_n": Vector3(3110, 9, 1830), "bz_s": Vector3(3110, 5, 2270),
	"bz_sw": Vector3(2800, 5, 2270), "bz_se": Vector3(3420, 5, 2270),
	# The original city meets the new roads at six of its outer crossings.
	"city_e": Vector3(480, 0, 0), "city_ne": Vector3(480, 0, -320), "city_se": Vector3(480, 0, 320),
	"city_s": Vector3(0, 0, 480), "city_sw": Vector3(-320, 0, 480), "city_ss": Vector3(320, 0, 480),
	# East: Linden Park
	"ew": Vector3(695, 0, 0), "ee": Vector3(905, 0, 0), "mall": Vector3(1010, 0, 0),
	"n1": Vector3(640, 0, -320), "m1": Vector3(640, 0, 320),
	"l1": Vector3(1120, 4, -320), "l2": Vector3(1400, 8, -320), "l3": Vector3(1700, 6, -320),
	"k1": Vector3(1120, 3, -160), "k2": Vector3(1400, 5, -160), "k3": Vector3(1700, 4, -160),
	"s1": Vector3(1120, 1, 0), "s2": Vector3(1400, 2, 0), "s3": Vector3(1700, 2, 0),
	"q1": Vector3(1120, 0, 160), "q2": Vector3(1400, 1, 160), "q3": Vector3(1700, 1, 160),
	"p1": Vector3(1120, 0, 320), "p2": Vector3(1400, 0, 320), "p3": Vector3(1700, 1, 320),
	"o1": Vector3(1250, 2, 620), "o2": Vector3(1290, 3, 1000),
	# South: Market Quarter and the harbour
	"pk": Vector3(-160, 0, 760), "mk": Vector3(0, 0, 760), "mk2": Vector3(320, 0, 760),
	"sn": Vector3(0, 1, 1030), "ss": Vector3(0, 1, 1270), "ax": Vector3(0, 1, 1420),
	"h1": Vector3(-320, 0, 760), "h2": Vector3(-320, 1, 1420), "h5": Vector3(-660, 0, 760),
	"h6": Vector3(-660, 0, 1000), "h7": Vector3(-660, 1, 1420), "h8": Vector3(-320, 0, 1000),
	"de": Vector3(-900, 0, 720), "dw": Vector3(-1100, 0, 720), "w1": Vector3(-1190, 0, 860), "w2": Vector3(-1190, 1, 1420),
	# Coral Sands
	"b00": Vector3(-1000, 2, 2000), "b10": Vector3(-780, 3, 2000), "b20": Vector3(-540, 3, 2000), "b30": Vector3(-300, 3, 2000),
	"b01": Vector3(-1000, 2, 2200), "b11": Vector3(-780, 3, 2200), "b21": Vector3(-540, 3, 2200), "b31": Vector3(-300, 3, 2200),
	"b02": Vector3(-1000, 2, 2400), "b12": Vector3(-780, 3, 2400), "b22": Vector3(-540, 3, 2400), "b32": Vector3(-300, 3, 2400),
	"b13": Vector3(-780, 2, 2620), "b23": Vector3(-540, 2, 2620), "b33": Vector3(-300, 2, 2620),
	# Azure Airfield
	"av1": Vector3(0, 2, 1580), "a1": Vector3(480, 3, 1580), "a2": Vector3(900, 3, 1580), "al": Vector3(1100, 3, 1580),
	"a3": Vector3(1320, 3, 1580), "a4": Vector3(1900, 3, 1580), "a5": Vector3(2330, 3, 1580), "ap": Vector3(360, 3, 2440),
	# Vale Circuit
	"pit": Vector3(1390, 4, 1000), "padd": Vector3(1480, 4, 1000), "grid": Vector3(1560, 4, 1000),
	# Greenfield Vale
	"c0": Vector3(2050, 3, 0), "c1": Vector3(2400, 6, -60), "c2": Vector3(2960, 10, 80), "c3": Vector3(3200, 14, 600),
	"c5": Vector3(2480, 16, -560), "c6": Vector3(2600, 8, 1150), "c7": Vector3(2150, 5, 880), "d1": Vector3(2560, 8, 520),
	# Mount Corvus and Northwood
	"new": Vector3(695, 17, -1000), "nee": Vector3(905, 17, -1000), "m0": Vector3(1100, 23, -960),
	"v1": Vector3(1480, 104, -1380), "sum": Vector3(1790, 214, -1900), "f1": Vector3(450, 124, -2060),
	"f2": Vector3(-520, 22, -1750), "nwn": Vector3(-560, 9, -1525), "nws": Vector3(-560, 9, -1315), "cape": Vector3(-700, 16, -1180),
	# Badinan Coast. Columns W P C Q E R run west to east, rows N A M B S down to the sea.
	"kt_wa": Vector3(2800, 8, 1906), "kt_wb": Vector3(2800, 6, 2134),
	"kt_pn": Vector3(2955, 9, 1830), "kt_pa": Vector3(2955, 8, 1906), "kt_pm": Vector3(2955, 7, 2020), "kt_pb": Vector3(2955, 6, 2134), "kt_ps": Vector3(2955, 5, 2270),
	"kt_ca": Vector3(3110, 8, 1906), "kt_cb": Vector3(3110, 6, 2134),
	"kt_qn": Vector3(3265, 9, 1830), "kt_qa": Vector3(3265, 8, 1906), "kt_qm": Vector3(3265, 7, 2020), "kt_qb": Vector3(3265, 6, 2134), "kt_qs": Vector3(3265, 5, 2270),
	"kt_ea": Vector3(3420, 8, 1906), "kt_eb": Vector3(3420, 6, 2134),
	"kr_a": Vector3(3490, 7.8, 1906), "kr_m": Vector3(3490, 7, 2020), "kr_b": Vector3(3490, 6.3, 2134), "kr_s": Vector3(3490, 5.7, 2257),
	"kr_2": Vector3(3490, 5.8, 2400), "kr_c": Vector3(3490, 6.1, 2546),
	# the shore
	"ks_w": Vector3(2800, 4.5, 2403), "ks_c": Vector3(3110, 4.6, 2400), "ks_q": Vector3(3265, 4.8, 2400), "ks_cs": Vector3(3110, 4, 2556), "ks_qs": Vector3(3265, 4.3, 2555),
	# the quarter on the hill, the roundabout before it and the two ways in
	"kh_w1": Vector3(2622, 8.6, 1745), "kh_r": Vector3(2720, 9.5, 1745), "kh_w2": Vector3(2740, 7.6, 2020),
	"kh_w": Vector3(2812, 12.8, 1745), "kh_c": Vector3(3110, 13.4, 1745), "kh_e": Vector3(3400, 10.7, 1745), "kh_t": Vector3(3110, 27, 1650),
	# mountain, dam and gorge
	"km_v": Vector3(3090, 138, 1290), "km_a": Vector3(3505, 66, 1490), "km_b": Vector3(3700, 66, 1450), "km_l": Vector3(3775, 66, 1492), "km_t": Vector3(3955, 54, 1922),
	"ke_d": Vector3(3645, 9.2, 2020), "ke_s": Vector3(3625, 11.6, 2228), "ke_g": Vector3(3630, 21, 1660),
	# the old town on its rock
	"ko_j": Vector3(3988, 52, 1992), "ko_1": Vector3(3900, 56, 2003), "ko_3": Vector3(3808, 56, 2135),
	# the headland
	"kl_c": Vector3(3702, 9.1, 2506), "kl_h": Vector3(3812, 8, 2566), "kl_q": Vector3(3850, 3, 2732), "kl_1": Vector3(4200, 28, 2850), "kl_2": Vector3(4238, 32, 2960), "kl_e": Vector3(3999, 23.6, 2298),
	# Nizarke: a dense bazaar above the eastern shore, its avenue W C E and the lanes 1 and 2 between
	"kn_j": Vector3(4345, 40, 2680),
	"kn_w": Vector3(4620, 15.5, 2530), "kn_1": Vector3(4692, 15.5, 2530), "kn_c": Vector3(4765, 15.5, 2530), "kn_2": Vector3(4838, 15.5, 2530), "kn_e": Vector3(4910, 15.5, 2530),
	"kn_n1": Vector3(4692, 19, 2420), "kn_nc": Vector3(4765, 19, 2420), "kn_n2": Vector3(4838, 19, 2420),
	"kn_s1": Vector3(4692, 12.5, 2640), "kn_sc": Vector3(4765, 12.5, 2640), "kn_s2": Vector3(4838, 12.5, 2640),
	# Malta: the quiet streets above it
	"kq_s": Vector3(4765, 28, 2295), "kq_m": Vector3(4765, 34, 2200), "kq_n": Vector3(4765, 39.8, 2110), "kq_w": Vector3(4640, 34, 2200), "kq_e": Vector3(4890, 34, 2200),
	# Mount Gara
	"kg_v": Vector3(4500, 104, 1655), "km_x": Vector3(3865, 59.5, 1700),
}
const ROUNDABOUTS := {"s2": 30.0, "sn": 34.0, "ss": 34.0, "c1": 28.0, "m1": 30.0, "b11": 26.0, "a1": 32.0, "kh_r": 26.0}
## Junctions with traffic lights. Every other crossing gives way by road class.
const SIGNALS := ["ew", "ee", "mall", "s1", "mk", "mk2", "h1", "ax", "av1", "a2", "a3", "b20", "h5", "bz_c", "kn_c"]

## kind, name, chain, options (half: width override, r: bend radius, one_way, loop)
const ROADS := [
	[AVENUE, "Azure Parkway", ["city_e", "ew", "ee", "mall", "s1", "s2", "s3"], {}],
	[AVENUE, "Northgate Road", ["city_ne", "n1", Vector3(900, 2, -320), "l1"], {}],
	[AVENUE, "Southgate Road", ["city_se", "m1", Vector3(900, 0, 320), "p1"], {}],
	[STREET, "Hill Drive", ["l1", "l2", "l3"], {}],
	[STREET, "Aspen Street", ["k1", "k2", "k3"], {}],
	[STREET, "Birch Street", ["q1", "q2", "q3"], {}],
	[STREET, "Cedar Street", ["p1", "p2", "p3"], {}],
	[STREET, "First Lane", ["l1", "k1", "s1", "q1", "p1"], {}],
	[STREET, "Second Lane", ["l2", "k2", "s2", "q2", "p2"], {}],
	[STREET, "Third Lane", ["l3", "k3", "s3", "q3", "p3"], {}],
	[STREET, "North Crescent", ["l1", Vector3(1120, 9, -500), Vector3(1400, 14, -540), "l2"], {"r": 90.0}],
	[STREET, "Ridgeview Crescent", ["l2", Vector3(1480, 14, -480), Vector3(1700, 13, -500), "l3"], {"r": 70.0}],
	[STREET, "Orchard Loop", ["p1", Vector3(1100, 1, 560), "o1", Vector3(1440, 1, 600), "p2"], {"r": 80.0}],
	[LOT, "Linden Mall", ["mall", Vector3(1010, 0, 62), Vector3(1010, 0, 130)], {"half": 44.0}],
	[COUNTRY, "Vale Approach", ["o1", Vector3(1250, 3, 820), "o2", Vector3(1330, 3, 1200), "a3"], {}],
	[COUNTRY, "Meadow Road", ["p3", Vector3(1720, 2, 470), Vector3(1960, 4, 640), "c7"], {}],
	[AVENUE, "South Avenue", ["city_s", "mk", "sn", "ss", "ax", "av1"], {}],
	[AVENUE, "Harbour Way", ["city_sw", "h1"], {}],
	[STREET, "Harbour Way", ["h1", "h8", Vector3(-320, 0, 1150), "h2"], {}],
	[AVENUE, "Market Street", ["h1", "pk", "mk", "mk2"], {}],
	[AVENUE, "Commerce Street", ["city_ss", "mk2"], {}],
	[STREET, "Market Street", ["mk2", Vector3(560, 0, 760), Vector3(640, 0, 640), "m1"], {"r": 80.0}],
	[STREET, "Commerce Street", ["mk2", Vector3(320, 0, 1000), Vector3(330, 0, 1250), Vector3(430, 2, 1430), "a1"], {"r": 90.0}],
	[STREET, "Dock Road", ["h1", "h5", Vector3(-800, 0, 760), "de", "dw", Vector3(-1190, 0, 720), "w1"], {"r": 40.0}],
	[STREET, "Foundry Street", ["h8", "h6"], {}],
	[STREET, "Crane Street", ["h5", "h6", Vector3(-660, 0, 1150), "h7"], {}],
	[STREET, "Quay Road", ["w1", "w2"], {}],
	[STREET, "Container Way", ["w2", "h7", "h2", "ax"], {}],
	[LOT, "Freight Yard", ["w1", Vector3(-1146, 0, 860), Vector3(-1146, 0, 930)], {"half": 26.0}],
	[COUNTRY, "Shore Road", ["w2", Vector3(-1190, 5, 1640), Vector3(-1060, 6, 1800), "b00"], {"r": 110.0}],
	[STREET, "West Promenade", ["b00", "b01", "b02", Vector3(-1000, 2, 2620), "b13"], {"r": 70.0}],
	[STREET, "South Promenade", ["b13", "b23", "b33"], {}],
	[STREET, "Lagoon Street", ["b00", "b10", "b20", "b30"], {}],
	[STREET, "Coral Street", ["b01", "b11", "b21", "b31"], {}],
	[STREET, "Dune Street", ["b02", "b12", "b22", "b32"], {}],
	[STREET, "Pelican Lane", ["b10", "b11", "b12", "b13"], {}],
	[STREET, "Heron Lane", ["b20", "b21", "b22", "b23"], {}],
	[STREET, "Tern Lane", ["b30", "b31", "b32", "b33"], {}],
	[COUNTRY, "Sands Road", ["av1", Vector3(0, 6, 1800), Vector3(-130, 5, 2000), "b30"], {"r": 100.0}],
	[COUNTRY, "Bluff Road", ["b33", Vector3(0, 9, 2600), Vector3(200, 8, 2520), "ap"], {}],
	[AVENUE, "Airport Boulevard", ["av1", "a1", "a2", "al", "a3"], {}],
	[COUNTRY, "Airport East Road", ["a3", "a4", "a5"], {}],
	[RAMP, "Departures", ["a2", Vector3(900, 3, 1725), Vector3(1320, 3, 1725), "a3"], {"half": 7.0, "r": 40.0, "one_way": true}],
	[LOT, "Airport Parking", ["al", Vector3(1100, 3, 1640), Vector3(1145, 3, 1650)], {"half": 34.0}],
	[SERVICE, "Perimeter Road", ["a1", Vector3(480, 3, 1720), Vector3(360, 3, 1800), "ap", Vector3(380, 3, 2540),
		Vector3(1300, 3, 2560), Vector3(2330, 3, 2540), Vector3(2430, 3, 2300), Vector3(2430, 3, 1760), "a5"], {"r": 60.0}],
	[COUNTRY, "Mill Road", ["a5", Vector3(2480, 5, 1430), "c6"], {}],
	[STREET, "Paddock Road", ["o2", "pit"], {}],
	[LOT, "Paddock", ["pit", Vector3(1430, 4, 1000), "padd"], {"half": 26.0}],
	[STREET, "Pit Lane", ["padd", "grid"], {}],
	[CIRCUIT, "Vale Circuit", ["grid", Vector3(1560, 4, 830), Vector3(1700, 5, 760), Vector3(1880, 8, 800), Vector3(1960, 9, 930),
		Vector3(1800, 7, 1010), Vector3(1850, 6, 1130), Vector3(2020, 6, 1190), Vector3(1980, 5, 1370), Vector3(1740, 4, 1390),
		Vector3(1690, 4, 1240), Vector3(1560, 4, 1260), "grid"], {"r": 46.0, "one_way": true}],
	[COUNTRY, "Vale Road", ["s3", "c0", Vector3(2230, 5, -20), "c1", Vector3(2700, 8, -30), "c2", Vector3(3180, 12, 260), "c3",
		Vector3(3120, 13, 900), Vector3(2880, 10, 1120), "c6", Vector3(2350, 6, 1080), "c7"], {}],
	[COUNTRY, "Orchard Hill Road", ["c1", Vector3(2440, 11, -320), "c5", Vector3(2360, 20, -780), Vector3(1950, 26, -900),
		Vector3(1500, 25, -880), "m0"], {}],
	[DIRT, "Hay Track", ["c1", Vector3(2380, 7, 240), "d1", Vector3(2640, 9, 800), "c6"], {}],
	[DIRT, "Barn Track", ["d1", Vector3(2860, 11, 560), "c3"], {}],
	[DIRT, "Windmill Track", ["c5", Vector3(2780, 24, -620), Vector3(3080, 22, -360), "c2"], {}],
	[COUNTRY, "Foothill Road", ["n1", Vector3(640, 6, -560), Vector3(610, 13, -800), "new"], {}],
	[AVENUE, "Corvus Gate", ["new", "nee"], {"half": 9.0}],
	[MOUNTAIN, "Corvus Pass", ["nee", "m0", Vector3(1300, 36, -1050), Vector3(1575, 53, -1070), Vector3(1595, 60, -1180),
		Vector3(1260, 80, -1215), Vector3(1240, 87, -1325), "v1", Vector3(1760, 124, -1390), Vector3(1850, 140, -1500),
		Vector3(1690, 153, -1600), Vector3(1420, 170, -1620), Vector3(1390, 177, -1730), Vector3(1610, 198, -1790), "sum"], {}],
	[LOT, "Corvus Lookout", ["sum", Vector3(1850, 214, -1930), Vector3(1870, 214, -1930)], {"half": 24.0}],
	[MOUNTAIN, "Northwood Road", ["sum", Vector3(1740, 206, -2080), Vector3(1440, 190, -2130), Vector3(1120, 172, -2050),
		Vector3(800, 146, -2140), "f1", Vector3(150, 104, -1960), Vector3(-120, 72, -2040), Vector3(-380, 39, -1900), "f2",
		"nwn"], {"r": 60.0}],
	[DIRT, "Loggers Trail", ["v1", Vector3(1400, 112, -1500), Vector3(1230, 120, -1580), Vector3(1000, 126, -1770), Vector3(700, 126, -1840), "f1"], {}],
	[STREET, "Cape Gate", ["nwn", "nws"], {"half": 9.0}],
	[COUNTRY, "Redrock Canyon Road", ["c2", Vector3(3130, 13, 40), Vector3(3420, 18, 30), Vector3(3620, 26, -170), Vector3(3560, 34, -420),
		Vector3(3760, 40, -620), Vector3(4040, 36, -560), Vector3(4070, 30, -270), Vector3(3850, 26, -40), Vector3(3970, 24, 240),
		Vector3(4080, 22, 520), Vector3(3900, 20, 770), Vector3(3620, 18, 700), Vector3(3440, 16, 600), "c3"], {"r": 85.0}],
	[COUNTRY, "Cape Road", ["nws", Vector3(-580, 12, -1200), "cape"], {}],
	[LOT, "Cape Lookout", ["cape", Vector3(-760, 16, -1175), Vector3(-790, 16, -1170)], {"half": 22.0}],
	[COUNTRY, "ڕێکا بەھدینان", ["a5", Vector3(2600, 8, 1580), Vector3(2660, 9, 2020), "bz_w"], {"r": 95.0}],
	[AVENUE, "جاددەیا بازاڕێ", ["bz_w", "bz_c", "bz_e"], {}],
	[STREET, "کۆلانا دهۆکێ", ["bz_w", Vector3(2800, 9, 1830), "bz_n", Vector3(3420, 9, 1830), "bz_e"], {"r": 48.0}],
	[STREET, "جاددەیا زاخۆ", ["bz_n", "bz_c", "bz_s"], {}],
	[STREET, "کۆلانا گوڵان", ["bz_w", "bz_sw", "bz_s", "bz_se", "bz_e"], {"r": 48.0}],
	[COUNTRY, "ڕێکا کەنارێ", ["bz_sw", Vector3(2800, 4, 2520), Vector3(3140, 4, 2560),
		Vector3(3650, 8, 2540), Vector3(4020, 24, 2300), Vector3(3980, 54, 1920),
		Vector3(3700, 32, 1820), Vector3(3690, 14, 2220), "bz_se"], {"r": 115.0}],
]

## The rest of Badinan Coast is laid out after all of the above has its numbers, so
## nothing older is renumbered. These places divide a road that was there before.
const COAST_JOINS := ["kt_wa", "kt_pn", "kt_wb", "kt_pm", "kt_qm", "kt_qn", "kt_ea", "kt_ca", "kt_cb", "kt_ps", "kt_qs", "kt_eb",
	"ks_w", "ks_cs", "ks_qs", "kr_c", "kl_c", "kl_e", "ko_j", "km_t", "ke_s", "kr_s", "kh_w1", "kh_w2"]
const COAST_ROADS := [
	# The town: columns, then rows. Two wide blocks stay open for the mosque and the bazaar.
	[STREET, "جاددەیا نەورۆز", ["kt_pn", "kt_pa", "kt_pm", "kt_pb", "kt_ps"], {}],
	[STREET, "جاددەیا ئامێدیێ", ["kt_qn", "kt_qa", "kt_qm", "kt_qb", "kt_qs", "ks_q", "ks_qs"], {}],
	[STREET, "کۆلانا ئاکرێ", ["kt_wa", "kt_pa"], {}],
	[STREET, "کۆلانا ئاکرێ", ["kt_ca", "kt_qa", "kt_ea", "kr_a"], {}],
	[STREET, "کۆلانا سێمێلێ", ["kt_wb", "kt_pb", "kt_cb"], {}],
	[STREET, "کۆلانا سێمێلێ", ["kt_qb", "kt_eb", "kr_b"], {}],
	[AVENUE, "جاددەیا بازاڕێ", ["bz_e", "kr_m"], {}],
	[STREET, "کۆرنیشا خابووری", ["kr_a", "kr_m", "kr_b", "kr_s", "kr_2", "kr_c"], {}],
	[STREET, "جاددەیا زاخۆ", ["bz_s", "ks_c", "ks_cs"], {}],
	[STREET, "کۆلانا کەنارێ", ["ks_w", "ks_c", "ks_q", "kr_2"], {}],
	# The quarter on the hill and the second way into town.
	[COUNTRY, "ڕێکا زاویتە", ["kh_w1", "kh_r"], {}],
	[STREET, "کۆلانا چنارێ", ["kh_r", "kh_w", "kh_c", "kh_e", Vector3(3455, 10, 1745), Vector3(3490, 9, 1800), "kr_a"], {"r": 40.0}],
	[STREET, "جاددەیا باتیفا", ["kh_r", Vector3(2722, 8.6, 1900), "kh_w2"], {"r": 60.0}],
	[STREET, "جاددەیا زاخۆ", ["bz_n", "kh_c"], {}],
	[STREET, "کۆلانا سەرێ چیای", ["kh_w", Vector3(2812, 16.5, 1668), Vector3(2850, 19, 1652), "kh_t", Vector3(3330, 20, 1655), Vector3(3400, 15.2, 1668), "kh_e"], {"r": 30.0}],
	# Up the mountain, down to the dam, across it and back to the loop road.
	[MOUNTAIN, "ڕێکا چیایێ زاوا", ["kh_t", Vector3(3112, 28, 1600), Vector3(2960, 38, 1597), Vector3(2795, 49.5, 1590), Vector3(2795, 54, 1525),
		Vector3(3000, 68, 1504), Vector3(3215, 83, 1480), Vector3(3222, 88, 1410), Vector3(3000, 103, 1405), Vector3(2810, 116, 1400), Vector3(2805, 121, 1335),
		Vector3(2950, 131, 1312), "km_v"], {"r": 30.0}],
	[MOUNTAIN, "ڕێکا سکری", ["km_v", Vector3(3250, 128, 1262), Vector3(3440, 112, 1260), Vector3(3440, 106, 1325), Vector3(3278, 92.5, 1335), Vector3(3278, 87, 1400),
		Vector3(3462, 71.5, 1408), Vector3(3468, 66.5, 1468), "km_a"], {"r": 30.0}],
	[COUNTRY, "سکرێ خابووری", ["km_a", "km_b"], {}],
	[COUNTRY, "ڕێکا سکری", ["km_b", "km_l", Vector3(3850, 62, 1620), Vector3(3880, 57, 1780), Vector3(3950, 53.8, 1862), "km_t"], {"r": 60.0}],
	# The stone bridge at the end of the avenue and the far bank of the river.
	[SERVICE, "پرا دەلال", ["kr_m", Vector3(3514, 7.2, 2020), Vector3(3530, 8.4, 2020), Vector3(3545, 10.0, 2020), Vector3(3557, 11.0, 2020), Vector3(3568, 11.4, 2020),
		Vector3(3579, 11.1, 2020), Vector3(3592, 10.4, 2020), Vector3(3606, 9.6, 2020), Vector3(3620, 9.2, 2020), "ke_d"], {"half": 5.0, "stone": true}],
	[COUNTRY, "ڕێکا ئاشی", ["ke_d", Vector3(3626, 11.4, 2140), "ke_s"], {"r": 90.0}],
	[COUNTRY, "ڕێکا گەلی", ["ke_d", Vector3(3648, 11, 1900), Vector3(3634, 17, 1760), "ke_g"], {"r": 120.0}],
	# The old town.
	[STREET, "کۆلانێن کەلێ", ["ko_j", "ko_1", Vector3(3900, 56, 2135), "ko_3", Vector3(3808, 56, 2003), "ko_1"], {"half": 5.5, "r": 18.0}],
	# The headland.
	[COUNTRY, "ڕێکا فانۆسێ", ["kl_c", "kl_h", Vector3(3960, 12, 2625), Vector3(4110, 20, 2720), "kl_1", Vector3(4320, 36, 2760), Vector3(4370, 44, 2600),
		Vector3(4290, 44, 2440), Vector3(4150, 34, 2325), "kl_e"], {"r": 90.0}],
	[COUNTRY, "ڕێکا فانۆسێ", ["kl_1", "kl_2"], {}],
	[STREET, "ڕێکا بەندەری", ["kl_h", Vector3(3806, 5, 2655), "kl_q"], {"r": 50.0}],
	# Places to stop. A car park is a short drive and one wide slab.
	[LOT, "دیمەنگەها زاوا", ["km_v", Vector3(3091, 138, 1317), Vector3(3091, 138, 1331)], {"half": 16.0}],
	[LOT, "دیمەنگەها سکری", ["km_l", Vector3(3783, 66, 1462), Vector3(3786, 66, 1450)], {"half": 15.0}],
	[LOT, "گەلیێ سولاڤ", ["ke_g", Vector3(3631, 21.5, 1636), Vector3(3632, 21.5, 1626)], {"half": 15.0}],
	[LOT, "فانۆسا دەریایێ", ["kl_2", Vector3(4243, 32, 2984), Vector3(4246, 32, 2998)], {"half": 16.0}],
	[LOT, "بەندەرێ ماسیگران", ["kl_q", Vector3(3871, 3, 2745), Vector3(3896, 3, 2761)], {"half": 18.0}],
]

## The same once more for the eastern loop: Nizarke, Malta and the road over Mount Gara
## join the headland to the dam road. Laid out last, so the coast keeps its numbers too.
const EAST_JOINS := ["kn_j", "km_x"]
const EAST_ROADS := [
	[COUNTRY, "ڕێکا نزارکێ", ["kn_j", Vector3(4430, 35.3, 2690), Vector3(4530, 24, 2605), "kn_w"], {"r": 70.0}],
	[AVENUE, "جاددەیا نزارکێ", ["kn_w", "kn_1", "kn_c", "kn_2", "kn_e"], {}],
	[STREET, "کۆلانا زەیتوونێ", ["kn_w", Vector3(4620, 19, 2420), "kn_n1", "kn_nc", "kn_n2", Vector3(4910, 19, 2420), "kn_e"], {"r": 48.0}],
	[STREET, "کۆلانا دەریایێ", ["kn_w", Vector3(4620, 12.5, 2640), "kn_s1", "kn_sc", "kn_s2", Vector3(4910, 12.5, 2640), "kn_e"], {"r": 48.0}],
	[STREET, "کۆلانا هنارێ", ["kn_n1", "kn_1", "kn_s1"], {}],
	[STREET, "جاددەیا مالتا", ["kn_sc", "kn_c", "kn_nc", "kq_s", "kq_m", "kq_n"], {}],
	[STREET, "کۆلانا نێرگزێ", ["kn_n2", "kn_2", "kn_s2"], {}],
	[STREET, "کۆلانا بەیبوونێ", ["kq_s", Vector3(4640, 30.5, 2290), "kq_w", Vector3(4640, 36.8, 2110), "kq_n"], {"r": 40.0}],
	[STREET, "کۆلانا بەیبوونێ", ["kq_s", Vector3(4890, 30.5, 2290), "kq_e", Vector3(4890, 36.8, 2110), "kq_n"], {"r": 40.0}],
	[STREET, "کۆلانا کانیێ", ["kq_w", "kq_m", "kq_e"], {}],
	[MOUNTAIN, "ڕێکا چیایێ گارەی", ["kq_n", Vector3(4790, 47.3, 2010), Vector3(4720, 63.5, 1890), Vector3(4650, 81, 1760), Vector3(4600, 98, 1620), "kg_v",
		Vector3(4400, 101, 1690), Vector3(4260, 95, 1740), Vector3(4140, 84, 1760), Vector3(4000, 71.5, 1740), "km_x"], {"r": 90.0}],
	[LOT, "دیمەنگەها گارەی", ["kg_v", Vector3(4508.9, 104, 1680.5), Vector3(4513.5, 104, 1693.7)], {"half": 16.0}],
]
const NIZARKE := Rect2(4590, 2390, 350, 300)
const MALTA := Rect2(4600, 2070, 335, 250)

## Multi-storey car parks: identical floors joined by ramps that climb beside them, so
## every road here lies a full "rise" above the one below. "at" is the near end of the
## ground floor, "way" the direction from there to its far end.
const GARAGES := [
	{"name": "Market Garage", "from": "pk", "at": Vector3(-160, 0, 700), "way": Vector2(0, -1), "long": 64.0, "half": 17.0, "levels": 4, "rise": 6.0},
]

## The dual carriageway. Traffic on the right of this direction follows it.
const HIGHWAY_NAME := "Coast Ring"
const MEDIAN := 10.8 # carriageway centre from the middle
const RING := [Vector3(800, 8, 60), "~ground", Vector3(800, 8, 270), "~bridge", Vector3(800, 8, 370), "~ground",
	Vector3(800, 5, 700), Vector3(800, 8, 1150), Vector3(390, 9, 1150), "~bridge", Vector3(270, 9, 1150), "~ground",
	Vector3(70, 9, 1150), "~bridge", Vector3(-70, 9, 1150), "~ground", Vector3(-250, 9, 1150), "~bridge", Vector3(-660, 11, 1150),
	Vector3(-1000, 13, 1150), Vector3(-1000, 13, 720), Vector3(-1000, 20, 400), Vector3(-1000, 36, -120), Vector3(-1000, 36, -330),
	Vector3(-1000, 24, -850), Vector3(-1000, 19, -1150), "~ground", Vector3(-1000, 17, -1420), Vector3(-610, 17, -1420), "~bridge",
	Vector3(-510, 17, -1420), "~ground", Vector3(-110, 21, -1420), "~tunnel", Vector3(500, 28, -1420), "~ground",
	Vector3(800, 30, -1420), Vector3(800, 25, -1050), "~bridge", Vector3(800, 25, -950), "~ground", Vector3(800, 14, -620),
	Vector3(800, 9, -370), "~bridge", Vector3(800, 8, -270), "~ground", Vector3(800, 8, -60), "~bridge"]
## name, centre on the ring, node on the right of its direction, node on the left, ramp length
const INTERCHANGES := [
	["Azure Parkway", Vector2(800, 0), "ew", "ee", 250.0],
	["South Avenue", Vector2(0, 1150), "sn", "ss", 290.0],
	["Harbour", Vector2(-1000, 720), "de", "dw", 270.0],
	["Northwood", Vector2(-560, -1420), "nws", "nwn", 270.0],
	["Corvus Pass", Vector2(800, -1000), "new", "nee", 250.0],
]

## Land lies inside this outline; everything else is sea.
const COAST: PackedVector2Array = [Vector2(-1400, -4600), Vector2(-1330, -1750), Vector2(-1240, -1450), Vector2(-1150, -1210),
	Vector2(-900, -1075), Vector2(-660, -1060), Vector2(-506, -960), Vector2(-506, 540), Vector2(-640, 590), Vector2(-1240, 600),
	Vector2(-1240, 1520), Vector2(-1230, 1760), Vector2(-1075, 1960), Vector2(-1075, 2600), Vector2(-1000, 2695), Vector2(-300, 2700),
	Vector2(200, 2650), Vector2(900, 2710), Vector2(2300, 2720), Vector2(3000, 2640), Vector2(5200, 2800), Vector2(5200, -4600)]

## Hill tops that shape the land between roads: x, z, height, radius.
const PEAKS := [
	[-60, -1440, 118, 150], [230, -1470, 142, 190], [430, -1400, 96, 90], [150, -1150, 74, 130], [-300, -1180, 58, 90], [420, -1130, 70, 110],
	[1000, -1300, 128, 130], [1930, -2120, 318, 200], [1580, -1930, 262, 90], [1250, -1880, 226, 130], [2050, -1700, 236, 190],
	[1650, -1300, 118, 60], [1000, -2330, 250, 220], [500, -2350, 210, 230], [100, -2300, 178, 200], [150, -1720, 150, 130],
	[-330, -2250, 140, 190], [-760, -1950, 96, 170], [2250, -1300, 128, 220], [2700, -1100, 84, 200], [3000, -900, 66, 160],
	[620, -1100, 46, 60], [1500, -2450, 300, 260], [2300, -2300, 260, 260], [3050, 1650, 34, 160], [170, 2120, 16, 130], [2050, 380, 12, 90], [560, 900, 5, 60],
]

## Red rock country east of the farms; world/terrain.gd raises its walls and mesas.
const CANYON := Rect2(3300, -900, 1180, 2060)

## District, area, look. The first area containing a point wins.
enum { CITY, PORT, BEACH, MARKET, AIRPORT, SUBURB, FARM, ALPINE, FOREST, DESERT }
const DISTRICTS := [
	["بازاڕێ بەھدینان", BAZAAR, MARKET],
	["تاخێ چیای", Rect2(2690, 1600, 760, 160), SUBURB],
	["کەلا بەھدینان", Rect2(3745, 1950, 215, 250), MARKET],
	["کەنارێ دەریایێ", Rect2(2720, 2360, 840, 330), BEACH],
	["بازاڕێ نزارکێ", NIZARKE, MARKET],
	["تاخێ مالتا", MALTA, SUBURB],
	["چیایێن بەھدینان", Rect2(2690, 1170, 1790, 740), FARM],
	["سەرێ دەریایێ", Rect2(3560, 1910, 1700, 1300), FARM],
	["Redrock Canyon", CANYON, DESERT],
	["Harbour Works", Rect2(-1320, 500, 1140, 1240), PORT],
	["Coral Sands", Rect2(-1320, 1740, 1240, 1100), BEACH],
	["Eastgate", Rect2(496, -640, 224, 1130), MARKET],
	["Market Quarter", Rect2(-180, 490, 900, 860), MARKET],
	["Azure Airfield", Rect2(-80, 1350, 2560, 1500), AIRPORT],
	["Linden Park", Rect2(720, -640, 1190, 1440), SUBURB],
	["Vale Circuit", Rect2(1400, 700, 680, 760), FARM],
	["Greenfield Vale", Rect2(1200, -860, 2600, 3000), FARM],
	["Mount Corvus", Rect2(560, -3400, 2700, 2540), ALPINE],
	["Northwood", Rect2(-1500, -3400, 2060, 2480), FOREST],
]


static func district(p: Vector2) -> int:
	for i in DISTRICTS.size():
		if (DISTRICTS[i][1] as Rect2).has_point(p):
			return i
	return -1


## The look of the land at a point, also outside every named district.
static func style(p: Vector2) -> int:
	var i := district(p)
	if i >= 0:
		return DISTRICTS[i][2]
	if absf(p.x) < 500.0 and absf(p.y) < 500.0:
		return CITY
	return FOREST if p.y < -480.0 else FARM
