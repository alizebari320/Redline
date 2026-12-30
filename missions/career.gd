extends "res://core/module.gd"
## Career, driver level, reputation, medals, records, statistics, achievements
## and rotating challenges. Modes stay unaware of all of it: this module hands
## them options when they start and settles the books when they end.
##
## Saved sections: "career" {done: {id: medal}, cup, seen}, "records" {mode:route: {value, medal}},
## "stats" {counter: number}, "achievements" {id: day}, "tasks" {day, week, base, claimed}.

const Data = preload("res://missions/career_data.gd")
const Goals = preload("res://missions/goals.gd")
const Registry = preload("res://missions/registry.gd")
const Drivers = preload("res://missions/drivers.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const REPAIR_RATE := 1500 # credits for a wreck, before the car's own price is considered
const RUNNING := ["drive", "countdown", "pause", "result"]

## The career event being driven, or empty.
var active := {}
## What the last event changed, for the result page.
var summary := {}

var _launching := false
var _knocks := 0
var _damage := 0.0
var _peak_damage := 0.0
var _credits := -1
var _slot := -1
var _check := 0.0
var _subtitle := {}
var _subtitle_time := 0.0
var _notices: Array = []
var _notice_time := 0.0
var _heat := 0
var _own_sky := false
var _deal_cache: Array = []
var _deal_day := -1


func setup(owner) -> void:
	super(owner)
	_credits = game.profile.credits
	_slot = game.profile.slot


# --- Progress queries -------------------------------------------------------

func book() -> Dictionary:
	return game.profile.record("career")


## {event id: medal}. The first chapter is mirrored from profile.career.
func done() -> Dictionary:
	var record := book()
	if not record.get("done") is Dictionary:
		record.done = {}
	return record.done


func medal_of(id: String) -> int:
	var series: Array = Data.CHAPTERS[0].events
	for i in series.size():
		if series[i].id == id:
			return maxi(1, int(done().get(id, 1))) if i < game.profile.career else 0
	return int(done().get(id, 0))


func finished_in(chapter: int) -> int:
	var out := 0
	for event: Dictionary in Data.CHAPTERS[chapter].events:
		out += int(medal_of(event.id) > 0)
	return out


func total_done() -> int:
	var out := 0
	for i in Data.CHAPTERS.size():
		out += finished_in(i)
	return out


## A chapter is complete when enough events are done, its finale among them.
func complete(chapter: int) -> bool:
	var data: Dictionary = Data.CHAPTERS[chapter]
	return finished_in(chapter) >= data.needed and medal_of(data.events[-1].id) > 0


func chapters_done() -> int:
	var out := 0
	for i in Data.CHAPTERS.size():
		out += int(complete(i))
	return out


## Empty when open, otherwise what is still missing.
func chapter_lock(chapter: int) -> String:
	if chapter == 0:
		return ""
	if not complete(chapter - 1):
		return "Finish %s" % Data.CHAPTERS[chapter - 1].title
	var data: Dictionary = Data.CHAPTERS[chapter]
	if game.profile.level() < data.level:
		return "Needs driver level %d" % data.level
	if game.profile.reputation < data.rep:
		return "Needs %d reputation" % data.rep
	return ""


func event_lock(id: String) -> String:
	var chapter := Data.chapter_of(id)
	var lock := chapter_lock(chapter)
	if not lock.is_empty():
		return lock
	var events: Array = Data.CHAPTERS[chapter].events
	for i in events.size():
		if events[i].id != id:
			continue
		if chapter == 0 and i > game.profile.career:
			return "Finish %s" % events[i - 1].title
		if events[i].get("boss", false) and finished_in(chapter) < Data.CHAPTERS[chapter].needed - 1:
			return "Finish %d events here first" % (Data.CHAPTERS[chapter].needed - 1)
	return ""


## First open event that is not done yet, or "".
func next_event() -> String:
	for chapter: Dictionary in Data.CHAPTERS:
		for event: Dictionary in chapter.events:
			if medal_of(event.id) == 0 and event_lock(event.id).is_empty():
				return event.id
	return ""


func payout_of(event: Dictionary) -> int:
	return event.get("payout", event.get("options", {}).get("payout", Registry.TABLE.get(event.mode, {}).get("payout", 0)))


## Plain words for an event's extra conditions.
func needs_text(event: Dictionary) -> String:
	var need: Dictionary = event.get("need", {})
	var parts: Array[String] = []
	if need.has("medal"): parts.append("%s medal or better" % Data.MEDALS[need.medal])
	if need.has("time"): parts.append("under %s" % Registry.figure(need.time, "time"))
	if need.has("knocks"): parts.append("no more than %d knock%s" % [need.knocks, "" if need.knocks == 1 else "s"])
	return ", ".join(parts)


# --- Starting ---------------------------------------------------------------

func launch(id: String) -> bool:
	var event := Data.find(id)
	if event.is_empty() or not event_lock(id).is_empty():
		return false
	active = event
	if event.mode == "cup":
		var cup: Variant = book().get("cup")
		if not cup is Dictionary or cup.get("id") != id or int(cup.get("round", 0)) >= event.rounds.size():
			book().cup = {"id": id, "round": 0, "points": {}}
	_launching = true
	var series := Data.chapter_of(id) == 0
	# The first chapter still advances through profile.award, exactly as it always did.
	var contract: bool = series and game.profile.career < game.Profile.TOURS.size() and Data.CHAPTERS[0].events[game.profile.career].id == id
	game.start_mode(_mode(), contract)
	_launching = false
	return true


func cup_round() -> int:
	var cup: Variant = book().get("cup")
	return int(cup.get("round", 0)) if cup is Dictionary and cup.get("id") == active.get("id") else 0


func _mode() -> String:
	if active.is_empty():
		return ""
	return active.rounds[mini(cup_round(), active.rounds.size() - 1)].mode if active.mode == "cup" else active.mode


## Overrides for a mode that is starting. Leaving the event list, a pause or a
## result by restarting keeps the career event; any other start ends it.
func options_for(id: String) -> Dictionary:
	if active.is_empty():
		return {}
	if id != _mode() or not (_launching or game.game_state in RUNNING):
		active = {}
		return {}
	if active.mode != "cup":
		return active.get("options", {}).duplicate(true)
	var out: Dictionary = active.rounds[cup_round()].get("options", {}).duplicate(true)
	if not out.has("rivals"):
		out.rivals = active.field.duplicate()
	out.skill = active.get("skill", 0.0)
	out.payout = 800
	return out


func reset_drive() -> void:
	if game.mode == "free" or (game.activity == null and game.mode != "pursuit"):
		active = {}
	else:
		options_for(game.mode) # drops a stale event when another mode was chosen
	summary = {}
	_knocks = 0
	_damage = game.player.damage
	_peak_damage = 0.0
	_subtitle_time = 0.0
	_check = 1.0
	_heat = game.traffic.heat
	if active.has("heat") and game.mode == "pursuit":
		game.traffic.start_pursuit(active.heat)
	_weather()


func settings_changed(_settings: Dictionary) -> void:
	_weather()


## Events may bring their own sky. The player's choice returns afterwards.
func _weather() -> void:
	var sky: Dictionary = game.profile.settings
	if not active.is_empty() and (active.has("weather") or active.has("time")):
		sky = sky.duplicate()
		sky.weather = active.get("weather", sky.weather)
		sky.time = active.get("time", sky.time)
	elif not _own_sky:
		return
	_own_sky = not active.is_empty()
	game.climate.apply(sky)


# --- While driving ----------------------------------------------------------

func drive_step(dt: float) -> void:
	var player = game.player
	var log := stats()
	var damage: float = player.damage
	if damage > _damage + 0.015:
		_knocks += 1
	_damage = damage
	_peak_damage = maxf(_peak_damage, damage)
	log.seconds = float(log.get("seconds", 0.0)) + dt
	log.km = float(log.get("km", 0.0)) + player.speed / 3600.0 * dt
	if player.drift > 0.12 and player.speed > 28.0:
		log.drift = float(log.get("drift", 0.0)) + (player.speed - 12.0) * (1.5 + 4.5 * player.drift) * dt
	if game.activity == null:
		if game.traffic.heat > _heat:
			log.chases = int(log.get("chases", 0)) + int(_heat == 0)
		elif _heat > 0 and game.traffic.heat == 0 and game.mode == "free" and player.pos.distance_to(game.SPAWN) > 5.0:
			_count("escapes")
			gain_xp(60)
		_heat = game.traffic.heat
	elif not game.activity.get("chatter") in [null, {}]:
		speak(game.activity.chatter.who, game.activity.chatter.text)
		game.activity.chatter = {}
	_subtitle_time -= dt
	_check -= dt
	if _check <= 0.0:
		_check = 1.5
		_review()


## A spoken line, shown as a subtitle.
func speak(who: String, text: String, seconds := 0.0) -> void:
	_subtitle = {"who": who, "text": text}
	_subtitle_time = seconds if seconds > 0.0 else 2.2 + text.length() * 0.045


func notify(title: String, text: String, tint := "ice") -> void:
	if _notices.is_empty() and game.game_state == "drive":
		game.effects.cue("notice")
	if _notices.size() < 8:
		_notices.append({"title": title, "text": text, "tint": tint})


func frame(dt: float) -> void:
	# Watching the balance catches income from every system, present and future.
	var credits: int = game.profile.credits
	if _slot != game.profile.slot or _credits < 0:
		_slot = game.profile.slot
	elif credits > _credits:
		_count("earned", credits - _credits)
	elif credits < _credits:
		_count("spent", _credits - credits)
	_credits = credits
	if game.game_state == "drive" and not _notices.is_empty():
		_notice_time += dt
		if _notice_time > 3.6:
			_notice_time = 0.0
			_notices.pop_front()


func hud(state: Dictionary) -> void:
	if _subtitle_time > 0.0 and game.profile.settings.get("subtitles", 1) == 1:
		state.subtitle = _subtitle
	if not _notices.is_empty():
		state.notice = _notices[0]
		state.notice_time = _notice_time
	if active.is_empty():
		return
	state.event_title = active.title if active.mode != "cup" else "%s   %d/%d" % [active.title, cup_round() + 1, active.rounds.size()]
	var need: Dictionary = active.get("need", {})
	if need.has("knocks"):
		state.need = "KNOCKS %d / %d" % [_knocks, need.knocks]
		state.need_failed = _knocks > need.knocks
	elif need.has("time"):
		state.need = "FINISH UNDER %s" % Registry.figure(need.time, "time")
		state.need_failed = game.activity != null and game.activity.clock > need.time


# --- Settling up ------------------------------------------------------------

func state_changed(state: String) -> void:
	if state == "result":
		_settle()
	elif state == "menu":
		active = {}
		_notices.clear()
		_weather()


func _settle() -> void:
	var result: Dictionary = game.result
	var profile = game.profile
	var mode: String = game.mode
	var entry: Dictionary = Registry.TABLE.get(mode, {})
	var activity = game.activity
	var won: bool = result.won
	var medal := int(activity.medal) if activity and "medal" in activity else (_legacy_medal(result) if won else 0)
	var level: int = profile.level()
	var before: int = profile.xp
	var purse: int = profile.credits
	var paid: int = result.payout
	summary = {"medal": medal, "xp": 0, "reputation": 0, "repair": 0, "notes": [], "level_from": level, "xp_from": before, "event": active}
	_count("events")
	_count("won" if won else "lost")
	if won:
		_count("wins_" + mode)
		if _knocks == 0:
			_count("clean_wins")
		if mode == "pursuit":
			_count("escapes")
	if medal > 0:
		_count(["", "bronze", "silver", "gold"][medal])
	_keep_record(result, medal, entry)
	var xp := (110 + 25 * medal) if won else 45
	if active.is_empty():
		pass
	elif active.mode == "cup":
		xp += _settle_cup()
	else:
		xp += _settle_event(won, medal, result)
	gain_xp(xp)
	summary.xp = profile.xp - before
	summary.repair = 0 if game.module("condition") else _repair_bill()
	profile.credits -= summary.repair
	if profile.level() > level:
		var bonus: int = 500 * profile.level()
		profile.credits += bonus
		summary.notes.append("Driver level %d   /   +%s" % [profile.level(), profile.money(bonus)])
	_review()
	# Level, chapter, achievement and challenge money, itemised in the notes.
	summary.bonuses = profile.credits - purse + summary.repair - (int(result.payout) - paid)
	# What this result paid or cost on top of the prize itself.
	summary.extra = profile.credits - purse
	profile.save()
	# The page was built before the books were done.
	game.interface.focus = 0
	game.interface._build()


## The original modes only know success, so their medals come from the clock.
func _legacy_medal(result: Dictionary) -> int:
	var marks: Array = {"race": [104.0, 118.0], "drag": [19.0, 21.0], "time": [84.0, 98.0], "drift": [38.0, 50.0], "pursuit": [30.0, 60.0]}.get(game.mode, [0.0, 0.0])
	return 3 if result.time <= marks[0] else (2 if result.time <= marks[1] else 1)


func record_key() -> String:
	return game.activity.record_key() if game.activity and game.activity.has_method("record_key") else game.mode + ":"


func best(key: String) -> Dictionary:
	var entry: Variant = game.profile.record("records").get(key)
	return entry if entry is Dictionary else {}


func _keep_record(result: Dictionary, medal: int, entry: Dictionary) -> void:
	var value: float = result.time
	if game.activity and "score" in game.activity:
		value = game.activity.score
	elif not result.won:
		value = -1.0
	if value <= 0.0 or not result.won:
		result.record = false
		return
	var unit: String = entry.get("unit", "time")
	var old := best(record_key())
	var better: bool = old.is_empty() or (value < old.value if unit == "time" else value > old.value)
	result.record = better and unit != "place"
	if better:
		game.profile.record("records")[record_key()] = {"value": snappedf(value, 0.001), "medal": maxi(medal, int(old.get("medal", 0)))}
	elif medal > int(old.get("medal", 0)):
		old.medal = medal


func _settle_event(won: bool, medal: int, result: Dictionary) -> int:
	var id: String = active.id
	var chapter := Data.chapter_of(id)
	if chapter == 0:
		# profile.award already advanced the series.
		if won:
			done()[id] = maxi(medal, int(done().get(id, 0)))
			if result.bonus > 0:
				return _reward_event(chapter, medal, 0)
		return 0
	var missing := _unmet(active.get("need", {}), medal, result)
	if not won:
		return 0
	if not missing.is_empty():
		summary.notes.append("Won, but the event asks for " + missing)
		return 0
	return _reward_event(chapter, medal, medal_of(id))


func _unmet(need: Dictionary, medal: int, result: Dictionary) -> String:
	if need.has("medal") and medal < need.medal: return "a %s medal" % Data.MEDALS[need.medal].to_lower()
	if need.has("time") and result.time > need.time: return "a time under " + Registry.figure(need.time, "time")
	if need.has("knocks") and _knocks > need.knocks: return "at most %d knocks" % need.knocks
	return ""


## First completions pay experience and reputation; better medals later pay the difference.
func _reward_event(chapter: int, medal: int, old: int) -> int:
	var id: String = active.id
	var was_complete := complete(chapter) if chapter > 0 else false
	if medal <= old:
		return 0
	done()[id] = medal
	var reputation := (20 + 5 * (chapter + 1) if old == 0 else 0) + 5 * (medal - old)
	game.profile.reputation += reputation
	summary.reputation += reputation
	if complete(chapter) and not was_complete:
		_finish_chapter(chapter)
	return 200 + 60 * (chapter + 1) if old == 0 else 40 * (medal - old)


func _finish_chapter(chapter: int) -> void:
	var data: Dictionary = Data.CHAPTERS[chapter]
	summary.chapter = chapter
	summary.notes.append("Chapter complete   /   %s" % data.title)
	var credits: int = data.get("reward", 0)
	var car := Catalog.index_of(data.get("reward_car", ""))
	if car >= 0:
		if game.profile.cars[car].owned:
			credits += Catalog.DATA[car].price / 2
		else:
			game.profile.cars[car].owned = true
			summary.notes.append("%s added to your garage" % Catalog.DATA[car].title)
	if credits > 0:
		game.profile.credits += credits
		summary.notes.append("Chapter prize   /   +%s" % game.profile.money(credits))


func _settle_cup() -> int:
	var cup: Dictionary = book().cup
	var points: Dictionary = cup.points
	var order: Array = game.activity.finish_order()
	for place in order.size():
		if place < Data.POINTS.size():
			points[order[place]] = int(points.get(order[place], 0)) + Data.POINTS[place]
	for id: String in active.field + ["you"]:
		points[id] = int(points.get(id, 0))
	cup.round = int(cup.round) + 1
	summary.cup = cup_table()
	summary.cup_round = cup.round
	if cup.round < active.rounds.size():
		summary.next_round = true
		return 40
	var place: int = summary.cup.map(func(row): return row[0]).find("you")
	book().erase("cup")
	if place > 0:
		game.result.won = false
		game.result.detail = "%s in the final standings. The cup needs a first place." % ["Second", "Third", "Fourth", "Fifth", "Sixth"][mini(place - 1, 4)]
		var share := roundi(active.payout * [0.35, 0.2, 0.0][mini(place - 1, 2)] / 10.0) * 10
		game.result.payout += share
		game.profile.credits += share
		return 60
	game.result.won = true
	game.result.detail = "%s won" % active.title
	game.result.payout += active.payout
	game.profile.credits += active.payout
	summary.medal = 3
	return _reward_event(Data.chapter_of(active.id), 3, medal_of(active.id))


## [driver id, points] from first to last. A tie goes to the player.
func cup_table() -> Array:
	var cup: Variant = book().get("cup")
	if not cup is Dictionary:
		return []
	var rows: Array = []
	for id: String in cup.points:
		rows.append([id, int(cup.points[id])])
	rows.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[0] == "you"))
	return rows


## The condition module keeps dents on the car and sells repairs itself. Without it
## the bill comes at once.
## Only full damage costs money, and never more than a fifth of what is there.
func _repair_bill() -> int:
	if game.profile.settings.damage != 2 or _peak_damage < 0.05:
		return 0
	var price: int = Catalog.DATA[game.player.car_id].price
	var bill := _peak_damage * (REPAIR_RATE + price * 0.03)
	return roundi(minf(bill, game.profile.credits * 0.2) / 10.0) * 10


func gain_xp(amount: int) -> void:
	game.profile.xp += maxi(0, amount)


# --- Counters, achievements and rotating challenges -------------------------

func stats() -> Dictionary:
	return game.profile.record("stats")


func _count(key: String, amount := 1) -> void:
	stats()[key] = int(stats().get(key, 0)) + amount


## A counter by name. Some are read straight from the profile.
func counter(key: String) -> float:
	var profile = game.profile
	match key:
		"km": return profile.distance / 1000.0
		"wins": return profile.wins
		"top_speed": return profile.max_speed
		"level": return profile.level()
		"chapters": return chapters_done()
		"cars": return profile.cars.filter(func(car): return car.owned).size()
		"upgrades":
			var stages := 0
			for car: Dictionary in profile.cars:
				for part: String in profile.PARTS:
					stages += int(car[part])
			return stages
		"modes_won": return stats().keys().filter(func(k): return k.begins_with("wins_")).size()
	return float(stats().get(key, 0))


func _review() -> void:
	var earned: Dictionary = game.profile.record("achievements")
	for id: String in Goals.ACHIEVEMENTS:
		if earned.has(id):
			continue
		var goal: Array = Goals.ACHIEVEMENTS[id]
		if counter(goal[2]) >= goal[3]:
			earned[id] = Goals.today()
			game.profile.credits += goal[4]
			_announce("Achievement", goal[0], goal[4], "gold")
	for task: Dictionary in tasks():
		if not task.claimed and task.progress >= task.goal:
			_book_tasks().claimed.append(task.key)
			game.profile.credits += task.credits
			gain_xp(120 if task.span == "daily" else 400)
			_count("dailies")
			_announce("%s challenge" % task.span.capitalize(), task.text, task.credits, "ice")


func _announce(title: String, text: String, credits: int, tint: String) -> void:
	if game.game_state == "drive":
		notify(title.to_upper(), "%s   +%s" % [text, game.profile.money(credits)], tint)
		game.effects.cue("cash")
	elif summary.has("notes"):
		summary.notes.append("%s: %s   /   +%s" % [title, text, game.profile.money(credits)])


func _book_tasks() -> Dictionary:
	var record: Dictionary = game.profile.record("tasks")
	var day := Goals.today()
	var week := (day + 3) / 7
	if not record.get("base") is Dictionary or not record.get("claimed") is Array:
		record.clear()
		record.base = {}
		record.claimed = []
	for span: Array in [["day", day, "daily"], ["week", week, "weekly"]]:
		if int(record.get(span[0], -1)) == span[1]:
			continue
		# A new period: forget its old claims and count from here.
		record[span[0]] = span[1]
		record.claimed = record.claimed.filter(func(key): return not str(key).begins_with(span[2]))
		for i in 4:
			var task: Dictionary = Goals.deal(day)[i]
			if task.span == span[2]:
				record.base[span[2] + str(i)] = counter(task.stat)
	return record


## Today's challenges with progress: {text, goal, progress, credits, span, claimed, key}.
func tasks() -> Array:
	var record := _book_tasks()
	var deal := _deal_cache if _deal_day == Goals.today() else Goals.deal(Goals.today())
	_deal_cache = deal
	_deal_day = Goals.today()
	for i in deal.size():
		var task: Dictionary = deal[i]
		task.key = task.span + str(i)
		task.claimed = task.key in record.claimed
		task.progress = task.goal if task.claimed else clampf(counter(task.stat) - float(record.base.get(task.key, 0.0)), 0.0, task.goal)
	return deal
