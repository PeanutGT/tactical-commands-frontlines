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
