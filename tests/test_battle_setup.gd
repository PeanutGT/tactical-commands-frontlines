extends TestCase
## Pre-battle deployment (布陣): free units up to 4 weight per point on the map, half the cap at most,
## inside the side's own supply range, in a group or the
## idle slot; taken back freely; closed once the battle starts.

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
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin"]


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS, [], 50.0)
	map.config.weight_cap = 50
	map.config.start_points = 1
	var sim: Simulation = Simulation.new(map, 4)
	sim.economy_points = 7
	sim.setup_army(P, LINEUP)
	sim.setup_army(E, LINEUP)
	return sim


func test_places_for_free_inside_supply() -> void:
	var sim: Simulation = _sim()
	var supply: float = sim.sides[P].supply
	check_eq(BattleSetup.limit(sim), 25, "half of 50, though 7 points would give 28")
	var u: GroupUnit = BattleSetup.place(sim, P, &"tank", 0, Vector2i(4, 4))
	check(u != null, "placed near home")
	check_eq(sim.armies[P].group(u.id), 0, "under 賀蘭策")
	check_eq(sim.sides[P].supply, supply, "no supply spent")
	check_eq(BattleSetup.check(sim, P, &"tank", 0, Vector2i(30, 4)), BattleSetup.Result.BAD_PLACE, "not out of supply")
	check_eq(BattleSetup.check(sim, P, &"mrl", 0, Vector2i(4, 4)), BattleSetup.Result.OK, "any type under any general")
	check_eq(BattleSetup.check(sim, P, &"infantry", Army.IDLE, Vector2i(4, 5)), BattleSetup.Result.OK, "infantry may wait idle")


func test_half_the_weight_cap_at_most() -> void:
	var sim: Simulation = _sim()
	var placed: int = 0
	for x: int in range(3, 12):
		for y: int in [3, 4, 5]:
			if BattleSetup.place(sim, P, &"infantry", 0, Vector2i(x, y)) != null:
				placed += 1
	check(sim.field_weight(P) <= BattleSetup.limit(sim), "within the limit: %d" % sim.field_weight(P))
	check(placed > 0, "some placed")


func test_weight_and_income_follow_the_number_of_points() -> void:
	# Map, points, setup weight, supply per minute at the start before upkeep.
	for row: Array in [["hecheng", 7, 28, 8.5], ["hecheng192", 11, 44, 14.9], ["gaotai", 11, 44, 14.9],
			["hegu", 13, 52, 16.3], ["hewan", 14, 56, 17.0], ["heyi", 15, 60, 17.7], ["hegu288", 15, 60, 17.7]]:
		var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/%s" % row[0]), 1)
		check_eq(sim.map.pois.size(), row[1], "%s: points" % row[0])
		check_eq(BattleSetup.limit(sim), row[2], "%s: setup weight" % row[0])
		for side: int in 2:
			check(absf(sim.supply_income(side) * 60.0 - float(row[3])) < 0.01, "%s: income %.2f" % [row[0], sim.supply_income(side) * 60.0])
			BattleSetup.auto(sim, side, 3)
			check(sim.field_weight(side) <= row[2], "%s: placed %d" % [row[0], sim.field_weight(side)])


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
			var at: Vector2i = (u as SimUnit).cell() if u is SimUnit else Vector2i(sim.world_cells(u).floor())
			check(sim.supply.in_supply(E, at), "in its own supply")
			eng = eng or (u.type.id == &"infantry" and sim.armies[E].group(u.id) == Army.IDLE)
	check(eng, "a squad kept idle to build")
	var hashes: Array[int] = []
	for i: int in 2:
		var s: Simulation = _sim()
		BattleSetup.auto(s, E, 3)
		hashes.append(s.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same setup")


## Two points held side by side, far apart: a general's group starts at each,
## so the match does not open with one pile in the middle.
func test_the_ais_generals_start_at_different_points() -> void:
	var rows: Array[String] = []
	for y: int in 50:
		var end: String = "eee" if y >= 22 and y <= 27 else "..."
		var home: String = "ppp" if y >= 22 and y <= 27 else "..."
		var point: String = "yyy" if y in [4, 5, 6, 43, 44, 45] else "..."
		rows.append(home + "..." + point + ".".repeat(22) + point + "..." + end)
	rows[21] = "hhh" + rows[21].substr(3, 34) + "hhh"
	rows[20] = rows[21]
	rows[19] = rows[21]
	var map: GameMap = map_from_rows(rows, [], 20.0)
	map.config.weight_cap = 60
	map.config.start_points = 2
	var sim: Simulation = Simulation.new(map, 4)
	sim.economy_points = 13
	sim.setup_army(P, LINEUP)
	sim.setup_army(E, LINEUP)
	BattleSetup.auto(sim, E, 3)
	var at: Dictionary[bool, int] = {true: 0, false: 0}
	for u: GroupUnit in sim.group_units():
		if u.side == E and not u is SimUnit:
			at[sim.world_cells(u).y < 25.0] += 1
	check(at[true] >= 2 and at[false] >= 2, "units at the north and the south point: %d, %d" % [at[true], at[false]])


func _drop(sim: Simulation, unit_type: StringName, cell: Vector2i, facing: Vector2 = Vector2.RIGHT) -> GroupUnit:
	return SetupMoves.place(sim, P, SetupMoves.plan_new(sim, P, unit_type, 0, cell, facing))


func test_a_moved_card_goes_whole_and_keeps_its_id() -> void:
	var sim: Simulation = _sim()
	var tank: GroupUnit = _drop(sim, &"tank", Vector2i(4, 3))
	var sq: Squad = _drop(sim, &"infantry", Vector2i(7, 4)) as Squad
	var weight: int = sim.field_weight(P)
	var spots: Array[SetupMoves.Spot] = SetupMoves.plan(sim, P, SetupMoves.cards(sim, P, PackedInt32Array([tank.id, sq.id])), Vector2i(1, 0), 0.0, Vector2.UP)
	check(SetupMoves.apply(sim, P, spots), "moved together")
	check_eq(SetupMoves.spot_of(sim, tank.id).cell, Vector2i(5, 3), "the section one cell on")
	check_eq(SetupMoves.spot_of(sim, sq.id).cell, Vector2i(8, 4), "and the squad")
	check_eq(sq.facing, Vector2.UP, "facing as told")
	for v: GroupUnit in SetupMoves.members(sim, tank.id):
		check_eq((v as CombatVehicle).turret, Vector2.UP, "hull and turret too")
	for man: Soldier in sq.soldiers:
		check(man.ground_pos().distance_to(sq.anchor) < 60.0, "the men came along")
	check_eq(sim.field_weight(P), weight, "nothing gained or lost")
	check_eq(sim.armies[P].group(sq.id), 0, "still under its general")


func test_a_move_out_of_supply_moves_nobody() -> void:
	var sim: Simulation = _sim()
	var a: GroupUnit = _drop(sim, &"infantry", Vector2i(4, 4))
	var b: GroupUnit = _drop(sim, &"infantry", Vector2i(6, 4))
	var spots: Array[SetupMoves.Spot] = SetupMoves.plan(sim, P, PackedInt32Array([a.id, b.id]), Vector2i(26, 0))
	check(spots.any(func(s: SetupMoves.Spot) -> bool: return s.cell == SetupMoves.NONE), "no place out there")
	check(not SetupMoves.apply(sim, P, spots), "refused")
	check_eq(SetupMoves.spot_of(sim, a.id).cell, Vector2i(4, 4), "stays")
	check(SetupMoves.cards(sim, E, PackedInt32Array([a.id])).is_empty(), "not the enemy's to move")


func test_cards_dropped_on_each_other_stand_apart() -> void:
	var sim: Simulation = _sim()
	for i: int in 3:
		_drop(sim, &"infantry", Vector2i(5, 4))
	var cells: Dictionary[Vector2i, bool] = {}
	for s: SetupMoves.Spot in SetupMoves.layout(sim, P):
		cells[s.cell] = true
	check_eq(cells.size(), 3, "each its own place")


func test_restore_brings_back_the_layout() -> void:
	var sim: Simulation = _sim()
	var a: GroupUnit = _drop(sim, &"tank", Vector2i(4, 3), Vector2.DOWN)
	_drop(sim, &"infantry", Vector2i(7, 4))
	var before: Array[SetupMoves.Spot] = SetupMoves.layout(sim, P)
	var weight: int = sim.field_weight(P)
	BattleSetup.remove(sim, P, before[0].id)
	SetupMoves.apply(sim, P, SetupMoves.plan(sim, P, PackedInt32Array([before[1].id]), Vector2i(0, -1)))
	_drop(sim, &"infantry", Vector2i(8, 1))
	SetupMoves.restore(sim, P, before)
	check_eq(sim.field_weight(P), weight, "same weight")
	var want: Array = before.map(func(s: SetupMoves.Spot) -> Array: return [s.unit_type, s.group, s.cell, s.facing])
	var got: Array = SetupMoves.layout(sim, P).map(func(s: SetupMoves.Spot) -> Array: return [s.unit_type, s.group, s.cell, s.facing])
	for w: Array in want:
		check(got.has(w), "back: %s" % str(w))
	check_eq(got.size(), want.size(), "and nothing else")
	check(a != null, "placed")
	sim.step()
	check(not SetupMoves.apply(sim, P, SetupMoves.layout(sim, P)), "closed once the battle runs")
