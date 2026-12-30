class_name Sfx
extends Node
## Sound effects. Each sound has a name; a file `res://audio/sfx/<name>.ogg`
## (or .wav), or several called <name>_a_1, <name>_a_2, <name>_b_1 ...,
## replaces the built-in placeholder, which is synthesised at start-up, so real
## sounds can be dropped in without touching code. The letters are different
## recordings of the same kind of sound, the numbers versions of one. All are
## mixed, but a gun keeps to one letter (BattleSounds.Cue.voice).
## The sounds of the fighting have players of their own, behind a limiter, so
## that a volley neither cuts off an alert nor overloads the speakers; each
## sound has a minimum gap so that it does not stack into noise.

const DIR: String = "res://audio/sfx"
const RATE: int = 22050
const VOICES: int = 10
const BATTLE_VOICES: int = 24
const ENGINE_VOICES: int = 8
## How fast an engine comes and goes, and how much louder a newcomer has to be
## to push one out.
const ENGINE_DB_PER_SEC: float = 50.0
const ENGINE_KEEP_DB: float = 4.0
## Left, middle and right: Godot pans buses, not plain players.
const BATTLE_BUSES: Array[StringName] = [&"BattleLeft", &"BattleMid", &"BattleRight"]
const BATTLE_BUS: StringName = &"Battle"
const PAN: float = 0.6
const BUS_VOLUME_DB: float = -6.0
## How fast a sound already playing follows the view, and the time (s) in
## which the battle covers most of the way to a new zoom.
const FADE_DB_PER_SEC: float = 80.0
const ZOOM_SEC: float = 0.15

## Name -> [minimum gap between plays (s), volume dB].
const SOUNDS: Dictionary[StringName, Array] = {
	&"rifle": [0.06, -4.0],
	&"mg": [0.09, -4.0],
	&"cannon": [0.1, 2.0],
	&"explosion": [0.1, 3.0],
	&"near_miss": [0.25, -5.0],
	&"armor_ping": [0.08, -7.0],
	&"armor_bounce": [0.08, 0.0],
	&"armor_pierce": [0.08, 2.0],
	&"tank_drive": [0.0, -3.0],
	&"truck_drive": [0.0, -5.0],
	&"engine_idle": [0.0, -11.0],
	&"vehicle_lost": [0.25, -4.0],
	&"deploy": [0.15, -8.0],
	&"order": [0.08, -12.0],
	&"alert": [3.0, -4.0],
	&"capture": [0.5, -4.0],
	&"lost_point": [0.5, -4.0],
	&"victory": [1.0, -2.0],
	&"defeat": [1.0, -2.0],
	&"click": [0.05, -12.0],
}

var muted: bool = false
## How close the view is (0 the whole map, 1 right in); the battle follows.
var closeness: float = 1.0
var _heard_close: float = 1.0
## Sound -> its kinds, each an Array[AudioStream] of versions.
var _streams: Dictionary[StringName, Array] = {}
## The one each sound played last.
var _played: Dictionary[StringName, AudioStream] = {}
var _last: Dictionary[StringName, float] = {}
## Seconds of frames shown, not of the wall clock, so that a film made with
## --write-movie sounds like the game.
var _clock: float = 0.0
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _battle_players: Array[AudioStreamPlayer] = []
var _battle_next: int = 0
## What each battle player is playing, and how it is heard (as play_battle).
var _battle_cues: Array[BattleSounds.Cue] = []
var _heard: Callable
## Engines being heard, by vehicle and sound: [sound, player].
var _engines: Dictionary[Vector2i, Array] = {}
var _engine_players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	_make_buses()
	for i: int in VOICES + BATTLE_VOICES:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		(_players if i < VOICES else _battle_players).append(p)
	_battle_cues.resize(BATTLE_VOICES)
	# Twice as many as are heard, for those fading out meanwhile.
	for i: int in ENGINE_VOICES * 2:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_engine_players.append(p)
	for id: StringName in SOUNDS:
		_streams[id] = load_all(id)
	for id: StringName in EngineSounds.IDS:
		for kind: Array in _streams[id]:
			for s: AudioStream in kind:
				if s is AudioStreamOggVorbis:
					(s as AudioStreamOggVorbis).loop = true


func _process(delta: float) -> void:
	_clock += delta
	_heard_close = lerpf(closeness, _heard_close, exp(-delta / ZOOM_SEC))
	var bus: int = AudioServer.get_bus_index(BATTLE_BUS)
	AudioServer.set_bus_volume_db(bus, BattleSounds.zoom_db(_heard_close) + GameSettings.volume_db(&"battle_volume"))
	(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = BattleSounds.zoom_cutoff(_heard_close)
	for i: int in _battle_players.size():
		var p: AudioStreamPlayer = _battle_players[i]
		if p.playing and _battle_cues[i] != null:
			p.volume_db = glide(p.volume_db, _level(_battle_cues[i], (_heard.call(_battle_cues[i]) as Vector2).x), delta)


static func glide(from: float, to: float, delta: float) -> float:
	return move_toward(from, to, FADE_DB_PER_SEC * delta)


## Plays `id` unless it played less than its gap ago.
func play(id: StringName) -> void:
	if not _ready_for(id):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.volume_db = float(SOUNDS[id][1]) + BUS_VOLUME_DB
	_start(p, id, 1.0, -1)


## Plays the loudest of each sound among `cues`, heard as `heard` says:
## Callable(cue: BattleSounds.Cue) -> Vector2 as BattleSounds.hearing.
func play_battle(cues: Array[BattleSounds.Cue], heard: Callable) -> void:
	if muted:
		return
	_heard = heard
	var best: Dictionary[StringName, Array] = {}
	for c: BattleSounds.Cue in cues:
		var h: Vector2 = heard.call(c)
		var db: float = h.x + c.db
		if h.x > BattleSounds.SILENT_DB and (not best.has(c.id) or db > float(best[c.id][0])):
			best[c.id] = [db, h, c]
	for id: StringName in best:
		if not _ready_for(id):
			continue
		var i: int = _battle_player()
		var p: AudioStreamPlayer = _battle_players[i]
		var h: Vector2 = best[id][1]
		var cue: BattleSounds.Cue = best[id][2]
		_battle_cues[i] = cue
		p.bus = BATTLE_BUSES[0 if h.y < -0.33 else (2 if h.y > 0.33 else 1)]
		p.volume_db = _level(cue, h.x)
		_start(p, id, cue.pitch, cue.voice)


## Keeps the loudest engines among `cues` running and fades the others out;
## call it a few times a second, with none to fall silent, and glide_engines
## in the frames between.
func play_engines(cues: Array[BattleSounds.Cue], heard: Callable, delta: float) -> void:
	var wanted: Array[Array] = []
	if not muted:
		for c: BattleSounds.Cue in cues:
			var h: Vector2 = heard.call(c)
			if h.x > BattleSounds.SILENT_DB:
				var key: Vector2i = Vector2i(c.voice, EngineSounds.IDS.find(c.id))
				var db: float = _level(c, h.x)
				wanted.append([db + (ENGINE_KEEP_DB if _engines.has(key) else 0.0), key, c, db, h.y])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var keep: Dictionary[Vector2i, bool] = {}
	for w: Array in wanted.slice(0, ENGINE_VOICES):
		var c: BattleSounds.Cue = w[2]
		keep[w[1]] = true
		if not _engines.has(w[1]):
			var free: AudioStreamPlayer = _free_engine()
			if free == null:
				continue
			_engines[w[1]] = [c.id, free, BattleSounds.SILENT_DB]
			free.stream = choose(_streams[c.id], c.voice, null)
			free.pitch_scale = c.pitch
			free.volume_db = BattleSounds.SILENT_DB
			if free.is_inside_tree():
				free.play(randf() * free.stream.get_length())
		var p: AudioStreamPlayer = _engines[w[1]][1]
		_engines[w[1]][2] = w[3]
		var bus: StringName = BATTLE_BUSES[0 if w[4] < -0.33 else (2 if w[4] > 0.33 else 1)]
		if p.bus != bus:
			p.bus = bus
	for key: Vector2i in _engines:
		if not keep.has(key):
			_engines[key][2] = BattleSounds.SILENT_DB
	glide_engines(delta)


## Brings each engine nearer to the loudness it should have, and stops those
## that have faded out.
func glide_engines(delta: float) -> void:
	for key: Vector2i in _engines.keys():
		var p: AudioStreamPlayer = _engines[key][1]
		var want: float = _engines[key][2]
		p.volume_db = move_toward(p.volume_db, want, ENGINE_DB_PER_SEC * delta)
		if want <= BattleSounds.SILENT_DB and p.volume_db <= BattleSounds.SILENT_DB:
			p.stop()
			_engines.erase(key)


## The sounds of the engines being heard, those fading out included.
func engines_heard() -> Array:
	return _engines.values().map(func(e: Array) -> StringName: return e[0])


func _free_engine() -> AudioStreamPlayer:
	for p: AudioStreamPlayer in _engine_players:
		if not _engines.values().any(func(e: Array) -> bool: return e[1] == p):
			return p
	return null


static func _level(cue: BattleSounds.Cue, heard_db: float) -> float:
	return float(SOUNDS[cue.id][1]) + BUS_VOLUME_DB + cue.db + heard_db


## The sound of a point going from side `was` to side `now`, for the side
## `viewer` (Viewer.ALL: watching, for whom every capture is the same);
## empty for none.
static func point_sound(was: int, now: int, viewer: int) -> StringName:
	if now == was:
		return &""
	if now != CellGroup.NO_OWNER:
		return &"capture" if Viewer.owns(viewer, now) else &"lost_point"
	return &"lost_point" if was == viewer else &""


func stream(id: StringName) -> AudioStream:
	return _streams[id][0][0] if _streams.has(id) else null


## Every kind of `id` there are files for, each an Array[AudioStream] of its
## versions; else one kind with the placeholder.
static func load_all(id: StringName) -> Array[Array]:
	var out: Array[Array] = []
	for letter: String in ["", "_a", "_b", "_c", "_d", "_e", "_f"]:
		var names: Array[String] = []
		if letter == "":
			names.append(String(id))
		for i: int in range(1, 10):
			names.append("%s%s_%d" % [id, letter, i])
		var kind: Array[AudioStream] = []
		for file: String in names:
			for ext: String in ["ogg", "wav"]:
				var path: String = "%s/%s.%s" % [DIR, file, ext]
				if ResourceLoader.exists(path):
					kind.append(load(path) as AudioStream)
					break
		if not kind.is_empty():
			out.append(kind)
	if out.is_empty():
		var made: Array[AudioStream] = [placeholder(id)]
		out.append(made)
	return out


## A version other than `last` from the kind `voice` stands for, or from all
## the `kinds` when it is -1.
static func choose(kinds: Array[Array], voice: int, last: AudioStream) -> AudioStream:
	var from: Array[AudioStream] = []
	if voice >= 0:
		from.assign(kinds[voice % kinds.size()])
	else:
		for kind: Array in kinds:
			from.append_array(kind)
	if from.size() > 1:
		from.erase(last)
	return from.pick_random()


func _ready_for(id: StringName) -> bool:
	if muted or not _streams.has(id):
		return false
	if _clock - _last.get(id, -100.0) < float(SOUNDS[id][0]):
		return false
	_last[id] = _clock
	return true


func _start(p: AudioStreamPlayer, id: StringName, pitch: float, voice: int) -> void:
	_played[id] = choose(_streams[id], voice, _played.get(id))
	p.stream = _played[id]
	p.pitch_scale = pitch * (randf_range(0.96, 1.04) if BattleSounds.IDS.has(id) else 1.0)
	p.play()


## A battle player (index) that is idle, else the one started longest ago.
func _battle_player() -> int:
	for i: int in _battle_players.size():
		var at: int = (_battle_next + i) % _battle_players.size()
		if not _battle_players[at].playing:
			_battle_next = at
			break
	var i: int = _battle_next
	_battle_next = (_battle_next + 1) % _battle_players.size()
	return i


## Buses outlive the scene, so a rematch finds them there.
static func _make_buses() -> void:
	if AudioServer.get_bus_index(BATTLE_BUS) >= 0:
		return
	_add_bus(BATTLE_BUS, &"Master")
	AudioServer.add_bus_effect(AudioServer.get_bus_index(BATTLE_BUS), AudioEffectLowPassFilter.new())
	var limiter: AudioEffectHardLimiter = AudioEffectHardLimiter.new()
	limiter.ceiling_db = -3.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(BATTLE_BUS), limiter)
	for i: int in BATTLE_BUSES.size():
		_add_bus(BATTLE_BUSES[i], BATTLE_BUS)
		var pan: AudioEffectPanner = AudioEffectPanner.new()
		pan.pan = PAN * (i - 1)
		AudioServer.add_bus_effect(AudioServer.get_bus_index(BATTLE_BUSES[i]), pan)


static func _add_bus(bus: StringName, into: StringName) -> void:
	AudioServer.add_bus()
	var at: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(at, bus)
	AudioServer.set_bus_send(at, into)


## The built-in stand-in for `id`.
static func placeholder(id: StringName) -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(id)
	match id:
		&"rifle", &"mg", &"near_miss", &"armor_ping", &"armor_bounce", &"armor_pierce":
			return _make(0.09, func(t: float) -> float: return rng.randf_range(-1, 1) * exp(-t * 60.0) * 0.7)
		&"cannon":
			return _make(0.35, func(t: float) -> float:
				return (rng.randf_range(-1, 1) * 0.6 + sin(TAU * 70.0 * t) * 0.6) * exp(-t * 14.0))
		&"explosion":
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
