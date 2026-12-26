extends TestCase
## Everyone has a body: men and vehicles keep out of each other (Crowd,
## Traffic) and wrecks do not shut a road for good (Wrecks).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _in_hull(s: Soldier, v: CombatVehicle, slack: float = 0.5) -> bool:
	var d: Vector2 = s.ground_pos() - v.ground_pos()
	return absf(d.dot(v.facing)) < v.half.x - slack and absf(d.cross(v.facing)) < v.half.y - slack


func _lane(gap_rows: int = 1) -> GameMap:
	var rows: Array[String] = []
	for y: int in 11:
		rows.append(".........." + (".".repeat(10) if y >= 5 and y < 5 + gap_rows else "#".repeat(10)) + "..........")
	return SquadsTest.map_from_rows(rows)


func test_the_body_is_as_wide_as_the_man_drawn() -> void:
	check(Crowd.BIN_M >= 2.0 * Crowd.MAN_M, "a bucket holds a body")
	check(absf(Crowd.MAN_M / Soldiers3D.MAN_SCALE - 0.28) < 0.05, "half a man's width at the scale drawn")


func test_two_squads_on_one_spot_part_and_come_to_rest() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var a: Squad = w.add_squad(P, Vector2(200, 200))
	var b: Squad = w.add_squad(P, Vector2(201, 200))
	SquadsTest.run(w, 10.0)
	var men: Array[Soldier] = a.soldiers + b.soldiers
	for i: int in men.size():
		for j: int in i:
			check(men[i].ground_pos().distance_to(men[j].ground_pos()) > 2.0, "men %d and %d apart" % [i, j])
	var moved: float = 0.0
	for t: int in 40:
		var was: Array = men.map(func(s: Soldier) -> Vector2: return s.ground_pos())
		w.step()
		for i: int in men.size():
			moved += men[i].ground_pos().distance_to(was[i])
	check(moved / men.size() < 1.0, "nobody shuffles about: %.2f m each in 2 s" % (moved / men.size()))


func test_squads_meeting_in_a_lane_get_past_each_other() -> void:
	var w: SoldierWorld = SoldierWorld.new(_lane(), 1)
	var a: Squad = w.add_squad(P, Vector2(100, 110))
	var b: Squad = w.add_squad(P, Vector2(500, 110))
	w.order_move(a, Vector2(500, 110))
	w.order_move(b, Vector2(100, 110))
	SquadsTest.run(w, 130.0)
	check(a.center.x > 450.0, "one side: %s" % a.center)
	check(b.center.x < 150.0, "the other: %s" % b.center)


func test_men_clear_the_way_of_a_tank() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(P, Vector2(300, 200))
	var v: CombatVehicle = w.add_vehicle(P, Vector2(120, 200), &"tank")
	w.order_vehicle_move(v, Vector2(480, 200))
	var run_over: int = 0
	for t: int in 60 * SoldierRules.TICK_RATE:
		w.step()
		for s: Soldier in sq.soldiers:
			run_over += 1 if _in_hull(s, v, 1.0) else 0
	check(run_over < 5, "in the tank for %d ticks" % run_over)
	check(v.ground_pos().distance_to(Vector2(480, 200)) < 10.0, "it is not held up: %s" % v.ground_pos())
	check(sq.center.distance_to(Vector2(300, 200)) < 12.0, "they are back in place: %s" % sq.center)


func test_men_walk_round_a_wreck() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(E, Vector2(250, 200), &"tank")
	v.facing = Vector2(0, 1)
	w.damage_vehicle(v, 1.0e6)
	var sq: Squad = w.add_squad(P, Vector2(150, 200))
	w.order_move(sq, Vector2(400, 200))
	var inside: int = 0
	for t: int in 80 * SoldierRules.TICK_RATE:
		w.step()
		for s: Soldier in sq.soldiers:
			inside += 1 if _in_hull(s, v) else 0
	check_eq(inside, 0, "nobody walks through it")
	for s: Soldier in sq.soldiers:
		check(s.ground_pos().distance_to(sq.slot_world(s.slot)) < 5.0, "man %d is there: %s" % [s.slot, s.ground_pos()])


func test_a_wreck_across_a_lane_stops_nobody_for_good() -> void:
	var w: SoldierWorld = SoldierWorld.new(_lane(), 1)
	var x: CombatVehicle = w.add_vehicle(E, Vector2(300, 110), &"tank")
	x.facing = Vector2(0, 1)
	w.damage_vehicle(x, 1.0e6)
	var sq: Squad = w.add_squad(P, Vector2(150, 110))
	w.order_move(sq, Vector2(480, 110))
	SquadsTest.run(w, 110.0)
	check(sq.center.x > 430.0, "men climb over: %s" % sq.center)
	check(not x.flat, "which does it no harm")
	var v: CombatVehicle = w.add_vehicle(P, Vector2(120, 110), &"tank")
	w.order_vehicle_move(v, Vector2(480, 150))
	SquadsTest.run(w, 100.0)
	check(v.pos.x > 420.0, "a tank gets through: %s" % v.ground_pos())
	check(x.flat or x.pos.x > 320.0, "over or behind the wreck it shoved")


func test_scrap_neither_hides_nor_blocks() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(E, Vector2(250, 200), &"tank")
	w.damage_vehicle(v, 1.0e6)
	var behind: Vector2 = Vector2(232, 200)
	check(w.cover_against(behind, Vector2(400, 200), P) > 0.0, "a wreck gives cover")
	Wrecks.wear(v, v.max_hp * Wrecks.WORN)
	Wrecks.update(w)
	check(v.flat, "shells broke it up")
	check_eq(w.cover_against(behind, Vector2(400, 200), P), 0.0, "scrap does not")
	var old: CombatVehicle = w.add_vehicle(E, Vector2(250, 300), &"tank")
	w.damage_vehicle(old, 1.0e6)
	w.tick += roundi(Wrecks.LAST_SEC * SoldierRules.TICK_RATE) + 1
	Wrecks.update(w)
	check(old.flat, "one left alone falls to pieces in time")


func test_hulls_gap_is_the_shortest_way_out() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var a: CombatVehicle = w.add_vehicle(P, Vector2(200, 200), &"tank")
	var b: CombatVehicle = w.add_vehicle(P, Vector2(200, 212), &"tank")
	var by: Vector2 = Traffic.hull_gap(a, b, 0.0)
	check(by.distance_to(Vector2(0, a.half.y + b.half.y - 12.0)) < 0.01, "sideways: %s" % by)
	b.pos.y = 200.0 + a.half.y + b.half.y + 0.1
	check_eq(Traffic.hull_gap(a, b, 0.0), Vector2.ZERO, "side by side is clear")


func test_a_squad_lets_a_passing_tank_by() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var sq: Squad = w.add_squad(P, Vector2(300, 150))
	var v: CombatVehicle = w.add_vehicle(P, Vector2(150, 200), &"tank")
	w.order_move(sq, Vector2(300, 260))
	w.order_vehicle_move(v, Vector2(500, 200))
	var inside: int = 0
	for t: int in 60 * SoldierRules.TICK_RATE:
		w.step()
		for s: Soldier in sq.soldiers:
			inside += 1 if _in_hull(s, v, 1.0) else 0
	check(inside < 10, "in the tank for %d ticks" % inside)
	check(sq.center.distance_to(Vector2(300, 260)) < 15.0, "then walks on: %s" % sq.center)
	check(v.pos.x > 480.0, "the tank is there: %s" % v.ground_pos())


func test_the_dead_and_scrap_are_left_out_of_who_still_counts() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var gone: Squad = w.add_squad(0, Vector2(200, 200))
	var hurt: Squad = w.add_squad(0, Vector2(260, 200))
	var scrap: CombatVehicle = w.add_vehicle(0, Vector2(200, 300))
	var wreck: CombatVehicle = w.add_vehicle(0, Vector2(260, 300))
	for s: Soldier in gone.soldiers:
		s.state = Soldier.State.DEAD
	for s: Soldier in hurt.soldiers:
		s.state = Soldier.State.WOUNDED
	scrap.dead = true
	scrap.flat = true
	wreck.dead = true
	check_eq(w.manned(), [hurt] as Array[Squad], "the wounded may get up again")
	check_eq(w.standing(), [wreck] as Array[CombatVehicle], "a wreck is still in the way")
	var fresh: CombatVehicle = w.add_vehicle(1, Vector2(320, 300))
	check(w.standing().has(fresh), "one that just came counts at once")
	check(w.squads.size() == 2 and w.vehicles.size() == 3, "nobody is forgotten")
	w.dispose()
