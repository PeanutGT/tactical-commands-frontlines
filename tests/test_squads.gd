extends TestCase
## Individual soldiers and squads: formations, point-to-point moves, stances.


static func open_map(w: int = 40, h: int = 20, mpc: float = 20.0) -> GameMap:
	var rows: Array[String] = []
	for y: int in h:
		rows.append(".".repeat(w))
	return map_from_rows(rows, [], mpc)


static func run(world: SoldierWorld, seconds: float) -> void:
	for i: int in roundi(seconds * SoldierRules.TICK_RATE):
		world.step()


func test_formation_offsets_line_column_wedge() -> void:
	var s: float = SoldierRules.SPACING_M
	check_eq(Squad.formation_offsets(Squad.Shape.LINE, 3),
		PackedVector2Array([Vector2(0, 0), Vector2(-s, 0), Vector2(s, 0)]), "line: leader then left, right")
	check_eq(Squad.formation_offsets(Squad.Shape.COLUMN, 3),
		PackedVector2Array([Vector2(0, 0), Vector2(0, s), Vector2(0, 2 * s)]), "column: one behind another")
	check_eq(Squad.formation_offsets(Squad.Shape.WEDGE, 3),
		PackedVector2Array([Vector2(0, 0), Vector2(-s, s), Vector2(s, s)]), "wedge: steps back to both sides")


func test_new_squad_has_soldiers_with_roles_hp_and_height() -> void:
	var map: GameMap = open_map()
	map.elevation[map.index_of(Vector2i(10, 10))] = 1
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(210.0, 210.0), 9, true, true)
	check_eq(sq.soldiers.size(), 9, "nine soldiers")
	check_eq(w.soldiers.size(), 9, "registered in the world")
	var medics: int = 0
	var mgs: int = 0
	for s: Soldier in sq.soldiers:
		check_eq(s.state, Soldier.State.OK, "starts unhurt")
		check_eq(s.hp, SoldierRules.SOLDIER_HP, "full hp")
		check_eq(s.squad, sq, "knows its squad")
		medics += 1 if s.role == Soldier.Role.MEDIC else 0
		mgs += 1 if s.role == Soldier.Role.MG else 0
	check_eq(medics, 1, "one medic")
	check_eq(mgs, 1, "one machine gunner")
	check_eq(sq.soldiers[0].pos.z, SoldierRules.LEVEL_HEIGHT_M, "leader on level 1 stands one level up")


func test_squad_walks_to_target_and_keeps_formation() -> void:
	var w: SoldierWorld = SoldierWorld.new(open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 200.0), 9, true, true)
	w.order_move(sq, Vector2(500.0, 200.0))
	run(w, 300.0)
	check(not sq.moving, "arrived")
	check(sq.anchor.distance_to(Vector2(500.0, 200.0)) < 1.0, "anchor on target: %s" % sq.anchor)
	for s: Soldier in sq.soldiers:
		var slot: Vector2 = sq.slot_world(s.slot)
		check(Vector2(s.pos.x, s.pos.y).distance_to(slot) < 2.0, "soldier %d in its slot" % s.slot)


func test_walking_speed_is_in_metres_per_second() -> void:
	var w: SoldierWorld = SoldierWorld.new(open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 200.0), 1, false, false)
	w.order_move(sq, Vector2(700.0, 200.0))
	run(w, 20.0)
	var moved: float = sq.anchor.x - 100.0
	var expected: float = SoldierRules.WALK_MPS * 20.0
	check(absf(moved - expected) < expected * 0.1, "about %.0f m in 20 s, got %.0f" % [expected, moved])


func test_same_move_covers_same_metres_on_a_finer_grid() -> void:
	var coarse: SoldierWorld = SoldierWorld.new(open_map(40, 20, 20.0), 1)
	var fine: SoldierWorld = SoldierWorld.new(open_map(160, 80, 5.0), 1)
	var a: Squad = coarse.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 200.0), 1, false, false)
	var b: Squad = fine.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 200.0), 1, false, false)
	coarse.order_move(a, Vector2(700.0, 200.0))
	fine.order_move(b, Vector2(700.0, 200.0))
	run(coarse, 20.0)
	run(fine, 20.0)
	check(absf(a.anchor.x - b.anchor.x) < 5.0, "20 m and 5 m cells walk the same distance: %.1f vs %.1f" % [a.anchor.x, b.anchor.x])


func test_prone_squad_crawls_slower_than_standing() -> void:
	var w: SoldierWorld = SoldierWorld.new(open_map(), 1)
	var up: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 100.0), 3, false, false)
	var down: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 300.0), 3, false, false)
	w.order_stance(down, Squad.Posture.PRONE)
	w.order_move(up, Vector2(700.0, 100.0))
	w.order_move(down, Vector2(700.0, 300.0))
	run(w, 15.0)
	for s: Soldier in down.soldiers:
		check_eq(s.stance, Soldier.Stance.PRONE, "ordered prone")
	for s: Soldier in up.soldiers:
		check_eq(s.stance, Soldier.Stance.STAND, "auto stance stands when nothing is near")
	check(down.anchor.x - 100.0 < (up.anchor.x - 100.0) * 0.5, "prone covers less than half the ground")


func test_soldiers_never_stand_on_water_or_buildings() -> void:
	var rows: Array[String] = [
		"........................",
		"........~~~~~~..........",
		"........~~~~~~....###...",
		"........................",
		"........~~~~~~....###...",
		"........~~~~~~..........",
		"........................",
	]
	var map: GameMap = map_from_rows(rows)
	var w: SoldierWorld = SoldierWorld.new(map, 3)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(50.0, 70.0), 9, true, true)
	w.order_move(sq, Vector2(450.0, 70.0))
	for i: int in 320 * SoldierRules.TICK_RATE:
		w.step()
		for s: Soldier in sq.soldiers:
			var c: Vector2i = map.cell_of_m(Vector2(s.pos.x, s.pos.y))
			if not Movement.passable(map, c, false):
				check(false, "soldier %d on impassable cell %s at tick %d" % [s.slot, c, w.tick])
				return
	check(sq.anchor.distance_to(Vector2(450.0, 70.0)) < 1.0, "got through the gap")


## The way up is one ramp cell wide between cliffs: men whose slots are off to
## the side used to end up under the cliff, and the squad crept on without
## them at COHESION_SLOW for good.
func test_nobody_is_left_behind_a_cliff() -> void:
	var rows: Array[String] = []
	var heights: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(40))
		heights.append("0".repeat(10) + ("1" if y == 10 else "0") + "2".repeat(29))
	var map: GameMap = map_from_rows(rows, heights)
	for goal: Vector2 in [Vector2(600.0, 60.0), Vector2(600.0, 340.0)] as Array[Vector2]:
		var w: SoldierWorld = SoldierWorld.new(map, 1)
		var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(60.0, goal.y), 9, true, true)
		w.order_move(sq, goal)
		run(w, 1100.0 / SoldierRules.WALK_MPS)
		check(not sq.moving, "arrived at %s, now at %s" % [goal, sq.anchor])
		for s: Soldier in sq.soldiers:
			check(s.ground_pos().distance_to(sq.slot_world(s.slot)) < 2.0, "soldier %d came along to %s" % [s.slot, goal])


## The leader's position may cut a house corner the men cannot: they find
## their own way round instead of waiting at the last cell they shared.
func test_men_left_behind_a_corner_follow() -> void:
	var map: GameMap = map_from_rows(["........", "..##....", "..##....", "........"])
	var world: SoldierWorld = SoldierWorld.new(map, 3)
	var mpc: float = map.config.meters_per_cell
	var sq: Squad = world.add_squad(GameMap.Side.PLAYER, Vector2(1.5, 1.5) * mpc, 3)
	sq.trail = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)] as Array[Vector2i]
	sq.anchor = Vector2(4.5, 1.5) * mpc
	sq.target = sq.anchor
	for i: int in 60 * SoldierRules.TICK_RATE:
		world.step()
	for s: Soldier in sq.soldiers:
		check(s.ground_pos().distance_to(sq.anchor) < mpc, "man %d is at %s" % [s.slot, s.ground_pos() / mpc])
