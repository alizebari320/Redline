extends RefCounted
## What a phone can afford: its class, the settings a new driver starts with there and
## the state of the battery. Saved choices are never changed by any of this.
##
## The rule: "Low" for less than 5.5 GB of memory, fewer than eight processor cores or a
## graphics chip of an entry-level series; "Medium" for everything else. High and Ultra
## are left to the player.

const LOW := 0
const MEDIUM := 1
const GB := 1073741824.0

## Stands in for the battery in tests: percent, or -2 to ask the device.
static var forced_charge := -2
## The same for the heat: a thermal status of Android, or -2.
static var forced_heat := -2
const SEVERE := 3 # Android's name for "the phone slows itself down"; 1 is light, 2 moderate


static func device_class() -> int:
	return classify(OS.get_memory_info().get("physical", -1), OS.get_processor_count(), RenderingServer.get_video_adapter_name())


static func classify(memory: int, cores: int, chip: String) -> int:
	# A phone sold with 6 GB reports a little less.
	if memory > 0 and memory < 5.5 * GB or cores < 8 or _entry_level(chip.to_lower()):
		return LOW
	return MEDIUM


## Series by name. An unknown chip is judged by memory and cores alone.
static func _entry_level(chip: String) -> bool:
	var number := 0
	for word in chip.replace("-", " ").split(" ", false):
		var digits := word.trim_prefix("g").trim_prefix("t")
		if digits.is_valid_int():
			number = digits.to_int()
			break
	if chip.contains("adreno"):
		return number > 0 and number < 640 # 8xx and 7xx are current, 640 was the best of 2019
	if chip.contains("mali"):
		# Two digits: G31 to G57 are the small ones. Three digits: G310 and G510 are.
		return chip.contains("mali-t") or number in [31, 51, 52, 57, 310, 510]
	return chip.contains("powervr") or chip.contains("videocore")


## Where a new profile on a phone differs from core/settings.gd.
static func first_settings(level: int) -> Dictionary:
	return {
		"graphics": level,
		"frame_limit": 2, # 60, with 30 one step to the left
		"dynamic": 1,
		"battery": 2,
		"traffic": 1 if level == LOW else 2,
		"pedestrians": 1,
		"mirrors": 0, # each mirror draws the city once more
	}


## After a crash while driving: everything at its lightest. The player can turn it up again.
static func gentle_settings() -> Dictionary:
	var out := first_settings(LOW)
	for key in ["shadows", "reflections", "occlusion", "antialias", "scale", "distance", "volumetric", "bloom", "particles", "detail", "motion_blur"]:
		out[key] = 0 # as the preset says
	out.pedestrians = 0
	return out


## Percent left, or -1 when unknown. Charging counts as full.
static func charge() -> int:
	if forced_charge > -2:
		return forced_charge
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return -1
	var context: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if context == null:
		return -1
	var battery: Variant = context.getSystemService("batterymanager")
	if battery == null:
		return -1
	if battery.isCharging():
		return 100
	var percent: Variant = battery.getIntProperty(4) # BATTERY_PROPERTY_CAPACITY
	return percent if percent is int and percent >= 0 and percent <= 100 else -1


## Android's thermal status from 0 (cool) to 6 (shutting down), or -1 when unknown.
static func heat() -> int:
	if forced_heat > -2:
		return forced_heat
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return -1
	var context: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if context == null:
		return -1
	var power: Variant = context.getSystemService("power")
	# Android 9 and older cannot tell.
	if power == null or not power.has_java_method("getCurrentThermalStatus"):
		return -1
	var status: Variant = power.getCurrentThermalStatus()
	return status if status is int and status >= 0 and status <= 6 else -1
