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
