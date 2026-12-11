class_name Sfx
extends Node
## Procedurally synthesized sound effects (no audio files). Each player gets
## their own bus panned toward their half of the screen.

const RATE := 22050

var streams: Dictionary[String, AudioStreamWAV] = {}
var drill: AudioStreamWAV


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_bus("P1", -0.55)
	_setup_bus("P2", 0.55)
	drill = _drill_loop()
	streams["break"] = _crunch()
	streams["ore"] = _chime(PackedFloat32Array([1318.5, 1975.5]), 0.32)
	streams["clank"] = _clank()
	streams["boom"] = _boom()
	streams["coin"] = _chime(PackedFloat32Array([1046.5, 1568.0, 2093.0]), 0.38)
	streams["level"] = _chime(PackedFloat32Array([523.3, 659.3, 784.0, 1046.5]), 0.7)
	streams["revive"] = _chime(PackedFloat32Array([392.0, 587.3, 784.0]), 0.5)
	streams["blip"] = _chime(PackedFloat32Array([880.0]), 0.08)


func bus_for(label: String) -> StringName:
	return StringName(label) if AudioServer.get_bus_index(label) >= 0 else &"Master"


## Plays sound `id` once, on `label`'s panned bus if a player label is given.
func play(id: String, label := "", pitch := 1.0, volume_db := 0.0) -> void:
	if not streams.has(id):
		return
	var p := AudioStreamPlayer.new()
	p.stream = streams[id]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.bus = bus_for(label) if label != "" else &"Master"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _setup_bus(bus_name: String, pan: float) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, &"Master")
	var panner := AudioEffectPanner.new()
	panner.pan = pan
	AudioServer.add_bus_effect(idx, panner)


# --- synthesis -------------------------------------------------------------------


func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Gritty motor + grinding teeth. 0.5 s with whole cycles so it loops cleanly.
func _drill_loop() -> AudioStreamWAV:
	var n := int(RATE * 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var saw := fmod(t * 56.0, 1.0) * 2.0 - 1.0
		var grind := signf(sin(TAU * 112.0 * t)) * (0.5 + 0.5 * sin(TAU * 18.0 * t))
		lp += (randf_range(-1.0, 1.0) - lp) * 0.25
		s[i] = saw * 0.28 + grind * 0.14 + lp * 0.35
	return _wav(s, true)


func _crunch() -> AudioStreamWAV:
	var n := int(RATE * 0.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 22.0)
		lp += (randf_range(-1.0, 1.0) - lp) * 0.35
		s[i] = (lp * 0.9 + sin(TAU * 85.0 * t) * 0.6) * env
	return _wav(s)


func _chime(freqs: PackedFloat32Array, length: float) -> AudioStreamWAV:
	var n := int(RATE * length)
	var s := PackedFloat32Array()
	s.resize(n)
	var step := length / freqs.size()
	for i in n:
		var t := float(i) / RATE
		var k := mini(int(t / step), freqs.size() - 1)
		var lt := t - k * step
		var f := freqs[k]
		var env := exp(-lt * 9.0) * minf(lt * 400.0, 1.0)
		s[i] = (sin(TAU * f * t) * 0.35 + sin(TAU * f * 2.0 * t) * 0.1) * env
	return _wav(s)


func _clank() -> AudioStreamWAV:
	var n := int(RATE * 0.14)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 40.0)
		s[i] = (
			(sin(TAU * 520.0 * t) + sin(TAU * 1230.0 * t) * 0.6 + sin(TAU * 2110.0 * t) * 0.4)
			* 0.3
			* env
		)
	return _wav(s)


func _boom() -> AudioStreamWAV:
	var n := int(RATE * 0.7)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 6.0)
		lp += (randf_range(-1.0, 1.0) - lp) * 0.08
		s[i] = (lp * 2.2 + sin(TAU * (55.0 - t * 30.0) * t) * 0.7) * env
	return _wav(s)
