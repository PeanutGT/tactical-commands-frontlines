extends TestCase
## Phase 1 (d): placeholder sounds, pointer pictures, minimap pings.


func test_every_sound_has_a_placeholder() -> void:
	for id: StringName in Sfx.SOUNDS:
		var w: AudioStreamWAV = Sfx.placeholder(id)
		check(w != null and w.data.size() > 100, "%s has samples" % id)
		check(w.get_length() > 0.02, "%s has length" % id)


func test_cursor_pictures_are_drawn() -> void:
	for mode: int in Cursors.Mode.values():
		if mode == Cursors.Mode.NORMAL:
			continue
		var img: Image = Cursors.image(mode)
		check_eq(img.get_size(), Vector2i(Cursors.SIZE, Cursors.SIZE), "size of %d" % mode)
		check(not img.is_invisible(), "mode %d draws something" % mode)


func test_vehicle_shots_are_marked_big() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(["............"], [], 20.0), 3)
	sim.spawn(UnitType.tank(), GameMap.Side.PLAYER, Vector2i(0, 0))
	var foe: UnitType = UnitType.new(&"dummy", "dummy", UnitType.Kind.INFANTRY, 0.0)
	foe.max_hp = 500.0
	sim.spawn(foe, GameMap.Side.ENEMY, Vector2i(5, 0))
	var big: bool = false
	for i: int in 200:
		sim.step()
		for s: Simulation.Shot in sim.shots:
			big = big or s.big
	check(big, "the tank's shots are big")


func test_a_point_changing_hands_sounds_good_or_bad() -> void:
	const NONE: int = CellGroup.NO_OWNER
	const ME: int = GameMap.Side.PLAYER
	const FOE: int = GameMap.Side.ENEMY
	check_eq(Sfx.point_sound(NONE, ME, ME), &"capture", "I take a free point")
	check_eq(Sfx.point_sound(FOE, ME, ME), &"capture", "I take one of his")
	check_eq(Sfx.point_sound(ME, FOE, ME), &"lost_point", "he takes mine")
	check_eq(Sfx.point_sound(NONE, FOE, ME), &"lost_point", "he takes a free one")
	check_eq(Sfx.point_sound(ME, NONE, ME), &"lost_point", "mine falls free")
	check_eq(Sfx.point_sound(FOE, NONE, ME), &"", "his falls free: no fuss")
	check_eq(Sfx.point_sound(ME, FOE, Viewer.ALL), &"capture", "watching: neither side is ours")
	check_eq(Sfx.point_sound(ME, ME, ME), &"", "nothing changed")


func test_the_point_sounds_are_recorded() -> void:
	for id: StringName in [&"capture", &"lost_point"]:
		var kinds: Array[Array] = Sfx.load_all(id)
		check(not (kinds[0][0] is AudioStreamWAV), "%s has a file" % id)
		check(kinds[0][0].get_length() > 1.0 and kinds[0][0].get_length() < 3.0, "%s is short" % id)
