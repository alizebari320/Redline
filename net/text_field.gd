extends RefCounted
## One line of typing inside a menu page. The page forwards its raw input here.

var text := ""
var limit := 40
var secret := false
var active := false
var _before := ""


func _init(value: String = "", longest: int = 40, hide: bool = false) -> void:
	text = value
	limit = longest
	secret = hide


func begin() -> void:
	active = true
	_before = text


func shown() -> String:
	var out := "*".repeat(text.length()) if secret else text
	return out + "_" if active else out


## Returns "typing", "done", "cancelled", or "" when the event was not for the field.
func input(event: InputEvent) -> String:
	if not active:
		return ""
	if event is InputEventMouseButton and event.pressed or event is InputEventJoypadButton and event.pressed:
		active = false
		return "done"
	if not event is InputEventKey or not event.pressed:
		return "typing" if event is InputEventKey else ""
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			active = false
			return "done"
		KEY_ESCAPE:
			active = false
			text = _before
			return "cancelled"
		KEY_BACKSPACE:
			text = text.left(text.length() - 1)
			return "typing"
		KEY_V:
			if event.ctrl_pressed:
				_append(DisplayServer.clipboard_get())
				return "typing"
	if event.unicode >= 32 and not event.ctrl_pressed:
		_append(char(event.unicode))
	return "typing"


func _append(more: String) -> void:
	for i in mini(more.length(), limit):
		var c := more.unicode_at(i)
		if text.length() < limit and c >= 32 and c != 127:
			text += more[i]
