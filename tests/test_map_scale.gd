extends TestCase
## Maps drawn larger (map.json sizeScale): the ground, houses, trees, hedges
## and walls grow; units and loose things keep their size.


func _object(kind: int) -> CoverObject:
	var o: CoverObject = CoverObject.new()
	o.kind = kind
	o.pos = Vector2(100.0, 40.0)
	o.length_m = 10.0
	o.depth_m = 2.0
	return o


func test_the_map_grows_with_its_cells() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu")
	check_eq(map.config.size_scale, 1.5, "size scale")
	check_eq(Vector2i(map.width, map.height), Vector2i(384, 128), "same cells")
	check_eq(map.config.meters_per_cell, 30.0, "metres per cell")
	check_eq(map.level_height_m(), 30.0, "height of a level")
	check(absf(map.std_cells(3.0) - 2.0) < 0.001, "three 20 m cells are two of these")


func test_growth_and_walls_and_loose_things() -> void:
	var hedge: CoverObject = _object(CoverObject.Kind.HEDGE)
	hedge.grow(1.5)
	check_eq([hedge.pos, hedge.length_m, hedge.depth_m, hedge.tall], [Vector2(150.0, 60.0), 15.0, 3.0, 1.5], "hedge")
	var wall: CoverObject = _object(CoverObject.Kind.LOW_WALL)
	wall.grow(1.5)
	check_eq([wall.pos, wall.length_m, wall.depth_m, wall.tall], [Vector2(150.0, 60.0), 15.0, 2.0, 1.0], "wall: longer, still low enough to shoot over")
	var bags: CoverObject = _object(CoverObject.Kind.SANDBAG)
	bags.grow(1.5)
	check_eq([bags.pos, bags.length_m, bags.depth_m, bags.tall], [Vector2(150.0, 60.0), 10.0, 2.0, 1.0], "sandbags")


## Distances of the rules stay in metres: a point is held from within 60 m of
## its middle and an HQ approached within 150 m, on a grown map too.
func test_capture_and_approach_keep_their_metres() -> void:
	for m: float in [50.0, 75.0]:
		var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hegu"), 3)
		var point: int = sim.points.owner.find(CellGroup.NO_OWNER)
		_squad_at(sim, sim.map.pois[point].center, m)
		for i: int in CapturePoints.CAPTURE_TICKS + 5:
			sim.step()
		check_eq(sim.points.owner[point] == GameMap.Side.PLAYER, m < CapturePoints.RADIUS_M, "%d m from the point" % int(m))
	for m: float in [135.0, 170.0]:
		var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hegu"), 3)
		_squad_at(sim, Vector2(sim.hq[GameMap.Side.ENEMY].pos) / Simulation.SUBCELL, m)
		check_eq(Battle._enemy_near_hq(sim), m < BattleRules.HQ_APPROACH_M, "%d m from the HQ" % int(m))


## A player squad standing `m` metres to the side of `at` (cells).
func _squad_at(sim: Simulation, at: Vector2, m: float) -> void:
	var sq: Squad = sim.spawn_squad(UnitType.of(&"infantry"), GameMap.Side.PLAYER, Vector2i(at))
	var by: Vector2 = at * sim.map.config.meters_per_cell + Vector2(m, 0.0) - sq.center
	sq.anchor += by
	sq.center += by
	for s: Soldier in sq.soldiers:
		s.pos.x += by.x
		s.pos.y += by.y
