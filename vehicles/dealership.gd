extends RefCounted
## Showroom favourites use stable catalog IDs across saves.

const Catalog = preload("res://vehicles/catalog.gd")


static func favourites(profile) -> Array:
	var list: Variant = profile.record("collection").get("favourites")
	return list.filter(func(id): return id is String and Catalog.index_of(id) >= 0) if list is Array else []


static func toggle_favourite(profile, id: int) -> void:
	if id < 0 or id >= Catalog.size(): return
	var list := favourites(profile)
	var key: String = Catalog.DATA[id].id
	if key in list: list.erase(key)
	else: list.append(key)
	profile.record("collection").favourites = list
	profile.save()
