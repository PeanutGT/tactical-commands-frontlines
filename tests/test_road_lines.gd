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
	check(l.main.count(0) == 5, "its cells are lane")


func test_street_only_between_houses() -> void:
	var open: RoadLines = _lines(["............", "############", "............"])
	var town: RoadLines = _lines(["HHHHHHHHHHHH", "############", "HHHHHHHHHHHH"])
	check(open.street[6] < 0.01, "a track in the open")
	check(town.street[6] > 0.99, "a street in town")


func test_image_holds_the_distance_to_the_road() -> void:
	var im: Image = _lines(["............", "############", "............", "............", "............"]).image()
	check(im.get_pixel(6 * RoadLines.FINE, 6).g < 0.15, "the lane runs along its cells")
	check(im.get_pixel(6 * RoadLines.FINE, 18).g > 0.99, "and ends beyond its reach")
