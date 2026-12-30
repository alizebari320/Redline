extends RefCounted
## Save file formats, oldest to newest. Each step converts exactly one version.
##
## 1 (game 1.0): "cars" is an array of five in showroom order, "active" an index.
## 2 (game 1.1): "cars" is keyed by catalog id, so vehicles can be added freely.
##    Adds xp, reputation, records and per-car condition and tuning.

const Catalog = preload("res://vehicles/catalog.gd")
const CURRENT := 2
const FIRST_FIVE := ["kairo_s1", "tempest_rs", "vanta_gt", "mistral_x", "solstice_r"]


## Returns valid data in the current format, or {} if it cannot be trusted.
## A file from a newer game is returned as is; the caller must not overwrite it.
static func upgrade(data: Dictionary) -> Dictionary:
	var version: Variant = data.get("version")
	if not (version is int or version is float) or version < 1:
		return {}
	data.version = int(version)
	if data.version > CURRENT:
		return data
	var original: int = data.version
	if data.version == 1:
		data = _from_1(data)
	if data.is_empty() or not _valid(data):
		return {}
	if original < CURRENT:
		data.migrated_from = original
	return data


static func _from_1(old: Dictionary) -> Dictionary:
	if not old.get("cars") is Array or old.cars.size() != 5:
		return {}
	var garage := {}
	for i in 5:
		var car: Variant = old.cars[i]
		if not car is Dictionary or not car.get("owned") is bool:
			return {}
		garage[FIRST_FIVE[i]] = car.duplicate()
	var data := old.duplicate()
	data.version = 2
	data.cars = garage
	var active: Variant = old.get("active")
	data.active = FIRST_FIVE[clampi(int(active) if active is int or active is float else 0, 0, 4)]
	# Reward the history of returning drivers instead of starting them at level 1.
	var wins: Variant = old.get("wins")
	data.xp = int(clampf(wins if wins is int or wins is float else 0.0, 0.0, 200.0)) * 150
	return data


static func _valid(data: Dictionary) -> bool:
	if not data.get("cars") is Dictionary or not data.get("settings") is Dictionary:
		return false
	if not (data.get("credits") is int or data.get("credits") is float):
		return false
	var starter: Variant = data.cars.get(FIRST_FIVE[0])
	return starter is Dictionary and starter.get("owned") == true
