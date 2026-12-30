extends RefCounted
## Career structure, unlocking, experience, cups, records, achievements and
## rotating challenges, driven through the same calls the game makes.

const Data = preload("res://missions/career_data.gd")
const Goals = preload("res://missions/goals.gd")
const Registry = preload("res://missions/registry.gd")
const Drivers = preload("res://missions/drivers.gd")
const Routes = preload("res://missions/routes.gd")
const Catalog = preload("res://vehicles/catalog.gd")

var game
var career
var t


func run(harness) -> void:
	t = harness
	_data()
	_deals()
	game = await t.launch()
	if not game:
		return
	game.set_physics_process(false)
	career = game.module("career")
	_first_chapter()
	_whole_career()
	_cup_loss()
	_records()
	_repairs()
	_tasks()
	_achievements()
	game.set_physics_process(true)
	await t.close(game)


func _data() -> void:
	t._check(Data.count() >= 45, "the career has %d events" % Data.count())
	var ids := {}
	var modes := {}
	var bad := ""
	for chapter: Dictionary in Data.CHAPTERS:
		if not Drivers.TABLE.has(chapter.host) or chapter.intro.is_empty() or chapter.needed > chapter.events.size(): bad += chapter.id + " "
		for line: Array in chapter.intro:
			if not Drivers.TABLE.has(line[0]): bad += line[0] + " "
		for event: Dictionary in chapter.events:
			ids[event.id] = true
			modes[event.mode] = true
			if event.mode != "cup" and not Registry.TABLE.has(event.mode): bad += event.id + " "
			var parts: Array = event.rounds if event.mode == "cup" else [event]
			for part: Dictionary in parts:
				var options: Dictionary = part.get("options", {})
				if options.has("route") and not Routes.TABLE.has(options.route): bad += event.id + ":route "
				for id: String in options.get("rivals", event.get("field", [])):
					if not Drivers.TABLE.has(id): bad += event.id + ":" + id + " "
	t._check(bad.is_empty(), "career data is consistent " + bad)
	t._check(ids.size() == Data.count() and modes.size() >= 18, "event ids are unique and use %d modes" % modes.size())
	t._check(Data.CHAPTERS[0].events.map(func(e): return e.mode) == load("res://profile.gd").TOURS, "the first chapter is the original series")


func _deals() -> void:
	var same := true
	var fits := true
	var kinds := {}
	for day in range(20000, 20060):
		var deal := Goals.deal(day)
		same = same and str(deal) == str(Goals.deal(day))
		fits = fits and deal.size() == 4 and deal[3].span == "weekly"
		for task in deal:
			fits = fits and task.xp == (400 if task.span == "weekly" else 120)
			kinds[task.stat + ":" + task.span] = true
	t._check(same and fits, "a day always deals the same challenges and XP")
	t._check(kinds.size() > 12, "challenges vary from day to day")
	t._check(kinds.has("wins_duel:daily"), "rival duels feature in the daily rotation")
	t._check(str(Goals.deal(20003)[3]) == str(Goals.deal(20004)[3]), "the weekly challenge stays for the week")


## Finish the running event through the game's own result path.
func settle(won: bool, medal := 1, seconds := 60.0) -> void:
	var activity = game.activity
	game.player.damage = 0.0
	if activity == null:
		game._finish(won, "test", seconds)
		return
	activity.clock = seconds
	activity.finish(won, "test")
	if activity != game.events:
		activity.medal = medal if won else 0
		activity.rank = 1 if won else 9
		activity.score = seconds if won else -1.0
	game._finish(activity.won, activity.result_text, activity.clock)


func _first_chapter() -> void:
	t._check(career.next_event() == "coast1" and career.event_lock("coast2") != "" and career.event_lock("harbor1") != "", "a new driver starts with the first event only")
	t._check(not career.launch("coast3"), "locked events do not start")
	t._check(career.launch("coast1") and game.mode == "drag" and game.career_mode, "the first event is the original contract")
	settle(false)
	t._check(not game.result.advanced and game.profile.career == 0 and career.medal_of("coast1") == 0 and career.summary.xp > 0, "losing keeps the event open but still teaches something")
	game.command("restart")
	t._check(game.career_mode and career.active.get("id") == "coast1", "a retry stays a career event")
	var before: int = game.profile.xp
	settle(true, 1, 20.0)
	t._check(game.result.advanced and game.profile.career == 1, "the first win advances the original tour")
	t._check(career.summary.xp >= 420 and game.profile.xp == before + career.summary.xp, "the result includes the win, silver medal and first completion XP")
	t._check(career.medal_of("coast1") == 2 and game.profile.reputation > 0 and career.next_event() == "coast2", "progress, medal and reputation")
	var reputation: int = game.profile.reputation
	career.launch("coast1")
	t._check(not game.career_mode, "replaying a finished event does not advance the series")
	settle(true, 1, 20.0)
	t._check(not game.result.advanced and game.profile.career == 1 and game.profile.reputation == reputation, "a replay keeps the same tour progress and reputation")


## A driver who wins every event once with bronze and never repeats anything.
func _whole_career() -> void:
	t._check(game.profile.collection() == range(Catalog.collection_size()), "all cars available before the first chapter ends")
	var guard := 0
	var levels: Array = []
	while career.next_event() != "" and guard < 90:
		guard += 1
		var id: String = career.next_event()
		var event := Data.find(id)
		var need: Dictionary = event.get("need", {})
		if not career.launch(id):
			t._check(false, "could not start " + id)
			return
		if id == "ridge1":
			t._check(game.climate.wet == 1.0 and game.profile.settings.weather == 0, "an event brings its own weather without touching the settings")
			t._check(game.activity.options.route == "descent" and game.activity.racers[0].id == "ines", "event options reach the mode")
		if id == "iron5":
			t._check(game.traffic.heat == 3, "a pursuit starts at its own level")
		if event.mode == "cup":
			for part in event.rounds.size():
				t._check(game.mode == event.rounds[part].mode and career.cup_round() == part, "%s round %d" % [id, part + 1])
				settle(true)
				if part < event.rounds.size() - 1:
					t._check(career.summary.get("next_round", false) and career.medal_of(id) == 0, "a cup waits for its last round")
					career.launch(id)
		else:
			settle(true, need.get("medal", 1), minf(need.get("time", 200.0) - 1.0, 100.0))
		t._check(career.medal_of(id) > 0, id + " is recorded")
		if career.summary.has("chapter"):
			levels.append(game.profile.level())
			t._check(game.profile.collection() == range(Catalog.collection_size()), "chapter completion preserves the full garage")
	t._check(career.next_event() == "" and career.total_done() == Data.count(), "one clean run reaches every event without grinding (%d of %d)" % [career.total_done(), Data.count()])
	t._check(career.chapters_done() == Data.CHAPTERS.size(), "all chapters complete at levels %s" % str(levels))
	game.command("menu")
	t._check(game.climate.wet == 0.0 and career.active.is_empty(), "leaving an event restores the player's sky")
	var stored = load("res://profile.gd").new()
	stored.restore()
	t._check(stored.record("career").done.size() == game.profile.record("career").done.size() and stored.xp == game.profile.xp, "career progress is saved")


func _cup_loss() -> void:
	career.done().erase("iron7")
	career.launch("iron7")
	var rounds: int = Data.find("iron7").rounds.size()
	for part in rounds:
		settle(false)
		if part < rounds - 1:
			career.launch("iron7")
	t._check(career.medal_of("iron7") == 0 and not game.result.won and career.summary.cup[0][0] != "you", "a cup can be lost")
	t._check(not game.profile.record("career").has("cup"), "a finished cup starts over")
	career.launch("iron7")
	settle(true)
	career.launch("harbor2")
	settle(true)
	career.launch("iron7")
	t._check(career.cup_round() == 1, "a cup in progress waits while you drive something else")
	game.back_to_menu()
	game.start_mode("circuit")
	t._check(career.active.is_empty() and game.activity.options.route == "downtown", "the event list starts the plain mode")


func _records() -> void:
	game.start_mode("sprint")
	settle(true, 1, 50.0)
	var first: Dictionary = career.best("sprint:backstreets")
	t._check(game.result.record and first.value == 50.0 and first.medal == 1, "first record")
	game.command("restart")
	settle(true, 3, 60.0)
	t._check(not game.result.record and career.best("sprint:backstreets").value == 50.0 and career.best("sprint:backstreets").medal == 3, "a slower run keeps the time and the better medal")
	game.start_mode("highway")
	settle(true, 2, 4000.0)
	game.command("restart")
	settle(true, 2, 5000.0)
	t._check(game.result.record and career.best("highway:").value == 5000.0, "higher scores beat lower ones")


## Full damage persists until the driver repairs the car from the result page.
func _repairs() -> void:
	var condition = game.module("condition")
	var car: int = game.profile.active
	game.change_setting("damage", 1)
	game.start_mode("sprint")
	game.player.sim.engine_wear = 0.6
	game.player.sim.zones[0] = 0.8
	career.drive_step(1.0 / 60.0)
	settle(false)
	t._check(condition.needs_repair(car) and not game.profile.cars[car].wear.is_empty(), "a damaged finish keeps the wear on the car")
	t._check(career.summary.notes.any(func(note): return note.begins_with("Car damaged")), "the result page says so")
	t._check(game.interface.panel.any(func(row): return row.key == "repair"), "and offers the repair")
	game.interface._activate("repair")
	t._check(not condition.needs_repair(car) and game.profile.cars[car].wear.is_empty(), "repair clears active and saved damage")
	t._check(not condition.repair_owned(car) and not game.interface.panel.any(func(row): return row.key == "repair"), "a repaired car needs no second repair")
	game.change_setting("damage", -1)
	game.start_mode("sprint")
	game.player.damage = 0.5
	career.drive_step(1.0 / 60.0)
	settle(false)
	t._check(not condition.needs_repair(car) and not game.interface.panel.any(func(row): return row.key == "repair"), "arcade damage needs no repair")


func _tasks() -> void:
	game.profile.record("tasks").clear()
	var tasks: Array = career.tasks()
	t._check(tasks.size() == 4 and tasks.all(func(task): return task.progress == 0.0 and not task.claimed), "challenges count from the start of the day")
	var task: Dictionary = tasks[0]
	game.profile.record("tasks").base[task.key] = career.counter(task.stat) - task.goal
	var before: int = game.profile.xp
	career._review()
	t._check(career.tasks()[0].claimed and game.profile.xp == before + task.xp, "a finished challenge grants its XP")
	career._review()
	t._check(game.profile.xp == before + task.xp, "and only once")
	game.profile.records = JSON.parse_string(JSON.stringify(game.profile.records))
	t._check(career.tasks()[0].claimed, "claims survive a save")
	game.profile.record("tasks").day = 3
	t._check(not career.tasks()[0].claimed, "a new day deals again")


func _achievements() -> void:
	t._check(game.profile.record("achievements").has("chapter_8") and game.profile.record("achievements").has("wins_10"), "achievements follow the counters")
	var earned: Dictionary = game.profile.record("achievements")
	t._check(not earned.has("cars_3") and not earned.has("cars_10"), "a full garage alone does not earn driving achievements")
	for i in 3: game.profile.cars[i].km = 1.0
	career._review()
	t._check(earned.has("cars_3") and not earned.has("cars_10"), "driving three cars earns the first milestone")
	earned.cars_3 = 1234
	for i in 10: game.profile.cars[i].km = 1.0
	career._review()
	t._check(earned.cars_3 == 1234 and earned.has("cars_10"), "old achievement dates survive new milestones")
	var stats := {}
	for id: String in Goals.ACHIEVEMENTS:
		stats[Goals.ACHIEVEMENTS[id][2]] = true
	for stat: String in stats:
		t._check(career.counter(stat) >= 0.0, "counter exists: " + stat)
