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
			off += 1 if absf(map.relief[i] - map.elevation[i]) > 0.501 else 0
			# Fails when the houses or heights changed and the tool was not run again.
			# Tents at the edge of an HQ may stand on the very foot of a slope.
			var most: float = 0.02 if map.terrain[i] == Terrain.Type.HQ else 0.001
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


func test_the_view_follows_the_relief() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu288")
	var field: HeightField = HeightField.new(map)
	var c: Vector2i = Vector2i(200, 32)
	check(absf(field.cell_height(c) - map.relief[map.index_of(c)] * ViewMath3D.LEVEL_H) < 0.001, "cell height")
	map.relief = PackedFloat32Array()
	check_eq(field.cell_height(c), map.elevation_at(c) * ViewMath3D.LEVEL_H, "without one, the level")
