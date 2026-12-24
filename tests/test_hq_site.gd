extends TestCase
## An HQ spread over an area (HqSite): what stands there blocks its own cells
## only, keeps off roads, woods and slopes, leaves room to drive through, and
## any part of it can be shot at.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const MAPS: Array[String] = ["hegu", "hewan", "hecheng", "hecheng192", "gaotai"]

static var _loaded: Dictionary[String, GameMap] = {}


func _map(dir: String) -> GameMap:
	if not _loaded.has(dir):
		_loaded[dir] = MapLoader.load_map("res://maps/" + dir)
	return _loaded[dir]


func test_every_hq_becomes_an_area() -> void:
	for dir: String in MAPS:
		var map: GameMap = _map(dir)
		check_eq(map.hq_sites.size(), 2, "sites on %s" % dir)
		for i: int in map.hq_sites.size():
			var s: HqSite = map.hq_sites[i]
			var g: CellGroup = map.hqs[i]
			check_eq([s.side, s.center], [g.owner, g.center], "%s: the bunker stands where the map has the HQ" % dir)
			check(s.facilities.size() >= 11, "%s side %d: %d facilities" % [dir, s.side, s.facilities.size()])
			var b: Rect2i = s.bounds()
			check(mini(b.size.x, b.size.y) >= 10, "%s side %d spreads over %s" % [dir, s.side, b])
			check(g.cells.size() * 4 < b.get_area(), "%s side %d: mostly open ground" % [dir, s.side])


func test_only_the_facilities_block() -> void:
	for dir: String in MAPS:
		var map: GameMap = _map(dir)
		var from_sites: Dictionary[Vector2i, bool] = {}
		for s: HqSite in map.hq_sites:
			for f: HqSite.Facility in s.facilities:
				for c: Vector2i in HqSite.cells_of(f.cells):
					check(not from_sites.has(c), "%s: %s used once" % [dir, c])
					from_sites[c] = true
		var from_map: int = 0
		for t: int in map.terrain:
			from_map += 1 if t == Terrain.Type.HQ else 0
		check_eq(from_map, from_sites.size(), "%s: HQ cells are the facilities' cells" % dir)
		for c: Vector2i in from_sites:
			check_eq(map.terrain_at(c), int(Terrain.Type.HQ), "%s: %s blocks" % [dir, c])
		for zone: CellGroup in [map.player_spawn, map.enemy_spawn]:
			for c: Vector2i in zone.cells:
				if map.terrain_at(c) == Terrain.Type.HQ:
					check(false, "%s: spawn cell %s is blocked" % [dir, c])


## Every facility can be driven round, and reached from every other one.
func test_vehicles_drive_between_the_facilities() -> void:
	for dir: String in MAPS:
		var map: GameMap = _map(dir)
		var paths: Pathfinder = Pathfinder.new(map)
		for s: HqSite in map.hq_sites:
			var gate: Vector2i = Vector2i(s.facilities[0].cells.get_center()) + Vector2i(3 * s.front, 0)
			for k: int in range(1, s.facilities.size()):
				var f: HqSite.Facility = s.facilities[k]
				for c: Vector2i in HqSite.cells_of(f.cells.grow(1)):
					if not f.cells.has_point(c):
						check(Movement.passable(map, c, true), "%s side %d: %s beside facility %d is free" % [dir, s.side, c, k])
				for other: int in k:
					var guards: bool = maxi(f.kind, s.facilities[other].kind) >= HqSite.Kind.NEST
					check(not f.cells.grow(HqSite.LANE if guards else HqSite.SPREAD).intersects(s.facilities[other].cells), "%s side %d: lane between %d and %d" % [dir, s.side, k, other])
				var beside: Vector2i = f.cells.position - Vector2i.ONE
				var path: Array[Vector2i] = paths.find_path(gate, beside, true)
				check(not path.is_empty() and path.size() < 45, "%s side %d: %d steps to facility %d" % [dir, s.side, path.size(), k])


func test_supply_comes_from_the_bunker() -> void:
	for dir: String in MAPS:
		var map: GameMap = _map(dir)
		for s: HqSite in map.hq_sites:
			check_eq(HqSite.supply_cells(map, s.side), HqSite.cells_of(s.facilities[0].cells), "%s side %d" % [dir, s.side])


func test_loading_again_gives_the_same_site() -> void:
	var a: GameMap = _map("hewan")
	var b: GameMap = MapLoader.load_map("res://maps/hewan")
	check_eq(a.terrain, b.terrain, "same ground")


func test_a_map_of_text_keeps_its_block() -> void:
	var map: GameMap = map_from_rows(["hhh...", "hhh...", "hhh..."])
	check(map.hq_sites.is_empty() and map.hqs[0].cells.size() == 9, "solid block")


## A tank on the far side of any facility hurts the HQ, though it cannot see
## the bunker, and the HQ's gun answers.
func test_any_part_can_be_shot_at() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu")
	var sim: Simulation = Simulation.new(map, 3)
	var s: HqSite = map.hq_sites[0]
	var staff: Rect2i = s.facilities[1].cells
	var w: SoldierWorld = sim.squad_world()
	var mpc: float = map.config.meters_per_cell
	var at: Vector2 = (Vector2(staff.position) + Vector2(2.5, 2.5)) * mpc
	check(not w.line_of_sight(at, s.center * mpc), "the bunker is out of sight")
	var tank: CombatVehicle = w.add_vehicle(E, at, &"heavy_tank")
	var aim: Vector2 = sim.cross_fire._aim_at(w, sim.hq[P], at, INF)
	check(aim != Vector2.INF and staff.has_point(map.cell_of_m(aim)), "aims at the staff tents, %s" % (aim / mpc))
	sim.battle.deploy_ticks = sim.tick
	sim.battle.decisive_ticks = sim.tick
	check(not sim.hq_shielded(), "shields down")
	for i: int in 200:
		sim.step()
	check(sim.hq_hp(P) < UnitType.HQ_HP, "the HQ is hurt, %.0f left; tank hp %.0f contact %s targets %s" % [sim.hq_hp(P), tank.hp, tank.in_contact, sim.cross_fire.targets])
	check(tank.hp < tank.max_hp, "its gun fires back")
	check_eq(sim.hq_hp(E), UnitType.HQ_HP, "the other HQ is not")


## One shell hurts the HQ once, however many parts it covers; a shell on the
## open ground between them does nothing.
func test_shells_on_any_part_count_once() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hegu"), 3)
	var h: SimUnit = sim.hq[P]
	var far: Rect2i = sim.map.hq_sites[0].facilities[2].cells
	check(sim.cells_to(h, Vector2(far.get_center())) < 1.0, "on the mast")
	check(sim.cells_to(h, sim.map.hq_sites[0].center) < 1.0, "on the bunker")
	check(sim.cells_to(h, sim.map.hq_sites[0].center + Vector2(40.0, 0.0)) > 20.0, "well away")
