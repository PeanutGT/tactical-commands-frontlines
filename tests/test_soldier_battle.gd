extends TestCase
## The test battle the prototype scene and the benchmark use.

const SquadsTest = preload("res://tests/test_squads.gd")


func test_battle_counts_and_placement() -> void:
	var map: GameMap = SquadsTest.open_map(120, 60)
	map.terrain[map.index_of(Vector2i(60, 30))] = Terrain.Type.WATER
	var w: SoldierWorld = SoldierBattle.make(map, 200, 1)
	var per_side: Array[int] = [0, 0]
	for sq: Squad in w.squads:
		per_side[0 if sq.side == GameMap.Side.PLAYER else 1] += sq.soldiers.size()
	for v: CombatVehicle in w.vehicles:
		per_side[0 if v.side == GameMap.Side.PLAYER else 1] += 1
	check_eq(w.vehicles.size(), 20, "one vehicle per 20 entities")
	check_eq(per_side, [199, 199], "189 soldiers and 10 vehicles a side")
	for s: Soldier in w.soldiers:
		check(Movement.passable(map, map.cell_of_m(s.ground_pos()), false), "soldier on passable ground")
	w.dispose()
	check(w.soldiers.is_empty() and w.squads.is_empty(), "disposed")
