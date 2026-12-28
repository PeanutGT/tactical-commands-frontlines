extends TestCase
## What the view shows about points of interest (PointState), and the
## districts they stand for on the map (PointRegions).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"p..................",
	"p......yyy.........",
	"p......yyy........e",
	"p......yyy........e",
	"p.................e",
]
const CENTRE: Vector2i = Vector2i(8, 2)


func _dummy() -> UnitType:
	var t: UnitType = UnitType.new(&"dummy", "dummy", UnitType.Kind.INFANTRY, 0.0)
	t.max_hp = 10000.0
	return t


func test_state_follows_a_capture() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(ROWS), 9)
	var s: PointState = PointState.of(sim, 0)
	check_eq(s.owner, PointState.NOBODY, "nobody holds it at first")
	check_eq(s.taker, PointState.NOBODY, "nobody takes it at first")
	sim.spawn(_dummy(), P, CENTRE)
	for i: int in Simulation.TICK_RATE * 3:
		sim.step()
	s = PointState.of(sim, 0)
	check_eq(s.taker, P, "being taken")
	check(absf(s.share - 0.2) < 0.001, "3 of 15 s done: %f" % s.share)
	check_eq(s.seconds_left(), 12, "12 s left")
	check(not s.contested, "alone on it")
	sim.spawn(_dummy(), E, CENTRE + Vector2i(1, 1))
	sim.step()
	s = PointState.of(sim, 0)
	check(s.contested, "both sides on it")
	check(absf(s.share - 0.2) < 0.001, "the count shown is paused")


func test_whole_map_is_shared_out_and_holds_every_capture_area() -> void:
	var map: GameMap = MapLoader.load_map("res://maps/hegu")
	var radius: float = CapturePoints.new(map).radius_cells
	var whole: PointRegions = PointRegions.new(map, radius)
	var left: int = 0
	for i: int in whole.ids.size():
		if (whole.ids[i] == PointRegions.NONE) == (map.playable[i] == 1):
			left += 1
	check_eq(left, 0, "every playable cell has a district, no other cell does")
	var outside: int = 0
	for p: int in map.pois.size():
		var c: Vector2 = map.pois[p].center
		for k: int in 16:
			var cell: Vector2i = Vector2i(c + Vector2.from_angle(TAU * k / 16.0) * radius)
			if map.is_playable(cell) and whole.at(cell) != p:
				outside += 1
	check_eq(outside, 0, "capture areas lie in their own district")


## Each HQ has a district of its own that its whole site and its guns lie in,
## however near a point is; the points keep theirs.
func test_every_hq_has_its_own_district() -> void:
	for dir: String in ["gaotai", "hecheng", "hegu", "hegu288", "hewan", "heyi"]:
		var map: GameMap = MapLoader.load_map("res://maps/" + dir)
		var radius: float = CapturePoints.new(map).radius_cells
		var r: PointRegions = PointRegions.new(map, radius)
		check_eq(r.shapes.size(), map.pois.size() + map.hqs.size(), "%s: a shape each" % dir)
		var astray: int = 0
		for k: int in map.hqs.size():
			var cells: Array[Vector2i] = map.hqs[k].cells.duplicate()
			for g: HqDefence.Gun in map.hq_sites[k].guns:
				cells.append(g.cell)
			for c: Vector2i in cells:
				if map.pois.any(func(p: CellGroup) -> bool: return p.center.distance_to(Vector2(c) + Vector2(0.5, 0.5)) < radius + 1.0):
					continue
				if r.at(c) != map.pois.size() + k:
					astray += 1
		check_eq(astray, 0, "%s: the site lies in the HQ's district" % dir)
		for p: int in map.pois.size():
			check_eq(r.at(Vector2i(map.pois[p].center)), p, "%s: point %d keeps its own" % [dir, p])


## Nobody stands on two points at once, nor takes one from inside an HQ.
func test_capture_areas_keep_clear_of_each_other_and_the_hqs() -> void:
	for dir: String in ["gaotai", "hecheng", "hecheng192", "hegu", "hegu288", "hewan", "heyi"]:
		var map: GameMap = MapLoader.load_map("res://maps/" + dir)
		var radius: float = CapturePoints.new(map).radius_cells
		var close: int = 0
		for i: int in map.pois.size():
			for j: int in i:
				close += 1 if map.pois[i].center.distance_to(map.pois[j].center) <= radius * 2.0 else 0
			for hq: CellGroup in map.hqs:
				for c: Vector2i in hq.cells:
					close += 1 if map.pois[i].center.distance_to(Vector2(c) + Vector2(0.5, 0.5)) <= radius else 0
		check_eq(close, 0, "%s: no capture area touches another or an HQ" % dir)


func test_river_parts_districts() -> void:
	var rows: Array[String] = []
	for y: int in 9:
		rows.append("....~~..........")
	rows[4] = ".y..~~.......y.."
	var map: GameMap = map_from_rows(rows)
	var r: PointRegions = PointRegions.new(map, 1.0)
	check_eq(r.at(Vector2i(3, 4)), 0, "near bank")
	check_eq(r.at(Vector2i(6, 4)), 1, "far bank, though the other point is nearer")
