extends TestCase
## What squads and vehicles may shoot at: smoke, the side's own sight and
## ground changed during the match (docs/unit_sim_research.md, slice 1).

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


static func _sim(rows: Array[String]) -> Simulation:
	var sim: Simulation = Simulation.new(map_from_rows(rows), 5)
	for side: int in 2:
		sim.setup_side(side, DeckStore.ai_deck(8))
	return sim


static func _open_rows() -> Array[String]:
	var rows: Array[String] = []
	for y: int in 9:
		rows.append("pp" + ".".repeat(30) + "ee")
	return rows


static func _step(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func test_smoke_between_squads_stops_the_shooting() -> void:
	var sim: Simulation = _sim(_open_rows())
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(10, 4)) as Squad
	sim.field_card(&"infantry", E, Vector2i(20, 4))
	sim.vision.add_smoke(Vector2(15.5, 4.5), 3.0)
	_step(sim, 5.0)
	check_eq(sim.soldier_world.shots_fired, 0, "nobody shoots through smoke")
	check(not a.in_contact, "no contact through smoke")
	sim.vision.remove_smoke(Vector2(15.5, 4.5), 3.0)
	_step(sim, 5.0)
	check(sim.soldier_world.shots_fired > 0, "it clears and they open fire")


func test_squad_hidden_in_forest_is_not_shot_until_spotted() -> void:
	var rows: Array[String] = _open_rows()
	for y: int in range(3, 6):
		rows[y] = rows[y].substr(0, 21) + "f" + rows[y].substr(22)
	var sim: Simulation = _sim(rows)
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(11, 4)) as Squad
	var b: Squad = sim.field_card(&"infantry", E, Vector2i(21, 4)) as Squad
	for m: Soldier in b.soldiers:
		m.pos = Vector3(430.0, 90.0, 0.0)
	b.anchor = Vector2(430.0, 90.0)
	b.offsets.fill(Vector2.ZERO)
	for i: int in 5 * Simulation.TICK_RATE:
		sim.step()
		if not sim.vision.sees_id(P, b.id, E):
			check(not a.contact_squads.has(b) or i < 12, "in contact with a squad its side cannot see")
	check(not sim.vision.sees_id(P, b.id, E), "the woods hide it (test set-up)")


func test_trench_dug_during_the_match_covers_soldiers() -> void:
	var map: GameMap = SquadsTest.open_map()
	var w: SoldierWorld = SoldierWorld.new(map, 5)
	var sq: Squad = w.add_squad(P, Vector2(210.0, 210.0), 1, false, false)
	map.works[map.index_of(Vector2i(10, 10))] = Works.Type.TRENCH
	w.refresh_ground([Vector2i(10, 10)] as Array[Vector2i])
	check(is_equal_approx(w.cover.cover_at(Vector2(210.0, 210.0)), SoldierRules.COVER_TRENCH), "the cover table follows")
	check(is_equal_approx(sq.soldiers[0].cover, SoldierRules.COVER_TRENCH), "and so does the man standing in it")


func test_building_gone_uncovers_the_cells_beside_it() -> void:
	var map: GameMap = map_from_rows(["....", ".#..", "...."])
	var c: CoverField = CoverField.new(map)
	check(c.cover_at_cell(Vector2i(2, 1)) > 0.0, "beside the building")
	map.terrain[map.index_of(Vector2i(1, 1))] = Terrain.Type.PLAIN
	c.refresh([Vector2i(1, 1)] as Array[Vector2i])
	check_eq(c.cover_at_cell(Vector2i(2, 1)), 0.0, "open once it is gone")
