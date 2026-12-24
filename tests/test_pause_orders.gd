extends TestCase
## Orders given while the clock stands still (PendingOrders) and the pause
## itself (main: P stops the clock only, Esc opens the menu).

const Match: GDScript = preload("res://tests/test_squads_in_match.gd")
const P: int = GameMap.Side.PLAYER


func test_routes_show_where_the_waiting_orders_lead() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2)) as Squad
	var b: Squad = sim.field_card(&"infantry", P, Vector2i(3, 5)) as Squad
	var both: PackedInt32Array = PackedInt32Array([a.id, b.id])
	sim.issue(SimCommand.move(P, both, Vector2i(8, 4)))
	sim.issue(SimCommand.move(P, both, Vector2i(10, 4), true, true))
	sim.issue(SimCommand.move(P, PackedInt32Array([b.id]), Vector2i(5, 5)))
	check_eq(PendingOrders.count(sim, P), 3, "three orders wait")
	var ways: Dictionary[int, PackedVector3Array] = PendingOrders.routes(sim, P)
	check_eq(ways[a.id], PackedVector3Array([Vector3(8.5, 4.5, 0.0), Vector3(10.5, 4.5, 1.0)]), "a queued one follows")
	check_eq(ways[b.id], PackedVector3Array([Vector3(5.5, 5.5, 0.0)]), "a new one replaces")
	check(PendingOrders.replaced(sim, P).has(a.id), "its present way is over")
	sim.issue(SimCommand.stop(P, PackedInt32Array([a.id])))
	check(not PendingOrders.routes(sim, P).has(a.id), "stop leaves nothing to draw")
	check(PendingOrders.routes(sim, 1 - P).is_empty(), "the other side's are its own")
	sim.step()
	check_eq(PendingOrders.count(sim, P), 0, "run with the clock")
	check(b.needs_path or b.moving, "and obeyed")


func test_posture_steps_on_from_the_waiting_order() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2)) as Squad
	var ctl: SelectionController = Match.new()._ctl(sim)
	ctl.select_ids(PackedInt32Array([a.id]))
	ctl._cycle_stance(ctl.selected_ids())
	ctl._cycle_stance(ctl.selected_ids())
	sim.step()
	check_eq(int(a.posture), 2, "two presses, two steps")
	ctl._layer.free()
	ctl.free()


func test_a_card_is_only_played_once() -> void:
	var sim: Simulation = Match.new()._sim()
	var card: StringName = sim.sides[P].hand[0]
	check(not PendingOrders.slot_played(sim, P, 0), "still in hand")
	sim.issue(SimCommand.deploy(P, 0, card, Vector2i(3, 3)))
	check(PendingOrders.slot_played(sim, P, 0), "on its way")
	check(not PendingOrders.slot_played(sim, P, 1), "the next one is not")
	check_eq(PendingOrders.supply(sim, P), PendingOrders.cost(sim, P, card, Vector2i(3, 3), Army.IDLE), "its supply is spoken for")
