extends TestCase
## Phase 1 (a) orders: fire stances, attack-move, fire on the move, Shift-
## queued moves and idle units reacting to fire they cannot answer.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROW: String = "........................"


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _sim(rows: Array[String]) -> Simulation:
	return Simulation.new(map_from_rows(rows, [], 20.0), 3)


func _dummy(kind: UnitType.Kind = UnitType.Kind.INFANTRY, hp: float = 10000.0) -> UnitType:
	var t: UnitType = UnitType.new(&"dummy", "dummy", kind, 0.0)
	t.max_hp = hp
	return t


func _lost(u: SimUnit) -> float:
	return u.type.max_hp - u.hp


func _ids(u: SimUnit) -> PackedInt32Array:
	return PackedInt32Array([u.id])


func test_hold_fire_stance_never_picks_targets() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var t: SimUnit = sim.spawn(_dummy(), E, Vector2i(4, 0))
	sim.issue(SimCommand.set_stance(P, _ids(u), SimUnit.Stance.HOLD_FIRE))
	_run(sim, 40)
	check_eq(_lost(t), 0.0, "hold fire stays silent")
	sim.issue(SimCommand.attack(P, _ids(u), t.id))
	_run(sim, 2)
	check(_lost(t) > 0.0, "a force-attack still fires")


func test_stance_order_keeps_the_move() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(20, 0)))
	_run(sim, 2)
	sim.issue(SimCommand.set_stance(P, _ids(u), SimUnit.Stance.RETURN))
	_run(sim, 2)
	check(u.is_moving(), "still on its way")
	check_eq(u.stance, SimUnit.Stance.RETURN, "stance set")


func test_return_fire_waits_until_shot_at() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	u.stance = SimUnit.Stance.RETURN
	var t: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(4, 0))
	t.stance = SimUnit.Stance.HOLD_FIRE
	_run(sim, 30)
	check_eq(_lost(t), 0.0, "quiet while nobody shoots")
	t.stance = SimUnit.Stance.FREE
	_run(sim, 30)
	check(_lost(t) > 0.0, "answers once shot at")
	check(u.attacked_tick > 0, "remembers the hit")


func test_attack_move_stops_to_fight_then_goes_on() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var t: SimUnit = sim.spawn(_dummy(UnitType.Kind.INFANTRY, 30.0), E, Vector2i(10, 0))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(22, 0), false, true))
	var stood: bool = false
	for i: int in 1200:
		var before: Vector2i = u.pos
		sim.step()
		if t.is_alive() and u.pos == before and u.is_moving():
			stood = true
	check(stood, "stood still while the enemy was in range")
	check(not t.is_alive(), "enemy destroyed")
	check(u.cell().x >= 20, "then reached the goal, at %s" % u.cell())
	check(not u.attack_move, "attack-move over at the goal")


func test_indirect_fire_needs_to_stand_still() -> void:
	var sim: Simulation = _sim([ROW])
	var m: SimUnit = sim.spawn(UnitType.mortar(), P, Vector2i(0, 0))
	var t: SimUnit = sim.spawn(_dummy(UnitType.Kind.ARMOR), E, Vector2i(10, 0))
	sim.issue(SimCommand.move(P, _ids(m), Vector2i(0, 0) + Vector2i(23, 0)))
	_run(sim, 20)
	check_eq(_lost(t), 0.0, "mortar does not fire on the move")


func test_moving_fires_slower() -> void:
	var sim: Simulation = _sim([ROW, ROW])
	var a: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var ta: SimUnit = sim.spawn(_dummy(), E, Vector2i(3, 0))
	var b: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 1))
	var tb: SimUnit = sim.spawn(_dummy(), E, Vector2i(3, 1))
	sim.issue(SimCommand.move(P, _ids(a), Vector2i(4, 0)))
	sim.step()
	sim.issue(SimCommand.move(P, _ids(b), Vector2i(4, 1)))
	sim.step()
	# Both shot at tick 1, a moving and b standing; their next shots differ.
	check(ta.hp < ta.type.max_hp and tb.hp < tb.type.max_hp, "both fired at tick 1")
	check_eq(a.cooldown - b.cooldown, 10, "the moving rifle waits 1.5 s, not 1 s")


func test_shift_queues_moves() -> void:
	var sim: Simulation = _sim([ROW, ROW, ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(6, 0)))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(6, 2), true))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(0, 2), true, true))
	sim.step()
	check_eq(u.waypoints.size(), 2, "two legs queued")
	check_eq(u.destination(), Vector2i(6, 0), "first leg first")
	var reached_corner: bool = false
	for i: int in 600:
		sim.step()
		reached_corner = reached_corner or u.cell() == Vector2i(6, 2)
	check(reached_corner, "went through the second point")
	check_eq(u.cell(), Vector2i(0, 2), "ended at the last one")
	check(u.waypoints.is_empty() and not u.attack_move, "queue empty")


func test_shift_move_on_an_idle_unit_starts_at_once() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(5, 0), true))
	sim.step()
	check(u.is_moving() and u.waypoints.is_empty(), "moving, nothing queued")


func test_plain_order_drops_the_queue() -> void:
	var sim: Simulation = _sim([ROW, ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(10, 0)))
	sim.issue(SimCommand.move(P, _ids(u), Vector2i(10, 1), true, true))
	sim.step()
	sim.issue(SimCommand.stop(P, _ids(u)))
	sim.step()
	check(u.waypoints.is_empty() and not u.is_moving(), "stop clears queued moves")


func test_idle_unit_backs_off_from_fire_it_cannot_answer() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 0))
	sim.step()
	sim.support_strike(E, u, 1.0, 0, 1.0, false, Simulation.cell_center(Vector2i(14, 0)))
	sim._react()
	check(u.is_moving(), "moves off")
	check(u.destination().x < 10, "away from the fire, to %s" % u.destination())
	var dest: Vector2i = u.destination()
	sim.support_strike(E, u, 1.0, 0, 1.0, false, Simulation.cell_center(Vector2i(6, 0)))
	sim._react()
	check_eq(u.destination(), dest, "no second reaction while already on the move")


func test_idle_unit_advances_on_a_shooter_it_sees() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	# Out of the rifle's 5 cells but inside its 7 cells of sight.
	var t: SimUnit = sim.spawn(UnitType.of(&"sniper"), E, Vector2i(7, 0))
	t.stance = SimUnit.Stance.HOLD_FIRE
	sim.step()
	sim._hit(t, u)
	sim._react()
	check(u.is_moving() and u.attack_move, "attack-moves towards the shooter")
	check(u.destination().x > 0, "forward, to %s" % u.destination())


func test_hold_fire_unit_does_not_react() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 0))
	u.stance = SimUnit.Stance.HOLD_FIRE
	sim.step()
	sim.support_strike(E, u, 1.0, 0, 1.0, false, Simulation.cell_center(Vector2i(14, 0)))
	sim._react()
	check(not u.is_moving(), "stays hidden")


func test_held_unit_does_not_react() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(10, 0))
	u.hold = SimUnit.Hold.HELD
	sim.step()
	sim.support_strike(E, u, 1.0, 0, 1.0, false, Simulation.cell_center(Vector2i(14, 0)))
	sim._react()
	check(not u.is_moving(), "dug-in units keep their position")


func test_replay_with_new_orders_matches() -> void:
	var a: Simulation = _sim([ROW, ROW])
	var b: Simulation = _sim([ROW, ROW])
	for s: Simulation in [a, b]:
		var u: SimUnit = s.spawn(UnitType.infantry(), P, Vector2i(0, 0))
		s.spawn(UnitType.infantry(), E, Vector2i(14, 1))
		s.issue(SimCommand.set_stance(P, _ids(u), SimUnit.Stance.RETURN))
		s.issue(SimCommand.move(P, _ids(u), Vector2i(12, 0), false, true))
		s.issue(SimCommand.move(P, _ids(u), Vector2i(2, 1), true))
		_run(s, 300)
	check_eq(a.state_hash(), b.state_hash(), "same orders, same match")
