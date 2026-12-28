extends TestCase
## Vehicles in one column (VehicleColumn): in order, evenly apart, at the
## slowest one's pace, stopping together.

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER


func _sim(cards: Array[StringName]) -> Simulation:
	var sim: Simulation = Simulation.new(SquadsTest.open_map(), 1)
	for i: int in cards.size():
		sim.squad_world().add_section(P, Vector2(200.0 - 50.0 * i, 200.0), cards[i])
	return sim


func _ids(sim: Simulation) -> PackedInt32Array:
	var ids: PackedInt32Array = []
	for v: CombatVehicle in sim.vehicles_of(P):
		ids.append(v.id)
	return ids


func _steps(sim: Simulation, seconds: float) -> void:
	for i: int in roundi(seconds * Simulation.TICK_RATE):
		sim.step()


func test_keeps_order_distance_and_pace() -> void:
	var sim: Simulation = _sim([&"supply_truck", &"supply_truck", &"supply_truck"])
	var cars: Array[CombatVehicle] = sim.vehicles_of(P)
	cars[1].speed_mps *= 0.6
	sim.issue(SimCommand.vehicle_column(P, _ids(sim), true))
	sim.issue(SimCommand.move(P, _ids(sim), Vector2i(Vector2(560.0, 200.0) / sim.map.config.meters_per_cell)))
	_steps(sim, 25.0)
	for i: int in 2:
		var gap: float = cars[i].ground_pos().distance_to(cars[i + 1].ground_pos())
		check(absf(gap - VehicleColumn._place(cars[i], cars[i + 1])) < 12.0, "gap %d on the move: %.1f" % [i, gap])
	check(cars.all(func(v: CombatVehicle) -> bool: return v.moving), "still going")
	_steps(sim, 90.0)
	check(cars.all(func(v: CombatVehicle) -> bool: return not v.moving), "all stopped")
	for i: int in 2:
		var gap: float = cars[i].ground_pos().x - cars[i + 1].ground_pos().x
		check(absf(gap - VehicleColumn._place(cars[i], cars[i + 1])) < 3.0, "gap %d at the end: %.1f" % [i, gap])
	check(cars.all(func(v: CombatVehicle) -> bool: return v.cap_mps == 0.0), "no cap left on")
	sim.dispose()


func test_stops_together_when_one_is_lost() -> void:
	var sim: Simulation = _sim([&"supply_truck", &"supply_truck", &"supply_truck"])
	var cars: Array[CombatVehicle] = sim.vehicles_of(P)
	sim.issue(SimCommand.vehicle_column(P, _ids(sim), true))
	sim.issue(SimCommand.move(P, _ids(sim), Vector2i(Vector2(560.0, 200.0) / sim.map.config.meters_per_cell)))
	_steps(sim, 8.0)
	sim.soldier_world.damage_vehicle(cars[0], 1.0e6)
	_steps(sim, 1.0)
	check(not cars[1].moving and not cars[2].moving, "the others halted")
	sim.dispose()


func test_leaves_the_column_when_sent_alone_or_dissolved() -> void:
	var sim: Simulation = _sim([&"supply_truck", &"supply_truck", &"supply_truck"])
	var ids: PackedInt32Array = _ids(sim)
	sim.issue(SimCommand.vehicle_column(P, ids, true))
	sim.step()
	check(sim.columns.together(ids), "in column")
	sim.issue(SimCommand.move(P, [ids[2]], Vector2i(3, 3)))
	sim.step()
	check(not sim.columns.together(ids) and sim.columns.with(ids[0]).size() == 2, "one left")
	sim.issue(SimCommand.vehicle_column(P, ids, false))
	sim.step()
	check(sim.columns.with(ids[0]).is_empty(), "dissolved")
	check(sim.columns.hash_parts().is_empty(), "nothing kept")
	sim.dispose()


func test_one_vehicle_makes_no_column() -> void:
	var sim: Simulation = _sim([&"supply_truck"])
	sim.issue(SimCommand.vehicle_column(P, _ids(sim), true))
	sim.step()
	check(sim.columns.hash_parts().is_empty(), "no column of one")
	sim.dispose()


func test_cut_end() -> void:
	var way: PackedVector2Array = [Vector2(10, 0), Vector2(10, 10)]
	check_eq(VehicleColumn.cut_end(Vector2.ZERO, way, 4.0), PackedVector2Array([Vector2(10, 0), Vector2(10, 6)]), "in the last leg")
	check_eq(VehicleColumn.cut_end(Vector2.ZERO, way, 14.0), PackedVector2Array([Vector2(6, 0)]), "a leg back")
	check(VehicleColumn.cut_end(Vector2.ZERO, way, 25.0).is_empty(), "nothing left")
