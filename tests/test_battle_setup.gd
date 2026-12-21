extends TestCase
## Pre-battle deployment (布陣): free units up to half the map's weight cap,
## inside the side's own supply range, under a general's establishment or in
## the idle slot; taken back freely; closed once the battle starts.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"hhh..................................hhh",
	"hhh..yyy........................yyy..hhh",
	"hhh..yyy........................yyy..hhh",
	"ppp..yyy........................yyy..eee",
	"ppp..................................eee",
	"ppp..................................eee",
]
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [20, 10, 10, 5, 5]


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS, [], 50.0)
	map.config.weight_cap = 50
	map.config.start_points = 1
	var sim: Simulation = Simulation.new(map, 4)
	sim.setup_army(P, LINEUP, CAPS)
	sim.setup_army(E, LINEUP, CAPS)
	return sim


func test_places_for_free_inside_supply() -> void:
	var sim: Simulation = _sim()
	var supply: float = sim.sides[P].supply
	check_eq(BattleSetup.limit(sim), 25, "half of 50")
	var u: GroupUnit = BattleSetup.place(sim, P, &"tank", 0, Vector2i(4, 4))
	check(u != null, "placed near home")
	check_eq(sim.armies[P].group(u.id), 0, "under 賀蘭策")
	check_eq(sim.sides[P].supply, supply, "no supply spent")
	check_eq(BattleSetup.check(sim, P, &"tank", 0, Vector2i(30, 4)), BattleSetup.Result.BAD_PLACE, "not out of supply")
	check_eq(BattleSetup.check(sim, P, &"engineer", 0, Vector2i(4, 4)), BattleSetup.Result.BAD_UNIT, "not in 賀蘭策's establishment")
	check_eq(BattleSetup.check(sim, P, &"engineer", Army.IDLE, Vector2i(4, 5)), BattleSetup.Result.OK, "engineers may wait idle")


func test_half_the_weight_cap_at_most() -> void:
	var sim: Simulation = _sim()
	var placed: int = 0
	for x: int in range(3, 12):
		for y: int in [3, 4, 5]:
			if BattleSetup.place(sim, P, &"infantry", 0, Vector2i(x, y)) != null:
				placed += 1
	check(sim.field_weight(P) <= BattleSetup.limit(sim), "within the limit: %d" % sim.field_weight(P))
	check(placed > 0, "some placed")


func test_take_back_and_closed_after_start() -> void:
	var sim: Simulation = _sim()
	var before: int = sim.field_weight(P)
	var u: GroupUnit = BattleSetup.place(sim, P, &"tank", 0, Vector2i(4, 4))
	check(BattleSetup.remove(sim, P, u.id), "taken back")
	check(sim.unit(u.id) == null, "gone")
	check_eq(sim.field_weight(P), before, "weight freed")
	check(not BattleSetup.remove(sim, E, BattleSetup.place(sim, P, &"tank", 0, Vector2i(4, 4)).id), "not the enemy's to take")
	sim.step()
	check_eq(BattleSetup.check(sim, P, &"tank", 0, Vector2i(4, 5)), BattleSetup.Result.STARTED, "closed once the battle runs")


func test_ai_fills_its_setup() -> void:
	var sim: Simulation = _sim()
	BattleSetup.auto(sim, E, 3)
	var w: int = sim.field_weight(E)
	check(w > BattleSetup.limit(sim) / 2 and w <= BattleSetup.limit(sim), "most of the limit used: %d" % w)
	var eng: bool = false
	for u: GroupUnit in sim.group_units():
		if u.side == E and not u.type.structure:
			var at: Vector2i = (u as SimUnit).cell() if u is SimUnit else sim.map.cell_of_m((u as Squad).anchor)
			check(sim.supply.in_supply(E, at), "in its own supply")
			eng = eng or (u.type.id == &"engineer" and sim.armies[E].group(u.id) == Army.IDLE)
	check(eng, "an engineer kept idle")
	var hashes: Array[int] = []
	for i: int in 2:
		var s: Simulation = _sim()
		BattleSetup.auto(s, E, 3)
		hashes.append(s.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same setup")
