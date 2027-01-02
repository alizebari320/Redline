extends RefCounted
## The wire format. Every message is a type byte and fixed-width fields; nothing is ever
## deserialised into objects. Readers never run past the data and callers must check
## "ok()" before using what they read, so a hostile packet can only be dropped.

const Sim = preload("res://vehicles/vehicle_sim.gd")
const Catalog = preload("res://vehicles/catalog.gd")
const Settings = preload("res://core/settings.gd")
const Dress = preload("res://vehicles/customization.gd")
const Flat = preload("res://vehicles/performance.gd")

## 3: the eastern loop of 3.0, where older builds know no road, and heavier BMWs.
## 4: every car handles anew and has its own data, so 3.0.0 would compute other positions.
const VERSION := 4
const MAGIC := 0x4e4c4452 # "RDLN"
const PORT := 27460
const DISCOVERY_PORT := 27461
const TICK := 1.0 / 60.0
const MAX_PLAYERS := 16
const CHANNELS := 2
const CONTROL := 0 # reliable, ordered
const STREAM := 1 # unreliable: inputs, snapshots, pings
const MAX_FROM_CLIENT := 512
const MAX_FROM_SERVER := 4096
const MAX_NAME := 20
const MAX_CHAT := 160
const INPUTS := 12 # newest inputs repeated in every packet, so losing a few packets costs nothing
const NOBODY := 255

enum { HELLO = 1, CHALLENGE, JOIN, WELCOME, REFUSED, INPUT, PING, PONG, CHAT, READY, LOOK, RESPAWN, CONFIG, START, STOP, KICK, BAN,
	AUTH, SPECTATE, ROSTER, ROOM, SNAPSHOT, SAID, NOTICE, STANDINGS, RESULTS }

const MODES := ["roam", "race", "time", "drag", "drift"]
const MODE_TITLES := {"roam": "Free roam", "race": "Street race", "time": "Time trial", "drag": "Drag race", "drift": "Drift battle"}
enum Phase { LOBBY, COUNTDOWN, RUNNING, RESULTS }

## Player flags in the roster, and car flags in snapshots.
enum { IS_READY = 1, IS_SPECTATOR = 2, IS_OFFLINE = 4, IS_ADMIN = 8, IS_DRIVING = 16 }
enum { BRAKING = 1, BOOSTING = 2, REVERSING = 4, GHOST = 8, FRESH = 16 }

const PARTS := ["engine", "tires", "nitro", "brakes", "suspension", "weight", "turbo"]
const CAR_BYTES := 21


## A flat dirt road, for the fingerprint.
class Gravel extends Flat.FlatRoad:
	func surface_at(_p: Vector2) -> Vector2: return Vector2(0.74, 0.5)


class Text:
	static func valid_utf8(raw: PackedByteArray) -> bool:
		var i := 0
		while i < raw.size():
			var b := raw[i]
			var more := 0 if b < 0x80 else (1 if b >= 0xc2 and b < 0xe0 else (2 if b >= 0xe0 and b < 0xf0 else (3 if b >= 0xf0 and b < 0xf5 else -1)))
			if more < 0 or b == 0 or i + more >= raw.size():
				return false
			for k in range(1, more + 1):
				if raw[i + k] & 0xc0 != 0x80:
					return false
			# Overlong forms, surrogates and code points past the end of Unicode.
			if (b == 0xe0 and raw[i + 1] < 0xa0) or (b == 0xed and raw[i + 1] >= 0xa0) or (b == 0xf0 and raw[i + 1] < 0x90) or (b == 0xf4 and raw[i + 1] >= 0x90):
				return false
			i += more + 1
		return true

	## One visible line: no control characters, direction overrides or invisible padding.
	static func clean(text: String, longest: int) -> String:
		var out := ""
		for i in text.length():
			var c := text.unicode_at(i)
			if c < 32 or (c >= 127 and c < 160) or (c >= 0x200b and c <= 0x200f) or (c >= 0x2028 and c <= 0x202e) or (c >= 0x2060 and c <= 0x206f) or c == 0xfeff:
				continue
			out += text[i]
			if out.length() >= longest:
				break
		return out.strip_edges()


class Writer:
	var data := PackedByteArray()
	var at := 0

	func _init(type: int, expected: int = 64) -> void:
		data.resize(expected)
		u8(type)

	func _room(n: int) -> int:
		if at + n > data.size():
			data.resize(maxi(data.size() * 2, at + n))
		at += n
		return at - n

	func u8(v: int) -> void: data[_room(1)] = clampi(v, 0, 255)
	func s8(v: int) -> void: data.encode_s8(_room(1), clampi(v, -128, 127))
	func u16(v: int) -> void: data.encode_u16(_room(2), clampi(v, 0, 65535))
	func s16(v: int) -> void: data.encode_s16(_room(2), clampi(v, -32768, 32767))
	func u32(v: int) -> void: data.encode_u32(_room(4), v & 0xffffffff)
	func s32(v: int) -> void: data.encode_s32(_room(4), v)
	func f32(v: float) -> void: data.encode_float(_room(4), v)

	func bytes(v: PackedByteArray) -> void:
		var start := _room(v.size())
		for i in v.size():
			data[start + i] = v[i]

	func text(v: String) -> void:
		var raw := v.to_utf8_buffer()
		while raw.size() > 255:
			v = v.left(v.length() - 1)
			raw = v.to_utf8_buffer()
		u8(raw.size())
		bytes(raw)

	func done() -> PackedByteArray:
		data.resize(at)
		return data


class Reader:
	var data: PackedByteArray
	var at := 1
	var bad := false

	func _init(packet: PackedByteArray) -> void:
		data = packet

	func _need(n: int) -> bool:
		if bad or at + n > data.size():
			bad = true
			return false
		at += n
		return true

	func u8() -> int: return data[at - 1] if _need(1) else 0
	func s8() -> int: return data.decode_s8(at - 1) if _need(1) else 0
	func u16() -> int: return data.decode_u16(at - 2) if _need(2) else 0
	func s16() -> int: return data.decode_s16(at - 2) if _need(2) else 0
	func u32() -> int: return data.decode_u32(at - 4) if _need(4) else 0
	func s32() -> int: return data.decode_s32(at - 4) if _need(4) else 0

	func f32() -> float:
		var v := data.decode_float(at - 4) if _need(4) else 0.0
		if not is_finite(v):
			bad = true
			return 0.0
		return v

	func bytes(n: int) -> PackedByteArray:
		return data.slice(at - n, at) if _need(n) else PackedByteArray()

	func text(longest: int) -> String:
		var raw := bytes(u8())
		if bad or raw.size() > longest * 4 or not Text.valid_utf8(raw):
			bad = true
			return ""
		return Text.clean(raw.get_string_from_utf8(), longest)

	## Everything was present and nothing is left over.
	func ok() -> bool:
		return not bad and at == data.size()


# --- Text -------------------------------------------------------------------

static func clean(text: String, longest: int) -> String:
	return Text.clean(text, longest)


# --- Password ---------------------------------------------------------------

## The password itself never travels: only proof of knowing it for this one challenge.
static func proof(password: String, nonce: PackedByteArray) -> PackedByteArray:
	var context := HMACContext.new()
	context.start(HashingContext.HASH_SHA256, ("redline:" + password).sha256_buffer())
	context.update(nonce)
	return context.finish()


## Compare without revealing where the first difference is.
static func same(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a.size() != b.size():
		return false
	var difference := 0
	for i in a.size():
		difference |= a[i] ^ b[i]
	return difference == 0


# --- Compatibility ----------------------------------------------------------

## Both ends must run the same physics on the same roads, so compare behaviour, not a label:
## three short drives, the car data and samples of the road network, rounded to centimetres.
static func fingerprint(roads) -> int:
	var parts := PackedStringArray([str(VERSION), ",".join(Sim.STATE), str(Catalog.DATA).md5_text()])
	# Rear drive in the dry with every aid, front drive in the rain with none, and a rally
	# car on gravel.
	for id: int in [0, 5, 8]:
		var car := Sim.new()
		car.setup(Gravel.new() if id == 8 else Flat.FlatRoad.new(), Catalog.spec(id))
		car.abs_on = id != 5
		car.traction_control = id != 5
		car.stability_control = id != 5
		car.steering_assist = id != 5
		car.place(Vector2.ZERO, 0.0)
		for i in 180:
			car.advance(TICK, {"gas": 1.0, "steer": 0.5 if i % 90 > 60 else -0.2, "handbrake": i > 150, "boost": i > 60 and i < 100, "brake": 0.5 if i > 100 and i < 130 else 0.0, "wet": float(id == 5)})
		parts.append("%d %d %d" % [roundi(car.pos.x * 100.0), roundi(car.pos.y * 100.0), roundi(car.yaw * 100.0)])
	for i in 48:
		var p := Vector2.from_angle(i * 2.4) * i * 17.0
		var q: Vector2 = roads.confine(p)
		parts.append("%d %d %d" % [roundi(q.x * 10.0), roundi(q.y * 10.0), roundi(roads.altitude(q) * 10.0)])
	return "|".join(parts).hash()


# --- Driver inputs: 5 bytes a tick --------------------------------------------

static func pack_input(c: Dictionary) -> int:
	var steer := roundi(clampf(c.get("steer", 0.0), -1.0, 1.0) * 127.0) + 128
	var gas := roundi(clampf(c.get("gas", 0.0), 0.0, 1.0) * 255.0)
	var brake := roundi(clampf(c.get("brake", 0.0), 0.0, 1.0) * 255.0)
	var clutch := roundi(clampf(c.get("clutch", 0.0), 0.0, 1.0) * 255.0)
	var shift := int(c.get("shift", 0))
	var bits := int(c.get("handbrake", false) == true) | int(c.get("boost", false) == true) << 1 | int(shift > 0) << 2 | int(shift < 0) << 3
	bits |= int(c.get("repair", false) == true) << 4
	return steer | gas << 8 | brake << 16 | clutch << 24 | bits << 32


## Fills a reused dictionary for VehicleSim.advance().
static func unpack_input(v: int, c: Dictionary) -> void:
	c.steer = clampf(((v & 255) - 128) / 127.0, -1.0, 1.0)
	c.gas = (v >> 8 & 255) / 255.0
	c.brake = (v >> 16 & 255) / 255.0
	c.clutch = (v >> 24 & 255) / 255.0
	c.handbrake = v >> 32 & 1 == 1
	c.boost = v >> 33 & 1 == 1
	c.shift = (v >> 34 & 1) - (v >> 35 & 1)
	c.repair = v >> 36 & 1 == 1

const NEUTRAL := 128
const HELD_INPUTS := ~(7 << 34) # Never repeat a gear change or repair.
const PARKED := 128 | 1 << 32 # handbrake


# --- What a player drives: about 60 bytes ------------------------------------------

static func default_look() -> Dictionary:
	return {"car": 0, "paint": Color("f53527"), "wheel": 0, "wing": false, "stages": 0, "prefs": 0b111100, "response": 2, "custom": Dress.clean(0, {})}


## The local player's car and driver aids, for joining.
static func look_from(profile) -> Dictionary:
	var id: int = profile.active
	var car: Dictionary = profile.cars[id]
	var stages := 0
	for i in PARTS.size():
		stages |= clampi(int(car.get(PARTS[i], 0)), 0, 3) << i * 2
	var s: Dictionary = profile.settings
	return {"car": id, "paint": profile.paint(id), "wheel": car.wheel, "wing": car.wing, "stages": stages,
		"prefs": clampi(s.gearbox, 0, 2) | s.abs << 2 | s.traction << 3 | s.stability << 4 | s.countersteer << 5, "response": s.steering,
		"custom": Dress.clean(id, car.get("custom"))}


static func write_look(w: Writer, look: Dictionary) -> void:
	w.u8(look.car)
	w.u32(look.paint.to_rgba32())
	w.u8(look.wheel)
	w.u8(int(look.wing))
	w.u16(look.stages)
	w.u8(look.prefs)
	w.u8(look.response)
	for key: String in Dress.OPTIONS:
		var value: Variant = look.custom[key]
		match Dress.OPTIONS[key][2]:
			"list": w.u8(value)
			"number": w.u8(255 if value < 0 else value)
			"text": w.text(value)
			"colour":
				w.u8(int(not value.is_empty()))
				if value: w.u32(Color(value).to_rgba32())


## Always returns a legal car, whatever was sent.
static func read_look(r: Reader) -> Dictionary:
	var out := {"car": r.u8(), "paint": Color.hex(r.u32() | 0xff), "wheel": r.u8(), "wing": r.u8() != 0, "stages": r.u16() & 0x3fff, "prefs": r.u8() & 63, "response": r.u8()}
	var custom := {}
	for key: String in Dress.OPTIONS:
		match Dress.OPTIONS[key][2]:
			"list": custom[key] = r.u8()
			"number": custom[key] = r.u8()
			"text": custom[key] = r.text(Dress.PLATE_LENGTH)
			"colour": custom[key] = Color.hex(r.u32() | 0xff).to_html(false) if r.u8() == 1 else ""
	if out.car >= Catalog.size() or out.wheel > 63 or out.response > Settings.limit("steering") or out.prefs & 3 == 3:
		r.bad = true
		out.car = 0
	# The game's own rules decide what a legal look is.
	out.custom = Dress.clean(out.car, custom)
	return out


static func upgrades(look: Dictionary) -> Dictionary:
	var out := {}
	for i in PARTS.size():
		out[PARTS[i]] = look.stages >> i * 2 & 3
	return out


## Apply everything about the driver and car that both ends must agree on.
static func prepare(sim, look: Dictionary, stock: bool, roads) -> void:
	sim.setup(roads, Catalog.spec(look.car), {} if stock else upgrades(look))
	sim.gearbox = look.prefs & 3
	sim.abs_on = look.prefs >> 2 & 1 == 1
	sim.traction_control = look.prefs >> 3 & 1 == 1
	sim.stability_control = look.prefs >> 4 & 1 == 1
	sim.steering_assist = look.prefs >> 5 & 1 == 1
	sim.damage_mode = Sim.Damage.ARCADE
	sim.fuel_on = false


static func response(look: Dictionary) -> float:
	return 0.7 + look.response * 0.15


# --- Complete state of one's own car -------------------------------------------

static func write_state(w: Writer, sim) -> void:
	for key: String in Sim.STATE:
		var v: Variant = sim.get(key)
		match typeof(v):
			TYPE_VECTOR2:
				w.f32(v.x)
				w.f32(v.y)
			TYPE_FLOAT: w.f32(v)
			TYPE_INT: w.s16(v)
			TYPE_BOOL: w.u8(int(v))
			TYPE_PACKED_FLOAT32_ARRAY:
				w.u8(v.size())
				for x: float in v:
					w.f32(x)


## Reads into the reader's "state"; the types come from a car of the same version.
static func read_state(r: Reader, like) -> Dictionary:
	var out := {}
	for key: String in Sim.STATE:
		match typeof(like.get(key)):
			TYPE_VECTOR2: out[key] = Vector2(r.f32(), r.f32())
			TYPE_FLOAT: out[key] = r.f32()
			TYPE_INT: out[key] = r.s16()
			TYPE_BOOL: out[key] = r.u8() != 0
			TYPE_PACKED_FLOAT32_ARRAY:
				var values := PackedFloat32Array()
				for i in mini(r.u8(), 16):
					values.append(r.f32())
				if values.size() != like.get(key).size():
					r.bad = true
				out[key] = values
	return out


# --- Other cars in a snapshot ---------------------------------------------------

class Car:
	var id := 0
	var flags := 0
	var pos := Vector2.ZERO
	var yaw := 0.0
	var velocity := Vector2.ZERO
	var steer := 0.0
	var spin := 0.0 # turning rate, radians a second
	var roll := 0.0
	var drift := 0.0
	var rpm := 900.0


static func write_car(w: Writer, id: int, flags: int, sim) -> void:
	w.u8(id)
	w.u8(flags | (BRAKING if sim.braking else 0) | (BOOSTING if sim.boosting else 0) | (REVERSING if sim.gear < 0 else 0))
	w.s32(roundi(clampf(sim.pos.x, -4e6, 4e6) * 256.0))
	w.s32(roundi(clampf(sim.pos.y, -4e6, 4e6) * 256.0))
	w.u16(roundi(fposmod(sim.yaw, TAU) / TAU * 65536.0) & 0xffff)
	w.s16(roundi(sim.velocity.x * 128.0))
	w.s16(roundi(sim.velocity.y * 128.0))
	w.s8(roundi(sim.steer_angle * 127.0))
	w.s8(roundi(sim.yaw_rate * 25.0))
	w.s8(roundi(sim.roll * 400.0))
	w.u8(roundi(sim.drift * 255.0))
	w.u8(roundi(sim.rpm / 50.0))


static func read_car(r: Reader, c: Car) -> void:
	c.id = r.u8()
	c.flags = r.u8()
	c.pos = Vector2(r.s32(), r.s32()) / 256.0
	c.yaw = r.u16() / 65536.0 * TAU
	c.velocity = Vector2(r.s16(), r.s16()) / 128.0
	c.steer = r.s8() / 127.0
	c.spin = r.s8() / 25.0
	c.roll = r.s8() / 400.0
	c.drift = r.u8() / 255.0
	c.rpm = r.u8() * 50.0


# --- Room rules ------------------------------------------------------------------

## key: [lowest, highest, default]. The order is the wire format.
const RULES := {
	"mode": [0, 4, 0], "track": [0, 15, 0], "laps": [1, 9, 2], "minutes": [1, 30, 3], "weather": [0, 7, 0], "time": [0, 8, 0],
	"contact": [0, 1, 1], "upgrades": [0, 1, 0], "max_players": [2, 16, 8],
}


static func default_rules() -> Dictionary:
	var out := {}
	for key: String in RULES:
		out[key] = RULES[key][2]
	return out


static func write_rules(w: Writer, rules: Dictionary) -> void:
	for key: String in RULES:
		w.u8(rules[key])


static func read_rules(r: Reader) -> Dictionary:
	var out := {}
	for key: String in RULES:
		var v := r.u8()
		if v < RULES[key][0] or v > RULES[key][1]:
			r.bad = true
		out[key] = clampi(v, RULES[key][0], RULES[key][1])
	return out


## Wetness of the road for each weather setting, as climate.gd leaves it after a while.
## The server decides it, never a client's sky.
const WET := [0.0, 1.0, 0.0, 0.0, 0.0, 0.532, 1.0, 1.0]

static func wetness(weather: int) -> float:
	return WET[clampi(weather, 0, WET.size() - 1)]
