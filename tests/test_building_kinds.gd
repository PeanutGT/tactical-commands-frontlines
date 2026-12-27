extends TestCase
## Which model each building is drawn with (BuildingKinds).

const DIRS: Array[String] = ["res://maps/hegu", "res://maps/hewan", "res://maps/hecheng192", "res://maps/heyi", "res://maps/hegu288"]


func _kinds(map: GameMap) -> BuildingKinds:
	return BuildingKinds.new(map, Scenery.new(map).buildings)


func test_there_are_models_for_every_kind_and_plot() -> void:
	check_eq(BuildingKinds.MODELS.size(), BuildingKinds.Kind.size(), "kinds")
	check_eq(MapConfig.DISTRICT_KEYS.size(), BuildingKinds.Kind.size(), "names for map.json")
	for kind: Array in BuildingKinds.MODELS:
		check_eq(kind.size(), BuildingKinds.Plot.size(), "plots")
		for list: Array in kind:
			check(not list.is_empty(), "at least one model")


func test_the_same_every_time_and_the_kind_it_says() -> void:
	for dir: String in DIRS:
		var map: GameMap = MapLoader.load_map(dir)
		var live: Scenery = Scenery.new(map)
		var a: BuildingKinds = _kinds(map)
		check_eq(a.models.size(), live.buildings.size(), "%s: one each" % dir)
		check_eq(a.models, _kinds(map).models, "%s: twice the same" % dir)
		for k: int in a.models.size():
			var list: Array = BuildingKinds.MODELS[a.kinds[k]][BuildingKinds.plot_of(live.buildings[k].rect.size)]
			if not list.has(a.models[k]) and not BuildingKinds.UNIQUE.has(a.models[k]):
				check(false, "%s: %s on plot %s" % [dir, a.models[k], live.buildings[k].rect])


func test_denser_places_get_denser_buildings() -> void:
	var seen: Dictionary[int, bool] = {}
	for dir: String in DIRS:
		for k: int in _kinds(MapLoader.load_map(dir)).kinds:
			seen[k] = true
	check_eq(seen.size(), BuildingKinds.Kind.size(), "every kind stands somewhere")
	var rows: Array[String] = []
	for y: int in 40:
		rows.append("....................." if y < 32 else ".##.##.##.##.##.##...")
	rows[4] = "..........##........."
	rows[5] = "..........##........."
	var map: GameMap = TestCase.map_from_rows(rows)
	var kinds: BuildingKinds = _kinds(map)
	check(kinds.kinds[0] == BuildingKinds.Kind.RURAL or kinds.kinds[0] == BuildingKinds.Kind.CIVIC, "alone in the fields")
	check(kinds.kinds.has(BuildingKinds.Kind.MID) or kinds.kinds.has(BuildingKinds.Kind.HIGH), "close together")


func test_a_district_decides() -> void:
	var map: GameMap = TestCase.map_from_rows(["....##....", "....##....", "..........", ".........."])
	map.config.districts.assign(MapConfig.from_dict({"districts": [{"x": 5, "y": 1, "r": 3, "kind": "industry"}]}).districts)
	check_eq(_kinds(map).kinds[0], BuildingKinds.Kind.INDUSTRY, "a factory")


func test_bad_districts_are_reported() -> void:
	check_eq(MapConfig.from_dict({}).errors().size(), 0, "none is fine")
	check_eq(MapConfig.from_dict({"districts": [{"x": 5, "y": 1, "r": 3, "kind": "castle"}, {"x": 5}]}).errors().size(), 2, "both named")


func test_the_buildings_a_map_names_stand_there() -> void:
	for dir: String in ["res://maps/hegu", "res://maps/hewan"]:
		var map: GameMap = MapLoader.load_map(dir)
		var live: Scenery = Scenery.new(map)
		var kinds: BuildingKinds = _kinds(map)
		check(map.config.building_models.size() >= 6, "%s names some" % dir)
		var found: int = 0
		for k: int in live.buildings.size():
			var want: String = map.config.building_models.get(live.buildings[k].rect.position, "")
			if want != "":
				found += 1
				check_eq(live.buildings[k].rect.size, Vector2i(3, 3), "%s: %s has its plot" % [dir, want])
				check_eq(kinds.models[k], want, "%s: at %s" % [dir, live.buildings[k].rect.position])
		check_eq(found, map.config.building_models.size(), "%s: all of them" % dir)


func test_bad_named_buildings() -> void:
	check_eq(MapConfig.from_dict({"buildings": [{"x": 5}]}).errors().size(), 1, "no model")
	var map: GameMap = TestCase.map_from_rows(["....##....", "....##....", "..........", ".........."])
	map.config.building_models[Vector2i(4, 0)] = "hospital_c"
	check(_kinds(map).models[0] != "hospital_c", "too large for its plot")
