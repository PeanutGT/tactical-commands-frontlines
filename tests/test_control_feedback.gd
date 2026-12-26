extends TestCase
## What the player sees and gets when ordering squads and vehicles: Shift
## picks single squads, moves with a formation work, paths and minimap dots
## show them, orders they cannot carry out say so, being shot at is noticed.

const Match = preload("res://tests/test_squads_in_match.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const CEN: int = 1


func _squad(sim: Simulation, cell: Vector2i, side: int = P, g: int = CEN) -> Squad:
	return sim.field_card(&"infantry", side, cell, g if side == P else Army.IDLE) as Squad


func _ctl(sim: Simulation, notes: Array[String] = []) -> SelectionController:
	var ctl: SelectionController = Match.new()._ctl(sim)
	ctl.order_note.connect(func(t: String) -> void: notes.append(t))
	return ctl


func _drop(ctl: SelectionController) -> void:
	ctl._layer.free()
	ctl.free()


class PlainView:
	extends WorldView

	func world_to_screen(world: Vector2) -> Vector2:
		return world

	func screen_to_world(screen: Vector2) -> Vector2:
		return screen


func test_double_click_takes_every_squad_of_that_type_on_screen() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = _squad(sim, Vector2i(3, 2))
	var b: Squad = _squad(sim, Vector2i(3, 5))
	var far: Squad = _squad(sim, Vector2i(12, 5))
	sim.field_card(&"tank", P, Vector2i(5, 5))
	var ctl: SelectionController = _ctl(sim)
	ctl.view = PlainView.new()
	var px: float = float(ctl._style.cell_px)
	ctl._select_type(a.type.id, Rect2(0, 0, 9.0 * px, 20.0 * px), false)
	check_eq(ctl.selected_ids(), PackedInt32Array([a.id, b.id]), "both on screen, no tanks")
	check(not ctl.selected_ids().has(far.id), "not the one off screen")
	_drop(ctl)


func test_shift_click_adds_and_removes_one_squad() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = _squad(sim, Vector2i(3, 2))
	var b: Squad = _squad(sim, Vector2i(3, 5))
	_squad(sim, Vector2i(6, 5))
	var ctl: SelectionController = _ctl(sim)
	ctl.select_ids(PackedInt32Array([a.id]))
	ctl._drill(b, b.soldiers[0], true)
	check_eq(ctl.selected_ids(), PackedInt32Array([a.id, b.id]), "only the squad under the pointer joins")
	ctl._drill(a, a.soldiers[0], true)
	check_eq(ctl.selected_ids(), PackedInt32Array([b.id]), "and Shift again takes it out")
	_drop(ctl)


func test_squads_with_a_formation_still_take_a_move() -> void:
	var sim: Simulation = Match.new()._sim()
	var a: Squad = _squad(sim, Vector2i(3, 2))
	var b: Squad = _squad(sim, Vector2i(3, 5))
	var ctl: SelectionController = _ctl(sim)
	ctl.select_ids(PackedInt32Array([a.id, b.id]))
	ctl.do_action(&"wedge")
	ctl._order_move((Vector2(15, 4) + Vector2(0.5, 0.5)) * float(ctl._style.cell_px))
	sim.step()
	for sq: Squad in [a, b]:
		check(sq.target.x > 200.0, "on its way: %s" % sq.target)
	_drop(ctl)


func test_orders_with_no_effect_are_explained() -> void:
	var sim: Simulation = Match.new()._sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 5), 0) as CombatVehicle
	var notes: Array[String] = []
	var ctl: SelectionController = _ctl(sim, notes)
	ctl.select_ids(PackedInt32Array([tank.id]))
	var at: Vector2 = Vector2(10.5, 4.5) * float(ctl._style.cell_px)
	var tries: Array[Callable] = [ctl.do_action.bind(&"field_job"), ctl._cycle_stance.bind(ctl.selected_ids())]
	for i: int in tries.size():
		notes.clear()
		tries[i].call()
		check_eq(notes.size(), 1, "case %d says something: %s" % [i, notes])
	notes.clear()
	ctl._order_move(at)
	ctl._order_move(at, true)
	ctl._order_move(at, false, true)
	check(notes.is_empty(), "moves need no note: %s" % [notes])
	ctl.do_action(&"retreat")
	check_eq(notes.size(), 1, "a retreat says what it gives back")
	sim.step()
	notes.clear()
	ctl._order_move(at)
	check_eq(notes.size(), 1, "and that it takes no more orders")
	_drop(ctl)


func test_route_of_moving_squads_and_vehicles() -> void:
	var sim: Simulation = Match.new()._sim()
	var sq: Squad = _squad(sim, Vector2i(3, 2))
	check(PathDecals.route(sim, sq.id).is_empty(), "standing still: none")
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(15, 3)))
	for i: int in 10:
		sim.step()
	var way: PackedVector2Array = PathDecals.route(sim, sq.id)
	check(way.size() >= 2, "a line to walk")
	check(way[0].distance_to(sq.center / 20.0) < 0.5, "from the squad, in cells: %s" % way[0])
	check(way[way.size() - 1].distance_to(Vector2(15.5, 3.5)) < 1.0, "to where it was sent: %s" % way[way.size() - 1])


func test_minimap_dots_include_squads_and_vehicles() -> void:
	var sim: Simulation = Match.new()._sim()
	var sq: Squad = _squad(sim, Vector2i(3, 2))
	sim.field_card(&"tank", P, Vector2i(4, 5), 0)
	var foe: Squad = _squad(sim, Vector2i(27, 6), E)
	sim.step()
	var dots: Array[Array] = Minimap.world_dots(sim, P)
	check_eq(dots.size(), 1 + UnitType.of(&"tank").figures, "the squad and each tank, not the unseen enemy")
	check_eq(dots[0][0], sq.id, "by id")
	check((dots[0][1] as Vector2).distance_to(sq.center / 20.0) < 0.01, "at its place in cells")
	check(not dots.any(func(d: Array) -> bool: return d[0] == foe.id), "fog keeps the enemy off")


func test_being_shot_at_is_noticed() -> void:
	var sim: Simulation = Match.new()._sim()
	var sq: Squad = _squad(sim, Vector2i(12, 3))
	var watch: AttackWatch = AttackWatch.new()
	check(watch.hit(sim, P).is_empty(), "quiet")
	_squad(sim, Vector2i(17, 3), E)
	var seen: bool = false
	for i: int in 30 * Simulation.TICK_RATE:
		sim.step()
		for e: GroupUnit in watch.hit(sim, P):
			seen = seen or e.id == sq.id
	check(seen, "the squad under fire is reported")


func test_only_the_current_general_is_lit() -> void:
	var sim: Simulation = Match.new()._sim()
	var bar: GroupBar = (load("res://scenes/ui/group_bar.tscn") as PackedScene).instantiate() as GroupBar
	(Engine.get_main_loop() as SceneTree).root.add_child(bar)
	bar.setup(sim)
	bar.set_active(2)
	var lit: Array[int] = []
	for i: int in bar._row_buttons.size():
		if bar._row_buttons[i].button_pressed:
			lit.append(i)
	check_eq(lit, [2] as Array[int], "one card")
	bar.free()


# --- Making groups ------------------------------------------------------------

func test_the_player_makes_groups_of_what_is_selected() -> void:
	var sim: Simulation = Match.new()._sim()
	var notes: Array[String] = []
	var ctl: SelectionController = _ctl(sim, notes)
	var a: Army = sim.armies[P]
	var first: Squad = _squad(sim, Vector2i(3, 3), P, Army.IDLE)
	var second: Squad = _squad(sim, Vector2i(6, 3), P, Army.IDLE)
	sim.step()
	ctl.group_selection()
	check(notes[-1].contains("先選取"), "nothing selected: %s" % notes[-1])
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_2
	ctl._on_number_key(key)
	check(notes[-1].contains("還沒有部隊"), "no such group yet: %s" % notes[-1])
	ctl.select_ids(PackedInt32Array([first.id]))
	ctl.group_selection()
	check_eq(notes[-1], "編成第 1 組", "says so")
	ctl.select_ids(PackedInt32Array([second.id]))
	ctl.group_selection()
	check_eq(notes[-1], "編成第 2 組", "the first is taken though its order still waits")
	sim.step()
	check_eq([a.group(first.id), a.group(second.id)], [0, 1], "two groups")
	ctl.assign_selection(0)
	check_eq(notes[-1], "編入第 1 組", "joins one that is there")
	sim.step()
	check_eq(a.group(second.id), 0, "together")
	check_eq(PendingOrders.groups_in_use(sim, P), [0] as Array[int], "the emptied group is gone")
	check_eq(PendingOrders.free_group(sim, P), 1, "its number is free again")
	ctl.free()


func test_groups_made_before_the_battle_are_there_at_once() -> void:
	var sim: Simulation = Match.new()._sim()
	var ctl: SelectionController = _ctl(sim)
	var sq: Squad = _squad(sim, Vector2i(3, 3), P, Army.IDLE)
	check(BattleSetup.open(sim), "setting up")
	ctl.select_ids(PackedInt32Array([sq.id]))
	ctl.assign_selection(6)
	check_eq(sim.armies[P].group(sq.id), 6, "no waiting for the clock")
	check(sim.pending(P).is_empty(), "no command left over")
	ctl.free()
