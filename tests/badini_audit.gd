extends RefCounted
## What is still English while the game runs in Badini. Used by tests/suites/badini.gd.
## scan() reads every script for text in quotes; left() finds English in one shown text.

const Lang = preload("res://core/badini.gd")
const Words = preload("res://core/badini_text.gd")

## Scripts without any text for the player: servers, tools, models, shapes and signs.
## Signs on buildings, cars and plates belong to the world and read the same in both
## languages; the coast has its own signs in Badini.
const SILENT := ["tests/", "scripts/", "server/", "addons/", "zz_", "core/badini", "core/audio_buses.gd", "core/modules.gd", "ui/pages.gd",
	"rendering/", "car_body.gd", "cars.gd", "city.gd", "climate.gd", "event_markers.gd", "fx_audio.gd", "road_grid.gd", "road_ridge.gd",
	"audio/composer.gd", "audio/horns.gd", "audio/soundscape.gd", "mobile/budget.gd", "mobile/probe.gd", "police/helicopter.gd", "police/models.gd",
	"police/roadblock.gd", "vehicles/bodies/", "vehicles/cockpit.gd", "world/bodies.gd", "world/homes.gd", "world/works.gd",
	"world/streamer.gd", "world/rescue.gd", "world/rural.gd", "world/shops.gd", "world/signs.gd", "world/people.gd"]
## Lines that hold names of nodes, files, shaders and messages for the log.
const CODE := "\\.name = |push_error|push_warning|print\\(|printerr|has_method|get_node|find_child|is_class|hint_|shader|res://|user://|\\.bus = |bus\\(|get_class|RegEx|store_|OS\\.|JavaClass|StringName|_mesh\\(|trace\\("
## Words that are right in Latin letters, next to those in Words.KEEP.
const NAMES := "kp f/ jeremy tribby sil open font license condensed mit godotengine.org/license engine suv udp wi-fi multiplayer.md pictures/alpha go redline-midnight-rush/photos " +\
	"eric chadwick (c) darmstadt graphics group gmbh unity fan cc0 cc by bmw m4 m3 e30 srt performance martin trafas tesla model ameer studio 3d drcollect github.com/drcollect/collect-cars daniel zhabotinsky sketchfab.com/danielzhabotinsky creativecommons.org/licenses/by/4.0"

## Text in quotes that is shown only inside other text, and how it looks then.
const PARTS := {
	"%s UNTIL %s": ["BRONZE UNTIL 1:42.50", "SILVER UNTIL 99 KM/H", "GOLD UNTIL 300 PTS"],
	"%s AT %s": ["BRONZE AT 1:42.50", "SILVER AT 99 KM/H", "GOLD AT 300 PTS"],
	"Turn %s onto %s": ["Turn left onto Harbour Way", "Turn right onto Market Street"],
	"At the roundabout take exit %d onto %s": ["At the roundabout take exit 2 onto Harbour Way"],
	"Join %s": ["Join Azure Parkway"],
	"Turn %s in %s%s.": ["Turn left in 200 m.", "Turn right in 1.2 km onto Harbour Way.", "Turn left in 300 ft onto Mill Road.", "Turn right in 0.4 mi."],
	" onto ": [],
	"It stopped while driving. Graphics are now on Low to be safe. Report: ": ["It stopped while driving. Graphics are now on Low to be safe. Report: /storage/crash.txt"],
	" upgraded to stage ": ["Engine upgraded to stage 2"],
	"Lights: ": ["Lights: Auto", "Lights: On"],
	"Wipers: ": ["Wipers: Auto", "Wipers: Intermittent"],
	"Lighting: ": ["Lighting: Studio", "Lighting: Sunset", "Lighting: Neon", "Lighting: Street"],
	"Route: ": ["Route: fastest", "Route: shortest"],
	"Next: ": ["Next: Breakwater Laps"],
	"Finish %s": ["Finish Harbor Lights"],
	"%s medal or better": ["Bronze medal or better", "Silver medal or better", "Gold medal or better"],
	"under %s": ["under 1:55.00"],
	"no more than %d knock%s": ["no more than 1 knock", "no more than 3 knocks"],
	"FINISH UNDER %s": ["FINISH UNDER 1:55.00"],
	"Won, but the event asks for ": [],
	"a %s medal": ["Won, but the event asks for a gold medal", "Won, but the event asks for a silver medal"],
	"a time under ": ["Won, but the event asks for a time under 1:55.00"],
	"at most %d knocks": ["Won, but the event asks for at most 2 knocks"],
	"%s in the final standings. The cup needs a first place.": [],
	"Second": ["Second in the final standings. The cup needs a first place."],
	"Third": ["Third in the final standings. The cup needs a first place."],
	"Fourth": ["Fourth in the final standings. The cup needs a first place."],
	"Fifth": ["Fifth in the final standings. The cup needs a first place."],
	"Sixth": ["Sixth in the final standings. The cup needs a first place."],
	"%s won": ["Storm Cup won"],
	"%s challenge": ["Daily challenge", "Weekly challenge"],
	" is yours": ["Hangar Nine is yours"],
	"%s   Claim %s": ["F   Claim Hangar Nine"],
	"PICK UP %s   /   STOP IN THE RING": ["PICK UP MRS. ABARA   /   STOP IN THE RING"],
	"%s TOOK ANOTHER CAB": ["LEO TOOK ANOTHER CAB"],
	"TAKE %s HOME   /   DRIVE SMOOTHLY": ["TAKE PIP AND POP HOME   /   DRIVE SMOOTHLY"],
	"%s WALKED THE REST": ["OLD BARTO WALKED THE REST"],
	"TOO LATE FOR %s": ["TOO LATE FOR WEDDING CAKE"],
	"%s %d m   /   BREAK AWAY AT %d m": ["AHEAD BY 12 m   /   BREAK AWAY AT 180 m", "BEHIND BY 12 m   /   BREAK AWAY AT 180 m"],
	"%s is out.": ["Nova is out."],
	"BEAT %s": ["BEAT YOUR GHOST", "BEAT HOUSE GHOST"],
	"WATCHING %s   ": ["WATCHING \u2068Ready\u2069   LAP 1/3"],
	"WATCHING %s": ["WATCHING \u2068Ready\u2069"],
	"%d DRIVER%s ONLINE": ["1 DRIVER ONLINE", "3 DRIVERS ONLINE"],
	"%s left%s": ["Ready left"],
	"is back": ["Ready is back"],
	"{way}bound": [],
	"Press a key or gamepad button for %s": ["Press a key or gamepad button for Pause"],
	"Press a new key or button for %s          /          ESC    Cancel": ["Press a new key or button for Pause          /          ESC    Cancel"],
	"WITH %s   /   %d OF %d EVENTS": ["WITH NOVA   /   2 OF 5 EVENTS"],
	" is ready to drive": ["BMW M4 Competition is ready to drive"],
	"%s. This cannot be undone.": ["Last drive. This cannot be undone."],
	"White marks: your %s.": ["White marks: your BMW M4 Competition."],
	"%s again to %s %s": ["Press again to remove \u2068Ready\u2069", "Tap again to ban \u2068Ready\u2069"],
	"Press": [],
	"Others need UDP port %s open in this computer's firewall.": ["Others need UDP port 27460 open in this computer's firewall."],
	"%s MEDAL": ["BRONZE MEDAL", "SILVER MEDAL", "GOLD MEDAL"],
	"Needs ": [],
	"a spoiler": ["Needs a spoiler", "Needs transmission", "Needs brakes", "Needs suspension", "Needs differential", "Needs nitrous"],
	"Low fuel   /   %s in %d m": ["Low fuel   /   Harbor Fuel in 120 m"],
	" tire punctured": ["Front left tire punctured", "Front right tire punctured", "Rear left tire punctured", "Rear right tire punctured"],
	"%s   Refuel   /   Free": ["F   Refuel   /   Free"],
	" bar": ["2.1 bar"],
	" entry": ["Azure Parkway entry"],
	" exit": ["Azure Parkway exit"],
	"%s   /   %s in a %d zone": ["Northgate Road   /   92 km/h in a 50 zone"],
	"%s     %s x     %s CAMERA     %s": ["PLAYING     1 x     TRACKSIDE CAMERA     YOUR CAR", "PAUSED     0.5 x     FREE CAMERA     CAR 3"],
	"%s     %.1f KM%s": ["CLASSIC COURSE     1.2 KM     3 LAPS"],
	"%s    %d PTS    %d ms": ["READY    12 PTS    40 ms"],
	"%s on %s started with %d drivers": [],
}
## Text in quotes that no player sees: log lines, keys, file marks, fonts and signs.
const UNSEEN := ["DejaVu Sans", "Liberation Sans", "loading %d%% %s", "drive: started", "drive: car, ", "drive: traffic", "drive: effects", "drive: ready ",
	"REDLINE state: ", "drive: picture %d", "Dummy", "day %d", "week %d", "%s failed to become an administrator", "%s is now an administrator",
	"%s: the simulation became invalid and was reset", "Race over. Winner: %s", "RLRP", "RLGH", "extra_V", "extra_X", "extra_Y", "ABCDEFGHJKLMNPRSTUVWXYZ",
	"/admin ", "Kit", "AZ", "~ground", "~bridge", "~tunnel", "limit %d", "Patrol", "Interceptor", "Unmarked", "Heavy", "Air unit",
	"LINDEN", "CINEMA", "SPORTS", "EASTGATE ARENA", "SANDS PIER"]

static var _run: RegEx
static var _words := {}
static var _whole := {}


## The English that a shown text still has, "" when it is fine.
static func left(shown: String) -> String:
	if shown in ["S", "M"]: return shown # seconds and meters; keys are raw
	if _run == null:
		_run = RegEx.create_from_string("[A-Za-z][A-Za-z0-9_.+/&'’\\-]*(?: [A-Za-z0-9+/][A-Za-z0-9_.+/&'’\\-]*)*")
		Lang.localize("?a") # fills the names of cars and songs
		for name: String in Lang._names: _whole[name] = true
		for name: String in ["car concept", "collect cars"]: _whole[name] = true # licensed models
		for name: String in Words.KEEP:
			for word in name.to_lower().split(" "): _words[word] = true
		for word in NAMES.split(" "): _words[word] = true
	var typed := RegEx.create_from_string("\\x{2068}[^\\x{2069}]*\\x{2069}?|\\{\\w+\\}") # also {throttle}, which becomes a key
	var out := PackedStringArray()
	for hit in _run.search_all(typed.sub(shown, "", true)):
		var run := hit.get_string().to_lower().rstrip(".'-")
		if _whole.has(run): continue
		for word in run.split(" ", false):
			if not word.rstrip(".,").is_valid_float() and not _words.has(word) and not _words.has(word.rstrip("0123456789.")):
				out.append(hit.get_string())
				break
	return ", ".join(out)


## The line to add to core/badini_text.gd for a text: its figures are #, what is put in is {0}.
static func entry(text: String) -> String:
	var form := Lang._atom.sub(text, "#", true)
	for i in 10:
		var at := form.find("%s")
		if at < 0: break
		form = form.left(at) + "{%d}" % i + form.substr(at + 2)
	return "\"%s\": \"\"," % form.to_lower().c_escape().replace("\\'", "'")


## Every text in the scripts as it is drawn: {text: "file:line"}.
static func scan() -> Dictionary:
	var out := {}
	var literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var code := RegEx.create_from_string(CODE)
	var letters := RegEx.create_from_string("[A-Za-z]{2}")
	var plain := RegEx.create_from_string("^[a-z0-9_:/.%*{}\\-]+$") # a key, a name in code or a path
	for path in _files("res://"):
		var short := path.trim_prefix("res://")
		if SILENT.any(func(start: String): return short.begins_with(start)): continue
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line := lines[i]
			if line.strip_edges().begins_with("#") or code.search(line) != null: continue
			for hit in literal.search_all(line):
				if line.left(hit.get_start()).count("\"") % 2 == 0 and line.left(hit.get_start()).contains("# "): break
				var text := hit.get_string(1).c_unescape()
				if letters.search(text) == null or plain.search(text) != null or text in UNSEEN: continue
				if line.substr(hit.get_start() - 1, 1) in ["&", "^"]: continue
				for whole: String in _whole_text(text): out[sample(whole)] = "%s:%d" % [short, i + 1]
	return out


static func _whole_text(text: String) -> Array:
	if text.contains("{place}") or text.contains("{way}") or text.contains("{offence}"):
		return [text.format({"place": "Harbour Way", "way": "north", "offence": "speeding"})]
	return PARTS.get(text, [text])


## Put a figure in each place for a figure, and a name for the rest.
static func sample(text: String) -> String:
	var number := RegEx.create_from_string("%[+]?0?\\d*(?:\\.(\\d))?[df]")
	text = text.replace("%%", "\u0001")
	while true:
		var hit := number.search(text)
		if hit == null: break
		text = text.left(hit.get_start()) + ("7.5" if hit.get_string().contains(".") and hit.get_string(1) != "0" else "7") + text.substr(hit.get_end())
	return text.replace("\u0001", "%")


static func _files(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"): out.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		if not name.begins_with("."): out.append_array(_files(folder.path_join(name)))
	return out
