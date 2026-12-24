extends TestCase
## Friends keep out of each other's way (Traffic): spots of their own at the
## end, round parked and oncoming vehicles, through narrow lanes without
## getting stuck.

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER


## Runs until all of `cars` have stopped, at most `seconds`; the deepest any
## two stood in each other on the way (metres, by their widths).
func _drive(w: SoldierWorld, cars: Array[CombatVehicle], seconds: float) -> float:
	var deepest: float = 0.0
	for t: int in roundi(seconds * SoldierRules.TICK_RATE):
		w.step()
		var going: bool = false
		for i: int in cars.size():
			going = going or cars[i].moving or cars[i].needs_path
			for j: int in i:
				deepest = maxf(deepest, _depth(cars[i], cars[j]))
			if not Movement.passable(w.map, w.map.cell_of_m(cars[i].ground_pos()), true):
				check(false, "car %d in a wall at %s" % [i, cars[i].ground_pos()])
				return deepest
		if not going:
			break
	for i: int in cars.size():
		check(not cars[i].moving and not cars[i].needs_path, "car %d stopped, now at %s" % [i, cars[i].ground_pos()])
	return deepest


func _depth(a: CombatVehicle, b: CombatVehicle) -> float:
	return a.half.y + b.half.y - a.ground_pos().distance_to(b.ground_pos())


func _check_at(v: CombatVehicle, to: Vector2, off: float, who: String) -> void:
	check(v.ground_pos().distance_to(to) <= off, "%s got to %s: %s" % [who, to, v.ground_pos()])


func test_sizes_are_those_drawn() -> void:
	for card: StringName in Traffic.HALF_SIZE:
		check(UnitModels.has_car(card), "%s has a model" % card)
		var box: Vector3 = UnitModels.car(card).hull.get_aabb().size * 0.5 * Soldiers3D.CAR_SCALE
		check(Traffic.half_size(card).distance_to(Vector2(box.z, box.x)) < 0.2, "%s is drawn %s" % [card, Vector2(box.z, box.x)])


func test_many_sent_to_one_place_stand_side_by_side() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var cars: Array[CombatVehicle] = []
	for i: int in 8:
		cars.append(w.add_vehicle(P, Vector2(60.0 + 40.0 * (i / 4), 120.0 + 40.0 * (i % 4)), &"heavy_tank"))
		w.order_vehicle_move(cars[i], Vector2(500.0, 200.0))
	_drive(w, cars, 180.0)
	for i: int in 8:
		_check_at(cars[i], Vector2(500.0, 200.0), 100.0, "tank %d" % i)
		for j: int in i:
			check(_depth(cars[i], cars[j]) < 0.5, "tanks %d and %d apart, %.1f m into each other" % [j, i, _depth(cars[i], cars[j])])


func test_squads_sent_to_one_place_spread_out() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	for i: int in 3:
		w.order_move(w.add_squad(P, Vector2(100.0, 100.0 + 80.0 * i)), Vector2(400.0, 200.0))
	SquadsTest.run(w, 120.0)
	for i: int in 3:
		check(not w.squads[i].moving, "squad %d arrived" % i)
		for j: int in i:
			check(w.squads[i].anchor.distance_to(w.squads[j].anchor) > 20.0, "squads %d and %d apart" % [j, i])


func test_an_exact_order_goes_to_the_very_place() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	w.add_squad(P, Vector2(300.0, 200.0))
	var sq: Squad = w.add_squad(P, Vector2(200.0, 200.0))
	w.order_move(sq, Vector2(300.0, 200.0), true)
	SquadsTest.run(w, 60.0)
	check(sq.anchor.distance_to(Vector2(300.0, 200.0)) < 1.0, "beside the other squad: %s" % sq.anchor)


func test_goes_round_a_parked_one() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var parked: CombatVehicle = w.add_vehicle(P, Vector2(300.0, 200.0), &"tank")
	var v: CombatVehicle = w.add_vehicle(P, Vector2(100.0, 200.0), &"tank")
	w.order_vehicle_move(v, Vector2(500.0, 200.0))
	check(_drive(w, [parked, v], 90.0) < 1.0, "never in it")
	_check_at(v, Vector2(500.0, 200.0), 1.0, "it")
	_check_at(parked, Vector2(300.0, 200.0), 5.0, "the parked one stayed: it")


func test_two_meeting_head_on_pass_each_other() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var a: CombatVehicle = w.add_vehicle(P, Vector2(100.0, 200.0), &"tank")
	var b: CombatVehicle = w.add_vehicle(P, Vector2(500.0, 200.0), &"tank")
	w.order_vehicle_move(a, Vector2(500.0, 200.0))
	w.order_vehicle_move(b, Vector2(100.0, 200.0))
	check(_drive(w, [a, b], 90.0) < 1.0, "never in each other")
	_check_at(a, Vector2(500.0, 200.0), 1.0, "a")
	_check_at(b, Vector2(100.0, 200.0), 1.0, "b")


## A lane one cell wide: nobody can go round, yet nobody may be stuck.
func _lane() -> GameMap:
	var rows: Array[String] = []
	for y: int in 11:
		rows.append(".........." + (".".repeat(10) if y == 5 else "#".repeat(10)) + "..........")
	return SquadsTest.map_from_rows(rows)


func test_nobody_is_stuck_in_a_narrow_lane() -> void:
	var w: SoldierWorld = SoldierWorld.new(_lane(), 1)
	var cars: Array[CombatVehicle] = []
	for i: int in 3:
		cars.append(w.add_vehicle(P, Vector2(60.0 + 40.0 * i, 110.0), &"heavy_tank"))
		w.order_vehicle_move(cars[-1], Vector2(460.0 + 40.0 * i, 110.0))
		cars.append(w.add_vehicle(P, Vector2(460.0 + 40.0 * i, 70.0), &"heavy_tank"))
		w.order_vehicle_move(cars[-1], Vector2(60.0 + 40.0 * i, 70.0))
	_drive(w, cars, 240.0)
	for i: int in 6:
		_check_at(cars[i], cars[i].goal, 60.0, "tank %d" % i)


func test_one_parked_in_a_narrow_lane_blocks_nobody() -> void:
	var w: SoldierWorld = SoldierWorld.new(_lane(), 1)
	var parked: CombatVehicle = w.add_vehicle(P, Vector2(300.0, 110.0), &"heavy_tank")
	var v: CombatVehicle = w.add_vehicle(P, Vector2(100.0, 110.0), &"heavy_tank")
	w.order_vehicle_move(v, Vector2(500.0, 110.0))
	_drive(w, [parked, v], 150.0)
	_check_at(v, Vector2(500.0, 110.0), 20.0, "it")


func test_keeps_off_the_houses() -> void:
	var w: SoldierWorld = SoldierWorld.new(_lane(), 1)
	var v: CombatVehicle = w.add_vehicle(P, Vector2(100.0, 40.0), &"heavy_tank")
	w.order_vehicle_move(v, Vector2(520.0, 180.0))
	for t: int in 90 * SoldierRules.TICK_RATE:
		w.step()
		if v.pos.x > 215.0 and v.pos.x < 385.0 and absf(v.pos.y - 110.0) > 2.5:
			check(false, "in the middle of the lane, not at %s" % v.ground_pos())
			return
	_check_at(v, Vector2(520.0, 180.0), 10.0, "it")


func test_a_general_leaves_one_next_to_a_taken_spot_alone() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var spot: Vector2 = Vector2(300.0, 200.0)
	w.add_vehicle(P, spot, &"tank")
	var v: CombatVehicle = w.add_vehicle(P, Vector2(100.0, 200.0), &"tank")
	w.order_vehicle_move(v, spot)
	_drive(w, [v], 60.0)
	check(v.ground_pos().distance_to(spot) > SoldierRules.GROUP_ARRIVE_M, "beside it: %s" % v.ground_pos())
	check(SquadLeader._at(v, spot), "counts as in place")
	check(not SquadLeader._at(v, spot + Vector2(60.0, 0.0)), "not for another spot")


func test_soldiers_stand_beside_a_parked_tank() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = w.add_vehicle(P, Vector2(300.0, 200.0), &"heavy_tank")
	var sq: Squad = w.add_squad(P, Vector2(200.0, 200.0))
	w.order_move(sq, Vector2(302.0, 203.0))
	SquadsTest.run(w, 60.0)
	for s: Soldier in sq.soldiers:
		var d: Vector2 = s.ground_pos() - v.ground_pos()
		check(absf(d.x) >= v.half.x or absf(d.y) >= v.half.y, "soldier %d inside the tank at %s" % [s.slot, d])
