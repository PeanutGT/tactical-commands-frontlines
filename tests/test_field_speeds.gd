extends TestCase
## UnitType.FIELD_MPS: how fast the unit cards really move in a match.

const P: int = GameMap.Side.PLAYER
const SEC: float = 12.0


## Metres a second `card` makes on `ground` over SEC seconds.
static func pace(card: StringName, ground: String) -> float:
	var rows: Array[String] = []
	for y: int in 9:
		rows.append("p" + ground.repeat(78) + "e")
	var sim: Simulation = Simulation.new(map_from_rows(rows), 5)
	var e: GroupUnit = sim.field_card(card, P, Vector2i(4, 4))
	sim.issue(SimCommand.move(P, PackedInt32Array([e.id]), Vector2i(74, 4)))
	for i: int in 3 * Simulation.TICK_RATE:
		sim.step()
	var from: Vector2 = SquadLeader.pos_of(e)
	for i: int in roundi(SEC * Simulation.TICK_RATE):
		sim.step()
	return SquadLeader.pos_of(e).distance_to(from) / SEC


func test_every_ground_unit_moves_at_its_own_speed() -> void:
	for id: StringName in UnitType.ids():
		var t: UnitType = UnitType.of(id)
		if t.kind == UnitType.Kind.AIR:
			continue
		check(UnitType.FIELD_MPS.has(id), "%s has a speed" % id)
		var plain: float = pace(id, ".")
		var road: float = pace(id, "r")
		print("  %s open %.1f road %.1f" % [t.display_name, plain, road])
		check(absf(plain - t.field_mps()) < t.field_mps() * 0.1, "%s: %.1f of %.1f m/s" % [id, plain, t.field_mps()])
		check(road > plain * 1.15, "%s is faster on a road: %.1f, %.1f" % [id, road, plain])


func test_every_vehicle_outruns_men_on_foot() -> void:
	var walk: float = UnitType.of(&"infantry").field_mps()
	for id: StringName in UnitType.FIELD_MPS:
		if UnitType.of(id).vehicle:
			check(UnitType.of(id).field_mps() >= walk * 1.2, "%s" % id)
	var truck: UnitType = UnitType.supply_truck()
	check(truck.speed_mps * Simulation.SPEED_SCALE < 30.0, "nor does the supply truck fly")
