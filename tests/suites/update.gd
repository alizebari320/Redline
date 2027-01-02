extends RefCounted
## Installing over 3.0.0: its save, a replay and a ghost, all written by 3.0.0 itself, open in this game.

const Profile = preload("res://profile.gd")
const Catalog := preload("res://vehicles/catalog.gd")
const Ghost = preload("res://replay/ghost.gd")
const Clip := preload("res://replay/clip.gd")
const FROM := "res://tests/fixtures/update_3_0_0"


func run(t) -> void:
	for dir: String in ["ghosts", "replays"]: DirAccess.make_dir_recursive_absolute("user://" + dir)
	_bring("driver.json", Profile.FILE)
	_bring("update_1.ghost", "user://ghosts/update_1.ghost")
	_bring("drive.replay", "user://replays/drive.replay")
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FROM + "/driver.json"))
	var game = await t.launch()
	if not game: return
	var p = game.profile
	t._check(not p.read_only and p.warning.is_empty(), "a save of 3.0.0 loads cleanly")
	t._check(p.credits == old.credits and p.xp == old.xp and p.reputation == old.reputation and p.wins == old.wins and is_equal_approx(p.distance, old.distance), "progress is kept")
	t._check(Catalog.DATA[p.active].id == "mistral_x", "the chosen car is kept")
	var lost := ""
	for name: String in old.settings:
		if p.settings.get(name) != old.settings[name]: lost += " " + name
	for id: String in old.cars:
		if p.cars[Catalog.DATA.find_custom(func(d): return d.id == id)].engine != old.cars[id].engine: lost += " " + id
	t._check(lost == "" and old.cars.size() == Catalog.size(), "settings and the parts of every car are kept" + lost)
	var ghost = Ghost.fetch("update/1")
	t._check(ghost != null and absf(ghost.length() - 200 / 60.0) < 0.2, "a ghost of 3.0.0 opens")
	game.start_mode("free")
	var replay = game.module("replay")
	t._check(replay.saved().size() == 1 and replay.saved()[0].error == "", "a replay of 3.0.0 is listed")
	var clip: Variant = replay.fetch("drive.replay")
	t._check(clip is Clip and replay.watch(clip), "and plays")
	if clip is Clip:
		replay.viewer.seek(0.0)
		replay.viewer.advance(0.0)
		var start: Vector3 = replay.viewer._cars[0].position
		replay.viewer.seek(replay.viewer.length())
		replay.viewer.advance(0.0)
		var end: Vector3 = replay.viewer._cars[0].position
		t._check(start.distance_to(end) > 20.0 and Vector2(end.x, end.z).distance_to(Vector2(-476.5, 216.54)) < 3.0, "its car drives the recorded way, to %s" % end)
	game.command("back")
	await t.close(game)


func _bring(from: String, to: String) -> void:
	var file := FileAccess.open(to, FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(FROM + "/" + from))
	file.close()
