extends TestCase
## Buildings, woods and cover objects brought down during a match (Scenery).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const Kind := CoverObject.Kind
const ROWS: Array[String] = [
	"pp............",
	"..............",
	"....##..ff....",
	"....##..ff....",
	"..............",
	"..............",
	"............ee",
]


func _sim(objects: Array[CoverObject] = []) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.cover_objects = objects
	return Simulation.new(map, 3)


func _middle(x: int, y: int) -> Vector2:
	return (Vector2(x, y) + Vector2(0.5, 0.5)) * 20.0


func test_every_building_cell_belongs_to_one_building() -> void:
	for path: String in ["res://maps/hegu", "res://maps/gaotai"]:
		var map: GameMap = MapLoader.load_map(path)
		var s: Scenery = Scenery.new(map)
		var seen: int = 0
		for k: int in s.buildings.size():
			for c: Vector2i in s.buildings[k].cells():
				seen += 1
				if map.terrain_at(c) != Terrain.Type.BUILDING or s.building_at[map.index_of(c)] != k:
					check(false, "%s: building %d at %s" % [path, k, c])
		check_eq(seen, map.terrain.count(Terrain.Type.BUILDING), "%s: all of them" % path)
		var again: Scenery = Scenery.new(map)
		check_eq(again.building_at, s.building_at, "%s: the same every time" % path)


func test_a_shelled_building_collapses_whole() -> void:
	var sim: Simulation = _sim()
	var b: Scenery.Building = sim.scenery.building_on(Vector2i(4, 2))
	check(b != null and not b.fallen, "stands")
	var was: int = sim.map_revision
	sim.scenery.damage_cell(Vector2i(4, 2), b.max_hp - 1.0)
	sim.step()
	check_eq(sim.map.terrain_at(Vector2i(4, 2)), Terrain.Type.BUILDING, "hurt but up")
	check(not Movement.passable(sim.map, Vector2i(4, 2), false), "no way through")
	sim.scenery.damage_cell(Vector2i(4, 2), 1.0)
	sim.step()
	for c: Vector2i in b.cells():
		check_eq(sim.map.terrain_at(c), Terrain.Type.RUBBLE, "rubble at %s" % c)
		check(Movement.passable(sim.map, c, true), "vehicles get over it")
	check(sim.map_revision > was, "the view is told")


func test_shells_fell_trees_and_open_the_view() -> void:
	var sim: Simulation = _sim()
	sim.damage_scenery_near(Vector2(9.0, 3.0), 0.5, Scenery.TREES_HP)
	sim.step()
	check_eq(sim.map.terrain_at(Vector2i(8, 2)), Terrain.Type.FELLED, "down")
	check(not Terrain.BLOCKS_SIGHT[Terrain.Type.FELLED], "one can see across")
	check_eq(sim.map.terrain_at(Vector2i(4, 2)), Terrain.Type.BUILDING, "out of reach")


func test_a_broken_wall_gives_little_cover() -> void:
	var at: Vector2 = Vector2(50.0, 92.5)
	var sim: Simulation = _sim([CoverObject.make(Kind.LOW_WALL, at, 10.0, 0.0)] as Array[CoverObject])
	var w: SoldierWorld = sim.squad_world()
	var behind: Vector2 = at + Vector2(0.0, 1.5)
	var foe: Vector2 = at + Vector2(0.0, -80.0)
	check(is_equal_approx(w.cover.cover_from(behind, foe), CoverObject.COVER[Kind.LOW_WALL]), "stands")
	sim.scenery.blast(at, 5.0, Scenery.OBJECT_HP[Kind.LOW_WALL])
	sim.step()
	check(sim.map.cover_objects[0].broken, "broken")
	check(is_equal_approx(w.cover.cover_from(behind, foe), CoverObject.BROKEN_COVER[Kind.LOW_WALL]), "a low heap of stones")
	check(is_equal_approx(w.cover.cover_at(behind), CoverObject.BROKEN_COVER[Kind.LOW_WALL]), "on the fine grid too")


func test_trenches_and_rocks_do_not_break() -> void:
	var list: Array[CoverObject] = [CoverObject.make(Kind.TRENCH, _middle(5, 5), 10.0, 0.0), CoverObject.make(Kind.ROCK, _middle(7, 5), 4.0, 0.0)]
	var sim: Simulation = _sim(list)
	sim.scenery.blast(_middle(6, 5), 40.0, 10000.0)
	check(not list[0].broken and not list[1].broken, "still there")


func test_what_vehicles_drive_over() -> void:
	var list: Array[CoverObject] = []
	for k: int in Kind.size():
		list.append(CoverObject.make(k, Vector2(20.0 + 20.0 * k, 90.0), 4.0, 0.0))
	var sim: Simulation = _sim(list)
	for o: CoverObject in list:
		sim.scenery.drive_over(o.pos, 2, 1.0)
	for o: CoverObject in list:
		check_eq(o.broken, Scenery.CRUSH[o.kind] == Scenery.Crush.ANY, "a light vehicle over a %s" % CoverObject.KEYS[o.kind])
		sim.scenery.drive_over(o.pos, FieldWorks.CRUSH_ARMOR, 1.0)
		check_eq(o.broken, Scenery.CRUSH[o.kind] != Scenery.Crush.NEVER, "a tank over a %s" % CoverObject.KEYS[o.kind])


func test_tanks_push_trees_over() -> void:
	var sim: Simulation = _sim()
	sim.scenery.drive_over(_middle(8, 2), 2, 1000.0)
	check_eq(sim.scenery.trees[sim.map.index_of(Vector2i(8, 2))], Scenery.TREES_HP, "a light vehicle goes round them")
	sim.scenery.drive_over(_middle(8, 2), FieldWorks.CRUSH_ARMOR, Scenery.TREES_HP / Scenery.TREES_PER_M)
	sim.step()
	check_eq(sim.map.terrain_at(Vector2i(8, 2)), Terrain.Type.FELLED, "a tank through the middle, three times over")


func test_fuel_goes_off_and_sets_off_the_next() -> void:
	var list: Array[CoverObject] = [CoverObject.make(Kind.FUEL, Vector2(40.0, 100.0), 3.0, 0.0),
		CoverObject.make(Kind.FUEL, Vector2(50.0, 100.0), 3.0, 0.0), CoverObject.make(Kind.FUEL, Vector2(150.0, 100.0), 3.0, 0.0)]
	var sim: Simulation = _sim(list)
	var foe: Squad = sim.squad_world().add_squad(E, Vector2(44.0, 103.0), 6)
	var hp: float = 0.0
	for s: Soldier in foe.soldiers:
		hp += s.hp
	sim.scenery.blast(Vector2(38.0, 100.0), 1.0, 100.0)
	for i: int in 3:
		sim.step()
	check(list[0].broken and list[1].broken, "one after the other")
	check(not list[2].broken, "the far one is safe")
	var left: float = 0.0
	for s: Soldier in foe.soldiers:
		left += s.hp
	check(left < hp, "men beside it are hurt")


func test_a_tank_gun_wears_down_what_shields_the_target() -> void:
	var wall: CoverObject = CoverObject.make(Kind.LOW_WALL, Vector2(200.0, 92.5), 10.0, 0.0)
	var sim: Simulation = _sim([wall] as Array[CoverObject])
	sim.scenery.shell_hit(Vector2(200.0, 200.0), Vector2(200.0, 94.0), 20.0)
	check_eq(sim.scenery.object_hp[0], Scenery.OBJECT_HP[Kind.LOW_WALL], "a round from behind passes it by")
	sim.scenery.shell_hit(Vector2(200.0, 20.0), Vector2(200.0, 94.0), 20.0)
	check_eq(sim.scenery.object_hp[0], Scenery.OBJECT_HP[Kind.LOW_WALL] - 20.0, "one from the front hits it")
	var b: Scenery.Building = sim.scenery.building_on(Vector2i(4, 3))
	sim.scenery.shell_hit(_middle(4, 0), _middle(4, 4), 20.0)
	check_eq(b.hp, b.max_hp - 20.0, "and the building someone leans against")


func test_artillery_and_missile_cards_hit_scenery() -> void:
	var sim: Simulation = _sim()
	sim.map.config.supply_cap = 20
	sim.spawn(UnitType.scout_car(), P, Vector2i(8, 0))
	var s: SideState = sim.sides[P]
	s.hand = [&"artillery"] as Array[StringName]
	s.supply = 10.0
	sim.step()
	sim.issue(SimCommand.deploy(P, 0, &"artillery", Vector2i(8, 2)))
	for i: int in roundi(Card.wait_sec(&"artillery") * Simulation.TICK_RATE) + 1:
		sim.step()
	check(sim.scenery.trees[sim.map.index_of(Vector2i(8, 2))] < Scenery.TREES_HP, "the wood took it")
	s.hand = [&"precision_missile"] as Array[StringName]
	s.supply = 20.0
	check(Support.can_aim(sim, P, &"precision_missile", Vector2i(5, 2)), "a building is a target")


func test_same_shelling_same_result() -> void:
	var hashes: Array[int] = []
	for i: int in 2:
		var sim: Simulation = _sim([CoverObject.make(Kind.CAR, Vector2(100.0, 100.0), 4.5, 30.0)] as Array[CoverObject])
		sim.damage_scenery_near(Vector2(5.0, 4.0), 2.0, 90.0)
		for t: int in 5:
			sim.step()
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "state hash")
