extends RefCounted

const Lang = preload("res://core/badini.gd")
const Settings = preload("res://core/settings.gd")
const Options = preload("res://ui/pages/settings.gd")
const Plan = preload("res://world/plan.gd")
const Platform = preload("res://mobile/platform.gd")


func run(t) -> void:
	Platform.forced = 1
	var game = await t.launch()
	if not game: return
	game.interface._activate("locale")
	t._check(Lang.enabled and Lang.localize("FREE DRIVE") == "لێخوڕینا ئازاد", "live switch")
	for key in Settings.TABLE:
		t._check(Lang.rtl(Lang.localize(Settings.label(key))), "setting " + key)
		t._check(Lang.rtl(Lang.localize(Options.ABOUT[key])), "description " + key)
	for event in preload("res://missions/registry.gd").TABLE.values():
		for field in ["title", "about", "win", "lose"]:
			t._check(Lang.rtl(Lang.localize(event[field])), "event " + event.title + " " + field)
	for chapter in preload("res://missions/career_data.gd").CHAPTERS:
		t._check(Lang.rtl(Lang.localize(chapter.title)), "chapter " + chapter.title)
		for line in chapter.intro:
			t._check(Lang.rtl(Lang.localize(line[1])), "intro " + line[1])
		for event in chapter.events:
			for field in ["title", "brief"]:
				t._check(Lang.rtl(Lang.localize(event[field])), field + " " + event.title)
			for line in event.get("talk", []) + event.get("after", []):
				t._check(Lang.rtl(Lang.localize(line[1])), "story " + line[1])
	for c in "ڤڕێڵچپۆژگکەی": t._check(Lang.FACE.has_char(c.unicode_at(0)), "font covers " + c)
	var restored = game.Profile.new()
	restored.restore()
	t._check(restored.settings.language == 1, "saved choice")
	game.profile.settings.graphics = 0
	game._apply_settings()
	game.interface._activate("badinan")
	var world = game.module("streamer")
	t._check(game.game_state == "drive" and game.player.pos.distance_to(Plan.START) < 1.0, "coast shortcut")
	t._check(game.roads.route(Plan.START, game.SPAWN).size() > 2, "route to original world")
	t._check(world._signs.any(func(node): return node.visible and Lang.rtl(node.text)), "visible Badini shop signs")
	t._check(world._signs.size() <= 16, "mobile sign budget")
	var small: int = world._squares.size()
	world._far = world.FAR
	world._near = world.NEAR
	world._plan(Plan.START, Vector2.ZERO)
	print("NOTE low mobile %d squares versus %d full range" % [small, world._squares.size()])
	t._check(small * 2 < world._squares.size(), "low mobile streaming budget")
	game.change_setting("language", -1)
	t._check(Lang.localize("Free drive") == "Free drive", "English restored")
	await t.close(game)
	Platform.forced = -1
