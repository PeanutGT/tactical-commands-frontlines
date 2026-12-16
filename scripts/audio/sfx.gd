class_name Sfx
extends Node
## Sound effects. Each sound has a name; a file `res://audio/sfx/<name>.ogg`
## (or .wav) replaces the built-in placeholder, which is synthesised at
## start-up, so real sounds can be dropped in without touching code.
## A small pool of players plays them; each sound has a minimum gap so a
## volley does not stack into noise.

const DIR: String = "res://audio/sfx"
const RATE: int = 22050
const VOICES: int = 10
const BUS_VOLUME_DB: float = -6.0

## Name -> [minimum gap between plays (s), volume dB].
const SOUNDS: Dictionary[StringName, Array] = {
	&"shot_small": [0.07, -14.0],
	&"shot_big": [0.12, -8.0],
	&"blast": [0.12, -6.0],
	&"vehicle_lost": [0.25, -4.0],
	&"deploy": [0.15, -8.0],
	&"order": [0.08, -12.0],
	&"alert": [3.0, -4.0],
	&"capture": [0.5, -6.0],
	&"lost_point": [0.5, -6.0],
	&"victory": [1.0, -2.0],
	&"defeat": [1.0, -2.0],
	&"click": [0.05, -12.0],
}

var muted: bool = false
var _streams: Dictionary[StringName, AudioStream] = {}
var _last: Dictionary[StringName, float] = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0


func _ready() -> void:
	for i: int in VOICES:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for id: StringName in SOUNDS:
		_streams[id] = _load(id)


## Plays `id` unless it played less than its gap ago.
func play(id: StringName) -> void:
	if muted or not _streams.has(id):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - _last.get(id, -100.0) < float(SOUNDS[id][0]):
		return
	_last[id] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[id]
	p.volume_db = float(SOUNDS[id][1]) + BUS_VOLUME_DB
	p.pitch_scale = randf_range(0.94, 1.06) if String(id).begins_with("shot") or id == &"blast" else 1.0
	p.play()


func stream(id: StringName) -> AudioStream:
	return _streams.get(id)


func _load(id: StringName) -> AudioStream:
	for ext: String in ["ogg", "wav"]:
		var path: String = "%s/%s.%s" % [DIR, id, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return placeholder(id)


## The built-in stand-in for `id`.
static func placeholder(id: StringName) -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(id)
	match id:
		&"shot_small":
			return _make(0.09, func(t: float) -> float: return rng.randf_range(-1, 1) * exp(-t * 60.0) * 0.7)
		&"shot_big":
			return _make(0.35, func(t: float) -> float:
				return (rng.randf_range(-1, 1) * 0.6 + sin(TAU * 70.0 * t) * 0.6) * exp(-t * 14.0))
		&"blast":
			return _make(0.7, _rumble(rng, 7.0))
		&"vehicle_lost":
			return _make(1.1, _rumble(rng, 4.0))
		&"deploy":
			return _make(0.22, _tones([520.0, 780.0], 0.11))
		&"order":
			return _make(0.06, func(t: float) -> float: return sin(TAU * 1200.0 * t) * exp(-t * 70.0) * 0.5)
		&"alert":
			return _make(0.5, _tones([880.0, 660.0, 880.0, 660.0], 0.12))
		&"capture":
			return _make(0.45, _tones([523.0, 659.0, 784.0], 0.15))
		&"lost_point":
			return _make(0.45, _tones([523.0, 415.0, 330.0], 0.15))
		&"victory":
			return _make(1.0, _tones([523.0, 659.0, 784.0, 1046.0], 0.25))
		&"defeat":
			return _make(1.2, _tones([392.0, 330.0, 262.0, 196.0], 0.3))
	return _make(0.03, func(t: float) -> float: return sin(TAU * 900.0 * t) * exp(-t * 120.0) * 0.4)


## Low filtered noise dying away at `decay` per second.
static func _rumble(rng: RandomNumberGenerator, decay: float) -> Callable:
	var state: Array[float] = [0.0]
	return func(t: float) -> float:
		state[0] = lerpf(state[0], rng.randf_range(-1, 1), 0.08)
		return clampf(state[0] * 4.0, -1.0, 1.0) * exp(-t * decay)


## Square-ish beeps, `each` seconds apiece.
static func _tones(freqs: Array, each: float) -> Callable:
	return func(t: float) -> float:
		var i: int = mini(int(t / each), freqs.size() - 1)
		var local: float = t - i * each
		var env: float = minf(local * 200.0, 1.0) * exp(-local * 6.0)
		return clampf(sin(TAU * float(freqs[i]) * t) * 1.6, -1.0, 1.0) * env * 0.35


static func _make(seconds: float, wave: Callable) -> AudioStreamWAV:
	var n: int = int(seconds * RATE)
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var v: float = clampf(float(wave.call(float(i) / RATE)), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w: AudioStreamWAV = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
