extends TestCase
## Which sounds the fighting makes, and how loud and from which side they
## are heard (BattleSounds, Sfx). Reads the rounds' events only.


static func event(kind: ShotEvent.Kind, size: float, extra: float = 0.0) -> ShotEvent:
	var e: ShotEvent = ShotEvent.new()
	e.kind = kind
	e.size = size
	e.extra = extra
	e.at = Vector3(100, 200, 1)
	e.to = Vector3(300, 200, 1)
	return e


static func ids(e: ShotEvent) -> Array[StringName]:
	var out: Array[StringName] = []
	for c: BattleSounds.Cue in BattleSounds.cues_of(e):
		out.append(c.id)
	return out


func test_a_rifle_and_a_machine_gun_sound_different() -> void:
	var world: SoldierWorld = SoldierWorld.new(map_from_rows(["...................."]), 5)
	var heard: Dictionary[StringName, StringName] = {}
	for w: SoldierWeapon in [SoldierWeapon.rifle(), SoldierWeapon.machine_gun(), SoldierWeapon.vehicle_mg()]:
		world.rounds.fire_at_card(w, UnitMods.new(), Vector2(10, 10), 1.4, 0, Vector2(200, 10), [], 20.0, 1.0)
		heard[w.name] = ids(world.rounds.events.back())[0]
	check_eq(heard[&"rifle"], &"rifle", "a rifle")
	check_eq(heard[&"mg"], &"mg", "a machine gun")
	check_eq(heard[&"vehicle_mg"], &"mg", "a vehicle's machine gun")


func test_where_a_bullet_ends_decides_the_second_sound() -> void:
	check_eq(ids(event(ShotEvent.Kind.TRACER, 0.38, 0.0)).size(), 1, "into a man: the gun only")
	check_eq(ids(event(ShotEvent.Kind.TRACER, 0.38, 1.0))[1], &"near_miss", "into the ground")
	check_eq(ids(event(ShotEvent.Kind.TRACER, 0.38, 2.0))[1], &"armor_ping", "onto armour")


func test_a_sound_comes_from_where_it_happens() -> void:
	var cues: Array[BattleSounds.Cue] = BattleSounds.cues_of(event(ShotEvent.Kind.TRACER, 0.38, 2.0))
	check_eq(cues[0].at_m, Vector2(100, 200), "the gun")
	check_eq(cues[1].at_m, Vector2(300, 200), "the armour")


func test_guns_bursts_and_armour() -> void:
	check_eq(ids(event(ShotEvent.Kind.MUZZLE, 1.0)), [&"cannon"] as Array[StringName], "a gun")
	check_eq(ids(event(ShotEvent.Kind.BURST, 12.0)), [&"explosion"] as Array[StringName], "a burst")
	check_eq(ids(event(ShotEvent.Kind.SPARK, 1.0)), [&"armor_bounce"] as Array[StringName], "a shell bouncing off")
	check_eq(ids(event(ShotEvent.Kind.PIERCE, 1.0)), [&"armor_pierce"] as Array[StringName], "a shell going through")
	check_eq(ids(event(ShotEvent.Kind.DUST, 1.0)).size(), 0, "dust is silent")


func test_a_small_gun_is_quieter_and_higher() -> void:
	var small: BattleSounds.Cue = BattleSounds.cues_of(event(ShotEvent.Kind.MUZZLE, 0.4))[0]
	var big: BattleSounds.Cue = BattleSounds.cues_of(event(ShotEvent.Kind.MUZZLE, 1.4))[0]
	check(small.db < big.db - 3.0, "quieter: %f against %f" % [small.db, big.db])
	check(small.pitch > big.pitch, "higher")
	var light: BattleSounds.Cue = BattleSounds.cues_of(event(ShotEvent.Kind.SPARK, 0.4))[0]
	var heavy: BattleSounds.Cue = BattleSounds.cues_of(event(ShotEvent.Kind.SPARK, 1.4))[0]
	check(light.db < heavy.db - 3.0 and light.pitch > heavy.pitch, "and so is its shell on armour")


func test_a_gun_keeps_its_voice_and_guns_differ() -> void:
	var voices: Dictionary[int, bool] = {}
	for i: int in 30:
		var e: ShotEvent = event(ShotEvent.Kind.TRACER, 0.38)
		e.at = Vector3(100 + i * 20, 200, 1)
		var voice: int = BattleSounds.cues_of(e)[0].voice
		check_eq(BattleSounds.cues_of(e)[0].voice, voice, "the same place, the same voice")
		check(voice >= 0, "a gun has a voice")
		voices[voice % 3] = true
	check_eq(voices.size(), 3, "a line of guns uses all three")
	check_eq(BattleSounds.cues_of(event(ShotEvent.Kind.BURST, 12.0))[0].voice, -1, "a burst takes any")


func test_each_event_is_heard_once() -> void:
	var world: SoldierWorld = SoldierWorld.new(map_from_rows(["...................."]), 5)
	var ears: BattleSounds = BattleSounds.new()
	check_eq(ears.fresh(world.rounds).size(), 0, "nothing fired yet")
	world.rounds.fire_at_card(SoldierWeapon.rifle(), UnitMods.new(), Vector2(10, 10), 1.4, 0, Vector2(200, 10), [], 20.0, 1.0)
	check_eq(ears.fresh(world.rounds).size(), 2, "the shot and its miss")
	check_eq(ears.fresh(world.rounds).size(), 0, "not again")
	var other: SoldierWorld = SoldierWorld.new(map_from_rows(["...................."]), 5)
	other.rounds.fire_at_card(SoldierWeapon.rifle(), UnitMods.new(), Vector2(10, 10), 1.4, 0, Vector2(200, 10), [], 20.0, 1.0)
	check_eq(ears.fresh(other.rounds).size(), 2, "a new match starts afresh")


func test_loudness_and_side_follow_the_screen() -> void:
	var size: Vector2 = Vector2(1600, 900)
	check_eq(BattleSounds.hearing(Vector2(800, 450), size, 1.0), Vector2(0, 0), "the middle, close up")
	check(BattleSounds.hearing(Vector2(100, 450), size, 1.0).y < -0.5, "left")
	check(BattleSounds.hearing(Vector2(1500, 450), size, 1.0).y > 0.5, "right")
	check(BattleSounds.hearing(Vector2(1500, 450), size, 1.0).x < -1.0, "the edge is quieter")
	check_eq(BattleSounds.hearing(Vector2(2500, 450), size, 0.0).x, BattleSounds.SILENT_DB, "off a wide view is silent")
	check(BattleSounds.hearing(Vector2(2500, 450), size, 1.0).x > -30.0, "just off a close view is still heard")
	check_eq(BattleSounds.hearing(Vector2(6000, 450), size, 1.0).x, BattleSounds.SILENT_DB, "far off it is silent")
	var last: float = 1.0
	for x: int in range(800, 6000, 100):
		var db: float = BattleSounds.hearing(Vector2(x, 450), size, 1.0).x
		check(db <= last and (last > 0.5 or last - db < 4.0), "fades without a step at %d" % x)
		last = db


func test_zooming_out_is_quieter_and_duller() -> void:
	check_eq(BattleSounds.zoom_db(1.0), 0.0, "close up: as recorded")
	check_eq(BattleSounds.zoom_cutoff(1.0), 20000.0, "and with every high note")
	check(BattleSounds.zoom_db(0.5) < -5.0 and BattleSounds.zoom_db(0.5) > BattleSounds.zoom_db(0.0), "half way")
	check(BattleSounds.zoom_db(0.0) < -12.0 and BattleSounds.zoom_db(0.0) > -24.0, "the whole map: soft, not silent")
	check(BattleSounds.zoom_cutoff(0.0) < 4000.0 and BattleSounds.zoom_cutoff(0.0) > 1500.0, "and dull")


func test_the_battle_glides_to_the_new_zoom() -> void:
	var sfx: Sfx = Sfx.new()
	sfx._ready()
	var bus: int = AudioServer.get_bus_index(Sfx.BATTLE_BUS)
	sfx.closeness = 1.0
	for i: int in 200:
		sfx._process(1.0 / 60.0)
	check(absf(AudioServer.get_bus_volume_db(bus)) < 0.1, "close up")
	sfx.closeness = 0.0
	sfx._process(1.0 / 60.0)
	check(AudioServer.get_bus_volume_db(bus) > -3.0, "no jump in the first frame")
	for i: int in 200:
		sfx._process(1.0 / 60.0)
	check(absf(AudioServer.get_bus_volume_db(bus) - BattleSounds.zoom_db(0.0)) < 0.1, "there in the end")
	sfx.free()


func test_a_playing_sound_glides_when_the_view_moves() -> void:
	check_eq(Sfx.glide(0.0, -40.0, 0.1), -Sfx.FADE_DB_PER_SEC * 0.1, "down by so much")
	check_eq(Sfx.glide(-40.0, 0.0, 0.1), -40.0 + Sfx.FADE_DB_PER_SEC * 0.1, "and up")
	check_eq(Sfx.glide(-1.0, 0.0, 1.0), 0.0, "not past it")


func test_every_battle_sound_mixes_three_recordings() -> void:
	for id: StringName in BattleSounds.IDS:
		check(Sfx.SOUNDS.has(id), "%s is known" % id)
		var kinds: Array[Array] = Sfx.load_all(id)
		check_eq(kinds.size(), 3, "%s has three kinds" % id)
		for kind: Array in kinds:
			for s: AudioStream in kind:
				check(s.get_length() > 0.1 and s.get_length() < 3.0, "%s is a short sound" % id)


func test_a_sound_without_files_falls_back_to_the_placeholder() -> void:
	var all: Array[Array] = Sfx.load_all(&"order")
	check_eq(all.size(), 1, "one kind")
	check_eq(all[0].size(), 1, "one placeholder")
	check(all[0][0] is AudioStreamWAV, "synthesised")


func test_mixing_repeats_nothing_and_a_gun_stays_in_its_kind() -> void:
	var kinds: Array[Array] = Sfx.load_all(&"rifle")
	var last: AudioStream = null
	var heard: Dictionary[AudioStream, bool] = {}
	for i: int in 200:
		var next: AudioStream = Sfx.choose(kinds, -1, last)
		check(next != last, "not the same twice running")
		heard[next] = true
		last = next
	check_eq(heard.size(), 9, "every recording gets its turn")
	for i: int in 30:
		check(kinds[1].has(Sfx.choose(kinds, 4, last)), "voice 4 of 3 kinds is the second")
	var one: Array[Array] = Sfx.load_all(&"order")
	check_eq(Sfx.choose(one, -1, one[0][0]), one[0][0], "only one to choose from")
