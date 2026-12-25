extends TestCase
## What the vehicles sound like (EngineSounds) and which of them are heard
## (Sfx.play_engines).


static func of(id: StringName) -> UnitType:
	return UnitType.of(id)


static func heard_all(_cue: BattleSounds.Cue) -> Vector2:
	return Vector2.ZERO


static func heard_none(_cue: BattleSounds.Cue) -> Vector2:
	return Vector2(BattleSounds.SILENT_DB, 0.0)


func test_tracks_wheels_and_standing() -> void:
	check_eq(EngineSounds.cue(1, of(&"tank"), Vector2.ZERO, 0, true).id, &"tank_drive", "a tank drives on tracks")
	check_eq(EngineSounds.cue(1, of(&"scout_car"), Vector2.ZERO, 0, true).id, &"truck_drive", "a scout car on wheels")
	check_eq(EngineSounds.cue(1, of(&"apc"), Vector2.ZERO, 0, true).id, &"truck_drive", "so does the carrier")
	check_eq(EngineSounds.cue(1, of(&"tank"), Vector2.ZERO, 0, false).id, &"engine_idle", "a tank standing ticks over")


func test_a_heavy_vehicle_is_deeper_and_louder() -> void:
	var heavy: BattleSounds.Cue = EngineSounds.cue(3, of(&"heavy_tank"), Vector2.ZERO, 0, true)
	var light: BattleSounds.Cue = EngineSounds.cue(3, of(&"light_tank"), Vector2.ZERO, 0, true)
	check(heavy.pitch < light.pitch - 0.03, "deeper")
	check(heavy.db > light.db + 1.0, "louder")


func test_only_living_ground_vehicles_the_viewer_sees() -> void:
	check(EngineSounds.has_engine(of(&"tank")), "a tank")
	check(not EngineSounds.has_engine(of(&"infantry")), "not men")
	check(not EngineSounds.has_engine(of(&"attack_heli")), "not a helicopter")


func test_the_loudest_are_heard_and_the_rest_fade() -> void:
	var sfx: Sfx = Sfx.new()
	sfx._ready()
	var cues: Array[BattleSounds.Cue] = []
	for i: int in 20:
		cues.append(EngineSounds.cue(i, of(&"tank"), Vector2(i, 0), 0, true))
	sfx.play_engines(cues, heard_all, 0.1)
	check_eq(sfx.engines_heard().size(), Sfx.ENGINE_VOICES, "as many as there are voices")
	var first: Array = sfx.engines_heard()
	sfx.play_engines(cues, heard_all, 0.1)
	check_eq(sfx.engines_heard(), first, "the same ones keep running")
	var none: Array[BattleSounds.Cue] = []
	sfx.play_engines(none, heard_all, 0.01)
	check_eq(sfx.engines_heard().size(), Sfx.ENGINE_VOICES, "still fading")
	for i: int in 40:
		sfx.play_engines(none, heard_all, 0.1)
	check_eq(sfx.engines_heard().size(), 0, "gone")
	sfx.play_engines(cues, heard_none, 0.1)
	check_eq(sfx.engines_heard().size(), 0, "nobody hears the unseen")
	sfx.free()


func test_a_tank_that_stops_goes_over_to_idling() -> void:
	var sfx: Sfx = Sfx.new()
	sfx._ready()
	var going: Array[BattleSounds.Cue] = [EngineSounds.cue(7, of(&"tank"), Vector2.ZERO, 0, true)]
	var stopped: Array[BattleSounds.Cue] = [EngineSounds.cue(7, of(&"tank"), Vector2.ZERO, 0, false)]
	sfx.play_engines(going, heard_all, 0.1)
	sfx.play_engines(stopped, heard_all, 0.02)
	check_eq(sfx.engines_heard().size(), 2, "one fades into the other")
	for i: int in 40:
		sfx.play_engines(stopped, heard_all, 0.1)
	check_eq(sfx.engines_heard(), [&"engine_idle"], "then only the idle")
	sfx.free()


func test_the_loops_run_on() -> void:
	var sfx: Sfx = Sfx.new()
	sfx._ready()
	for id: StringName in EngineSounds.IDS:
		var kinds: Array[Array] = Sfx.load_all(id)
		check_eq(kinds.size(), 3, "%s has three kinds" % id)
		for kind: Array in kinds:
			for s: AudioStreamOggVorbis in kind:
				check(s.loop, "%s loops" % id)
				check(absf(s.get_length() - 5.0) < 0.05, "%s is five seconds" % id)
	sfx.free()
