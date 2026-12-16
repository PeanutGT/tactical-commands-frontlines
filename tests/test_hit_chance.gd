extends TestCase
## Phase 1 (b): hit chance, shells in flight and attack arrows.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROW: String = "........................"


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _sim(rows: Array[String]) -> Simulation:
	return Simulation.new(map_from_rows(rows, [], 20.0), 3)


func _dummy(kind: UnitType.Kind = UnitType.Kind.INFANTRY, vehicle: bool = false) -> UnitType:
	var t: UnitType = UnitType.new(&"dummy", "dummy", kind, 0.0)
	t.max_hp = 100000.0
	t.vehicle = vehicle
	return t


func test_still_targets_are_always_hit() -> void:
	var sim: Simulation = _sim([ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var t: SimUnit = sim.spawn(_dummy(), E, Vector2i(4, 0))
	var shots: int = 0
	for i: int in 30 * Simulation.TICK_RATE:
		sim.step()
		for s: Simulation.Shot in sim.shots:
			check(s.hit, "no misses against a target standing still")
			shots += 1
	check(shots >= 25, "fired %d times" % shots)
	check_eq(sim.hit_chance(u, t), 1.0, "sure hit")


func test_moving_targets_and_shooters_are_harder_to_hit() -> void:
	var sim: Simulation = _sim([ROW, ROW])
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var inf: SimUnit = sim.spawn(_dummy(), E, Vector2i(4, 0))
	var car: SimUnit = sim.spawn(_dummy(UnitType.Kind.ARMOR, true), E, Vector2i(4, 1))
	inf.prev_pos = inf.pos - Vector2i(50, 0)
	car.prev_pos = car.pos - Vector2i(50, 0)
	check_eq(sim.hit_chance(u, inf), Simulation.HIT_MOVING_INFANTRY, "walking soldiers")
	check_eq(sim.hit_chance(u, car), Simulation.HIT_MOVING_VEHICLE, "a driving vehicle is harder")
	u.path = [Vector2i(10, 0)] as Array[Vector2i]
	check_eq(sim.hit_chance(u, car), Simulation.HIT_MOVING_VEHICLE * Simulation.HIT_SHOOTER_MOVING, "and harder again on the move")


func test_misses_do_no_damage_and_land_off_target() -> void:
	var sim: Simulation = _sim([ROW, ROW, ROW])
	sim.spawn(UnitType.infantry(), P, Vector2i(0, 1))
	var tt: UnitType = UnitType.infantry()
	tt.max_hp = 100000.0
	var t: SimUnit = sim.spawn(tt, E, Vector2i(3, 1))
	t.stance = SimUnit.Stance.HOLD_FIRE
	var misses: int = 0
	var hits: int = 0
	for i: int in 60 * Simulation.TICK_RATE:
		# Keep it walking back and forth inside the rifle's range.
		if not t.is_moving():
			sim.issue(SimCommand.move(E, PackedInt32Array([t.id]), Vector2i(5 if t.cell().x <= 3 else 3, 1)))
		var before: float = t.hp
		sim.step()
		for s: Simulation.Shot in sim.shots:
			if s.side != P:
				continue
			if s.hit:
				hits += 1
			else:
				misses += 1
				check_eq(t.hp, before, "a miss does no damage")
				check(s.to != t.pos, "and lands off the target")
	check(misses > 5 and hits > misses, "%d hits, %d misses" % [hits, misses])


func test_shells_fly_and_a_target_that_moves_off_escapes() -> void:
	var sim: Simulation = _sim([ROW, ROW, ROW, ROW, ROW, ROW, ROW, ROW, ROW, ROW])
	var m: SimUnit = sim.spawn(UnitType.mortar(), P, Vector2i(0, 0))
	var t: SimUnit = sim.spawn(_dummy(), E, Vector2i(6, 0))
	sim.step()
	check_eq(sim.shells.size(), 1, "a shell in the air")
	check_eq(t.hp, t.type.max_hp, "nothing yet")
	# 6 cells at 10 cells/s = 12 ticks; the target slips away meanwhile.
	t.pos = Simulation.cell_center(Vector2i(6, 8))
	t.prev_pos = t.pos
	_run(sim, 12)
	check(sim.shells.is_empty(), "landed")
	check_eq(t.hp, t.type.max_hp, "escaped the blast")
	check(m.cooldown > 0, "reloading")


func test_attack_arrow_advances_together() -> void:
	var sim: Simulation = _sim([ROW, ROW])
	var inf: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var car: SimUnit = sim.spawn(UnitType.scout_car(), P, Vector2i(0, 1))
	sim.issue(SimCommand.arrow_move(P, PackedInt32Array([inf.id, car.id]), Vector2i(20, 0)))
	_run(sim, 200)
	check_eq(car.speed_cap_mps, inf.type.speed_mps, "the car keeps to the infantry's pace")
	check(absi(car.pos.x - inf.pos.x) < Simulation.SUBCELL, "side by side, %d vs %d" % [car.pos.x, inf.pos.x])
	check(inf.attack_move and car.attack_move and inf.arrow_group == car.arrow_group, "one arrow, attack-moving")


func test_attack_arrow_halts_while_one_member_fights() -> void:
	var sim: Simulation = _sim([ROW, ROW])
	var a: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var b: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 1))
	var foe: SimUnit = sim.spawn(_dummy(), E, Vector2i(5, 0))
	sim.issue(SimCommand.arrow_move(P, PackedInt32Array([a.id, b.id]), Vector2i(22, 0)))
	_run(sim, 40)
	var at: Vector2i = b.pos
	_run(sim, 40)
	check(foe.hp < foe.type.max_hp, "the arrow is fighting")
	check_eq(b.pos, at, "the whole arrow waits")
	sim.issue(SimCommand.stop(P, PackedInt32Array([a.id, b.id])))
	sim.step()
	check(a.arrow_group == 0 and b.speed_cap_mps == 0.0, "a new order breaks the arrow up")
