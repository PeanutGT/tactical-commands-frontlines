extends TestCase
## Moves drawn as a line (where to stand, which way to look) and the command
## panel's buttons.

const Match: GDScript = preload("res://tests/test_squads_in_match.gd")
const P: int = GameMap.Side.PLAYER


func _until(sim: Simulation, sec: float, done: Callable) -> bool:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		if done.call():
			return true
		sim.step()
	return done.call()


func test_spots_fill_the_line_then_go_back_in_ranks() -> void:
	var one: Array[Vector2] = WorldOrders.line_spots(Vector2(0, 0), Vector2(100, 0), 1)
	check_eq(one, [Vector2(50, 0)] as Array[Vector2], "one stands in the middle")
	check_eq(WorldOrders.line_facing(Vector2(0, 0), Vector2(100, 0)), Vector2(0, -1), "drawn left to right they look up the map")
	var three: Array[Vector2] = WorldOrders.line_spots(Vector2(0, 0), Vector2(200, 0), 3)
	check_eq(three, [Vector2(0, 0), Vector2(100, 0), Vector2(200, 0)] as Array[Vector2], "spread to both ends")
	var short: Array[Vector2] = WorldOrders.line_spots(Vector2(0, 0), Vector2(60, 0), 5)
	check_eq(short.size(), 5, "everyone gets a spot")
	check(short.has(Vector2(0, 50)) and short.has(Vector2(60, 50)) and short.has(Vector2(0, 100)), "ranks behind the line: %s" % [short])


func test_squads_and_vehicles_line_up_and_face_the_way_drawn() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(3, 1)) as Squad
	var b: Squad = sim.field_card(&"infantry", P, Vector2i(3, 3)) as Squad
	var t: CombatVehicle = sim.field_card(&"tank", P, Vector2i(5, 6)) as CombatVehicle
	# Drawn upwards: they look left.
	sim.issue(SimCommand.line_move(P, PackedInt32Array([a.id, b.id, t.id]), Vector2i(9, 7), Vector2i(9, 2)))
	sim.step()
	check(a.target.y < b.target.y and b.target.y < t.target.y, "they keep their order: %s %s %s" % [a.target, b.target, t.target])
	check(_until(sim, 90.0, func() -> bool: return sim.world_orders.goal(a.id) == Vector2.INF and sim.world_orders.goal(b.id) == Vector2.INF \
		and sim.world_orders.goal(t.id) == Vector2.INF), "all in place")
	check(a.anchor.distance_to(Vector2(190, 50)) < 25.0, "the far end: %s" % a.anchor)
	for face: Vector2 in [a.facing, b.facing, t.facing] as Array[Vector2]:
		check(face.dot(Vector2.LEFT) > 0.99, "looks left: %s" % face)


func test_a_queued_line_is_kept_for_the_last_leg() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2)) as Squad
	var ids: PackedInt32Array = PackedInt32Array([a.id])
	sim.issue(SimCommand.move(P, ids, Vector2i(6, 3)))
	sim.issue(SimCommand.line_move(P, ids, Vector2i(8, 3), Vector2i(6, 3), true, true))
	check_eq(PendingOrders.routes(sim, P)[a.id][1], Vector3(7.5, 3.5, 1.0), "drawn to the middle of the line")
	sim.step()
	check_eq(sim.world_orders.legs(a.id).size(), 1, "waits its turn")
	check(_until(sim, 60.0, func() -> bool: return sim.world_orders.goal(a.id) == Vector2.INF), "done")
	check(a.facing.dot(Vector2.DOWN) > 0.99, "drawn right to left: looks down, %s" % a.facing)


func _button(index: MouseButton, down: bool, at: Vector2) -> InputEventMouseButton:
	var b: InputEventMouseButton = InputEventMouseButton.new()
	b.button_index = index
	b.pressed = down
	b.position = at
	return b


func test_holding_the_button_decides_between_a_move_and_a_line() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2)) as Squad
	var ctl: SelectionController = Match.new()._ctl(sim)
	var view: WorldView = preload("res://tests/test_control_feedback.gd").PlainView.new()
	ctl.view = view
	ctl.select_ids(PackedInt32Array([a.id]))
	var px: float = float(ctl._style.cell_px)
	ctl._hold_order(_button(MOUSE_BUTTON_RIGHT, true, Vector2(6.5, 4.5) * px), false)
	check_eq(sim.pending(P).size(), 0, "nothing before the button comes up")
	ctl._give_held_order()
	check(not sim.pending(P)[0].line and sim.pending(P)[0].target == Vector2i(6, 4), "a click moves")
	ctl._hold_order(_button(MOUSE_BUTTON_RIGHT, true, Vector2(6.5, 4.5) * px), true)
	ctl._held_to = Vector2(9.5, 4.5) * px
	ctl._lining = true
	ctl._give_held_order()
	var c: SimCommand = sim.pending(P)[1]
	check(c.line and c.attack_move and c.target == Vector2i(6, 4) and c.target2 == Vector2i(9, 4), "a drag draws the line")
	check(not ctl.busy(), "and is over")
	ctl._layer.free()
	ctl.free()


func test_panel_says_why_a_button_can_do_nothing() -> void:
	var sim: Simulation = Match.new()._sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), 0) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(5, 5), 0) as CombatVehicle
	var ctl: SelectionController = Match.new()._ctl(sim)
	ctl.select_ids(PackedInt32Array([tank.id]))
	check(ctl.action_state(&"line")[0] != "" and ctl.action_state(&"stance")[0] != "", "a tank has no formation or posture")
	check(ctl.action_state(&"trench")[0] != "" and ctl.action_state(&"field_job")[0] != "", "nor infantry")
	check(ctl.action_state(&"unload")[0] != "", "nobody on board")
	check(ctl.action_state(&"hand_back")[0] != "", "its general has it already")
	check_eq(ctl.action_state(&"move")[0], "", "but it can move")
	ctl.select_ids(PackedInt32Array([sq.id]))
	ctl.do_action(&"line")
	check(ctl.action_state(&"line")[1] and not ctl.action_state(&"wedge")[1], "the formation asked for is framed at once")
	ctl.do_action(&"move")
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(6, 3)))
	sim.step()
	check_eq(int(sq.formation), int(Squad.Shape.LINE), "and taken")
	check_eq(ctl.action_state(&"hand_back")[0], "", "taken over: can go back")
	check(ctl.action_state(&"move")[1] and ctl.busy(), "移動 waits for its click")
	ctl.do_action(&"attack_move")
	check(ctl.action_state(&"attack_move")[1] and not ctl.action_state(&"move")[1], "one at a time")
	for b: Array in UnitActions.BUTTONS + UnitActions.build_buttons():
		check(UnitActions.ICONS.has(b[0]), "%s has a picture" % b[0])
		check_eq(ctl.action_state(b[0]).size(), 3, "%s has a state" % b[0])
	ctl._layer.free()
	ctl.free()


func test_an_object_button_waits_for_its_place_and_sends_the_squad() -> void:
	var sim: Simulation = Match.new()._sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2), 0) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(5, 5), 0) as CombatVehicle
	var ctl: SelectionController = Match.new()._ctl(sim)
	ctl.view = preload("res://tests/test_control_feedback.gd").PlainView.new()
	var armed: Array[StringName] = []
	ctl.object_armed.connect(func(id: StringName) -> void: armed.append(id))
	sim.sides[P].supply = 5.0
	ctl.select_ids(PackedInt32Array([tank.id]))
	check(ctl.action_state(&"build")[0] != "" and ctl.action_state(&"obj_mg")[0] != "", "a tank builds nothing")
	ctl.select_ids(PackedInt32Array([sq.id]))
	check_eq(ctl.action_state(&"obj_mg"), ["", false, ""], "a squad can")
	ctl.do_action(&"obj_mg")
	check(ctl.busy() and ctl.action_state(&"obj_mg")[1], "waits for its place")
	var spot: Vector2i = Vector2i(-1, -1)
	for c: Vector2i in sim.map.player_spawn.cells:
		if ObjectWorks.can_place(sim, P, &"obj_mg", c):
			spot = c
			break
	var px: float = float(ctl._style.cell_px)
	ctl._build_click(_button(MOUSE_BUTTON_LEFT, true, Vector2(-5.0, -5.0) * px))
	check(sim.pending(P).is_empty() and ctl.busy(), "a bad place is refused and it still waits")
	ctl._build_click(_button(MOUSE_BUTTON_LEFT, true, (Vector2(spot) + Vector2(0.5, 0.5)) * px))
	check_eq(sim.pending(P).size(), 1, "one order")
	var cmd: SimCommand = sim.pending(P)[0]
	check(cmd.kind == SimCommand.Kind.BUILD_OBJECT and cmd.object_id == &"obj_mg" and cmd.target == spot, "to build it there")
	check(not ctl.busy(), "and is over")
	check_eq(armed, [&"obj_mg", SideState.EMPTY] as Array[StringName], "the zone shows meanwhile")
	check_eq(PendingOrders.supply(sim, P), float(FieldObject.cost(&"obj_mg")), "its cost counts while the clock stands")
	check(ctl.action_state(&"obj_at_gun")[0] != "", "so a second one is too dear")
	ctl._layer.free()
	ctl.free()


func test_the_build_page_and_back() -> void:
	var panel: UnitActions = UnitActions.new()
	panel._ready()
	var shown: Callable = func() -> Array:
		return panel._cells.filter(func(c: UnitActions.Cell) -> bool: return c.visible).map(func(c: UnitActions.Cell) -> StringName: return c.action)
	panel.set_selection(1)
	check(shown.call().has(&"build") and not shown.call().has(&"obj_mg"), "orders first")
	panel._on_pressed(&"build")
	for id: StringName in FieldObject.ids() + ([&"trench", &"back"] as Array[StringName]):
		check(shown.call().has(id), "%s on the page" % id)
	check(not shown.call().has(&"move"), "orders put away")
	panel._on_pressed(&"back")
	check(shown.call().has(&"move"), "and back")
	panel._on_pressed(&"build")
	panel.set_selection(2)
	check(shown.call().has(&"move"), "a new selection starts with the orders")
	panel.free()


## B opens the page, the numbers pick from it and Esc goes back; off the page
## the numbers are the groups' again.
func test_build_page_keys() -> void:
	var panel: UnitActions = UnitActions.new()
	panel._ready()
	var state: Dictionary = {}
	panel.state_of = func(a: StringName) -> Array: return state.get(a, ["", false, ""])
	var sent: Array[StringName] = []
	var why: Array[String] = []
	panel.action_pressed.connect(func(a: StringName) -> void: sent.append(a))
	panel.refused.connect(func(t: String) -> void: why.append(t))
	var press: Callable = func(code: Key, ctrl: bool = false) -> bool:
		var k: InputEventKey = InputEventKey.new()
		k.physical_keycode = code
		k.ctrl_pressed = ctrl
		k.pressed = true
		return panel.take_key(k)
	panel.set_selection(0)
	check(press.call(KEY_B) and not panel._build_page, "nothing selected: no page")
	check_eq(sent, [&"build"] as Array[StringName], "and the player is told")
	panel.set_selection(1)
	check(not press.call(KEY_1), "1 is group 1 while the orders show")
	check(press.call(KEY_B) and panel._build_page, "B opens the page")
	check(press.call(KEY_1) and press.call(KEY_3), "numbers pick")
	check_eq(sent.slice(1), [&"trench", &"obj_mg"] as Array[StringName], "in the order of the page")
	check(not press.call(KEY_1, true), "Ctrl+1 still makes a group")
	state[&"obj_wire"] = ["補給不足", false, ""]
	check(press.call(KEY_2) and sent.size() == 3 and why.size() == 1, "too dear: says so")
	state[&"obj_mg"] = ["", true, ""]
	check(not press.call(KEY_ESCAPE) and panel._build_page, "Esc first calls off the placing")
	state.clear()
	check(press.call(KEY_ESCAPE) and not panel._build_page, "then closes the page")
	panel.free()
