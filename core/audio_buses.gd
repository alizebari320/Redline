extends RefCounted
## Mixer layout. Everything plays through one of these buses, never Master directly.

## bus: setting that controls it
const BUSES := {"Engine": "engine_volume", "Effects": "effects_volume", "Ambient": "ambient_volume",
	"Music": "music_volume", "UI": "ui_volume", "Voice": "voice_volume"}


static func install() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	# Several loud layers can overlap in a crash; catch the peaks before they clip.
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.8
		AudioServer.add_bus_effect(0, limiter)


## Echo inside a tunnel, 0..1, on the car's own sounds.
static func echo(amount: float) -> void:
	for bus in ["Engine", "Effects"]:
		var index := AudioServer.get_bus_index(bus)
		if AudioServer.get_bus_effect_count(index) == 0:
			if amount <= 0.0: continue
			var room := AudioEffectReverb.new()
			room.room_size = 0.72
			room.damping = 0.35
			room.predelay_msec = 45.0
			room.hipass = 0.18
			AudioServer.add_bus_effect(index, room)
		AudioServer.set_bus_effect_enabled(index, 0, amount > 0.0) # costs nothing outside
		var reverb: AudioEffectReverb = AudioServer.get_bus_effect(index, 0)
		reverb.wet = amount * 0.34
		reverb.dry = 1.0 - amount * 0.12


static func apply(settings: Dictionary) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(settings.sound * 0.10, 0.0001)))
	AudioServer.set_bus_mute(0, settings.sound == 0)
	for bus: String in BUSES:
		var index := AudioServer.get_bus_index(bus)
		var level: int = settings[BUSES[bus]]
		# Eight of ten is unity gain; the last two steps add up to 2.5 dB.
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(pow(level / 8.0, 1.4), 0.0001)))
		AudioServer.set_bus_mute(index, level == 0)
