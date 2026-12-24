extends TestCase
## Hedges stand in woods or in straight rows round the fields of standing
## crops, never out on the open grass (tools/lay_hedges.py).

## How far a row may lie from the crops it goes round, in cells: the painted
## field is a turned rectangle, its cells are square.
const NEAR_CROPS: int = 2


func test_no_hedge_on_open_grass() -> void:
	for dir: String in ["res://maps/hegu", "res://maps/hewan"]:
		var map: GameMap = MapLoader.load_map(dir)
		var stray: int = 0
		var rows: int = 0
		for o: CoverObject in map.cover_objects:
			if o.kind != CoverObject.Kind.HEDGE:
				continue
			var c: Vector2i = Vector2i((o.pos / map.config.meters_per_cell).floor())
			if map.terrain[map.index_of(c)] == Terrain.Type.FOREST:
				continue
			if _crops_near(map, c):
				rows += 1
			else:
				stray += 1
		check_eq(stray, 0, "%s: hedges away from woods and crops (repaint moved the fields? run tools/lay_hedges.py)" % dir)
		check(rows > 1000, "%s: hedges round the fields (%d)" % [dir, rows])


func _crops_near(map: GameMap, c: Vector2i) -> bool:
	for y: int in range(maxi(0, c.y - NEAR_CROPS), mini(map.height, c.y + NEAR_CROPS + 1)):
		for x: int in range(maxi(0, c.x - NEAR_CROPS), mini(map.width, c.x + NEAR_CROPS + 1)):
			if map.terrain[y * map.width + x] == Terrain.Type.CROPS:
				return true
	return false
