extends RefCounted
## Songs for the car radio: length, level, silence, repeatability and cost.

const Composer = preload("res://audio/composer.gd")

var t


func run(harness) -> void:
	t = harness
	_music()


## Peak, loudness and the step across the loop point, relative to full scale.
func measure(wav: AudioStreamWAV) -> Dictionary:
	var data := wav.data
	var count := data.size() / 2
	var peak := 0.0
	var energy := 0.0
	var stride := maxi(1, count / 60000)
	if stride % 2 == 0: stride += 1
	for i in range(0, count, stride):
		var s := data.decode_s16(i * 2) / 32768.0
		peak = maxf(peak, absf(s))
		energy += s * s
	var channels := 2 if wav.stereo else 1
	return {"peak": peak, "rms": sqrt(energy * stride / count), "seam": absf(data.decode_s16(0) - data.decode_s16(data.size() - 2 * channels)) / 32768.0}


func _music() -> void:
	var titles := {}
	for station in Composer.STATIONS.size():
		var composer := Composer.new()
		var began := Time.get_ticks_msec()
		var song := composer.render(station, 5)
		var spent := Time.get_ticks_msec() - began
		var m := measure(song)
		titles[composer.title] = true
		var seconds := song.get_length()
		t._check(seconds > 45.0 and seconds < 75.0 and song.data.size() < 7000000, "%s plays %d s from %.1f MB" % [Composer.STATIONS[station].name, seconds, song.data.size() / 1e6])
		t._check(m.peak < 0.96 and m.rms > 0.08 and m.rms < 0.4 and m.seam < 0.01, "%s level (peak %.2f, loudness %.2f)" % [Composer.STATIONS[station].name, m.peak, m.rms])
		# Nothing in the arrangement may leave a hole.
		var quiet := 0.0
		var data := song.data
		for second in int(seconds) - 5:
			var energy := 0.0
			for i in 500: energy += absf(data.decode_s16((second + 2) * Composer.RATE * 4 + i * 176) / 32768.0)
			quiet = maxf(quiet, float(energy / 500.0 < 0.004))
		t._check(quiet == 0.0, "%s has no silent second" % Composer.STATIONS[station].name)
		t._check(spent < 60000, "%s was written in %.1f s" % [Composer.STATIONS[station].name, spent / 1000.0])
	var one := Composer.new()
	one.render(3, 5)
	t._check(titles.size() == 4 and titles.has(one.title), "a seed always gives the same song")
	var stopped := Composer.new()
	stopped.cancelled = true
	t._check(stopped.render(0, 1) == null, "rendering can be cancelled")
