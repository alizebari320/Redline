extends RefCounted
## Try another time of day or weather without touching the player's settings,
## then put every value of the sky and road back exactly as it was.

var game
var active := false
var time := -1
var weather := -1
var _kept := {}


func _init(owner) -> void:
	game = owner


## Indices of the "time" and "weather" settings; -1 keeps the current one. "hour" overrides the clock.
func show(next_time: int, next_weather: int, hour: float = -1.0) -> void:
	var climate = game.climate
	if not active:
		active = true
		_kept.clear()
		for property in climate.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and typeof(climate.get(property.name)) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
				_kept[property.name] = climate.get(property.name)
		# A half-finished change of weather.
		for key: String in ["_now", "_rate"]:
			if key in climate:
				_kept[key] = climate.get(key).duplicate()
	time = next_time
	weather = next_weather
	var wanted: Dictionary = game.profile.settings.duplicate()
	if time >= 0:
		wanted.time = time
	if weather >= 0:
		wanted.weather = weather
	climate.apply(wanted)
	if hour >= 0.0:
		climate.hour = hour
	elif time < 0:
		climate.hour = _kept.hour
	_refresh()


func restore() -> void:
	if not active:
		return
	active = false
	time = -1
	weather = -1
	game.climate.apply(game.profile.settings)
	for key: String in _kept:
		game.climate.set(key, _kept[key])
	_kept.clear()
	game.roads.set_wet(game.climate.wet)
	_refresh()


func _refresh() -> void:
	if game.climate.has_method("_refresh"):
		game.climate._refresh(true)
