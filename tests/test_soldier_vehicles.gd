extends TestCase
## Vehicles as single entities that can carry one squad.

const SquadsTest = preload("res://tests/test_squads.gd")


func test_vehicle_drives_to_target() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, Vector2(100.0, 200.0))
	w.order_vehicle_move(v, Vector2(700.0, 200.0))
	SquadsTest.run(w, 10.0)
	var moved: float = v.pos.x - 100.0
	var expected: float = SoldierRules.VEHICLE_MPS * 10.0
	check(absf(moved - expected) < expected * 0.1, "about %.0f m in 10 s, got %.0f" % [expected, moved])
	SquadsTest.run(w, 70.0)
	check(Vector2(v.pos.x, v.pos.y).distance_to(Vector2(700.0, 200.0)) < 1.0, "arrived")


func test_squad_boards_rides_and_unloads() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, Vector2(200.0, 200.0))
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(160.0, 200.0), 9, true, true)
	w.order_board(sq, v)
	SquadsTest.run(w, 20.0)
	check_eq(v.passengers, sq, "on board")
	for s: Soldier in sq.soldiers:
		check(s.mounted, "soldier %d mounted" % s.slot)
	w.order_vehicle_move(v, Vector2(600.0, 200.0))
	SquadsTest.run(w, 70.0)
	for s: Soldier in sq.soldiers:
		check_eq(Vector2(s.pos.x, s.pos.y), Vector2(v.pos.x, v.pos.y), "rides with the vehicle")
	w.order_unload(v)
	w.step()
	check(v.passengers == null, "empty")
	for s: Soldier in sq.soldiers:
		check(not s.mounted, "dismounted")
		check(Vector2(s.pos.x, s.pos.y).distance_to(Vector2(v.pos.x, v.pos.y)) < 40.0, "near the vehicle")


func test_destroyed_vehicle_throws_out_hurt_passengers() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, Vector2(200.0, 200.0))
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(190.0, 200.0), 9, true, true)
	w.order_board(sq, v)
	SquadsTest.run(w, 5.0)
	w.damage_vehicle(v, 10000.0)
	check(v.dead, "destroyed")
	check(v.passengers == null, "nobody left inside")
	for s: Soldier in sq.soldiers:
		check(not s.mounted, "out")
		check(s.state != Soldier.State.OK or s.hp < SoldierRules.SOLDIER_HP, "hurt")


func test_vehicle_machine_gun_hits_soldiers() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 3)
	w.add_vehicle(GameMap.Side.PLAYER, Vector2(200.0, 200.0))
	var b: Squad = w.add_squad(GameMap.Side.ENEMY, Vector2(400.0, 200.0), 9, false, false)
	SquadsTest.run(w, 30.0)
	check(b.alive_count() < 9 or b.soldiers.any(func(s: Soldier) -> bool: return s.hp < SoldierRules.SOLDIER_HP), "vehicle MG drew blood")


func test_units_that_clip_a_blocked_cell_drive_on() -> void:
	var map: GameMap = map_from_rows(["....................", "..#.................", "...................."])
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, Vector2(30.0, 30.0))
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(30.0, 30.0), 1, false, false)
	w.order_vehicle_move(v, Vector2(350.0, 30.0))
	w.order_move(sq, Vector2(350.0, 50.0))
	while v.needs_path or sq.needs_path:
		w.step()
	v.pos = Vector3(58.0, 30.0, 0.0)
	sq.anchor = Vector2(58.0, 30.0)
	for i: int in 100 * SoldierRules.TICK_RATE:
		w.step()
	check(not v.moving and v.ground_pos().x > 330.0, "the vehicle got there: %s" % v.ground_pos())
	check(not sq.moving and sq.anchor.x > 330.0, "the squad got there: %s" % sq.anchor)
