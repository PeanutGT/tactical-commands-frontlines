extends TestCase
## Units taken over by the player go back to their group by themselves
## (Rejoin), and a group's order can be drawn while all of it is taken over.

const P: int = GameMap.Side.PLAYER
const Orders = preload("res://tests/test_group_orders.gd")


func _sim() -> Simulation:
	var sim: Simulation = Orders.make_sim()
	sim.armies[P].auto_rejoin = true
	return sim


func _squad(sim: Simulation, at: Vector2i = Vector2i(10, 20)) -> Squad:
	return sim.field_card(&"infantry", P, at, 0) as Squad


func _ids(e: GroupUnit) -> PackedInt32Array:
	return PackedInt32Array([e.id])


func test_a_squad_goes_back_once_its_move_is_done_not_before() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim)
	sim.issue(SimCommand.move(P, _ids(sq), Vector2i(16, 20)))
	Orders.run(sim, 5.0)
	check(sq.moving, "still walking")
	check(sim.armies[P].is_manual(sq.id), "the player's until it is there")
	Orders.run(sim, 30.0)
	check(sq.anchor.distance_to(Vector2(330, 410)) < 40.0, "got there: %s" % sq.anchor)
	check(sim.armies[P].under_orders(sq.id), "then back with its group")


func test_a_drawn_line_and_queued_moves_are_finished_first() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim)
	sim.issue(SimCommand.line_move(P, _ids(sq), Vector2i(13, 18), Vector2i(13, 22), false, false))
	sim.issue(SimCommand.move(P, _ids(sq), Vector2i(18, 20), true))
	var early: bool = false
	for i: int in 60:
		Orders.run(sim, 1.0)
		if sim.armies[P].under_orders(sq.id) and sq.anchor.x < 340.0:
			early = true
	check(not early, "not between two moves")
	check(sim.armies[P].under_orders(sq.id), "back after the last one")


func test_vehicles_and_card_units_go_back_too() -> void:
	var sim: Simulation = _sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(10, 20), 0) as CombatVehicle
	var card: SimUnit = Orders.grouped(sim, [UnitType.infantry()] as Array[UnitType])[0]
	sim.issue(SimCommand.move(P, PackedInt32Array([tank.id, card.id]), Vector2i(14, 22)))
	sim.step()
	check(sim.armies[P].is_manual(tank.id) and sim.armies[P].is_manual(card.id), "taken over")
	Orders.run(sim, 40.0)
	check(sim.armies[P].under_orders(tank.id), "the tank is back")
	check(sim.armies[P].under_orders(card.id), "so is the card unit")


func test_stop_keeps_a_squad_until_the_group_gets_an_order() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim)
	sim.issue(SimCommand.stop(P, _ids(sq)))
	Orders.run(sim, 10.0)
	check(sim.armies[P].is_manual(sq.id), "told to stop: stays")
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(40, 20)))
	Orders.run(sim, 1.0)
	check(sim.armies[P].under_orders(sq.id), "the group's order takes it along")
	check(sq.target.x > 600.0, "on its way: %s" % sq.target)


func test_builders_finish_before_they_go_back() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim)
	var bp: SimUnit = ObjectWorks.place(sim, P, &"obj_mg", Vector2i(12, 20))
	sim.issue(SimCommand.move(P, _ids(sq), Vector2i(12, 21)))
	var left: bool = false
	for i: int in 90:
		Orders.run(sim, 0.5)
		if bp.is_blueprint() and sim.armies[P].under_orders(sq.id):
			left = true
	check(not bp.is_blueprint(), "built")
	check(not left, "nobody left the work")
	check(sim.armies[P].under_orders(sq.id), "back afterwards")


func test_a_group_all_taken_over_still_shows_its_order() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim)
	sim.issue(SimCommand.move(P, _ids(sq), Vector2i(30, 20)))
	sim.step()
	check(sim.armies[P].is_manual(sq.id), "taken over")
	check_eq(OrderMarks.places(sim, P, 0).size(), 1, "the arrow being drawn has somewhere to start")


func test_the_ai_side_is_left_alone() -> void:
	var sim: Simulation = Orders.make_sim()
	var sq: Squad = _squad(sim)
	sim.issue(SimCommand.move(P, _ids(sq), Vector2i(12, 20)))
	Orders.run(sim, 20.0)
	check(sim.armies[P].is_manual(sq.id), "no automatic rejoin unless the side asks for it")


func test_a_line_may_start_on_an_enemy_or_a_carrier() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim)
	var ctl: SelectionController = SelectionController.new()
	var layer: UnitLayer = UnitLayer.new()
	layer.sim = sim
	ctl.setup(sim, layer, StylePack.new(), preload("res://tests/test_control_feedback.gd").PlainView.new())
	ctl.select_ids(_ids(sq))
	var px: float = float(ctl._style.cell_px)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.position = Vector2(12.5, 20.5) * px
	var hits: Array[int] = [0]
	var on_it: Callable = func() -> void: hits[0] += 1
	ctl._hold_order(press, false, on_it)
	ctl._give_held_order()
	check_eq(hits[0], 1, "a click boards or attacks what is there")
	check_eq(sim.pending(P).size(), 0, "and does not move as well")
	ctl._hold_order(press, false, on_it)
	ctl._held_to = Vector2(16.5, 20.5) * px
	ctl._lining = true
	ctl._give_held_order()
	check_eq(hits[0], 1, "a drag does not")
	check(sim.pending(P).size() == 1 and sim.pending(P)[0].line, "it draws the line")
	layer.free()
	ctl.free()
