extends TestCase
## Map symbols and the unit status shown in the UI.

const Squads := preload("res://tests/test_squads.gd")


func test_every_unit_type_has_a_symbol() -> void:
	for id: StringName in UnitType.ids():
		check(UnitSymbol.SIGNS.has(id), "%s has a symbol" % id)
		check(not UnitSymbol.SIGNS.get(id, []).is_empty(), "%s has a sign inside" % id)


func test_a_squad_reports_men_left_and_what_it_does() -> void:
	var w: SoldierWorld = SoldierWorld.new(Squads.open_map(), 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(200.0, 200.0))
	var m: MemberStatus = MemberStatus.of_squad(sq, 10.0)
	check_eq(m.count, m.full, "all there")
	check_eq(m.doing, MemberStatus.Doing.IDLE, "waiting")
	sq.soldiers[2].state = Soldier.State.DEAD
	sq.in_contact = true
	m = MemberStatus.of_squad(sq, 10.0)
	check_eq(m.count, m.full - 1, "one man lost")
	check_eq(m.doing, MemberStatus.Doing.FIGHTING, "in contact")
	w.dispose()


func test_one_mark_per_section_and_wrecks_still_count_as_full() -> void:
	var w: SoldierWorld = SoldierWorld.new(Squads.open_map(), 1)
	var cars: Array[CombatVehicle] = []
	for i: int in 3:
		cars.append(w.add_vehicle(GameMap.Side.ENEMY, Vector2(200.0 + 20.0 * i, 200.0), &"tank"))
	for v: CombatVehicle in cars:
		v.section = cars[0].id
	cars[2].dead = true
	var units: Array[GroupUnit] = [cars[0], cars[1]]
	var list: Array[MemberStatus] = MemberStatus.list(units, w, 10.0)
	check_eq(list.size(), 1, "one entry for the section")
	check_eq(list[0].count, 2, "two still run")
	check_eq(list[0].full, 3, "out of three")
	check_eq(list[0].ids.size(), 2, "only the running ones can be picked")
	w.dispose()


func test_a_click_on_a_mark_finds_its_unit() -> void:
	var marks: WorldMarks = WorldMarks.new()
	marks._rects[7] = Rect2(100.0, 100.0, 24.0, 20.0)
	check_eq(marks.id_at(Vector2(110.0, 110.0)), 7, "on the mark")
	check_eq(marks.id_at(Vector2(90.0, 110.0)), 0, "beside it")


func test_marks_show_only_when_zoomed_out() -> void:
	check_eq(WorldMarks.opacity(14.0), 1.0, "far away")
	check_eq(WorldMarks.opacity(30.0), 0.0, "close up")
