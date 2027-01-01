extends RefCounted
## Every sign on Badinan Coast: Badini Kurdish in its Arabic-based script, also while
## the menus are in English. One table, so a native speaker can review it in one go.
##
## Texts are drawn once, offline, by scripts/bake-signs.py into world/signs.res, one
## cell each in the order below, and shown as instances of a single textured quad: a
## whole street of signs is one draw call. Append new texts and bake again; a test
## compares the picture with this table.

const Metrics = preload("res://world/sign_metrics.gd")
const COLUMNS := 4
const ROWS := 32
## Key: text, meaning, and a note where a native speaker should confirm the choice.
const TABLE := {
	# Food and drink
	"bakery": ["نانپێژخانا زاخۆ", "Zakho Bakery"],
	"bakery2": ["نانێ گەرم", "Hot bread"],
	"tea": ["چایخانا دەلال", "Delal Tea House"],
	"tea2": ["چایخانا ڕووباری", "Riverside Tea House", "ڕووبار / ڕویبار for river"],
	"butcher": ["قەسابخانا چیای", "Mountain Butcher", "قەسابخانە / گۆشتفرۆش"],
	"restaurant": ["خوارنگەها دهۆکێ", "Duhok Restaurant"],
	"restaurant2": ["خوارنگەها دەریایێ", "Sea Restaurant"],
	"kebab": ["کەبابخانا ئاکرێ", "Akre Kebab House"],
	"sweets": ["شرینیێن زاخۆ", "Sweets of Zakho", "شرینی / شیرینی"],
	"cafe": ["کافێیا کەنارێ", "Shore Café"],
	"fruit": ["فێقی و زەرزەوات", "Fruit and vegetables", "زەرزەوات / کەسکاتی"],
	"honey": ["هنگڤینێ چیای", "Mountain honey"],
	"dairy": ["ماست و پەنیر", "Yoghurt and cheese"],
	"fish": ["ماسیێن تازە", "Fresh fish"],
	"juice": ["شەربەتا هنارێ", "Pomegranate juice"],
	"ice": ["دۆندرمە", "Ice cream", "دۆندرمە / بەستەنی"],
	"spice": ["بەهاراتێن بازاڕی", "Bazaar Spices"],
	"grocer": ["دوکانا خوارنێ", "Food shop"],
	# Shops
	"pharmacy": ["دەرمانخانا ژیان", "Life Pharmacy"],
	"books": ["پەرتووکخانا هێڤی", "Hope Bookshop"],
	"clothes": ["جلکێن کوردی", "Kurdish clothes"],
	"women": ["جلکێن ژنان", "Women's clothes"],
	"children": ["جلکێن زارۆکان", "Children's clothes"],
	"shoes": ["پێلاڤێن نوی", "New shoes"],
	"tailor": ["خەیات", "Tailor", "خەیات / دروومانکەر"],
	"gold": ["زێڕنگر", "Goldsmith", "زێڕنگر / زێڕینگەر"],
	"carpet": ["فەرشێن دەستی", "Handmade carpets"],
	"phone": ["مۆبایل و ئینتەرنێت", "Mobile phones and internet"],
	"flowers": ["گولفرۆش", "Florist"],
	"toys": ["یاریێن زارۆکان", "Toys"],
	"electric": ["کەلوپەلێن کارەبێ", "Electrical goods"],
	"furniture": ["کەلوپەلێن مالێ", "Household goods"],
	"copper": ["سفر و مس", "Copperware", "سفر / مس for copper"],
	"smith": ["ئاسنگەر", "Blacksmith"],
	"carpenter": ["دارتراش", "Carpenter", "دارتراش / نەجار"],
	"barber": ["سەرتاش", "Barber"],
	"photo": ["وێنەگر", "Photographer"],
	"glasses": ["بەرچاڤک", "Spectacles", "بەرچاڤک / چاڤک"],
	"print": ["چاپخانە", "Print shop"],
	"build": ["کەلوپەلێن ئاڤاکرنێ", "Building supplies"],
	# Offices and services
	"bank": ["بانکا بەھدینان", "Bahdinan Bank"],
	"post": ["پۆستە", "Post office"],
	"town_hall": ["شارەڤانی", "Municipality", "شارەڤانی / شارەوانی"],
	"hospital": ["نەخۆشخانە", "Hospital"],
	"clinic": ["نۆژدارێ ددانان", "Dentist", "نۆژدار / دختۆر"],
	"school": ["قوتابخانا نەورۆز", "Newroz School"],
	"lawyer": ["نڤیسینگەها پارێزەری", "Law office"],
	"engineer": ["نڤیسینگەها ئەندازیاری", "Engineering office"],
	"estate": ["فرۆتنا خانی و زەڤیان", "Houses and land for sale"],
	"travel": ["کۆمپانیا گەشتیاریێ", "Travel company"],
	"computer": ["کۆمپیوتەر", "Computers"],
	"language": ["خولێن زمانان", "Language courses"],
	"hotel": ["هۆتێلا دیمەن", "View Hotel"],
	"hotel2": ["مێهڤانخانا دەریایێ", "Sea Guest House"],
	"library": ["پەرتووکخانا گشتی", "Public library"],
	"market": ["بازاڕێ فێقی", "Fruit market"],
	"qaysari": ["قەیسەریا زاخۆ", "Zakho covered bazaar"],
	"khan": ["خانا کەڤن", "The old inn", "خان is masculine in some areas: خانێ کەڤن"],
	"mosque": ["مزگەفتا مەزن", "Great Mosque"],
	"park": ["پارکا ڕووباری", "River Park"],
	# Cars
	"fuel": ["بەنزینخانە", "Petrol station"],
	"garage": ["کارگەها ترومبێلان", "Car workshop"],
	"tyre": ["پەنچەرچی", "Tyre repair"],
	"wash": ["شووشتنا ترومبێلان", "Car wash", "شووشتن / شویشتن"],
	"oil": ["گوهۆڕینا ڕۆنی", "Oil change", "ڕۆن / ڕوین for oil"],
	"parts": ["پارچێن ترومبێلان", "Car parts"],
	"parking": ["جهێ ڕاگرتنا ترومبێلان", "Car park", "ڕاگرتن / ڕاوەستان for parking"],
	"bus": ["گەراجا باژێڕی", "City bus station"],
	"taxi": ["تاکسی", "Taxi"],
	# Landmarks and notices
	"welcome": ["هوین ب خێر هاتن", "Welcome"],
	"welcome_to": ["ب خێر بێن بەھدینان", "Welcome to Bahdinan", "ب خێر بێن / ب خێر هاتن بۆ"],
	"goodbye": ["ب خاترا هەوە", "Goodbye"],
	"delal": ["پرا دەلال", "Delal Bridge"],
	"castle": ["کەلا بەھدینان", "Bahdinan Castle"],
	"gate": ["دەرگەهێ کەلێ", "Castle gate"],
	"old_town": ["باژێڕێ کەڤن", "Old town"],
	"dam": ["سکرێ خابووری", "Khabur Dam", "خابوور / خابویر"],
	"zawa": ["چیایێ زاوا", "Mount Zawa"],
	"view": ["دیمەنگەهـ", "Viewpoint", "دیمەنگەهـ is a coined word"],
	"sulav": ["گەلیێ سولاڤ", "Sulav Gorge"],
	"mill": ["ئاشێ ئاڤێ", "Water mill"],
	"lighthouse": ["فانۆسا دەریایێ", "Lighthouse", "a literal 'sea lantern'"],
	"harbour": ["بەندەرێ ماسیگران", "Fishermen's harbour"],
	"beach": ["کەنارێ دەریایێ", "Sea shore"],
	"boats": ["گەشتێن ب بەلەمێ", "Boat trips"],
	"slow": ["هێدی هاژۆ", "Drive slowly"],
	"bend": ["پێچێن مەترسیدار", "Dangerous bends", "پێچ / قەلایش"],
	"rocks": ["کەڤر دکەڤن", "Falling rocks"],
	"children_go": ["زارۆک دەربازدبن", "Children crossing"],
	"stop": ["ڕاوەستە", "Stop"],
	"centre": ["ناڤەندا باژێڕی", "City centre"],
	"bazaar": ["بازاڕ", "Bazaar"],
	# Places on road signs, without distances to real towns
	"zakho": ["زاخۆ", "Zakho"],
	"duhok": ["دهۆک", "Duhok"],
	"amedi": ["ئامێدی", "Amedi"],
	"akre": ["ئاکرێ", "Akre"],
	"semel": ["سێمێل", "Semel"],
	"batifa": ["باتیفا", "Batifa"],
	"zawita": ["زاویتە", "Zawita"],
	"sersink": ["سەرسنک", "Sersink"],
	"bamarni": ["بامەڕنێ", "Bamarni"],
	"kanimasi": ["کانی ماسێ", "Kani Masi", "کانی ماسێ / کانی ماسی"],
	"shiladze": ["شێلادزێ", "Shiladze"],
	"airport": ["فڕۆکەخانە", "Airport"],
	# Names of the streets, as on the plates at their corners
	"st_bazaar": ["جاددەیا بازاڕێ", "Bazaar Avenue", "بازاڕ is feminine here, masculine in بازاڕێ فێقی"],
	"st_zakho": ["جاددەیا زاخۆ", "Zakho Street"],
	"st_newroz": ["جاددەیا نەورۆز", "Newroz Street"],
	"st_amedi": ["جاددەیا ئامێدیێ", "Amedi Street"],
	"st_batifa": ["جاددەیا باتیفا", "Batifa Street"],
	"st_duhok": ["کۆلانا دهۆکێ", "Duhok Lane"],
	"st_akre": ["کۆلانا ئاکرێ", "Akre Lane"],
	"st_semel": ["کۆلانا سێمێلێ", "Semel Lane"],
	"st_roses": ["کۆلانا گوڵان", "Lane of Flowers", "گوڵان / گولان"],
	"st_plane": ["کۆلانا چنارێ", "Plane Tree Lane"],
	"st_shore": ["کۆلانا کەنارێ", "Shore Lane"],
	"st_river": ["کۆرنیشا خابووری", "Khabur Corniche"],
	# The eastern loop
	"nizarke": ["نزارکێ", "Nizarke"],
	"malta": ["مالتا", "Malta, a quarter"],
	"gara": ["چیایێ گارەی", "Mount Gara", "گارەی / گارا"],
	"st_nizarke": ["جاددەیا نزارکێ", "Nizarke Avenue"],
	"st_malta": ["جاددەیا مالتا", "Malta Street"],
	"st_olive": ["کۆلانا زەیتوونێ", "Olive Lane", "زەیتوونێ / زەیتوینێ"],
	"st_sea": ["کۆلانا دەریایێ", "Sea Lane"],
	"st_pomegranate": ["کۆلانا هنارێ", "Pomegranate Lane"],
	"st_narcissus": ["کۆلانا نێرگزێ", "Narcissus Lane"],
	"st_chamomile": ["کۆلانا بەیبوونێ", "Chamomile Lane", "بەیبوون / بەیبین"],
	"st_spring": ["کۆلانا کانیێ", "Spring Lane"],
}
## Names that only appear on the map, in the satnav and on the HUD, for the same review.
const MAP_NAMES := {
	"بازاڕێ بەھدینان": "Bahdinan Bazaar, the town", "تاخێ چیای": "The mountain quarter", "کەلا بەھدینان": "Bahdinan Castle", "کەنارێ دەریایێ": "Sea shore",
	"چیایێن بەھدینان": "Mountains of Bahdinan", "سەرێ دەریایێ": "The headland (literally: head of the sea); review", "ڕێکا بەھدینان": "Bahdinan Road",
	"ڕێکا کەنارێ": "Shore Road", "ڕێکا زاویتە": "Zawita Road", "کۆلانا سەرێ چیای": "Hilltop Lane", "ڕێکا چیایێ زاوا": "Mount Zawa Road", "ڕێکا سکری": "Dam Road",
	"سکرێ خابووری": "Khabur Dam", "پرا دەلال": "Delal Bridge", "ڕێکا ئاشی": "Mill Road", "ڕێکا گەلی": "Gorge Road", "کۆلانێن کەلێ": "Castle Lanes",
	"ڕێکا فانۆسێ": "Lighthouse Road", "ڕێکا بەندەری": "Harbour Road", "دیمەنگەها زاوا": "Zawa Viewpoint", "دیمەنگەها سکری": "Dam Viewpoint",
	"گەلیێ سولاڤ": "Sulav Gorge", "فانۆسا دەریایێ": "Lighthouse", "بەندەرێ ماسیگران": "Fishermen's Harbour",
	"بازاڕێ نزارکێ": "Nizarke Bazaar; review", "تاخێ مالتا": "The Malta quarter; review", "ڕێکا نزارکێ": "Nizarke Road; review",
	"ڕێکا چیایێ گارەی": "Mount Gara Road; review", "دیمەنگەها گارەی": "Gara Viewpoint; review",
}
const SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D ink : filter_linear_mipmap_anisotropic, repeat_disable;
const vec3 TONES[8] = { vec3(0.95, 0.95, 0.91), vec3(1.0, 0.76, 0.36), vec3(0.62, 0.93, 1.0), vec3(0.93, 0.25, 0.2),
	vec3(0.45, 0.9, 0.55), vec3(0.06, 0.08, 0.13), vec3(1.0, 0.55, 0.22), vec3(0.12, 0.3, 0.62) };
varying flat vec3 tone;
void vertex() {
	float code = length(MODEL_MATRIX[2].xyz) - 1.0;
	float index = floor(code);
	tone = TONES[int(clamp(floor((code - index) * 8.0), 0.0, 7.0))];
	UV = (UV + vec2(mod(index, 4.0), floor(index * 0.25))) / vec2(4.0, 32.0);
}
void fragment() {
	ALBEDO = pow(tone, vec3(2.2));
	ALPHA = smoothstep(0.18, 0.72, texture(ink, UV).r);
}
"""
enum { WHITE, GOLD, ICE, RED, GREEN, INK, ORANGE, BLUE }

static var _keys: Array = TABLE.keys()


static func text(key: String) -> String:
	return TABLE[key][0]


## The size a text takes inside a box, at its own proportions.
static func fit(key: String, width: float, height: float) -> Vector2:
	var wide: float = Metrics.WIDE[_keys.find(key)]
	var high := minf(height, width / wide)
	return Vector2(high * wide, high)


## Lettering in the local space of a plot, facing its +Z turned by "yaw".
static func put(kit, chunk, at: Vector3, key: String, width: float, height: float, tone := WHITE, yaw := 0.0) -> void:
	if not chunk.detailed:
		return
	var size := fit(key, width, height)
	var z: Vector3 = kit.at.basis.z
	# The quad has no thickness, so its third scale is free to say which text it shows.
	chunk.add("sign", kit.at * at, atan2(z.x, z.z) + yaw, Vector3(size.x, size.y, 1.0 + _keys.find(key) + (tone + 0.5) / 8.0))


## A panel with a rim and the text on it. Only its front is drawn: it hangs on a wall.
static func board(kit, chunk, at: Vector3, key: String, width: float, height: float, tone := WHITE, panel := Color("22304a"), rim := Color("d8b46a")) -> void:
	for front: bool in [false, true]:
		var x := Vector3.RIGHT * (width * 0.5 - (0.08 if front else 0.0))
		var y := Vector3.UP * (height * 0.5 - (0.08 if front else 0.0))
		var p := at + Vector3.BACK * (0.05 if front else 0.0)
		kit.quad(p - x - y, p - x + y, p + x + y, p + x - y, panel if front else rim, 0.06)
	put(kit, chunk, at + Vector3.BACK * 0.1, key, width * 0.88, height * 0.86, tone)


## The same on a slab, for a board that is seen from behind as well.
static func slab(kit, chunk, at: Vector3, key: String, width: float, height: float, tone := WHITE, panel := Color("22304a"), rim := Color("d8b46a")) -> void:
	kit.box(at - Vector3.BACK * 0.08, Vector3(width, height, 0.14), rim.darkened(0.2), 0.06, true)
	board(kit, chunk, at, key, width, height, tone, panel, rim)


## The quad all texts are shown on. Its picture is drawn by scripts/bake-signs.py.
static func model() -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0), Vector3(-0.5, 0.5, 0), Vector3(0.5, 0.5, 0), Vector3(0.5, -0.5, 0)])
	data[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	data[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = SHADER
	look.set_shader_parameter("ink", ImageTexture.create_from_image(load("res://world/signs.res")))
	mesh.surface_set_material(0, look)
	return mesh


## Identifies the table a picture was made from.
static func stamp() -> String:
	return "\n".join(_keys.map(func(key: String) -> String: return TABLE[key][0])).md5_text()
