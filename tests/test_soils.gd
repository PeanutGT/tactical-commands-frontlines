extends TestCase
## Marsh, tall crops, mud and sand: their colours in map pictures and their
## rules (speed, sight, works, supply).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const T: Dictionary[String, int] = {"marsh": Terrain.Type.MARSH, "crops": Terrain.Type.CROPS,
	"mud": Terrain.Type.MUD, "sand": Terrain.Type.SAND}


static func _open(soil: int = -1, at: Vector2i = Vector2i.ZERO) -> GameMap:
	var rows: Array[String] = []
	for y: int in 9:
		rows.append("pp" + ".".repeat(60) + "ee")
	var map: GameMap = map_from_rows(rows)
	if soil >= 0:
		map.terrain[map.index_of(at)] = soil
	return map


func test_every_table_has_an_entry_per_type() -> void:
	for table: Array in [Terrain.RGB, Terrain.INFANTRY_OK, Terrain.VEHICLE_OK, Terrain.SPEED_INFANTRY,
			Terrain.SPEED_VEHICLE, Terrain.BLOCKS_SIGHT, SupplyRules.TERRAIN_COST, Hud.TERRAIN_NAMES,
			StylePack.nato().terrain_colors, StylePack.nato().terrain_layer, StylePack.nato().terrain_tints]:
		check_eq(table.size(), Terrain.COUNT, "one entry per terrain type")
	check_eq(Terrain.Type.size(), Terrain.COUNT, "count")


func test_colours_are_read_and_rubble_has_none() -> void:
	for t: int in Terrain.COUNT:
		var c: Vector3i = Terrain.RGB[t]
		if c != Terrain.NO_RGB:
			check_eq(Terrain.nearest(c.x, c.y, c.z), t, "colour of type %d" % t)
	check_eq(Terrain.RGB[Terrain.Type.RUBBLE], Terrain.NO_RGB, "rubble only comes about in a match")
	check_eq(Terrain.nearest(0, 0, 0), Terrain.Type.BUILDING, "black is still a building")


func test_soft_ground_slows_vehicles_more_than_men() -> void:
	for n: String in ["marsh", "mud", "sand"]:
		var man: float = Terrain.SPEED_INFANTRY[T[n]]
		var tank: float = Terrain.SPEED_VEHICLE[T[n]]
		check(tank < man and man < 1.0 and tank > 0.0, "%s: men %.2f, vehicles %.2f" % [n, man, tank])


func test_tank_goes_round_a_marsh() -> void:
	var map: GameMap = _open()
	for y: int in range(2, 7):
		for x: int in range(20, 30):
			map.terrain[map.index_of(Vector2i(x, y))] = Terrain.Type.MARSH
	var path: Array[Vector2i] = Pathfinder.new(map).find_path(Vector2i(10, 4), Vector2i(40, 4), true)
	check(not path.is_empty(), "a way")
	for c: Vector2i in path:
		check(map.terrain_at(c) != Terrain.Type.MARSH, "dry at %s" % c)


## How far off (cells) a unit of `type` at (30, 4) is spotted on `soil`.
func _spotted_from(type: StringName, soil: int) -> int:
	for d: int in range(28, 0, -1):
		var sim: Simulation = Simulation.new(_open(soil, Vector2i(30, 4)), 5)
		var target: SimUnit = sim.spawn(UnitType.of(type), E, Vector2i(30, 4))
		sim.spawn(UnitType.of(&"infantry"), P, Vector2i(30 - d, 4))
		sim.vision.update(sim.units)
		if sim.vision.seen[P].has(target.id):
			return d
	return 0


func test_crops_hide_infantry_but_not_tanks() -> void:
	var open: int = _spotted_from(&"infantry", Terrain.Type.PLAIN)
	var hidden: int = _spotted_from(&"infantry", Terrain.Type.CROPS)
	check(hidden > 3 and absi(hidden * 2 - open) <= 2, "men: %d cells in the open, %d in crops" % [open, hidden])
	check_eq(_spotted_from(&"tank", Terrain.Type.CROPS), _spotted_from(&"tank", Terrain.Type.PLAIN), "a tank stands out")


func test_no_works_in_marsh() -> void:
	check(not FieldWorks.can_build(_open(Terrain.Type.MARSH, Vector2i(9, 4)), Vector2i(9, 4)), "no trench in marsh")
	check(FieldWorks.can_build(_open(Terrain.Type.CROPS, Vector2i(9, 4)), Vector2i(9, 4)), "trench in crops")


func test_soil_picture_marks_each_kind() -> void:
	for k: int in 4:
		var img: Image = HeightField.new(_open(Terrain.Type.MARSH + k, Vector2i(9, 4))).masks.soil_image()
		for n: int in 4:
			check_eq(img.get_pixel(9, 4)[n], 1.0 if n == k else 0.0, "soil %d channel %d" % [k, n])
		check_eq(img.get_pixel(12, 4), Color(0, 0, 0, 0), "plain")
