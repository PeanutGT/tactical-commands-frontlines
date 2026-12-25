extends SceneTree
## Plays the pre-battle deployment with injected mouse and keys (not
## headless), prints what each action did and saves pictures:
##   godot --path . --resolution 1600x900 --script res://tools/probe_setup.gd -- --map=hegu --out=<folder> [--view=2d]
## Point APPDATA at a scratch folder first: starting a match saves the 編成.
## Exits with 1 when something did not do what it should.

const P: int = GameMap.Side.PLAYER

var _main: Node
var _out: String = "user://probe"
var _bad: int = 0
var _at: Vector2 = Vector2.ZERO


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_go.call_deferred()


func _go() -> void:
	await _frames(10)
	var map: GameMap = _main.map
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	var sim: Simulation = _main.sim
	var panel: SetupPanel = _main._setup
	var sel: SelectionController = _main._selection
	await _frames(10)
	await _shot("0_empty")
	var button: UnitButton = null
	for b: UnitButton in panel._entries:
		if panel._entries[b][0] == &"infantry" and button == null:
			button = b
	var home: Vector2i = _open_cell(sim)
	_look(Vector2(home))
	await _frames(20)
	var mid: Vector2 = _screen(home)
	var list: Vector2 = button.get_global_rect().get_center()

	await _press(list)
	await _move(mid)
	await _shot("1_drag_from_list")
	await _release(mid)
	_check(sim.squads_of(P).size() == 1, "drag from the list places one squad")
	var first: Squad = sim.squads_of(P)[0]

	await _press(list)
	await _release(list)
	_check(panel.picked.size() == 2, "a click picks the type")
	await _press(mid + Vector2(120, 0))
	await _move(mid + Vector2(120, 90))
	await _shot("2_place_facing")
	await _release(mid + Vector2(120, 90))
	_check(sim.squads_of(P).size() == 2, "press and pull places another")
	var second: Squad = sim.squads_of(P)[1]
	var want: Vector2 = (_ground(mid + Vector2(120, 90)) - _ground(mid + Vector2(120, 0))).normalized()
	_check(second.facing.dot(want) > 0.99, "facing where it was pulled")
	await _press(mid, MOUSE_BUTTON_RIGHT)
	await _release(mid, MOUSE_BUTTON_RIGHT)
	_check(panel.picked.is_empty() and sim.squads_of(P).size() == 2, "right-click only puts the type away")

	var was: Vector2 = first.anchor
	await _press(_man(first))
	await _move(_man(first) + Vector2(0, -80))
	await _shot("3_move_one")
	await _release(_man(first) + Vector2(0, -80))
	_check(first.anchor.distance_to(was) > 20.0, "dragged one squad")
	was = first.anchor
	var was2: Vector2 = second.anchor
	sel.select_ids(PackedInt32Array([first.id, second.id]))
	await _press(_man(second))
	await _move(_man(second) + Vector2(-90, 30))
	await _shot("4_move_two")
	await _release(_man(second) + Vector2(-90, 30))
	_check((first.anchor - was).distance_to(second.anchor - was2) < 1.0 and first.anchor != was, "dragged both, keeping their places")

	await _press(mid + Vector2(250, 150), MOUSE_BUTTON_RIGHT)
	await _move(mid + Vector2(400, 150))
	await _shot("5_turn")
	want = (_ground(mid + Vector2(400, 150)) - _ground(mid + Vector2(250, 150))).normalized()
	await _release(mid + Vector2(400, 150), MOUSE_BUTTON_RIGHT)
	_check(first.facing.dot(want) > 0.99 and second.facing.dot(want) > 0.99, "right-drag turns both")

	was = first.anchor
	await _press(_man(first))
	await _move(_man(first) + Vector2(60, 60))
	await _press(_man(first) + Vector2(60, 60), MOUSE_BUTTON_RIGHT)
	await _release(_man(first) + Vector2(60, 60), MOUSE_BUTTON_RIGHT)
	await _release(_man(first) + Vector2(60, 60))
	_check(first.anchor == was and sim.squads_of(P).size() == 2, "right button calls a drag off")

	# Out of supply: the far side of the map.
	var enemy: Vector2 = Vector2(sim.hq[1].cell())
	_look(enemy)
	await _frames(20)
	await _press(list)
	await _move(_screen(Vector2i(enemy) + Vector2i(3, 0)))
	await _shot("6_refused")
	await _release(_screen(Vector2i(enemy) + Vector2i(3, 0)))
	_check(sim.squads_of(P).size() == 2, "nothing placed out of supply")
	_look(Vector2(home))
	await _frames(20)

	sel.select_ids(PackedInt32Array([first.id]))
	await _press(_man(first))
	await _move(Vector2(150, 700))
	await _move(panel.get_global_rect().get_center())
	await _release(panel.get_global_rect().get_center())
	_check(sim.squads_of(P).size() == 1, "dragged onto the panel: taken back")
	await _key(KEY_Z, true)
	_check(sim.squads_of(P).size() == 2, "Ctrl+Z brings it back")
	var one: Squad = sim.squads_of(P)[0]
	await _press(_man(one), MOUSE_BUTTON_RIGHT)
	await _release(_man(one), MOUSE_BUTTON_RIGHT)
	_check(sim.squads_of(P).size() == 1, "right-click takes one back")
	one = sim.squads_of(P)[0]
	await _press(_man(one))
	await _release(_man(one))
	_check(sel.selected_ids().has(one.id), "a click still selects")
	await _key(KEY_DELETE)
	_check(sim.squads_of(P).is_empty(), "Delete takes back the selection")

	panel.auto_pressed.emit()
	await _frames(20)
	var n: int = SetupMoves.all_cards(sim, P).size()
	_check(n > 3, "auto places %d cards" % n)
	_look(sim.squads_of(P)[0].center / map.config.meters_per_cell)
	await _frames(20)
	sel._select_all()
	var worst: int = 0
	await _press(_man(sim.squads_of(P)[0]))
	for i: int in 12:
		var t: int = Time.get_ticks_usec()
		SetupMoves.plan(sim, P, SetupMoves.all_cards(sim, P), Vector2i(i, 1))
		worst = maxi(worst, Time.get_ticks_usec() - t)
	print("working out %d cards: %.1f ms at worst" % [n, worst / 1000.0])
	await _move(_at + Vector2(60, 20))
	await _shot("7_all")
	_check(not panel.get_global_rect().intersects(_main._hud._selection_panel.get_global_rect()), "the panel leaves the selection readout free")
	await _release(_at)
	panel.clear_pressed.emit()
	_check(SetupMoves.all_cards(sim, P).is_empty(), "clear all")
	await _key(KEY_Z, true)
	_check(SetupMoves.all_cards(sim, P).size() == n, "and undone")
	# The build menu while setting up: an armed object takes the clicks.
	var squad: Squad = null
	for q: Squad in sim.squads_of(P):
		squad = q if squad == null and q.type.can_dig() else squad
	sel.select_ids(PackedInt32Array([squad.id]))
	_look(squad.center / map.config.meters_per_cell)
	await _frames(20)
	_main._hud.unit_actions.show_build(true)
	sel.do_action(&"obj_mg")
	_check(sel.busy(), "an object waits for its place")
	await _shot("9_build_armed")
	var spot: Vector2 = _man(squad)
	await _press(spot, MOUSE_BUTTON_RIGHT)
	await _release(spot, MOUSE_BUTTON_RIGHT)
	_check(not sel.busy() and SetupMoves.all_cards(sim, P).size() == n, "right-click calls it off and takes nobody back")
	# Before the battle nobody controls ground yet: only the spawn zone will do.
	var site: Vector2i = Vector2i(-1, -1)
	for c: Vector2i in sim.map.player_spawn.cells:
		if ObjectWorks.can_order(sim, P, PackedInt32Array([squad.id]), &"obj_mg", c) == Simulation.Deploy.OK:
			site = c
	_look(Vector2(site))
	await _frames(20)
	_check(site.x >= 0, "a place for it in the spawn zone")
	sel.do_action(&"obj_mg")
	await _press(_screen(site))
	await _release(_screen(site))
	_check(not sel.busy() and PendingOrders.supply(sim, P) > 0 and SetupMoves.all_cards(sim, P).size() == n, "a click orders it")
	await _shot("9_build_ordered")
	BattleSetup.remove(sim, P, squad.id)
	_main._setup_control._refresh()
	await _frames(5)
	_check(PendingOrders.supply(sim, P) > 0, "its builders taken back: the order waits")
	panel.start_pressed.emit()
	await _frames(40)
	_check(sim.tick > 0 and not _main._setup_control.active and not _main.supply_shown, "the battle runs")
	await _shot("8_started")
	_check(PendingOrders.supply(sim, P) == 0, "the order is gone")
	_check(ObjectWorks.built(sim, P, &"obj_mg").is_empty() and sim.units.all(func(u: SimUnit) -> bool: return u.type.object_id != &"obj_mg" or u.side != P), "nobody left to build it: nothing put down")
	print("%d wrong" % _bad)
	quit(1 if _bad > 0 else 0)


## A cell with open ground in supply all round it, nearest the HQ.
func _open_cell(sim: Simulation) -> Vector2i:
	var hq: Vector2i = sim.hq[P].cell()
	var best: Vector2i = hq
	var best_d: float = INF
	sim._update_supply()
	for y: int in range(maxi(8, hq.y - 40), mini(sim.map.height - 8, hq.y + 40)):
		for x: int in range(maxi(8, hq.x - 40), mini(sim.map.width - 8, hq.x + 40)):
			var c: Vector2i = Vector2i(x, y)
			var d: float = Vector2(c).distance_to(Vector2(hq))
			if d >= best_d:
				continue
			var ok: bool = true
			for dy: int in range(-7, 8):
				for dx: int in range(-7, 8):
					ok = ok and SetupMoves._open(sim, P, c + Vector2i(dx, dy), true)
			if ok:
				best = c
				best_d = d
	return best


func _look(cells: Vector2) -> void:
	_main.view.frame(cells * float(_main.style.cell_px), 66.0 * _main.style.cell_px)


func _check(ok: bool, what: String) -> void:
	_bad += 0 if ok else 1
	print("%s  %s" % ["ok   " if ok else "WRONG", what])


func _ground(screen: Vector2) -> Vector2:
	return _main.view.screen_to_world(screen)


func _screen(cell: Vector2i) -> Vector2:
	return _main.view.world_to_screen((Vector2(cell) + Vector2(0.5, 0.5)) * float(_main.style.cell_px))


func _man(sq: Squad) -> Vector2:
	return _main.view.world_to_screen(sq.soldiers[0].ground_pos() / _main.map.config.meters_per_cell * float(_main.style.cell_px))


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _move(to: Vector2) -> void:
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.position = to
	mm.global_position = to
	mm.relative = to - _at
	_at = to
	root.push_input(mm, true)
	await _frames(3)


func _button(at: Vector2, button: MouseButton, down: bool) -> void:
	await _move(at)
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.position = at
	mb.global_position = at
	mb.button_index = button
	mb.pressed = down
	root.push_input(mb, true)
	await _frames(3)


func _press(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await _button(at, button, true)


func _release(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await _button(at, button, false)


func _key(code: Key, ctrl: bool = false) -> void:
	var k: InputEventKey = InputEventKey.new()
	k.physical_keycode = code
	k.keycode = code
	k.ctrl_pressed = ctrl
	k.pressed = true
	root.push_input(k, true)
	await _frames(3)


func _shot(name: String) -> void:
	await _frames(12)
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
