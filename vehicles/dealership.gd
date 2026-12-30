extends RefCounted
## Buying, selling and collecting. A sale always returns clearly less than was
## spent, bonuses are paid once per profile, and the starter car cannot be sold,
## so no sequence of trades creates credits.

const Catalog = preload("res://vehicles/catalog.gd")
const Dress = preload("res://vehicles/customization.gd")
const Tuning = preload("res://vehicles/tuning.gd")

const PRICE_SHARE := 0.60
const PART_SHARE := 0.40
const LOOK_SHARE := 0.25
## id, title, credits
const BONUSES := [
	["three_classes", "Three different classes", 2500],
	["five_cars", "Five cars", 4000],
	["six_classes", "Six different classes", 6000],
	["ten_cars", "Ten cars", 10000],
	["every_class", "One of every class", 16000],
	["full_house", "The complete collection", 40000],
]


static func owned(profile) -> Array[int]:
	var out: Array[int] = []
	for i in profile.cars.size():
		if profile.cars[i].owned: out.append(i)
	return out


static func classes(profile) -> int:
	var seen := {}
	for i in owned(profile): seen[Catalog.class_of(i)] = true
	return seen.size()


## "" when the car was bought, otherwise the reason it was not.
## spaces is the room in the driver's garages; below zero there is no limit.
static func full(profile, spaces: int) -> String:
	if spaces < 0: return ""
	var parked := 0
	for car: Dictionary in profile.cars: parked += int(car.owned)
	return "Your garages are full: %d of %d spaces. Sell a car or buy a garage" % [parked, spaces] if parked >= spaces else ""


static func buy(profile, id: int, spaces: int = -1) -> String:
	if id < 0 or id >= Catalog.size(): return "Unknown car"
	if profile.cars[id].owned: return "You already own this car"
	var crowded := full(profile, spaces)
	if not crowded.is_empty(): return crowded
	var price: int = Catalog.DATA[id].price
	if profile.credits < price: return "%s short" % profile.money(price - profile.credits)
	profile.buy_or_select(id)
	return ""


static func spent_on_parts(profile, car: Dictionary) -> int:
	var sum := 0
	for part: String in profile.PARTS:
		for stage in clampi(int(car.get(part, 0)), 0, 3): sum += profile.PARTS[part][stage]
	return sum + Tuning.invested(car)


## What the dealer pays for a car in its present state.
static func resale(profile, id: int) -> int:
	var car: Dictionary = profile.cars[id]
	var value: float = Catalog.DATA[id].price * PRICE_SHARE + spent_on_parts(profile, car) * PART_SHARE + Dress.invested(car) * LOOK_SHARE
	var wear: Dictionary = car.wear if car.wear is Dictionary else {}
	value *= 1.0 - 0.15 * Tuning.number(wear.get("damage"), 0, 1, 0) - 0.15 * Tuning.number(wear.get("engine"), 0, 1, 0)
	return floori(value / 50.0) * 50


static func refusal(profile, id: int) -> String:
	if id < 0 or id >= profile.cars.size() or not profile.cars[id].owned: return "You do not own this car"
	if id == 0: return "Your first car is not for sale"
	if owned(profile).size() < 2: return "You cannot sell your last car"
	return ""


## Credits received, or 0 when the sale was refused.
static func sell(profile, id: int) -> int:
	if not refusal(profile, id).is_empty(): return 0
	var value := resale(profile, id)
	# The next owner gets the parts: a car bought again starts from new.
	var car: Dictionary = profile.cars[id]
	var fresh: Dictionary = profile._new_car(id)
	fresh.owned = false
	for key in fresh: car[key] = fresh[key]
	if profile.active == id: profile.active = 0
	profile.credits += value
	profile.save()
	return value


## Pay every collection bonus reached for the first time. Returns their titles.
static func collect(profile) -> Array[String]:
	var record: Dictionary = profile.record("collection")
	var paid: Array = record.bonuses if record.get("bonuses") is Array else []
	var out: Array[String] = []
	for bonus: Array in BONUSES:
		if bonus[0] in paid or not reached(profile, bonus[0]): continue
		paid.append(bonus[0])
		profile.credits += bonus[2]
		out.append("%s   /   +%s" % [bonus[1], profile.money(bonus[2])])
	if not out.is_empty():
		record.bonuses = paid
		profile.save()
	return out


static func reached(profile, key: String) -> bool:
	match key:
		"three_classes": return classes(profile) >= 3
		"six_classes": return classes(profile) >= 6
		"every_class": return classes(profile) >= Catalog.CLASSES.size()
		"five_cars": return owned(profile).size() >= 5
		"ten_cars": return owned(profile).size() >= 10
		"full_house": return owned(profile).size() == Catalog.size()
	return false


static func favourites(profile) -> Array:
	var list: Variant = profile.record("collection").get("favourites")
	return list.filter(func(id): return id is String and Catalog.index_of(id) >= 0) if list is Array else []


static func toggle_favourite(profile, id: int) -> void:
	var list := favourites(profile)
	var key: String = Catalog.DATA[id].id
	if key in list: list.erase(key)
	else: list.append(key)
	profile.record("collection").favourites = list
	profile.save()
