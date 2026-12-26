extends TestCase
## Roads as smooth lines for the 3D view.


func _lines(rows: Array[String], places: Array[CellGroup] = []) -> RoadLines:
	var road: PackedByteArray = PackedByteArray()
	var house: PackedByteArray = PackedByteArray()
	for row: String in rows:
		for ch: String in row:
			road.append(1 if ch == "#" else 0)
			house.append(1 if ch == "H" else 0)
	return RoadLines.new(road, house, places, rows[0].length(), rows.size())


## Groups of joined points.
func _parts(l: RoadLines) -> int:
	var part: PackedInt32Array = PackedInt32Array(range(l.points.size()))
	for r: int in l.points.size():
		for k: int in range(0, l.links.size(), 2):
			var low: int = mini(part[l.links[k]], part[l.links[k + 1]])
			part[l.links[k]] = low
			part[l.links[k + 1]] = low
	var seen: Dictionary[int, bool] = {}
	for p: int in part:
		seen[p] = true
	return seen.size()


func test_stepped_main_road_is_one_line() -> void:
	var l: RoadLines = _lines([
		"######..............",
		"#############.......",
		"......##############",
		".............#######"])
	check(_parts(l) == 1, "the steps are joined")
	check(l.main.count(1) == l.points.size(), "all of it is main road")


func test_lane_stays_a_lane_and_meets_the_main_road() -> void:
	var l: RoadLines = _lines([
		"################",
		"################",
		"......#.........",
		"......#.........",
		"......##........",
		".......#........"])
	check(_parts(l) == 1, "the lane joins the main road")
	check(l.main.count(0) == 6, "its cells are lane, and a point past the border (%d)" % l.main.count(0))


func test_street_only_between_houses() -> void:
	var open: RoadLines = _lines(["............", "############", "............"])
	var town: RoadLines = _lines(["HHHHHHHHHHHH", "############", "HHHHHHHHHHHH"])
	check(open.street[6] < 0.01, "a track in the open")
	check(town.street[6] > 0.99, "a street in town")


func test_image_holds_the_distance_to_the_road() -> void:
	var im: Image = _lines(["............", "............", "############", "............", "............", "............"]).image()
	check(im.get_pixel(6 * RoadLines.FINE, 10).g < 0.15, "the lane runs along its cells (%.2f)" % im.get_pixel(6 * RoadLines.FINE, 10).g)
	check(im.get_pixel(6 * RoadLines.FINE, 22).g > 0.99, "and ends beyond its reach")


func _ends(l: RoadLines) -> int:
	var n: int = 0
	for i: int in l.points.size():
		n += 1 if l.links.count(i) == 1 else 0
	return n


func test_thick_junction_has_no_loop_or_stub() -> void:
	var l: RoadLines = _lines([
		"........##..........",
		"........##..........",
		"........##..........",
		"........##..........",
		"......######........",
		"####################",
		"####################",
		"......######........",
		"....................",
		"...................."])
	var used: Dictionary[int, bool] = {}
	for i: int in l.links:
		used[i] = true
	check_eq(l.links.size() / 2, used.size() - 1, "no way round")
	check_eq(_ends(l), 3, "three roads meet")


func test_roads_run_through_a_place() -> void:
	var g: CellGroup = CellGroup.new()
	for y: int in range(1, 4):
		for x: int in range(9, 12):
			g.cells.append(Vector2i(x, y))
	g.center = Vector2(10.5, 2.5)
	var l: RoadLines = _lines([
		"....................",
		"....................",
		"#########...########",
		"....................",
		"...................."], [g])
	check_eq(_ends(l), 2, "only the ends at the borders are left")


func test_listed_roads_are_drawn_as_they_say() -> void:
	var c: MapConfig = MapConfig.from_dict({"roads": [{"kind": "main", "line": [[0, 3], [12, 3]]},
		{"kind": "street", "line": [[0, 8], [12, 8]]}, {"kind": "track", "line": [[0, 13], [12, 13]]},
		{"kind": "canal", "line": [[0, 1], [2, 1]]}, {"kind": "main", "line": [[0, 1]]}]})
	check_eq(c.ways.size(), 3, "good roads")
	check_eq(c.errors().size(), 2, "the bad ones are named")
	var im: Image = RoadLines.from_ways(c.ways, 12, 16).image()
	var at: Callable = func(y: int) -> Color: return im.get_pixel(6 * RoadLines.FINE, y * RoadLines.FINE)
	check(at.call(3).r < 0.15 and at.call(3).g > 0.99, "a main road")
	check(at.call(8).g < 0.15 and at.call(8).b > 0.99, "a street")
	check(at.call(13).g < 0.15 and at.call(13).b < 0.01, "a track")
