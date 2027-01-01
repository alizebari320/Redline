extends RefCounted
## Version 1 fixtures were written by the released 1.0 profile.gd.

const Profile = preload("res://profile.gd")
const NEVER := {"engine": 0, "tires": 0, "nitro": 0}


func _install(name: String, target: String = Profile.FILE) -> String:
	var text := FileAccess.get_file_as_string("res://tests/fixtures/%s.json" % name)
	_write(target, text)
	return text


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _clear() -> void:
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("driver") or name == "slot":
			DirAccess.remove_absolute("user://" + name)


func run(t) -> void:
	for name in ["profile_v1_new", "profile_v1_midgame", "profile_v1_veteran"]:
		_clear()
		var text := _install(name)
		var old: Dictionary = JSON.parse_string(text)
		var p = Profile.new()
		p.restore()
		t._check(not p.read_only and p.warning.is_empty(), name + " loads cleanly")
		_same(t, name + " migrated", p, old)
		t._check(p.save(), name + " saves in the new format")
		t._check(FileAccess.get_file_as_string(Profile.FILE + ".v1") == text, name + " original kept byte for byte")
		var again = Profile.new()
		again.restore()
		_same(t, name + " reloaded", again, old)
		t._check(again.save() and FileAccess.get_file_as_string(Profile.FILE + ".v1") == text, name + " original never overwritten")
	# A damaged main file recovers from a version 1 backup, and keeps that backup too.
	_clear()
	var source := _install("profile_v1_veteran", Profile.FILE + ".bak")
	_write(Profile.FILE, "{\"version\":1,\"cars\":[")
	var p = Profile.new()
	p.restore()
	t._check(p.credits == 122300 and p.recovering, "version 1 backup recovers a truncated save")
	t._check(p.save() and FileAccess.get_file_as_string(Profile.FILE + ".v1") == source, "recovered backup is preserved")
	# Files from a future release must never be replaced by an older game.
	_clear()
	_write(Profile.FILE, '{"version":99,"credits":5}')
	p = Profile.new()
	p.restore()
	t._check(p.read_only and not p.save() and FileAccess.get_file_as_string(Profile.FILE).contains("99"), "newer save left untouched")
	# New fields and foreign sections survive a round trip.
	_clear()
	p = Profile.new()
	p.record("career").flag = 3
	p.cars[0].fuel = 0.25
	p.cars[0].custom.paint = "00ff80"
	p.xp = 4200
	p.save()
	var q = Profile.new()
	q.restore()
	t._check(q.record("career").get("flag") == 3 and is_equal_approx(q.cars[0].fuel, 0.25) and q.xp == 4200, "records, fuel and XP round trip")
	t._check(q.paint(0).is_equal_approx(Color("00ff80")), "custom paint round trip")
	# Earlier version 2 profiles could lock cars. A missing balance is harmless.
	var legacy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Profile.FILE))
	legacy.erase("credits")
	legacy.active = "tempest_rs"
	legacy.cars.tempest_rs.owned = false
	legacy.cars.tempest_rs.tuning = {"gearbox": 2}
	legacy.cars.tempest_rs.wear = {"engine": 0.25}
	legacy.cars.erase("vanta_gt")
	_write(Profile.FILE, JSON.stringify(legacy))
	q = Profile.new()
	q.restore()
	t._check(not q.recovering and not q.read_only and q.active == 1 and q.cars.all(func(car): return car.owned), "legacy cars and new catalog entries are immediately available")
	t._check(q.credits == 0 and q.cars[1].tuning.gearbox == 2 and q.cars[1].wear.engine == 0.25 and q.xp == 4200 and q.save(), "tuning, wear and progress survive a missing balance")
	for value in ["x", {}, -5, 1e300, null]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Profile.FILE))
		data.xp = value
		data.cars.kairo_s1.fuel = value
		data.settings.graphics = value
		data.records = value
		_write(Profile.FILE, JSON.stringify(data))
		q = Profile.new()
		q.restore()
		t._check(q.xp >= 0 and q.cars[0].fuel >= 0 and q.cars[0].fuel <= 1 and q.settings.graphics in range(4) and q.records is Dictionary, "hostile value %s is contained" % [value])
	# Saving beside a drive ends in the same file, and a save right after it waits its turn.
	_clear()
	p = Profile.new()
	p.save()
	p.xp = 900
	t._check(p.save_soon() and p._settle(), "a save on the other thread works")
	q = Profile.new()
	q.restore()
	t._check(q.xp == 900 and not q.recovering and FileAccess.file_exists(Profile.FILE + ".bak") and not FileAccess.file_exists(Profile.FILE + ".new"), "and leaves the same files")
	p.xp = 1000
	p.save_soon()
	p.xp = 1100
	t._check(p.save(), "a proper save waits for it")
	q = Profile.new()
	q.restore()
	t._check(q.xp == 1100, "and has the last word")
	# Slots are independent.
	_clear()
	p = Profile.new()
	p.wins = 111
	p.save()
	q = Profile.new()
	q.select_slot(2)
	q.restore()
	t._check(q.wins == 0 and q.credits == 0 and q.cars.all(func(car): return car.owned), "empty slot starts with every car")
	q.wins = 222
	q.save()
	q.remember_slot()
	p = Profile.new()
	p.restore()
	t._check(p.wins == 111 and Profile.last_slot() == 2, "slots do not share progress")
	var before := 0
	for i in 60:
		p.xp = i * 700
		t._check(p.level() >= before, "level never falls") if p.level() < before else null
		before = p.level()
	t._check(before > 5, "levels advance with XP")
	_clear()


func _same(t, label: String, p, old: Dictionary) -> void:
	var ok := true
	t._check(p.cars.all(func(car): return car.owned), label + ": full catalog available")
	for i in 5:
		for key: String in old.cars[i]:
			if key == "owned": continue
			if p.cars[i][key] != old.cars[i][key] and not is_equal_approx(float(p.cars[i][key]), float(old.cars[i][key])):
				ok = false
	t._check(ok, label + ": vehicles, upgrades and paint")
	t._check(p.credits == int(old.credits) and p.active == int(old.active), label + ": credits and active car")
	t._check(p.wins == int(old.wins) and p.career == int(old.career), label + ": wins and career")
	ok = p.best.size() == old.best.size()
	for mode: String in old.best:
		ok = ok and is_equal_approx(p.best.get(mode, -1.0), old.best[mode])
	t._check(ok, label + ": best times")
	ok = true
	for key: String in old.settings:
		ok = ok and p.settings[key] == int(old.settings[key])
	t._check(ok, label + ": settings")
	if old.pos.size() == 2:
		t._check(p.saved_pos.is_equal_approx(Vector2(old.pos[0], old.pos[1])) and is_equal_approx(p.saved_yaw, old.yaw), label + ": location")
	if old.waypoint.size() == 2:
		t._check(p.waypoint.is_equal_approx(Vector2(old.waypoint[0], old.waypoint[1])), label + ": waypoint")
