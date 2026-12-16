extends TestCase
## Taking units over (docs/core_redesign.md section 6): ordering a group
## member directly makes it the player's; H hands it back to its general.

const P: int = GameMap.Side.PLAYER
const Orders = preload("res://tests/test_group_orders.gd")
const TARGET: Vector2i = Vector2i(40, 25)


func test_a_direct_order_takes_a_group_member_over() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry(), UnitType.infantry()])
	sim.issue(SimCommand.move(P, PackedInt32Array([units[0].id]), Vector2i(8, 5)))
	sim.step()
	check(sim.armies[P].is_manual(units[0].id), "moved by hand: taken over")
	check(not sim.armies[P].is_manual(units[1].id), "the other is still the general's")
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, TARGET))
	Orders.run(sim, 60.0)
	check(Orders.at(units[0]).distance_to(Vector2(8.5, 5.5)) < 1.5, "the general leaves it alone: %s" % Orders.at(units[0]))
	check(Orders.at(units[1]).distance_to(Vector2(TARGET)) < 5.0, "the rest attack")


func test_every_unit_order_takes_over_but_fire_stance_does_not() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry()])
	var ids: PackedInt32Array = PackedInt32Array([units[0].id])
	sim.issue(SimCommand.set_stance(P, ids, SimUnit.Stance.RETURN))
	sim.step()
	check(not sim.armies[P].is_manual(units[0].id), "stance alone keeps it with the general")
	for cmd: SimCommand in [SimCommand.stop(P, ids), SimCommand.hold(P, ids)]:
		sim.issue(SimCommand.release(P, ids))
		sim.step()
		sim.issue(cmd)
		sim.step()
		check(sim.armies[P].is_manual(units[0].id), "kind %d takes over" % cmd.kind)


func test_h_hands_the_unit_back_to_its_general() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry(), UnitType.infantry()])
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(25, 25)))
	sim.step()
	sim.issue(SimCommand.move(P, PackedInt32Array([units[0].id]), Vector2i(8, 5)))
	Orders.run(sim, 30.0)
	sim.issue(SimCommand.release(P, PackedInt32Array([units[0].id])))
	sim.step()
	check(not sim.armies[P].is_manual(units[0].id), "handed back")
	Orders.run(sim, 70.0)
	check(Orders.at(units[0]).distance_to(Vector2(25, 25)) < 4.0, "back in the line: %s" % Orders.at(units[0]))


func test_moving_to_another_group_or_idle_ends_the_takeover() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry()])
	var ids: PackedInt32Array = PackedInt32Array([units[0].id])
	sim.issue(SimCommand.stop(P, ids))
	sim.step()
	check(sim.armies[P].is_manual(units[0].id), "taken over")
	sim.issue(SimCommand.assign(P, ids, 1))
	sim.step()
	check(not sim.armies[P].is_manual(units[0].id), "new group: its general leads it")
	sim.issue(SimCommand.stop(P, ids))
	sim.issue(SimCommand.assign(P, ids, Army.IDLE))
	sim.step()
	check(not sim.armies[P].manual.has(units[0].id), "idle units are never 'taken over'")


func test_idle_units_ordered_by_hand_are_not_marked() -> void:
	var sim: Simulation = Orders.make_sim()
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(8, 8))
	sim.issue(SimCommand.move(P, PackedInt32Array([u.id]), Vector2i(12, 8)))
	sim.step()
	check(sim.armies[P].manual.is_empty(), "nothing taken over")


func test_the_general_does_not_take_units_over_itself() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry(), UnitType.infantry()])
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(25, 25)))
	Orders.run(sim, 60.0)
	check(sim.armies[P].manual.is_empty(), "the general's own orders leave them its")


func test_h_splits_group_members_from_the_rest() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry()])
	var loose: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(8, 8))
	var parts: Array[PackedInt32Array] = SelectionController.split_hand_back(sim.armies[P], PackedInt32Array([units[0].id, loose.id]))
	check_eq(parts[0], PackedInt32Array([units[0].id]), "group member goes back")
	check_eq(parts[1], PackedInt32Array([loose.id]), "idle unit holds position")
	var none: Array[PackedInt32Array] = SelectionController.split_hand_back(null, PackedInt32Array([loose.id]))
	check_eq(none[1], PackedInt32Array([loose.id]), "no army: H holds as before")
