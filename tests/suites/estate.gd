extends RefCounted
## Garages, businesses, sights, districts and hidden tags.

const Estate = preload("res://missions/estate.gd")
const DT := 1.0 / 60.0

var t
var game
var estate


func run(harness) -> void:
	t = harness
	game = await t.launch()
	if game == null: return
	estate = game.module("estate")
	_places()
	_buying()
	_perks()
	_discovery()
	_pages()
	_saving()
	await t.close(game)


func _places() -> void:
	var clear := true
	for id: String in Estate.properties():
		var spot: Dictionary = estate._spots[id]
		var stand := Vector2(spot.stand.x, spot.stand.z)
		clear = clear and game.roads.clearance(stand) > 0.8 and spot.kerb.distance_to(Estate.of(id).at) < 30.0
	t._check(clear, "every sign stands beside the road near its address")
	var apart := true
	for id: String in Estate.properties():
		for other: Dictionary in game.module("condition").Stops.PLACES:
			apart = apart and estate._spots[id].kerb.distance_to(other.road + other.side * 14.0) > 26.0
	t._check(apart, "none shares its bay with a station or shop")
	var on := true
	for tag: Vector3 in estate._tags:
		on = on and game.roads.clearance(Vector2(tag.x, tag.z)) < -1.5
	t._check(on, "all %d tags hang over a road" % Estate.TAGS.size())
	var close := []
	for i in Estate.TAGS.size():
		var moved := Vector2(estate._tags[i].x, estate._tags[i].z).distance_to(Estate.TAGS[i])
		if moved > 60.0: close.append([i, roundi(moved)])
	t._check(close.is_empty(), "tags are where the list says %s" % [close])
	var far := []
	for id: String in Estate.SIGHTS:
		var sight: Array = Estate.SIGHTS[id]
		if game.roads.closest(sight[1]).distance_to(sight[1]) > sight[2] - 5.0: far.append(id)
	t._check(far.is_empty(), "every sight can be reached by road %s" % [far])


func _buying() -> void:
	var profile = game.profile
	t._check(estate.owns("lockup") and estate.capacity() == 8, "everybody starts with one garage")
	profile.credits = 1000
	t._check(not estate.buy("eastgate").is_empty() and profile.credits == 1000 and not estate.owns("eastgate"), "no money, no garage")
	profile.credits = 20000
	t._check(estate.buy("eastgate").is_empty() and profile.credits == 2000 and estate.capacity() == 12, "a garage costs its price and adds its spaces")
	profile.credits = 90000
	t._check(not estate.buy("eastgate").is_empty() and profile.credits == 90000, "and is only sold once")
	t._check(not estate.buy("nowhere").is_empty() and profile.credits == 90000, "unknown places are not for sale")
	# On the road: stop at the sign, buy, then enter.
	game.command("free")
	settle_at("fuel")
	profile.credits = 90000
	var state := {}
	estate.hud(state)
	t._check(estate.here == "fuel" and String(state.get("prompt", "")).contains("Buy Quay Fuel"), "stopping at a sign offers the place")
	t._check(estate.action("interact") and estate.owns("fuel") and profile.credits == 66000, "one press buys it")
	t._check(estate.travel("eastgate") and game.player.pos.distance_to(estate._spots.eastgate.kerb) < 14.0 and game.roads.clearance(game.player.pos) < -1.0, "driving from an owned garage starts beside it")
	t._check(not estate.travel("hangar"), "but not from somebody else's")
	estate._check = 0.0
	estate.drive_step(DT)
	estate.action("interact")
	t._check(game.game_state == "garage", "the interact key opens the garage there")
	game.command("back")
	game.back_to_menu()
	game.start_mode("sprint")
	t._check(not estate.travel("eastgate"), "events cannot be left through a garage door")
	game.back_to_menu()


func settle_at(id: String) -> void:
	var spot: Dictionary = estate._spots[id]
	game.player.teleport(spot.road + spot.out * (spot.half - 4.0), 0.0)
	estate._check = 0.0
	estate.drive_step(DT)


func _perks() -> void:
	var condition = game.module("condition")
	var wear := {"engine": 1.0, "damage": 1.0, "zones": [1.0, 1.0, 1.0, 1.0], "tires": [1.0, 1.0, 1.0, 1.0]}
	var full: int = condition.bill(wear)
	t._check(full == condition.repair_price(wear), "repairs cost their full price at first")
	game.profile.credits = 200000
	estate.buy("body")
	t._check(condition.bill(wear) == ceili(full * 0.5), "the body shop halves them")
	t._check(estate.rate("fuel") == 0.5, "the fuel company halves fuel")
	t._check(estate.sponsor(2000) == 0, "no studio, no sponsors")
	estate.buy("sponsor")
	t._check(estate.sponsor(2000) == 200 and estate.sponsor(0) == 0, "sponsors pay a tenth of a prize")
	var before: int = game.profile.credits
	game.start_mode("sprint")
	var activity = game.activity
	activity.clock = 60.0
	activity.finish(true, "test", 2000)
	game._finish(true, activity.reward, activity.result_text, activity.clock)
	var summary: Dictionary = game.module("career").summary
	t._check(summary.notes.any(func(note): return note.begins_with("Sponsors")) and game.profile.credits == before + game.result.payout + game.result.bonus + summary.extras, "and the result page lists them")
	game.back_to_menu()


func _discovery() -> void:
	var book: Dictionary = estate.book()
	game.command("free")
	for list: String in ["sights", "districts", "tags"]: book[list].clear()
	var credits: int = game.profile.credits
	visit(Estate.SIGHTS.wheel[1])
	t._check(book.sights == ["wheel"] and book.districts == ["Sunset Bay"] and game.profile.credits == credits + Estate.SIGHT_PAY + Estate.DISTRICT_PAY, "a sight and its district pay when first seen %s %s" % [book.sights, book.districts])
	credits = game.profile.credits
	visit(Estate.SIGHTS.wheel[1])
	t._check(game.profile.credits == credits, "and only then")
	for id: String in Estate.SIGHTS: visit(Estate.SIGHTS[id][1])
	t._check(book.sights.size() == Estate.SIGHTS.size(), "every sight is found by driving there")
	# Drive through a tag rather than appearing on it.
	var tag: Vector3 = estate._tags[0]
	var at := Vector2(tag.x, tag.z)
	var way: Vector2 = game.roads.direction_of(game.roads.segment_at(at))
	game.player.teleport(at - way * 40.0, atan2(-way.x, -way.y))
	estate._check = 0.0
	estate.drive_step(DT)
	t._check(estate._shown.has(0) and estate._nodes[0].visible, "a tag shows when it is near")
	for i in 400:
		game.player.step(DT, {"gas": 1.0})
		estate.drive_step(DT)
		if "0" in book.tags: break
	t._check(book.tags == ["0"] and not estate._shown.has(0), "driving through collects it once")
	credits = game.profile.credits
	for i in range(1, Estate.TAGS.size()):
		game.player.teleport(Vector2(estate._tags[i].x, estate._tags[i].z), 0.0)
		estate._check = 0.0
		estate.drive_step(DT)
		estate.drive_step(DT)
	t._check(book.tags.size() == Estate.TAGS.size() and game.profile.credits - credits >= (Estate.TAGS.size() - 1) * Estate.TAG_PAY + Estate.ALL_TAGS_PAY, "all of them can be collected (%d)" % book.tags.size())
	estate._check = 0.0
	estate.drive_step(DT)
	t._check(estate._nodes.all(func(node): return not node.visible), "then the streets are clear")
	game.back_to_menu()


func visit(p: Vector2) -> void:
	game.player.teleport(game.roads.closest(p), 0.0)
	estate._check = 0.0
	estate.drive_step(DT)


func _pages() -> void:
	game.command("garage")
	game.command("page:estate")
	for tab in 3:
		t._check(game.interface.panel.size() == [5, 3, 0][tab], "property page %d lists its places" % tab)
		game.interface.queue_redraw()
		game.interface.custom().tab(1)
		game.interface._build()
	game.back_to_menu()


func _saving() -> void:
	game.profile.save()
	var copy = game.Profile.new()
	copy.file = game.profile.file
	copy.restore()
	t._check(copy.records.estate.owned == estate.book().owned and copy.records.estate.tags.size() == Estate.TAGS.size(), "property and finds survive a save")
	game.profile.records.estate = {"owned": ["eastgate", 4, "eastgate"], "tags": "x", "sights": null}
	estate._tidy()
	t._check(estate.book().owned == ["eastgate"] and estate.book().tags == [] and estate.capacity() == 12, "a damaged record is cleaned, not lost")
