extends TestCase
## Developer mode's hands on a running match (DevTools) and its clock (PerfLog).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"hhh..................................hhh",
	"hhh..yyy........................yyy..hhh",
	"hhh..yyy........................yyy..hhh",
	"ppp..yyy........................yyy..eee",
	"ppp.....~............................eee",
	"ppp..................................eee",
]
const AT: Vector2i = Vector2i(20, 4)


func _sim() -> Simulation:
	var sim: Simulation = Simulation.new(map_from_rows(ROWS, [], 50.0), 4)
	sim.step()
	return sim


func test_places_every_unit_for_both_sides_in_a_running_match() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var x: int = 10
	for id: StringName in BattleSetup.unit_ids():
		var e: GroupUnit = tools.place_unit(id, x % 2, Vector2i(x, 1 + x % 4))
		check(e != null and e.is_alive() and e.side == x % 2, "placed %s" % id)
		x = 10 + (x - 9) % 20
	for i: int in 40:
		sim.step()


func test_no_place_outside_the_map() -> void:
	var tools: DevTools = DevTools.new(_sim())
	check(tools.place_unit(&"infantry", P, Vector2i(-1, 2)) == null, "outside")
	check(tools.place_object(FieldObject.ids()[0], P, Vector2i(99, 2)) == null, "outside")
	check(not tools.place_works(Works.Type.TRENCH, Vector2i(99, 2)), "outside")


func test_every_object_finished_or_as_a_blueprint() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var x: int = 10
	for id: StringName in FieldObject.ids():
		var u: SimUnit = tools.place_object(id, E, Vector2i(x, 3))
		check(u != null and not u.is_blueprint(), "finished %s" % id)
		check(tools.place_object(id, E, Vector2i(x, 5), true).is_blueprint(), "blueprint %s" % id)
		x += 3
	sim.step()


func test_works_put_down_and_cleared() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	for kind: Works.Type in DevTools.WORKS:
		check(tools.place_works(kind, AT), "works %d" % kind)
		check_eq(sim.map.works_at(AT), kind, "there")
	check(tools.place_works(Works.Type.NONE, AT), "cleared")
	check_eq(sim.map.works_at(AT), Works.Type.NONE, "gone")


func test_strength_of_a_squad_down_and_up() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var sq: Squad = tools.place_unit(&"infantry", P, AT) as Squad
	var full: int = sq.alive_count()
	tools.set_strength(sq, 0.5)
	check_eq(sq.alive_count(), roundi(full * 0.5), "half are left")
	tools.set_strength(sq, 0.0)
	check_eq(sq.alive_count(), 1, "never the last one")
	tools.set_strength(sq, 1.0)
	check_eq(sq.alive_count(), full, "all back")
	sim.step()


func test_strength_and_armour_of_a_section() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var v: CombatVehicle = tools.place_unit(&"tank", E, AT) as CombatVehicle
	tools.set_strength(v, 0.5)
	tools.set_armour(v, 33)
	check(tools.members(v).size() > 1, "a whole section")
	for m: GroupUnit in tools.members(v):
		check_eq((m as CombatVehicle).hp, (m as CombatVehicle).max_hp * 0.5, "half health")
		check_eq((m as CombatVehicle).armor, 33, "armour")


func test_tuning_counts_from_what_it_came_with() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var sq: Squad = tools.place_unit(&"infantry", P, AT) as Squad
	var other: Squad = tools.place_unit(&"infantry", P, AT + Vector2i(4, 0)) as Squad
	var damage: float = sq.soldiers[0].weapon.damage
	var pace: float = sq.type.field_mps()
	tools.tune(sq, DevTools.Stat.FIREPOWER, 2.0)
	tools.tune(sq, DevTools.Stat.FIREPOWER, 3.0)
	tools.tune(sq, DevTools.Stat.SPEED, 2.0)
	check(is_equal_approx(sq.soldiers[0].weapon.damage, damage * 3.0), "three times, not six")
	check(is_equal_approx(sq.type.field_mps(), pace * 2.0), "twice as fast")
	check(is_equal_approx(other.soldiers[0].weapon.damage, damage), "nobody else")
	check(is_equal_approx(other.type.field_mps(), pace), "nobody else")


func test_tuned_object_has_its_own_gun() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var a: SimUnit = tools.place_object(&"obj_mg", P, AT)
	var b: SimUnit = tools.place_object(&"obj_mg", P, AT + Vector2i(4, 0))
	var damage: float = b.type.weapon.damage
	tools.tune(a, DevTools.Stat.FIREPOWER, 2.0)
	check(is_equal_approx(a.type.weapon.damage, damage * 2.0), "tuned")
	check(is_equal_approx(b.type.weapon.damage, damage), "the other as before")
	check(is_equal_approx(FieldObject.type_of(&"obj_mg").weapon.damage, damage), "new ones as before")


func test_moves_and_turns() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var to: Vector2i = Vector2i(28, 2)
	for id: StringName in [&"infantry", &"tank"] as Array[StringName]:
		var e: GroupUnit = tools.place_unit(id, P, AT)
		check(tools.move(e, to) == e, "moved %s" % id)
		check(((Vector2(to) + Vector2(0.5, 0.5)) * sim.map.config.meters_per_cell).distance_to(SquadLeader.pos_of(e)) < 60.0, "there %s" % id)
		var before: Vector2 = SetupMoves.spot_of(sim, e.id).facing
		tools.turn(e, PI / 2.0)
		check(absf(before.angle_to(SetupMoves.spot_of(sim, e.id).facing)) > 1.0, "turned %s" % id)
		check(tools.remove(e), "taken off")
	var u: SimUnit = tools.place_object(FieldObject.ids()[0], P, AT)
	u.hp = 5.0
	var there: SimUnit = tools.move(u, to) as SimUnit
	check_eq(there.cell(), to, "object moved")
	check_eq(there.hp, 5.0, "as worn as before")
	check(sim.any_unit(u.id) == null, "not in two places")


func test_removes_without_a_loss_and_destroys_with_one() -> void:
	var sim: Simulation = _sim()
	var tools: DevTools = DevTools.new(sim)
	var gone: Array[GroupUnit] = [tools.place_unit(&"infantry", E, AT), tools.place_unit(&"tank", E, Vector2i(28, 2)),
		tools.place_object(FieldObject.ids()[0], E, Vector2i(14, 2))]
	for e: GroupUnit in gone:
		check(tools.remove(e), "removed")
		check(sim.any_unit(e.id) == null, "no trace")
	var shot: Array[GroupUnit] = [tools.place_unit(&"infantry", E, AT), tools.place_unit(&"tank", E, Vector2i(28, 2)),
		tools.place_object(FieldObject.ids()[0], E, Vector2i(14, 2))]
	for e: GroupUnit in shot:
		tools.destroy(e)
	sim.step()
	for e: GroupUnit in shot:
		check(not e.is_alive(), "destroyed")
	sim.step()


func test_hq_is_not_taken_off() -> void:
	var sim: Simulation = _sim()
	var hq: SimUnit = sim.spawn(UnitType.hq(), P, Vector2i(1, 4))
	var tools: DevTools = DevTools.new(sim)
	check(not tools.remove(hq), "refused")
	check(tools.move(hq, AT) == null, "stays")


func test_supply_gift_stops_at_the_cap() -> void:
	var sim: Simulation = _sim()
	DevTools.new(sim).give_supply(P, 100000.0)
	check(sim.sides[P].supply <= sim.map.config.supply_cap, "capped")


func test_perf_log() -> void:
	var log: PerfLog = PerfLog.new()
	log.frame(1000)
	check(log.frames.is_empty(), "one frame has no length yet")
	log.frame(11000)
	log.frame(41000)
	check(is_equal_approx(PerfLog.average(log.frames), 20.0), "average")
	check(is_equal_approx(PerfLog.worst(log.frames), 30.0), "worst")
	for i: int in 500:
		log.tick(1000, 2000)
	check_eq(log.steps.size(), PerfLog.TICKS, "only the last ones")
	log.clear()
	log.frame(99000000)
	check(log.frames.is_empty(), "the time closed is no frame")
