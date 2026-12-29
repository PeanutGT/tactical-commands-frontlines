extends TestCase
## Relief pictures (map.json "files.relief", tools/shape_relief.py): hills for
## the eye that agree with the levels the rules use.

const NAMES: Array[String] = ["hegu288", "heyi"]


func test_relief_agrees_with_the_levels() -> void:
	for name: String in NAMES:
		var map: GameMap = MapLoader.load_map("res://maps/" + name)
		check_eq(map.relief.size(), map.elevation.size(), "%s has a relief" % name)
		var off: int = 0
		var uneven: int = 0
		for i: int in map.relief.size():
			if absf(map.relief[i] - map.elevation[i]) > 0.6 and not _road_near(map, i % map.width, i / map.width):
				off += 1
			# Fails when the houses or heights changed and the tool was not run again.
			# Tents at the edge of an HQ may stand on the very foot of a slope.
			var most: float = 0.1 if map.terrain[i] == Terrain.Type.HQ else 0.001
			if map.terrain[i] in [Terrain.Type.HQ, Terrain.Type.WATER] and absf(map.relief[i] - map.elevation[i]) > most:
				uneven += 1
		check_eq(off, 0, "%s: cells nearer another level" % name)
		check_eq(uneven, 0, "%s: water or HQ off its level" % name)
		for g: CellGroup in map.pois:
			for c: Vector2i in g.cells:
				check(absf(map.relief[map.index_of(c)] - map.relief[map.index_of(g.cells[0])]) < 0.001, "%s: point %s lies level" % [name, c])
		for r: Rect2i in map.config.lots:
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					check(absf(map.relief[y * map.width + x] - map.relief[map.index_of(r.position)]) < 0.001, "%s: house %s stands level" % [name, r])


## Roads are cut into slopes or banked up, so the ground beside them may differ.
static func _road_near(map: GameMap, x: int, y: int) -> bool:
	for cy: int in range(maxi(0, y - 6), mini(map.height, y + 7)):
		for cx: int in range(maxi(0, x - 6), mini(map.width, x + 7)):
			if map.terrain[cy * map.width + cx] in [Terrain.Type.ROAD, Terrain.Type.BRIDGE]:
				return true
	return false


## Left and right edge at one height all along; decks are level by themselves.
func test_roads_do_not_lean_sideways() -> void:
	for name: String in NAMES:
		var map: GameMap = MapLoader.load_map("res://maps/" + name)
		var field: HeightField = HeightField.new(map)
		var worst: float = 0.0
		var where: Vector2 = Vector2.ZERO
		var seen: int = 0
		for way: MapConfig.Way in map.config.ways:
			for k: int in way.line.size() - 1:
				var p: Vector2 = (way.line[k] + way.line[k + 1]) * 0.5
				var side: Vector2 = (way.line[k + 1] - way.line[k]).normalized().orthogonal() * 0.45
				var c: Vector2i = Vector2i(p.floor())
				if not map.is_playable(c) or map.terrain_at(c) != Terrain.Type.ROAD or _water_near(map, c):
					continue
				seen += 1
				var lean: float = absf(field.ground_at(p + side) - field.ground_at(p - side))
				if lean > worst:
					worst = lean
					where = p
		check(seen > 300, "%s: stretches (%d)" % [name, seen])
		check(worst < 0.1, "%s: leans %.2f cells at %s" % [name, worst, where])


static func _water_near(map: GameMap, c: Vector2i) -> bool:
	for y: int in range(c.y - 1, c.y + 2):
		for x: int in range(c.x - 1, c.x + 2):
			var n: Vector2i = Vector2i(x, y)
			if map.in_bounds(n) and map.terrain_at(n) in [Terrain.Type.WATER, Terrain.Type.FORD, Terrain.Type.BRIDGE]:
				return true
	return false


func test_the_view_follows_the_relief() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu288")
	var field: HeightField = HeightField.new(map)
	var c: Vector2i = Vector2i(200, 32)
	check(absf(field.cell_height(c) - map.relief[map.index_of(c)] * ViewMath3D.LEVEL_H) < 0.001, "cell height")
	map.relief = PackedFloat32Array()
	check_eq(field.cell_height(c), map.elevation_at(c) * ViewMath3D.LEVEL_H, "without one, the level")
