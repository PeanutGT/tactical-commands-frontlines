extends TestCase
## The guns, trenches and wire an HQ starts with (HqDefence): the same for
## both sides on every map, ready from the first second, free, and lost for
## good once destroyed.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const MAPS: Array[String] = ["gaotai", "hecheng", "hecheng192", "hegu", "hegu288", "hewan", "heyi"]


func _guns(sim: Simulation, side: int) -> Array[SimUnit]:
	return sim.units.filter(func(u: SimUnit) -> bool: return u.side == side and u.type.is_object())


func test_both_sides_get_the_same_guns_on_every_map() -> void:
	for dir: String in MAPS:
		var map: GameMap = MapLoader.load_map("res://maps/" + dir)
		var kinds: Array[Array] = [[], []]
		for s: HqSite in map.hq_sites:
			for g: HqDefence.Gun in s.guns:
				kinds[s.side].append(g.object_id)
				check(Movement.passable(map, g.cell, false) and map.works_at(g.cell) == Works.Type.NONE, "%s: %s stands on open ground" % [dir, g.cell])
				check(Vector2(g.cell).distance_to(s.center) < 25.0, "%s: %s is near its HQ" % [dir, g.cell])
		check_eq(kinds[P], kinds[E], "%s: as many of each kind" % dir)
		check(kinds[P].size() >= 7, "%s: %d guns" % [dir, kinds[P].size()])


func test_they_stand_ready_and_cost_nothing() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hegu"), 3)
	for side: int in 2:
		var guns: Array[SimUnit] = _guns(sim, side)
		check_eq(guns.size(), HqDefence.GUNS.size(), "side %d" % side)
		for g: SimUnit in guns:
			check(not g.is_blueprint() and g.hp == g.type.max_hp, "%s is finished" % g.type.display_name)
		check_eq(sim.field_weight(side), 0, "no weight")
		check_eq(Upkeep.of_side(sim, side), 0.0, "no upkeep")


func test_a_map_of_text_has_none() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(["hhh......", "hhh......", "hhh......"]), 3)
	check(_guns(sim, P).is_empty(), "only maps with a site")


## Loading a map again gives the same guns, and a second match on a loaded map
## does not add more works.
func test_the_same_every_time() -> void:
	var a: GameMap = MapLoader.load_map("res://maps/hewan")
	var b: GameMap = MapLoader.load_map("res://maps/hewan")
	check_eq(a.works, b.works, "same trenches and wire")
	var before: PackedByteArray = a.works.duplicate()
	check_eq(Simulation.new(a, 3).state_hash(), Simulation.new(b, 3).state_hash(), "same start")
	check_eq(a.works, before, "a match lays none")


## With nobody there to help, a tank section and two squads do not get
## through to the HQ, and what they shoot to pieces does not come back.
func test_a_small_raid_is_beaten_off() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hegu"), 1)
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	sim.setup_army(P, Army.default_lineup(catalog), catalog)
	var at: Vector2 = Vector2(sim.hq[E].pos) / Simulation.SUBCELL
	var from: Vector2i = Vector2i(at.move_toward(sim.home_centre(P), 26.0))
	var raid: Array[StringName] = [&"tank", &"infantry", &"infantry"]
	for i: int in raid.size():
		sim.field_card(raid[i], P, from + Vector2i(0, 3 * i - 3), 0)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(at)))
	for i: int in 150 * Simulation.TICK_RATE:
		sim.step()
	var left: int = sim.squads_of(P).filter(func(q: Squad) -> bool: return q.is_alive()).size() + sim.vehicles_of(P).size()
	check_eq(left, 0, "the raid is gone")
	check(sim.hq_hp(E) > UnitType.HQ_HP * 0.8, "the HQ is hardly hurt: %.0f" % sim.hq_hp(E))
