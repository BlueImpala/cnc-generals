class_name Sfx
extends Node
## Placeholder sound: every effect and the music loop are synthesized in code (no audio files yet).
## Battle sounds play in 3D at their position; interface sounds and music play flat.

const RATE := 22050
const POOL := 24                     # 3D voices at once
const SOUNDS := ["rifle", "mg", "cannon", "rocket", "missile", "flame", "explosion", "big_explosion",
	"alert", "click", "build", "ready"]


var enabled := true
var played := 0                      # for tests
var music: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer3D] = []
var _ui: AudioStreamPlayer
var _next := 0


func _ready() -> void:
	for i in POOL:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 25.0
		v.max_distance = 160.0
		v.bus = "Master"
		add_child(v)
		_voices.append(v)
	_ui = AudioStreamPlayer.new()
	add_child(_ui)
	music = AudioStreamPlayer.new()
	music.volume_db = -16.0
	add_child(music)


func _exit_tree() -> void:
	for v in _voices:
		v.stop()
		v.stream = null
	for p in [_ui, music]:
		p.stop()
		p.stream = null


## The stream for a sound name (synthesized on first use).
static func stream(name: String) -> AudioStreamWAV:
	var cache: Dictionary = (Engine.get_main_loop() as SceneTree).root.get_node("Game").sound_cache
	if not cache.has(name):
		cache[name] = _make(name)
	return cache[name]


func play_at(name: String, pos: Vector3, volume_db := 0.0) -> void:
	if not enabled or not is_inside_tree():
		return
	var v := _voices[_next]
	_next = (_next + 1) % POOL
	v.stream = stream(name)
	v.volume_db = volume_db
	v.pitch_scale = randf_range(0.92, 1.08)
	v.global_position = pos
	v.play()
	played += 1


func play_ui(name: String, volume_db := -4.0) -> void:
	if not enabled or not is_inside_tree():
		return
	_ui.stream = stream(name)
	_ui.volume_db = volume_db
	_ui.play()
	played += 1


func play_music() -> void:
	if not enabled or not is_inside_tree():
		return
	music.stream = stream("music")
	if not music.playing:
		music.play()


## Hook a game session up: shots, hits, deaths and the local player's alerts make sounds.
func listen_to(session: GameSession) -> void:
	session.shot_fired.connect(_on_shot)
	session.impact.connect(_on_impact)
	session.alert.connect(func(p, kind, _t, _pos):
		if p == session.local_player:
			play_ui({"construction_complete": "build", "unit_ready": "ready"}.get(kind, "alert")))


func _on_shot(weapon: Weapon, pos: Vector3) -> void:
	match weapon.projectile:
		"bullet":
			play_at("mg" if weapon.reload < 0.4 else "rifle", pos, -8.0)
		"shell":
			play_at("cannon", pos, -2.0)
		"rocket":
			play_at("rocket", pos, -4.0)
		"missile":
			play_at("missile", pos, -4.0)
		"flame":
			play_at("flame", pos, -10.0)


func _on_impact(kind: String, splash: float, pos: Vector3) -> void:
	if kind in ["shell", "rocket", "missile"]:
		play_at("big_explosion" if splash >= 3.0 else "explosion", pos, -3.0)


# ------------------------------------------------------------------ synthesis

static func _make(name: String) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	match name:
		"rifle":
			s = _noise_burst(0.12, 30.0, 0.25)
		"mg":
			s = _noise_burst(0.07, 45.0, 0.2)
		"cannon":
			s = _mix(_noise_burst(0.5, 7.0, 0.55), _tone(55.0, 0.5, 8.0, 0.6))
		"rocket":
			s = _sweep_noise(0.6, 3.5)
		"missile":
			s = _mix(_sweep_noise(0.45, 5.0), _sweep(900.0, 300.0, 0.45, 0.15))
		"flame":
			s = _noise_burst(0.3, 6.0, 0.08)
		"explosion":
			s = _mix(_noise_burst(0.8, 4.5, 0.75), _tone(45.0, 0.8, 5.0, 0.7))
		"big_explosion":
			s = _mix(_noise_burst(1.4, 2.8, 0.9), _tone(35.0, 1.4, 3.0, 0.8))
		"alert":
			s = _beeps([880.0, 660.0], 0.14)
		"click":
			s = _tone(1200.0, 0.04, 60.0, 0.3)
		"build":
			s = _beeps([523.0, 659.0, 784.0], 0.1)
		"ready":
			s = _beeps([660.0, 880.0], 0.1)
		"music":
			return _music()
	return _to_wav(s, false)


static func _noise_burst(length: float, decay: float, lowpass: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(length * RATE))
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(length * 1000.0 + decay * 10.0)
	for i in out.size():
		var t := float(i) / RATE
		y += (rng.randf_range(-1.0, 1.0) - y) * lowpass      # simple low-pass for a duller crack
		out[i] = y * exp(-t * decay) * 1.6
	return out


static func _sweep_noise(length: float, decay: float) -> PackedFloat32Array:
	var out := _noise_burst(length, decay, 0.12)
	for i in out.size():
		var t := float(i) / out.size()
		out[i] *= minf(t * 8.0, 1.0)       # whoosh: fade in quickly
	return out


static func _tone(freq: float, length: float, decay: float, amp: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(length * RATE))
	for i in out.size():
		var t := float(i) / RATE
		out[i] = sin(TAU * freq * t) * exp(-t * decay) * amp
	return out


static func _sweep(f0: float, f1: float, length: float, amp: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(length * RATE))
	var phase := 0.0
	for i in out.size():
		var k := float(i) / out.size()
		phase += TAU * lerpf(f0, f1, k) / RATE
		out[i] = sin(phase) * amp * (1.0 - k)
	return out


static func _beeps(freqs: Array, each: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in freqs:
		var b := _tone(f, each, 6.0, 0.35)
		for i in b.size():
			b[i] *= minf(float(i) / 200.0, 1.0)
		out.append_array(b)
	return out


static func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate() if a.size() >= b.size() else b.duplicate()
	var other := b if a.size() >= b.size() else a
	for i in other.size():
		out[i] += other[i]
	return out


## A slow, low synth pad over a four-chord loop (16 s), with a soft pulse.
static func _music() -> AudioStreamWAV:
	var chords := [[110.0, 130.8, 164.8], [87.3, 110.0, 130.8], [98.0, 123.5, 146.8], [82.4, 103.8, 123.5]]
	var bar := 4.0
	var out := PackedFloat32Array()
	out.resize(int(bar * chords.size() * RATE))
	for i in out.size():
		var t := float(i) / RATE
		var c: Array = chords[int(t / bar) % chords.size()]
		var in_bar := fmod(t, bar)
		var env := minf(in_bar / 0.8, 1.0) * minf((bar - in_bar) / 0.8, 1.0)
		var v := 0.0
		for f in c:
			v += sin(TAU * f * t) * 0.18 + sin(TAU * f * 2.0 * t + 0.5) * 0.05
		var pulse := (1.0 - fmod(t * 2.0, 1.0)) * 0.12 * sin(TAU * c[0] * 0.5 * t)
		out[i] = v * env * 0.6 + pulse
	return _to_wav(out, true)


static func _to_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w
