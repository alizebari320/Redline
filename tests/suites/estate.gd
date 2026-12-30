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
	_claiming()
	_discovery()
	_pages()
	_event()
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


func _claiming() -> void:
	t._check(estate.owns("lockup") and estate.book().owned.is_empty(), "everybody starts with the home garage")
	t._check(estate.claim("eastgate").is_empty() and estate.owns("eastgate"), "a new driver can claim a garage immediately")
	t._check(not estate.claim("eastgate").is_empty() and not estate.claim("lockup").is_empty(), "owned garages cannot be claimed again")
	t._check(not estate.claim("nowhere").is_empty() and estate.book().owned == ["eastgate"], "only valid claims enter the record")
	game.command("free")
	settle_at("fuel")
	var state := {}
	estate.hud(state)
	t._check(estate.here == "fuel" and String(state.get("prompt", "")).contains("Claim Quay Fuel"), "stopping at a business offers a claim")
	t._check(estate.action("interact") and estate.owns("fuel") and not estate.action("interact"), "one press claims a business once")
	t._check(not estate.travel("fuel") and not estate.travel("hangar"), "travel requires an owned garage")
	settle_at("hangar")
	t._check(estate.action("interact") and estate.owns("hangar"), "one press claims a roadside garage")
	state.clear()
	estate.hud(state)
	t._check(String(state.get("prompt", "")).contains("Enter Hangar Nine"), "the claimed garage offers entry")
	t._check(game.profile.record("stats").properties == 3, "each garage and business claim counts once")
	t._check(estate.travel("eastgate") and game.player.pos.distance_to(estate._spots.eastgate.kerb) < 14.0 and game.roads.clearance(game.player.pos) < -1.0, "driving from an owned garage starts beside it")
	estate._check = 0.0
	estate.drive_step(DT)
	estate.action("interact")
	t._check(game.game_state == "garage", "the interact key opens the garage there")
	game.command("back")


func settle_at(id: String) -> void:
	var spot: Dictionary = estate._spots[id]
	game.player.teleport(spot.road + spot.out * (spot.half - 4.0), 0.0)
	estate._check = 0.0
	estate.drive_step(DT)


func _discovery() -> void:
	var book: Dictionary = estate.book()
	game.command("free")
	for list: String in ["sights", "districts", "tags"]: book[list].clear()
	var xp: int = game.profile.xp
	visit(Estate.SIGHTS.wheel[1])
	t._check(book.sights == ["wheel"] and book.districts == ["Sunset Bay"] and game.profile.xp == xp + Estate.SIGHT_XP + Estate.DISTRICT_XP, "a sight and its district grant XP when first seen %s %s" % [book.sights, book.districts])
	visit(Estate.SIGHTS.wheel[1])
	t._check(game.profile.xp == xp + Estate.SIGHT_XP + Estate.DISTRICT_XP, "revisiting earns no more XP")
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
	for i in range(1, Estate.TAGS.size()):
		game.player.teleport(Vector2(estate._tags[i].x, estate._tags[i].z), 0.0)
		estate._check = 0.0
		estate.drive_step(DT)
		estate.drive_step(DT)
	t._check(book.tags.size() == Estate.TAGS.size(), "all tags can be collected (%d)" % book.tags.size())
	var earned: int = book.sights.size() * Estate.SIGHT_XP + book.districts.size() * Estate.DISTRICT_XP + book.tags.size() * Estate.TAG_XP
	t._check(game.profile.xp == xp + earned, "every sight, district and tag grants XP once")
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
		for i in game.interface.panel.size():
			var row: Dictionary = game.interface.panel[i]
			if estate.owns(row.key): continue
			t._check(row.badge == "CLAIM", "%s offers a claim" % row.title)
			game.interface._activate(row.key)
			t._check(estate.owns(row.key) and game.interface.panel[i].badge == "OWNED", "%s is claimed in one press" % row.title)
		game.interface.queue_redraw()
		game.interface.custom().tab(1)
		game.interface._build()
	t._check(game.profile.record("stats").properties == Estate.properties().size() - 1, "all claims count toward property progress except the home garage")
	game.interface._activate("linden")
	t._check(game.game_state == "drive" and game.player.pos.distance_to(estate._spots.linden.kerb) < 14.0, "selecting a claimed garage starts a drive there")
	game.back_to_menu()


func _event() -> void:
	var owned: Array = estate.book().owned.duplicate()
	var xp: int = game.profile.xp
	game.start_mode("sprint")
	t._check(not estate.travel("eastgate"), "events cannot be left through a garage door")
	var activity = game.activity
	activity.clock = 60.0
	activity.finish(true, "test")
	game._finish(activity.won, activity.result_text, activity.clock)
	t._check(estate.book().owned == owned and game.profile.xp > xp, "finishing a sprint keeps property progress and grants XP")
	game.back_to_menu()


func _saving() -> void:
	game.profile.save()
	var copy = game.Profile.new()
	copy.file = game.profile.file
	copy.restore()
	t._check(copy.records.estate == estate.book() and copy.xp == game.profile.xp, "property, discoveries and XP survive a save")
	game.profile.records.estate = {"owned": ["eastgate", 4, "eastgate"], "tags": "x", "sights": null}
	estate._tidy()
	t._check(estate.book().owned == ["eastgate"] and estate.book().tags == [] and estate.owns("lockup"), "a damaged record keeps the valid garage and home")
