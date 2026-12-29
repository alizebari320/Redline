extends RefCounted
## The story of the bridge lamps: eight chapters, each a district, a crew and a
## handful of different jobs. The first chapter is the original five-event
## Coastal Series, whose progress lives in profile.career.
##
## Event keys: id, title, mode, brief, and optionally
##   options   overrides for the mode (see missions/registry.gd)
##   weather   0 clear, 1 rain, 2 fog      time  0 sunset, 1 day, 2 midnight, 3 dawn
##   heat      starting police level for a pursuit
##   need      extra goals: {"medal": 2}, {"time": seconds}, {"knocks": most allowed}
##   rounds    a cup: several events scored together, rivals named in "field"
##   talk      lines spoken before the event: [driver id, text]
##   boss      true: opens only when the rest of the chapter is nearly done

const CHAPTERS := [
	{"id": "coast", "title": "Coastal Series", "crew": "Harbor Lights", "place": "Sunset Bay", "level": 1, "rep": 0, "needed": 5, "host": "nova",
		"intro": [["nova", "New plates, no reputation, engine still ticking. You must be the one asking about the Midnight Rush."],
			["nova", "Every crew in Port Azure keeps the key to one lamp on Skyline Bridge. Hold all of them and you light the bridge. Then the city races by your rules for a year."],
			["dez", "Nobody has done it in six years. Because of Sable. Sorry, was I not supposed to say that yet?"],
			["nova", "Start small. Five events along the coast. Finish them and the Harbor Lights key is yours to earn."]],
		"events": [ # the original contract order; see profile.TOURS
			{"id": "coast1", "title": "First Light", "mode": "drag", "brief": "800 metres, three rivals, no corners to hide in."},
			{"id": "coast2", "title": "Eight Gates", "mode": "race", "brief": "The full coast to downtown run against the harbor regulars."},
			{"id": "coast3", "title": "Sideways", "mode": "drift", "brief": "Four thousand points in one minute around the center."},
			{"id": "coast4", "title": "Over the Top", "mode": "time", "brief": "The ridge road, end to end, against the clock."},
			{"id": "coast5", "title": "Uninvited Guests", "mode": "pursuit", "brief": "Somebody called the patrol. Lose them."}]},
	{"id": "harbor", "title": "Harbor Lights", "crew": "Harbor Lights", "place": "Sunset Bay", "level": 2, "rep": 60, "needed": 4, "host": "dez", "reward": 6000,
		"intro": [["dez", "So you can drive. Can you work? Harbor Lights pays its way. Parcels, fares, favors."],
			["nova", "And we race each other for the dishes. Do well and the first key is yours."]],
		"events": [
			{"id": "harbor1", "title": "Fish Market Rush", "mode": "delivery", "brief": "Four crates on ice, one hour of patience, compressed.", "time": 3, "options": {"drops": 4, "payout": 2200}},
			{"id": "harbor2", "title": "Breakwater Laps", "mode": "circuit", "brief": "Two laps of the harbor against four locals.", "options": {"route": "harbor", "laps": 2, "rivals": ["dez", "nova", "ines", "cass"], "skill": -0.12, "payout": 2600}, "talk": [["dez", "Last one there buys the fuel. That is a legally binding contract."]]},
			{"id": "harbor3", "title": "Night Shift Cab", "mode": "taxi", "brief": "Cover for a sick friend. Three fares, no complaints.", "time": 2, "options": {"fares": 3, "payout": 2000}},
			{"id": "harbor4", "title": "Boardwalk Clock", "mode": "sprint", "brief": "Keep the clock alive along the southern shore.", "options": {"route": "boardwalk", "pace": 38.0, "payout": 2300}},
			{"id": "harbor5", "title": "Valet Test", "mode": "parking", "brief": "The marina needs a valet who can reverse.", "time": 1, "options": {"payout": 1900}},
			{"id": "harbor6", "title": "Nova's Key", "mode": "duel", "boss": true, "brief": "One on one, across town. Nova has never lost this one.", "options": {"route": "crosstown", "rivals": ["nova"], "skill": 0.0, "payout": 3600},
				"talk": [["nova", "Do not let the smile fool you. I want to keep this key."]], "after": [["nova", "Take it. It has been on my hook for nine years, and it always looked borrowed."]]}]},
	{"id": "ridge", "title": "Ridge Runners", "crew": "Ridge Runners", "place": "Azure Ridge", "level": 3, "rep": 210, "needed": 4, "host": "ines", "reward": 8000,
		"intro": [["ines", "People come up here to look at the city. We come up here to leave it."],
			["tomas", "One hundred and four seconds, coast to coast. Write that down."],
			["ines", "The mountain keeps the second key. Rain, fog, night. She does not reschedule."]],
		"events": [
			{"id": "ridge1", "title": "Falling Water", "mode": "downhill", "brief": "Bridge to coast in the rain. The tires will tell you when.", "weather": 1, "options": {"route": "descent", "rivals": ["ines", "dez", "cass"], "skill": -0.08, "payout": 3000}},
			{"id": "ridge2", "title": "The Watchmaker", "mode": "ghost", "brief": "Chase a phantom from coast to coast over the summit.", "time": 3, "options": {"route": "summit", "rivals": ["tomas"], "house": true, "payout": 2700}, "talk": [["tomas", "It is not me you will be chasing. It is only my patience."]]},
			{"id": "ridge3", "title": "Clean Sheet", "mode": "time", "brief": "The original ridge trial, and not a mark on the car.", "need": {"knocks": 1}, "time": 1},
			{"id": "ridge4", "title": "West Side Story", "mode": "downhill", "brief": "The other way down. Tighter, darker, no apologies.", "time": 2, "options": {"route": "west_descent", "rivals": ["ines", "tomas", "bruno"], "payout": 3200}},
			{"id": "ridge5", "title": "Summit Average", "mode": "average", "brief": "Hold your speed over the whole mountain, not just the easy half.", "options": {"route": "summit", "medals": [128.0, 114.0, 98.0], "payout": 2800}},
			{"id": "ridge6", "title": "Fog Line", "mode": "duel", "boss": true, "brief": "Tomas, the full ridge, and visibility best described as a rumor.", "weather": 2, "options": {"route": "summit", "rivals": ["tomas"], "payout": 4200},
				"talk": [["tomas", "I timed the fog as well. It arrives now."]], "after": [["ines", "He checked his watch twice after you crossed the line. The second key is yours."]]}]},
	{"id": "slip", "title": "Slipstream Social", "crew": "Slipstream Social", "place": "Port Azure", "level": 4, "rep": 380, "needed": 4, "host": "cass", "reward_car": "tempest_rs", "reward": 9000,
		"intro": [["cass", "Good evening, night owls. We have a guest tonight, and the guest has two keys."],
			["cass", "Slipstream Social is a simple club. Be quick, be sideways, be worth talking about."]],
		"events": [
			{"id": "slip1", "title": "On Air", "mode": "drift", "brief": "Drift downtown in the wet while Cass narrates.", "weather": 1, "time": 2},
			{"id": "slip2", "title": "Rush Hour", "mode": "highway", "brief": "Thread the traffic. Closer is better. Touching is not.", "time": 1, "options": {"payout": 2800}, "need": {"medal": 1}},
			{"id": "slip3", "title": "Musical Chairs", "mode": "elimination", "brief": "Six cars, one loop, one fewer at every bell.", "options": {"route": "downtown", "interval": 18.0, "rivals": ["cass", "dez", "orson", "mika", "ines"], "payout": 3800}},
			{"id": "slip4", "title": "Flash Photography", "mode": "speedtrap", "brief": "Five cameras. Smile at two hundred.", "options": {"route": "grand", "medals": [820.0, 720.0, 600.0], "payout": 2900}},
			{"id": "slip5", "title": "Request Line", "mode": "challenges", "brief": "Listeners call in, you do whatever they say.", "options": {"payout": 2700}, "need": {"medal": 2}},
			{"id": "slip6", "title": "The Late Show", "mode": "circuit", "boss": true, "brief": "Three laps of the Heights, headlights only.", "time": 2, "options": {"route": "heights", "laps": 3, "rivals": ["cass", "orson", "tomas", "dez"], "skill": 0.05, "payout": 4400},
				"talk": [["cass", "This one goes out to whoever comes second."]], "after": [["cass", "Third key. I am going to make you famous, whether you like it or not."]]}]},
	{"id": "iron", "title": "Eastside Iron", "crew": "Eastside Iron", "place": "Eastside", "level": 5, "rep": 580, "needed": 5, "host": "bruno", "reward": 12000,
		"intro": [["bruno", "You talk on the radio now. Here we do not talk. Here we have engines."],
			["mika", "He means welcome. He also means the drag strip opens in five minutes."]],
		"events": [
			{"id": "iron1", "title": "Heavy Industry", "mode": "drag", "brief": "Bruno's strip, Bruno's rules, eight hundred metres.", "time": 2, "need": {"time": 21.0}},
			{"id": "iron2", "title": "Foundry Loop", "mode": "circuit", "brief": "Four laps of Eastside. Expect elbows.", "options": {"route": "eastside", "laps": 3, "rivals": ["bruno", "mika", "dez", "orson"], "payout": 4200}},
			{"id": "iron3", "title": "Overtime", "mode": "endurance", "brief": "Three laps of the ring on fumes. Pit when it hurts least.", "options": {"laps": 3, "rivals": ["mika", "bruno", "nova"], "fuel": 0.40, "payout": 5200}},
			{"id": "iron4", "title": "Spare Parts", "mode": "delivery", "brief": "Five gearboxes, five workshops, no dents.", "options": {"drops": 5, "payout": 3000}, "need": {"medal": 2}},
			{"id": "iron5", "title": "Wrong Side of the Law", "mode": "pursuit", "brief": "Mika borrowed something large. Three units noticed.", "heat": 3, "time": 2},
			{"id": "iron6", "title": "Last Crane Standing", "mode": "elimination", "brief": "Elimination on the Eastside loop.", "options": {"route": "eastside", "interval": 19.0, "rivals": ["bruno", "mika", "cass", "tomas", "orson"], "payout": 4200}},
			{"id": "iron7", "title": "Iron Cup", "mode": "cup", "boss": true, "brief": "Three rounds, one table. Consistency beats horsepower.", "field": ["bruno", "mika", "nova", "cass"], "payout": 7000,
				"rounds": [{"mode": "circuit", "options": {"route": "eastside", "laps": 2}}, {"mode": "downhill", "options": {"route": "descent"}}, {"mode": "circuit", "options": {"route": "downtown", "laps": 3}}],
				"talk": [["bruno", "Three rounds. If I lose one it is bad luck. If I lose two it is Mika's fault."]], "after": [["mika", "Fourth key. Bruno is not crying. It is the exhaust."]]}]},
	{"id": "glass", "title": "Glass Avenue", "crew": "Glass Avenue", "place": "Port Azure", "level": 6, "rep": 840, "needed": 5, "host": "yuki", "reward_car": "mistral_x", "reward": 15000,
		"intro": [["yuki", "I drew these streets on paper before you ever drove them. Do try to stay between the lines."],
			["orson", "A wager, then. My key against your evening."]],
		"events": [
			{"id": "glass1", "title": "Straight Edge", "mode": "sprint", "brief": "Market Street against a clock with no sympathy.", "options": {"route": "market", "pace": 44.0, "payout": 3400}},
			{"id": "glass2", "title": "Private Car", "mode": "taxi", "brief": "Four of Orson's guests. They notice everything.", "options": {"fares": 4, "medals": [2700.0, 2200.0, 1500.0], "payout": 3200}, "need": {"medal": 2}},
			{"id": "glass3", "title": "Drawn to Scale", "mode": "parking", "brief": "Yuki's own bays, at night, in the rain.", "weather": 1, "time": 2, "options": {"limit": 32.0, "medals": [2400.0, 2050.0, 1600.0], "payout": 2800}},
			{"id": "glass4", "title": "Golden Ratio", "mode": "average", "brief": "Hold a serious average through downtown.", "options": {"route": "backstreets", "medals": [150.0, 136.0, 120.0], "payout": 3400}},
			{"id": "glass5", "title": "Double or Nothing", "mode": "duel", "brief": "Orson's favorite bet, along the quay.", "options": {"route": "boardwalk", "rivals": ["orson"], "skill": 0.08, "payout": 5000}},
			{"id": "glass6", "title": "Moving Mirrors", "mode": "highway", "brief": "Rush hour again, twice as fast.", "time": 0, "options": {"limit": 65.0, "medals": [7500.0, 5200.0, 3200.0], "payout": 3600}},
			{"id": "glass7", "title": "The Commission", "mode": "circuit", "boss": true, "brief": "Four laps downtown against Glass Avenue's finest.", "options": {"route": "downtown", "laps": 4, "rivals": ["yuki", "orson", "tomas", "mika"], "skill": 0.10, "payout": 6000},
				"talk": [["yuki", "Turn four has a slight crown. I put it there for people like you."]], "after": [["orson", "Pay up, old boy, I said to the mirror. Your fifth key."]]}]},
	{"id": "storm", "title": "Storm Season", "crew": "All crews", "place": "All districts", "level": 7, "rep": 1120, "needed": 4, "host": "ines", "reward": 18000,
		"intro": [["ines", "Every autumn a storm sits on the ridge for a week. The sensible stay home."],
			["dez", "So obviously we hold a whole series in it."],
			["nova", "And somebody new has been setting times at three in the morning. No name on the board. Just a line."]],
		"events": [
			{"id": "storm1", "title": "Standing Water", "mode": "circuit", "brief": "Harbor laps in a downpour.", "weather": 1, "options": {"route": "harbor", "laps": 3, "rivals": ["ines", "nova", "bruno", "yuki"], "skill": 0.08, "payout": 5000}},
			{"id": "storm2", "title": "Zero Visibility", "mode": "speedtrap", "brief": "Trap to trap by memory.", "weather": 2, "options": {"route": "ring", "medals": [960.0, 860.0, 740.0], "payout": 4000}},
			{"id": "storm3", "title": "Aftershock", "mode": "downhill", "brief": "West descent, four cars, one dry line.", "weather": 1, "time": 2, "options": {"route": "west_descent", "rivals": ["ines", "tomas", "cass"], "skill": 0.12, "payout": 4800}},
			{"id": "storm4", "title": "Emergency Parcels", "mode": "delivery", "brief": "Medicine, not lanterns. Six stops.", "weather": 1, "options": {"drops": 6, "payout": 4400}, "need": {"medal": 1, "knocks": 4}},
			{"id": "storm5", "title": "Blue Lights, Grey Sky", "mode": "pursuit", "brief": "Four units and a wet road.", "heat": 4, "weather": 1},
			{"id": "storm6", "title": "Storm Cup", "mode": "cup", "boss": true, "brief": "Four rounds across every district.", "weather": 1, "field": ["ines", "bruno", "yuki", "cass"], "skill": 0.08, "payout": 11000,
				"rounds": [{"mode": "circuit", "options": {"route": "quay", "laps": 3}}, {"mode": "downhill", "options": {"route": "descent"}}, {"mode": "circuit", "options": {"route": "heights", "laps": 2}}, {"mode": "circuit", "options": {"route": "eastside", "laps": 2}}],
				"after": [["ines", "Sixth key, and the storm is leaving with its hat in its hand."], ["nova", "Look at the board. The one with no name left you a time and a place."]]}]},
	{"id": "crown", "title": "The Bridge Lamps", "crew": "The Night Shift", "place": "Skyline Bridge", "level": 8, "rep": 1400, "needed": 4, "host": "sable", "reward_car": "solstice_r", "reward": 40000,
		"intro": [["sable", "Six keys. That took me four years."],
			["sable", "The seventh is mine. Beat my times first, so that I know it was not the weather."]],
		"events": [
			{"id": "crown1", "title": "Her Ghost", "mode": "ghost", "brief": "Sable's reference lap of the Eastside.", "time": 2, "options": {"route": "eastside", "rivals": ["sable"], "house": true, "skill": 0.2, "payout": 5000}},
			{"id": "crown2", "title": "Empty Tank", "mode": "endurance", "brief": "Four laps of the coastal ring. She will not stop for long.", "time": 2, "options": {"laps": 4, "rivals": ["sable", "yuki", "mika"], "field_pace": 0.95, "payout": 9000}},
			{"id": "crown3", "title": "Everyone Is Out", "mode": "pursuit", "brief": "The whole department. No excuses.", "heat": 5, "time": 2},
			{"id": "crown4", "title": "Gold Standard", "mode": "time", "brief": "The ridge trial at Sable's pace.", "need": {"time": 88.0}, "time": 2},
			{"id": "crown5", "title": "Nobody Left", "mode": "elimination", "brief": "Elimination with the best of every crew.", "options": {"route": "heights", "interval": 17.0, "rivals": ["sable", "yuki", "ines", "bruno", "orson"], "skill": 0.10, "payout": 7000}},
			{"id": "crown6", "title": "Midnight Rush", "mode": "cup", "boss": true, "brief": "The final championship. Four rounds, every lamp, one name.", "time": 2, "field": ["sable", "yuki", "ines", "bruno", "cass"], "skill": 0.12, "payout": 25000,
				"rounds": [{"mode": "circuit", "options": {"route": "downtown", "laps": 3}}, {"mode": "downhill", "options": {"route": "west_descent"}}, {"mode": "circuit", "options": {"route": "grand", "laps": 1}}, {"mode": "duel", "options": {"route": "summit", "rivals": ["sable"]}}],
				"talk": [["sable", "I am glad it is you."]], "after": [["sable", "The city is yours. Look after it."], ["nova", "Go on, then. Switch them on."], ["cass", "And that, night owls, is what seven lamps look like from the studio."]]}]},
]
const POINTS := [10, 7, 5, 3, 2, 1]
const MEDALS := ["", "Bronze", "Silver", "Gold"]


static func find(id: String) -> Dictionary:
	for chapter: Dictionary in CHAPTERS:
		for event: Dictionary in chapter.events:
			if event.id == id:
				return event
	return {}


static func chapter_of(id: String) -> int:
	for i in CHAPTERS.size():
		for event: Dictionary in CHAPTERS[i].events:
			if event.id == id:
				return i
	return -1


static func count() -> int:
	var out := 0
	for chapter: Dictionary in CHAPTERS:
		out += chapter.events.size()
	return out
