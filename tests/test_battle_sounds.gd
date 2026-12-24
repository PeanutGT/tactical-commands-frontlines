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
	check_eq(ids(event(ShotEvent.Kind.TRACER, 0.38, 2.0))[1], &"armor_hit", "onto armour")


func test_a_sound_comes_from_where_it_happens() -> void:
	var cues: Array[BattleSounds.Cue] = BattleSounds.cues_of(event(ShotEvent.Kind.TRACER, 0.38, 2.0))
	check_eq(cues[0].at_m, Vector2(100, 200), "the gun")
	check_eq(cues[1].at_m, Vector2(300, 200), "the armour")


func test_guns_bursts_and_armour() -> void:
	check_eq(ids(event(ShotEvent.Kind.MUZZLE, 1.0)), [&"cannon"] as Array[StringName], "a gun")
	check_eq(ids(event(ShotEvent.Kind.BURST, 12.0)), [&"explosion"] as Array[StringName], "a burst")
	check_eq(ids(event(ShotEvent.Kind.SPARK, 1.0)), [&"armor_hit"] as Array[StringName], "a shell bouncing off")
	check_eq(ids(event(ShotEvent.Kind.PIERCE, 1.0)), [&"armor_hit"] as Array[StringName], "a shell going through")
	check_eq(ids(event(ShotEvent.Kind.DUST, 1.0)).size(), 0, "dust is silent")


func test_a_small_gun_is_quieter_and_higher() -> void:
	var small: BattleSounds.Cue = BattleSounds.cues_of(event(ShotEvent.Kind.MUZZLE, 0.4))[0]
	var big: BattleSounds.Cue = BattleSounds.cues_of(event(ShotEvent.Kind.MUZZLE, 1.4))[0]
	check(small.db < big.db - 3.0, "quieter: %f against %f" % [small.db, big.db])
	check(small.pitch > big.pitch, "higher")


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
	check(BattleSounds.hearing(Vector2(800, 450), size, 0.0).x < -6.0, "zoomed out is quieter")
	check(BattleSounds.hearing(Vector2(4000, 450), size, 1.0).x <= BattleSounds.SILENT_DB, "far off the screen is silent")


func test_every_battle_sound_has_its_files() -> void:
	for id: StringName in BattleSounds.IDS:
		check(Sfx.SOUNDS.has(id), "%s is known" % id)
		check(Sfx.load_all(id).size() >= 3, "%s has three versions" % id)
		for s: AudioStream in Sfx.load_all(id):
			check(s.get_length() > 0.2 and s.get_length() < 3.0, "%s is a short sound" % id)


func test_a_sound_without_files_falls_back_to_the_placeholder() -> void:
	var all: Array[AudioStream] = Sfx.load_all(&"order")
	check_eq(all.size(), 1, "one placeholder")
	check(all[0] is AudioStreamWAV, "synthesised")


func test_the_same_version_does_not_play_twice_running() -> void:
	var last: int = -1
	for i: int in 30:
		var next: int = Sfx.next_version(3, last)
		check(next != last and next >= 0 and next < 3, "version %d after %d" % [next, last])
		last = next
	check_eq(Sfx.next_version(1, 0), 0, "only one to choose from")
