extends RefCounted
## A bounded recording of up to SLOTS vehicles, RATE samples a second, 20 bytes each.
## Frames live in one preallocated ring, so a long drive keeps the last part only and
## recording never allocates. Also reads and writes the versioned .replay file format:
##
##   "RLRP"  u16 version  u32 header size  u32 raw size  32 bytes SHA-256 of the rest
##   header (JSON)  body (Zstandard; frame after frame, slot after slot)

const Catalog = preload("res://vehicles/catalog.gd")
const Dress = preload("res://vehicles/customization.gd")
const VERSION := 1
const MAGIC := "RLRP"
const PREFIX := 46
const RATE := 20
const SLOTS := 12
const SIZE := 20
const STRIDE := SLOTS * SIZE
const MAX_FRAMES := RATE * 300
const MAX_CAST := 400
const MAX_FILE := 3145728
const MAX_HEADER := 262144

enum { PRESENT = 1, BRAKE = 2, BOOST = 4, LIGHTS = 8, CUT = 16, SIREN = 32 }

## One vehicle at one instant, reused by callers to avoid allocations.
class Sample:
	var present := false
	var pos := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var roll := 0.0
	var speed := 0.0 # km/h, never negative
	var steer := 0.0
	var rpm := 0.0
	var gear := 1
	var drift := 0.0
	var flags := 0

## Frames kept, and the number of older ones already overwritten.
var frames := 0
var dropped := 0
## Who sits in a slot, and when: {slot, from, to, id, paint, wheel, wing, player}.
## "from" and "to" are absolute frame numbers; "to" is -1 while still recording.
var cast: Array[Dictionary] = []
## Free-form facts: mode, hour, weather, date, result.
var meta := {}

var _data := PackedByteArray()
var _capacity := 0
var _a := Sample.new()
var _b := Sample.new()


func _init(capacity: int = MAX_FRAMES) -> void:
	_capacity = clampi(capacity, 2, MAX_FRAMES)
	_data.resize(_capacity * STRIDE)


func clear() -> void:
	frames = 0
	dropped = 0
	cast.clear()
	meta.clear()


func length() -> float:
	return maxf(0.0, (frames - 1) / float(RATE))


# --- Recording --------------------------------------------------------------

func begin_frame() -> void:
	if frames == _capacity:
		dropped += 1
		if cast.size() > 0 and dropped % RATE == 0:
			cast = cast.filter(func(c): return c.to < 0 or c.to >= dropped)
	else:
		frames += 1
	var at := _row(frames - 1)
	for slot in SLOTS:
		_data[at + slot * SIZE + 18] = 0


## "id" is a body of cars.gd. "car" and "custom" describe a customised catalog car instead.
func enter(slot: int, id: int, paint: Color, wheel: int, wing: bool, player: bool = false, car: int = -1, custom: Dictionary = {}) -> void:
	leave(slot)
	if cast.size() >= MAX_CAST:
		return
	cast.append({"slot": slot, "from": dropped + maxi(0, frames - 1), "to": -1, "id": id, "paint": paint.to_html(false),
		"wheel": wheel, "wing": wing, "player": player, "car": car, "custom": custom})


func leave(slot: int) -> void:
	for i in range(cast.size() - 1, -1, -1):
		if cast[i].slot == slot and cast[i].to < 0:
			cast[i].to = dropped + frames - 1
			return


func write(slot: int, s: Sample) -> void:
	encode(_data, _row(frames - 1) + slot * SIZE, s)


static func encode(data: PackedByteArray, at: int, s: Sample) -> void:
	data.encode_s32(at, roundi(clampf(s.pos.x, -8e6, 8e6) * 256.0))
	data.encode_s32(at + 4, roundi(clampf(s.pos.z, -8e6, 8e6) * 256.0))
	data.encode_s16(at + 8, roundi(clampf(s.pos.y, -1023.0, 1023.0) * 32.0))
	data.encode_u16(at + 10, roundi(fposmod(s.yaw, TAU) / TAU * 65536.0) & 0xffff)
	data.encode_s8(at + 12, roundi(clampf(s.pitch, -1.0, 1.0) * 127.0))
	data.encode_s8(at + 13, roundi(clampf(s.roll, -1.0, 1.0) * 127.0))
	data.encode_u16(at + 14, roundi(clampf(s.speed, 0.0, 1023.0) * 64.0))
	data.encode_s8(at + 16, roundi(clampf(s.steer, -1.0, 1.0) * 127.0))
	data[at + 17] = roundi(clampf(s.rpm / 50.0, 0.0, 255.0))
	data[at + 18] = s.flags | PRESENT
	data[at + 19] = clampi(s.gear + 1, 0, 15) | roundi(clampf(s.drift, 0.0, 1.0) * 15.0) << 4


static func decode(data: PackedByteArray, at: int, s: Sample) -> void:
	s.flags = data[at + 18]
	s.present = s.flags & PRESENT != 0
	s.pos = Vector3(data.decode_s32(at) / 256.0, data.decode_s16(at + 8) / 32.0, data.decode_s32(at + 4) / 256.0)
	s.yaw = data.decode_u16(at + 10) / 65536.0 * TAU
	s.pitch = data.decode_s8(at + 12) / 127.0
	s.roll = data.decode_s8(at + 13) / 127.0
	s.speed = data.decode_u16(at + 14) / 64.0
	s.steer = data.decode_s8(at + 16) / 127.0
	s.rpm = data[at + 17] * 50.0
	s.gear = (data[at + 19] & 15) - 1
	s.drift = (data[at + 19] >> 4) / 15.0


# --- Reading ----------------------------------------------------------------

func _row(frame: int) -> int:
	return (dropped + frame) % _capacity * STRIDE


## State of a slot at a time in seconds from the start of the kept part.
func read(slot: int, time: float, out: Sample) -> void:
	if frames == 0:
		out.present = false
		return
	var x := clampf(time * RATE, 0.0, frames - 1.0)
	var i := mini(int(x), maxi(0, frames - 2))
	decode(_data, _row(i) + slot * SIZE, _a)
	decode(_data, _row(mini(i + 1, frames - 1)) + slot * SIZE, _b)
	blend(_a, _b, x - i, out)


static func blend(a: Sample, b: Sample, t: float, out: Sample) -> void:
	# A respawn, or a slot handed to another car, is a jump and not a movement.
	if not a.present or not b.present or b.flags & CUT:
		if t > 0.5 or not a.present:
			a = b
		t = 0.0
		b = a
	out.present = a.present
	out.flags = a.flags
	out.pos = a.pos.lerp(b.pos, t)
	out.yaw = lerp_angle(a.yaw, b.yaw, t)
	out.pitch = lerpf(a.pitch, b.pitch, t)
	out.roll = lerpf(a.roll, b.roll, t)
	out.speed = lerpf(a.speed, b.speed, t)
	out.steer = lerpf(a.steer, b.steer, t)
	out.rpm = lerpf(a.rpm, b.rpm, t)
	out.drift = lerpf(a.drift, b.drift, t)
	out.gear = a.gear


## Index into cast of the vehicle in a slot at a time, or -1.
func actor(slot: int, time: float) -> int:
	var frame := dropped + int(clampf(time * RATE, 0.0, maxf(0.0, frames - 1.0)))
	for i in range(cast.size() - 1, -1, -1):
		var c := cast[i]
		if c.slot == slot and c.from <= frame and (c.to < 0 or c.to >= frame):
			return i
	return -1


# --- Files ------------------------------------------------------------------

## An independent copy, so the recorder can go on while this one is watched.
func copy():
	var out = get_script().new(maxi(2, frames))
	out.frames = frames
	out.meta = meta.duplicate(true)
	out._data = _ordered()
	out._data.resize(out._capacity * STRIDE)
	for c in cast:
		if c.to < 0 or c.to >= dropped:
			var entry := c.duplicate()
			entry.from = maxi(0, c.from - dropped)
			entry.to = frames - 1 if c.to < 0 else mini(frames - 1, c.to - dropped)
			out.cast.append(entry)
	return out


func _ordered() -> PackedByteArray:
	var split := dropped % _capacity * STRIDE if frames == _capacity else 0
	if split == 0:
		return _data.slice(0, frames * STRIDE)
	return _data.slice(split) + _data.slice(0, split)


func to_bytes() -> PackedByteArray:
	var flat = copy()
	var raw := _ordered()
	var header := JSON.stringify({"rate": RATE, "slots": SLOTS, "frames": frames, "cast": flat.cast, "meta": meta}).to_utf8_buffer()
	var rest := header + raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := MAGIC.to_ascii_buffer()
	out.resize(14)
	out.encode_u16(4, VERSION)
	out.encode_u32(6, header.size())
	out.encode_u32(10, raw.size())
	return out + _digest(rest) + rest


static func _digest(data: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish()


## Returns "" or the reason the data is unusable. Nothing in the file is trusted:
## every size is checked before it is used, and unknown versions are refused.
func from_bytes(data: PackedByteArray) -> String:
	clear()
	if data.size() > PREFIX and data.size() <= MAX_FILE and _digest(data.slice(PREFIX)) != data.slice(14, PREFIX):
		return "The replay file is damaged."
	var header := parse_header(data)
	if header.has("error"):
		return header.error
	var raw_size: int = header.frames * STRIDE
	if data.decode_u32(10) != raw_size:
		return "The replay file is damaged."
	var raw := data.slice(PREFIX + data.decode_u32(6)).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		return "The replay file is damaged."
	_capacity = maxi(2, header.frames)
	_data = raw
	_data.resize(_capacity * STRIDE)
	frames = header.frames
	cast.assign(header.cast)
	meta = header.meta
	return ""


## Validated header, or {"error": text}. Enough for a list of saved replays.
static func parse_header(data: PackedByteArray) -> Dictionary:
	if data.size() < PREFIX or data.slice(0, 4) != MAGIC.to_ascii_buffer():
		return {"error": "This is not an Alpha Go replay."}
	if data.decode_u16(4) != VERSION:
		return {"error": "This replay needs another version of the game."}
	var size := data.decode_u32(6)
	if size > MAX_HEADER or data.size() < PREFIX + size or data.size() > MAX_FILE:
		return {"error": "The replay file is damaged."}
	var parser := JSON.new()
	if parser.parse(data.slice(PREFIX, PREFIX + size).get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return {"error": "The replay file is damaged."}
	var d: Dictionary = parser.data
	var count := _int(d.get("frames"), 0, MAX_FRAMES, -1)
	if count < 2 or _int(d.get("rate"), 0, 1000, 0) != RATE or _int(d.get("slots"), 0, 1000, 0) != SLOTS or not d.get("cast") is Array or d.cast.size() > MAX_CAST:
		return {"error": "The replay file is damaged."}
	var members: Array[Dictionary] = []
	for item: Variant in d.cast:
		if not item is Dictionary:
			return {"error": "The replay file is damaged."}
		var html := str(item.get("paint", ""))
		members.append({"slot": _int(item.get("slot"), 0, SLOTS - 1, 0), "from": _int(item.get("from"), 0, count - 1, 0),
			"to": _int(item.get("to"), 0, count - 1, count - 1), "id": _int(item.get("id"), 0, 255, 0),
			"paint": html if html.length() == 6 and html.is_valid_html_color() else "ffffff",
			"wheel": _int(item.get("wheel"), 0, 63, 0), "wing": item.get("wing") == true, "player": item.get("player") == true,
			"car": _int(item.get("car"), -1, Catalog.size() - 1, -1), "custom": {}})
		if members[-1].car >= 0:
			members[-1].custom = Dress.clean(members[-1].car, item.get("custom"))
	var facts := {}
	if d.get("meta") is Dictionary:
		for key: String in d.meta:
			var value: Variant = d.meta[key]
			if facts.size() < 24 and key.length() < 32 and (value is bool or (value is float and is_finite(value)) or (value is String and value.length() < 128)):
				facts[key] = value
	return {"frames": count, "cast": members, "meta": facts}


static func _int(value: Variant, low: int, high: int, fallback: int) -> int:
	if (value is float or value is int) and is_finite(value) and value >= low and value <= high:
		return int(value)
	return fallback
