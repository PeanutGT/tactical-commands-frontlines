extends TestCase
## Squads and vehicles carry out the longer orders too (WorldOrders,
## SquadWorks): attack-moves, queued moves, arrows, retreats and the
## infantry' bridge job.

const Match = preload("res://tests/test_squads_in_match.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const CEN: int = 1
const RIVER: Array[String] = [
	"pppp........",
	"............",
	"............",
	"~~~~~bb~~~~~",
	"~~~~~bb~~~~~",
	"~~~~~bb~~~~~",
	"............",
	"............",
	"........eeee",
]


func _sim() -> Simulation:
	return Match.new()._sim()


func _river() -> Simulation:
	var map: GameMap = map_from_rows(RIVER)
	map.config.supply_cap = 20
	return Simulation.new(map, 8)


func _ids(list: Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for e: GroupUnit in list:
		out.append(e.id)
	return out


func _step(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


## Steps until `done` or `sec` is over; whether it got done.
func _until(sim: Simulation, sec: float, done: Callable) -> bool:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		if done.call():
			return true
		sim.step()
	return done.call()


func _m(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * 20.0


func test_queued_moves_run_one_after_the_other() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), CEN) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 5), 0) as CombatVehicle
	for e: GroupUnit in [sq, tank]:
		var y: int = 2 if e == sq else 5
		sim.issue(SimCommand.move(P, _ids([e]), Vector2i(8, y)))
		sim.issue(SimCommand.move(P, _ids([e]), Vector2i(8, y + 1), true))
		sim.issue(SimCommand.move(P, _ids([e]), Vector2i(5, y + 1), true))
	sim.step()
	check_eq(sim.world_orders.legs(sq.id).size(), 2, "two wait")
	check(sq.goal.distance_to(_m(Vector2i(8, 2))) < 1.0, "the first goes on: %s" % sq.goal)
	var far: Array[float] = [0.0, 0.0]
	_until(sim, 90.0, func() -> bool:
		far[0] = maxf(far[0], sq.anchor.x)
		far[1] = maxf(far[1], tank.pos.x)
		return SquadLeader.idle(sq) and SquadLeader.idle(tank) and sim.world_orders.legs(sq.id).is_empty() and sim.world_orders.legs(tank.id).is_empty())
	check(far[0] > 160.0 and far[1] > 155.0, "both went out to the first stop: %s" % [far])
	check(sq.anchor.distance_to(_m(Vector2i(5, 3))) < 25.0, "the squad ends at the last: %s" % sq.anchor)
	check(tank.ground_pos().distance_to(_m(Vector2i(5, 6))) < 30.0, "the tank too: %s" % tank.ground_pos())


func test_a_new_move_drops_the_queue() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), CEN) as Squad
	sim.issue(SimCommand.move(P, _ids([sq]), Vector2i(8, 2), true))
	sim.issue(SimCommand.move(P, _ids([sq]), Vector2i(12, 2), true))
	sim.step()
	check(sq.goal.distance_to(_m(Vector2i(8, 2))) < 1.0, "with nothing to do the first starts at once")
	check_eq(sim.world_orders.legs(sq.id).size(), 1, "one waits")
	sim.issue(SimCommand.move(P, _ids([sq]), Vector2i(3, 5)))
	sim.step()
	check(sim.world_orders.legs(sq.id).is_empty(), "dropped")
	check(sq.goal.distance_to(_m(Vector2i(3, 5))) < 1.0, "on the new way")
	sim.issue(SimCommand.move(P, _ids([sq]), Vector2i(8, 2), true))
	sim.issue(SimCommand.stop(P, _ids([sq])))
	_step(sim, 1.0)
	check(sim.world_orders.legs(sq.id).is_empty() and SquadLeader.idle(sq), "stop drops it as well")


func test_attack_move_stops_to_shoot_and_goes_on() -> void:
	var sim: Simulation = _sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(2, 3), 0) as CombatVehicle
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(18, 3)) as Squad
	sim.issue(SimCommand.move(P, _ids([tank]), Vector2i(24, 3), false, true))
	check(_until(sim, 60.0, func() -> bool: return sim.world_orders.engaged(tank.id)), "it meets the squad")
	var at: Vector2 = tank.ground_pos()
	check(at.x < foe.center.x, "short of it")
	for s: Soldier in foe.soldiers:
		s.hp = 10000.0
	_step(sim, 3.0)
	check(tank.dead or tank.ground_pos().distance_to(at) < 3.0, "stands while it shoots: %s" % tank.ground_pos())
	check(PathDecals.route(sim, tank.id).size() == 2, "still shows where it is bound")
	for s: Soldier in foe.soldiers:
		sim.soldier_world.kill(s)
	check(_until(sim, 60.0, func() -> bool: return tank.pos.x > 440.0), "then goes on to its goal: %s" % tank.pos)
	check(_until(sim, 20.0, func() -> bool: return not sim.world_orders.attacking(tank.id)), "and is done")


func test_a_plain_move_does_not_stop() -> void:
	var sim: Simulation = _sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(2, 3), 0) as CombatVehicle
	sim.field_card(&"infantry", E, Vector2i(14, 3))
	sim.issue(SimCommand.move(P, _ids([tank]), Vector2i(8, 3)))
	check(_until(sim, 40.0, func() -> bool: return tank.dead or tank.pos.x > 150.0), "drives on under fire: %s" % tank.pos)


func test_arrow_keeps_one_pace() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), CEN) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(3, 5), 0) as CombatVehicle
	sim.issue(SimCommand.arrow_move(P, _ids([sq, tank]), Vector2i(20, 3)))
	sim.step()
	check(tank.pace_mps() <= sq.top_mps() + 0.01, "the tank keeps to the squad's pace: %.1f" % tank.pace_mps())
	check_eq(sim.world_orders.arrow_of(sq.id), sim.world_orders.arrow_of(tank.id), "one arrow")
	sim.issue(SimCommand.move(P, _ids([tank]), Vector2i(10, 5)))
	sim.step()
	check_eq(tank.pace_mps(), tank.top_mps(), "its own pace again after another order")


func test_retreat_leaves_the_field_for_half_the_cost() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(9, 3), CEN) as Squad
	var cars: Array[CombatVehicle] = []
	cars.assign(sim.soldier_world.section((sim.field_card(&"tank", P, Vector2i(9, 5), 0) as CombatVehicle).section))
	sim.soldier_world.kill(sq.soldiers[3])
	sim.step()
	var lost: float = sim.battle._gone_value[P] + Battle.world_lost_value(sim, P)
	sim.issue(SimCommand.retreat(P, _ids([sq] + cars)))
	sim.step()
	sim.issue(SimCommand.move(P, _ids([sq]), Vector2i(20, 3)))
	sim.issue(_release(sq.id))
	sim.sides[P].supply = 0.0
	var gained: Array[float] = [0.0]
	var last: Array[float] = [0.0]
	check(_until(sim, 120.0, func() -> bool:
		# Keep the running income out of the count.
		var got: float = sim.sides[P].supply - last[0]
		if got > 0.2:
			gained[0] += got
		last[0] = sim.sides[P].supply
		return sim.squads_of(P).is_empty() and sim.vehicles_of(P).is_empty()), "all gone home")
	gained[0] += maxf(0.0, sim.sides[P].supply - last[0])
	var want: float = (Card.cost(&"infantry") + Card.cost(&"tank")) * Simulation.RETREAT_REFUND
	check(absf(gained[0] - want) < 0.5, "half of both cards back: %.2f of %.2f" % [gained[0], want])
	check(sim.any_unit(sq.id) == null, "off the field")
	check(is_equal_approx(sim.battle._gone_value[P] + Battle.world_lost_value(sim, P), lost), "its dead man still counts as lost")
	_step(sim, 2.0)
	check_eq(sim.armies[P].group(sq.id), Army.IDLE, "its general no longer counts it")


func _release(id: int) -> SimCommand:
	return SimCommand._make(SimCommand.Kind.RELEASE, P, PackedInt32Array([id]))


func test_infantry_blow_the_bridge_and_walk_off_first() -> void:
	var sim: Simulation = _river()
	var eng: Squad = sim.field_card(&"infantry", P, Vector2i(5, 1)) as Squad
	sim.step()
	check_eq(sim.squad_works.site_of(eng), SquadWorks.Site.NONE, "too far off")
	sim.issue(SimCommand.move(P, _ids([eng]), Vector2i(5, 2)))
	check(_until(sim, 15.0, func() -> bool: return sim.tick > 5 and SquadLeader.idle(eng)), "walks up to it")
	check_eq(sim.squad_works.site_of(eng), SquadWorks.Site.DEMOLISH, "from the bridge's end")
	sim.issue(SimCommand.field_job(P, _ids([eng])))
	sim.issue(SimCommand.move(P, _ids([eng]), Vector2i(5, 0), true))
	_step(sim, 4.0)
	check(sim.squad_works.busy(eng.id) and not eng.moving, "planting, the way off waits")
	check(sim.squad_works.bridge_done(eng) > 0.3, "progress shows")
	_step(sim, 5.0)
	check(eng.moving, "planted and leaving")
	check(_until(sim, 25.0, func() -> bool: return sim.bridges.broken[0]), "blown")
	check_eq(eng.strength(), 1.0, "nobody was left on it")


func test_infantry_on_the_bridge_leave_before_it_blows() -> void:
	var sim: Simulation = _river()
	var eng: Squad = sim.field_card(&"infantry", P, Vector2i(5, 4)) as Squad
	sim.issue(SimCommand.field_job(P, _ids([eng])))
	_step(sim, 9.0)
	check(sim.bridges.fuses.is_empty() and eng.moving, "planted in the middle: it walks off before the fuse is lit")
	check(_until(sim, 40.0, func() -> bool: return sim.bridges.broken[0]), "blown")
	check_eq(eng.strength(), 1.0, "everyone got off")


func test_whoever_stays_on_the_bridge_falls_in() -> void:
	var sim: Simulation = _river()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(5, 4)) as CombatVehicle
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(5, 1)) as Squad
	sim.step()
	sim._break_bridge(0)
	check(tank.dead, "the tank is lost")
	check_eq(sq.strength(), 1.0, "the squad on the bank is not")


func test_infantry_rebuild_for_supply_and_get_it_back_when_called_off() -> void:
	var sim: Simulation = _river()
	var eng: Squad = sim.field_card(&"infantry", P, Vector2i(5, 2)) as Squad
	sim._break_bridge(0)
	sim.sides[P].supply = 1.0
	sim.issue(SimCommand.field_job(P, _ids([eng])))
	sim.step()
	check(not sim.squad_works.busy(eng.id), "too little supply")
	sim.sides[P].supply = 10.0
	sim.issue(SimCommand.field_job(P, _ids([eng])))
	sim.step()
	check(sim.sides[P].supply < 7.5, "paid: %.1f" % sim.sides[P].supply)
	sim.issue(SimCommand.stop(P, _ids([eng])))
	sim.step()
	check(sim.sides[P].supply > 9.9, "given back: %.1f" % sim.sides[P].supply)
	sim.issue(SimCommand.field_job(P, _ids([eng])))
	_step(sim, 21.0)
	check(not sim.bridges.broken[0], "standing again")


func test_one_squad_is_enough_for_a_bridge() -> void:
	var sim: Simulation = _river()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(5, 2)) as Squad
	var b: Squad = sim.field_card(&"infantry", P, Vector2i(4, 2)) as Squad
	sim._break_bridge(0)
	sim.sides[P].supply = 20.0
	sim.issue(SimCommand.field_job(P, _ids([a, b])))
	sim.step()
	check(sim.squad_works.busy(a.id) != sim.squad_works.busy(b.id), "one of the two takes the job")
	check(sim.sides[P].supply > 20.0 - 1.5 * Bridges.REPAIR_COST, "and the repair is paid for once: %.1f" % sim.sides[P].supply)


func test_infantry_cut_wire_around_them() -> void:
	var sim: Simulation = _sim()
	var eng: Squad = sim.field_card(&"infantry", P, Vector2i(6, 3)) as Squad
	sim.change_cells([Vector2i(7, 3), Vector2i(7, 4)] as Array[Vector2i], Simulation.KEEP, Works.Type.WIRE)
	sim.issue(SimCommand.field_job(P, _ids([eng])))
	_step(sim, 60.0)
	check_eq(sim.map.works_at(Vector2i(7, 3)), Works.Type.NONE, "cut")
	check_eq(sim.map.works_at(Vector2i(7, 4)), Works.Type.NONE, "both")


func test_same_orders_same_match() -> void:
	var hashes: Array[int] = []
	for k: int in 2:
		var sim: Simulation = _sim()
		var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), CEN) as Squad
		var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(3, 5), 0) as CombatVehicle
		sim.field_card(&"infantry", E, Vector2i(20, 3))
		sim.issue(SimCommand.arrow_move(P, _ids([sq, tank]), Vector2i(20, 3)))
		sim.issue(SimCommand.move(P, _ids([sq, tank]), Vector2i(10, 3), true, true))
		_step(sim, 20.0)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "replays alike")
