extends "res://core/module.gd"
## Tells automatic checks on a device what is on the screen: one line of JSON per
## second in the log. Only with --verbose.

var _on := OS.is_stdout_verbose()
var _wait := 0.0


func state_changed(_state: String) -> void:
	_wait = minf(_wait, 0.25)


func frame(dt: float) -> void:
	if not _on:
		return
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 1.0
	print("REDLINE probe ", JSON.stringify(report()))


func report() -> Dictionary:
	var ui = game.interface
	var to_screen: Transform2D = get_viewport().get_screen_transform()
	var rows := {}
	if ui.visible:
		if game.game_state == "map":
			rows.close_map = _flat(to_screen * ui.point_of(ui.custom().CLOSE.get_center()))
		for row: Dictionary in ui.panel:
			if ui.row_shown(row):
				rows[row.key] = _flat(to_screen * ui.point_of(ui.row_rect(row).get_center()))
	var spots := {}
	var touch = game.module("touch")
	if touch and touch.has_method("spots") and touch.active():
		var places: Dictionary = touch.spots()
		for key: String in places:
			spots[key] = _flat(places[key])
	var player = game.player
	return {"state": game.game_state, "mode": game.mode, "rows": rows, "spots": spots, "dialog": ui.dialog_open(),
		"speed": roundi(player.speed), "gear": player.gear, "x": snappedf(player.pos.x, 0.1), "z": snappedf(player.pos.y, 0.1), "yaw": snappedf(player.yaw, 0.01),
		"camera": game.profile.settings.camera, "nitro": snappedf(player.nitro, 0.01), "boosting": player.boosting,
		"damage": player.damage, "fps": roundi(Engine.get_frames_per_second()),
		"size": _flat(Vector2(DisplayServer.window_get_size())), "renderer": RenderingServer.get_video_adapter_name(),
		"memory": roundi(OS.get_static_memory_usage() / 1048576.0)}


static func _flat(p: Vector2) -> Array:
	return [roundi(p.x), roundi(p.y)]
