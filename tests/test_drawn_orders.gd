extends TestCase
## Generals' orders drawn on the map: arrows followed point by point, lines
## held from end to end, and what the map shows of them.

const P: int = GameMap.Side.PLAYER
const SEC: int = SoldierRules.TICK_RATE
const W: int = 80
const H: int = 50
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin"]

var world: SoldierWorld


func _setup(count: int) -> Array[Squad]:
	var rows: Array[String] = []
	for y: int in H:
		rows.append(".".repeat(W))
	var map: GameMap = map_from_rows(rows, [], 20.0)
	map.config.weight_cap = 40
	world = SoldierWorld.new(map, 5)
	check_eq(world.setup_army(P, LINEUP), Army.Setup.OK, "line-up accepted")
	var out: Array[Squad] = []
	for i: int in count:
		var sq: Squad = world.add_squad(P, Vector2(200, 460 + 40 * i))
		world.assign(P, sq.id, 0)
		out.append(sq)
	return out


func _cells(a: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(a)
	return out


func test_a_stroke_keeps_only_its_corners() -> void:
	var s: PackedVector2Array = PackedVector2Array()
	for i: int in 20:
		s.append(Vector2(i, 0.3 * (i % 2)))
	for i: int in 20:
		s.append(Vector2(19, i))
	check_eq(GroupOrder.simplify(s, 1.0), _cells([Vector2i(0, 0), Vector2i(19, 0), Vector2i(19, 19)]), "an L has three points")
	var wild: PackedVector2Array = PackedVector2Array()
	for i: int in 60:
		wild.append(Vector2(i, 12.0 * (i % 2)))
	check(GroupOrder.simplify(wild, 1.0).size() <= GroupOrder.MAX_POINTS, "a scribble is cut down")


func test_an_attack_follows_the_arrow_drawn() -> void:
	var squads: Array[Squad] = _setup(2)
	var arrow: Array[Vector2i] = _cells([Vector2i(20, 8), Vector2i(40, 8), Vector2i(40, 30)])
	check(world.group_order(P, 0, GroupOrder.Kind.ATTACK, arrow.back(), arrow), "order taken")
	var o: GroupOrder = world.armies[P].orders[0]
	check_eq(o.target, Vector2i(40, 30), "its end is the target")
	var top: float = INF
	var legs: Array[int] = []
	for i: int in 700 * SEC:
		world.step()
		top = minf(top, squads[0].anchor.y)
		if legs.is_empty() or legs.back() != o.leg:
			legs.append(o.leg)
	check_eq(legs, [0, 1, 2] as Array[int], "one point after the other")
	check(top < 260.0, "it went round by the top: %s" % top)
	for sq: Squad in squads:
		check(sq.anchor.distance_to(Vector2(810, 610)) < 120.0, "and ended at the tip: %s" % sq.anchor)
		check(sq.facing.dot(Vector2.DOWN) > 0.9, "facing along the last leg: %s" % sq.facing)


func test_a_drawn_flank_marches_in_column_and_attacks_in_wedge() -> void:
	var squads: Array[Squad] = _setup(2)
	var arrow: Array[Vector2i] = _cells([Vector2i(20, 12), Vector2i(30, 25)])
	world.group_order(P, 0, GroupOrder.Kind.FLANK, arrow.back(), arrow)
	for i: int in 2 * SEC:
		world.step()
	check_eq(squads[0].formation, Squad.Shape.COLUMN, "marches in column")
	check(not world.armies[P].orders[0].turned, "not turned yet")
	for i: int in 400 * SEC:
		world.step()
	check(world.armies[P].orders[0].turned, "turned at the corner")
	check_eq(squads[0].formation, Squad.Shape.WEDGE, "attacks in wedge")


func test_a_defence_spreads_along_the_line_drawn_and_faces_the_enemy() -> void:
	var squads: Array[Squad] = _setup(3)
	# Drawn upwards and downwards: the same side is the enemy's.
	for line: Array in [[Vector2i(25, 35), Vector2i(25, 10)], [Vector2i(25, 10), Vector2i(25, 35)]]:
		world.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(25, 22), _cells(line))
		for i: int in 400 * SEC:
			world.step()
		var ys: Array[float] = []
		for sq: Squad in squads:
			ys.append(sq.anchor.y)
			check(absf(sq.anchor.x - 510.0) < 30.0, "on the line: %s" % sq.anchor)
			var enemy: Vector2 = (world.home_m(1 - P) - world.home_m(P)).normalized()
			check(sq.facing.dot(enemy) > 0.9, "faces the enemy: %s" % sq.facing)
		ys.sort()
		check(ys[0] < 250.0 and ys[2] > 660.0, "from end to end: %s" % [ys])


func test_a_line_drawn_towards_the_enemy_faces_left_of_the_stroke() -> void:
	var o: GroupOrder = GroupOrder.make(GroupOrder.Kind.DEFEND, Vector2i.ZERO, 0, _cells([Vector2i(5, 9), Vector2i(20, 9)]))
	check_eq(o.line_forward(Vector2.RIGHT), Vector2.UP, "left to right looks up")
	o = GroupOrder.make(GroupOrder.Kind.DEFEND, Vector2i.ZERO, 0, _cells([Vector2i(20, 9), Vector2i(5, 9)]))
	check_eq(o.line_forward(Vector2.RIGHT), Vector2.DOWN, "right to left looks down")


func test_bad_strokes_fall_back_to_the_target() -> void:
	_setup(1)
	var o: GroupOrder = GroupOrder.make(GroupOrder.Kind.ATTACK, Vector2i(9, 9), 0, _cells([Vector2i(9, 9)]))
	check(o.path.is_empty() and o.goal() == Vector2i(9, 9) and o.on_last_leg(), "one point is a click")
	o = GroupOrder.make(GroupOrder.Kind.STANDBY, Vector2i(9, 9), 0, _cells([Vector2i(1, 1), Vector2i(9, 9)]))
	check(o.path.is_empty(), "standby has nowhere to go")


# --- Drawing them with the mouse ----------------------------------------------

const Match: GDScript = preload("res://tests/test_squads_in_match.gd")
const Orders: GDScript = preload("res://tests/test_group_orders.gd")


func _ctl(sim: Simulation) -> SelectionController:
	var ctl: SelectionController = Match.new()._ctl(sim)
	ctl.view = preload("res://tests/test_control_feedback.gd").PlainView.new()
	return ctl


## Draws the armed order through `cells` with the left button.
func _drag(ctl: SelectionController, cells: Array[Vector2]) -> void:
	var px: float = float(ctl._style.cell_px)
	ctl._start_stroke(cells[0] * px)
	for i: int in range(1, cells.size()):
		for k: int in range(1, 11):
			ctl._extend_stroke(cells[i - 1].lerp(cells[i], k / 10.0) * px)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = cells.back() * px
	ctl._group_target_click(up)


func test_a_stroke_becomes_the_order_and_a_click_still_works() -> void:
	var sim: Simulation = Orders.make_sim()
	var ctl: SelectionController = _ctl(sim)
	ctl.arm_group_order(0, GroupOrder.Kind.DEFEND)
	check(not ctl.busy(), "nobody in that group yet")
	for g: int in 3:
		sim.armies[P].assign(sim.spawn(UnitType.infantry(), P, Vector2i(5 + g * 3, 45)), g, 0)
	ctl.arm_group_order(0, GroupOrder.Kind.DEFEND)
	check(ctl.busy(), "waits for the map")
	check_eq(ctl._taken_over_note(0), "", "nobody taken over")
	_drag(ctl, [Vector2(20.5, 10.5), Vector2(20.5, 30.5)] as Array[Vector2])
	check(not ctl.busy(), "given")
	ctl.arm_group_order(1, GroupOrder.Kind.ATTACK)
	_drag(ctl, [Vector2(20.5, 10.5), Vector2(30.5, 10.5), Vector2(30.5, 30.5)] as Array[Vector2])
	ctl.arm_group_order(2, GroupOrder.Kind.ATTACK)
	_drag(ctl, [Vector2(25.5, 25.5)] as Array[Vector2])
	var waiting: Array[SimCommand] = []
	waiting.assign(sim.pending(P))
	check_eq(waiting[0].path, _cells([Vector2i(20, 10), Vector2i(20, 30)]), "a line has two ends")
	check_eq(waiting[1].path, _cells([Vector2i(20, 10), Vector2i(30, 10), Vector2i(30, 30)]), "an arrow keeps its corner")
	check(waiting[2].path.is_empty() and waiting[2].target == Vector2i(25, 25), "a click names the target")
	check_eq(OrderMarks.order_of(sim, P, 1).path.size(), 3, "shown before the clock runs")
	check_eq(sim.armies[P].orders[1].kind, GroupOrder.Kind.STANDBY, "though not carried out yet")
	sim.step()
	check_eq(sim.armies[P].orders[1].target, Vector2i(30, 30), "carried out")
	ctl._layer.free()
	ctl.free()


func test_an_arrow_drawn_from_the_troops_does_not_send_them_back() -> void:
	var sim: Simulation = Match.new()._sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), 0) as Squad
	var ctl: SelectionController = _ctl(sim)
	ctl.arm_group_order(0, GroupOrder.Kind.ATTACK)
	_drag(ctl, [sim.world_cells(sq), Vector2(9.5, 6.5)] as Array[Vector2])
	check(sim.pending(P)[0].path.is_empty() and sim.pending(P)[0].target == Vector2i(9, 6), "straight there: %s" % [sim.pending(P)[0].path])
	ctl._layer.free()
	ctl.free()


func test_a_stroke_off_the_map_is_not_followed() -> void:
	var sim: Simulation = Orders.make_sim()
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(20, 20), _cells([Vector2i(-4, 2), Vector2i(20, 20)])))
	sim.step()
	check(sim.armies[P].orders[0].path.is_empty() and sim.armies[P].orders[0].target == Vector2i(20, 20), "only the target is used")
	var long: Array[Vector2i] = []
	for i: int in GroupOrder.MAX_POINTS + 1:
		long.append(Vector2i(i, i))
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(20, 20), long))
	sim.step()
	check(sim.armies[P].orders[0].path.is_empty(), "nor one with too many points")


func test_marks_show_the_way_left_and_the_line_held() -> void:
	var sim: Simulation = Orders.make_sim()
	var o: GroupOrder = GroupOrder.make(GroupOrder.Kind.ATTACK, Vector2i(9, 9), 0, _cells([Vector2i(4, 4), Vector2i(9, 4), Vector2i(9, 9)]))
	check_eq(OrderMarks.way(o, Vector2(1, 1)).size(), 4, "the whole arrow")
	o.leg = 2
	check_eq(OrderMarks.way(o, Vector2(8, 4)), PackedVector2Array([Vector2(8, 4), Vector2(9.5, 9.5)]), "only what is left")
	var d: GroupOrder = GroupOrder.make(GroupOrder.Kind.DEFEND, Vector2i(20, 20), 0)
	var line: PackedVector2Array = OrderMarks.held_line(sim, P, d, 3)
	check(absf((line[1] - line[0]).dot(OrderMarks.ahead(sim, P, d))) < 0.01, "square to the enemy")
	var a: Army = sim.armies[P]
	var seen: Dictionary[Color, bool] = {}
	for g: int in a.group_count():
		seen[GroupCard.colour_of(g)] = true
	check_eq(seen.size(), a.group_count(), "every group has its own colour")
