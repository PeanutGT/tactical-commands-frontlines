extends SceneTree
## Plays the player's part with injected mouse and keys (not headless) and
## prints what each action did, with pictures:
##   godot --path . --resolution 1600x900 --script res://tools/probe_controls.gd -- --map=hegu --out=<folder>
## Point APPDATA at a scratch folder first: starting a match saves the 編成.

var _main: Node
var _out: String = "user://probe"
var _notes: Array[String] = []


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
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
	_main._after_setup_change()
	_main._end_setup()
	_main._selection.order_note.connect(func(t: String) -> void: _notes.append(t))
	_step(3.0)
	await _frames(20)
	await _shot("01_open")
	var sel: SelectionController = _main._selection
	var sim: Simulation = _main.sim
	_say("units: %d squads, %d vehicles, %d card units; ppc %.1f" % [sim.squads_of(0).size(), sim.vehicles_of(0).size(),
		sim.units.filter(func(u: SimUnit) -> bool: return u.side == 0).size(), _main._battle3d.camera.px_per_cell])

	# Two squads of one general, close up.
	var g: int = -1
	var pair: Array[Squad] = []
	for i: int in 5:
		var l: Array[Squad] = []
		for sq: Squad in sim.squads_of(0):
			if sim.armies[0].group(sq.id) == i:
				l.append(sq)
		if l.size() >= 2 and pair.is_empty():
			g = i
			pair = [l[0], l[1]]
	_say("general %d has %d members" % [g + 1, sim.world_members(0, g).size()])
	await _look(pair[0], 40.0)
	await _click(_spot(pair[0]))
	_say("click squad A: selected %d" % sel.selected_ids().size())
	await _shot("02_click1")
	await _click(_spot(pair[0]))
	_say("click A again: selected %s focus %d" % [sel.selected_ids(), sel.focus_soldier])
	await _look(pair[1], 40.0)
	await _click(_spot(pair[1]))
	_say("then click squad B: selected %d" % sel.selected_ids().size())
	await _click(_spot(pair[1]))
	_say("click B again: selected %d" % sel.selected_ids().size())
	await _look(pair[0], 40.0)
	await _click(_spot(pair[0]), MOUSE_BUTTON_LEFT, true)
	_say("shift+click A with B selected: selected %d" % sel.selected_ids().size())
	await _look(pair[1], 40.0)
	await _hover(_spot(pair[1]))
	_say("pointer over own squad: %s" % Cursors.Mode.find_key(sel.cursor_mode(_spot(pair[1]))))

	# An order: what shows a second later.
	sel.select_ids(PackedInt32Array([pair[0].id]))
	await _look(pair[0], 30.0)
	var goal: Vector2 = Vector2(1000, 330)
	await _click(goal, MOUSE_BUTTON_RIGHT)
	await _wait(1.2)
	_say("move order: moving %s path %d" % [pair[0].moving, pair[0].path.size()])
	await _shot("03_order_after_1s")
	var before: Vector2 = pair[0].target
	await _click(Vector2(1100, 500), MOUSE_BUTTON_RIGHT, true)
	await _wait(0.5)
	_say("shift+right: old goal kept %s, queued %d" % [pair[0].target.distance_to(before) < 1.0, sim.world_orders.legs(pair[0].id).size()])
	await _shot("03b_queued")
	await _key(KEY_Q)
	await _click(Vector2(1000, 330))
	await _wait(0.4)
	_say("Q + click: attack-moving %s, queue dropped %s" % [sim.world_orders.attacking(pair[0].id), sim.world_orders.legs(pair[0].id).is_empty()])
	await _shot("03c_attack_move")
	await _key(KEY_R)
	await _wait(0.3)
	_say("R: retreating %s" % sim.world_orders.retreating(pair[0].id))
	await _shot("03d_retreat")
	# A line drawn with the right button for a whole group.
	await _key(KEY_3)
	var group: PackedInt32Array = sel.selected_ids()
	await _look(pair[1], 30.0)
	await _drag(Vector2(900, 330), Vector2(1200, 250))
	await _wait(0.5)
	var facing: Vector2 = WorldOrders.line_facing(Vector2(900, 330), Vector2(1200, 250))
	var kept: int = 0
	for id: int in group:
		kept += 1 if sim.world_orders.goal(id) != Vector2.INF else 0
	_say("right drag: %d of %d on their way, to face %s" % [kept, group.size(), facing])
	await _shot("03f_line_given")
	sel.select_ids(PackedInt32Array([pair[1].id]))
	sel.do_action(&"wedge")
	before = pair[1].target
	await _click(Vector2(700, 300), MOUSE_BUTTON_RIGHT)
	await _wait(0.4)
	_say("move with a formation: got a new goal %s" % (pair[1].target.distance_to(before) > 1.0))
	for sq: Squad in sim.squads_of(0):
		if sq.type.id == &"infantry":
			sel.select_ids(PackedInt32Array([sq.id]))
			sel.do_action(&"field_job")
			break
	if not sim.vehicles_of(0).is_empty():
		var v: CombatVehicle = sim.vehicles_of(0)[0]
		sel.select_ids(PackedInt32Array([v.id]))
		var n: int = _notes.size()
		await _key(KEY_E)
		_say("E on a vehicle: note %s" % (_notes.size() > n))
	# Box select, group key, order key, minimap, pause, card.
	await _key(KEY_1)
	await _wait(0.3)
	await _shot("04_group1")
	await _key(KEY_Z)
	await _frames(3)
	await _shot("05_attack_armed")
	await _stroke([Vector2(700, 420), Vector2(760, 260), Vector2(1000, 200)] as Array[Vector2], "05b_attack_drawing")
	await _key(KEY_2)
	await _key(KEY_X)
	await _stroke([Vector2(620, 560), Vector2(800, 480), Vector2(960, 540)] as Array[Vector2], "05c_defence_drawing")
	await _key(KEY_3)
	await _key(KEY_V)
	await _click(Vector2(1150, 420))
	await _key(KEY_4)
	await _key(KEY_C)
	await _stroke([Vector2(420, 250), Vector2(560, 180)] as Array[Vector2], "05d_screen_drawing")
	await _key(KEY_1)
	await _wait(1.0)
	for i: int in 5:
		var o: GroupOrder = sim.armies[0].orders[i]
		_say("general %d: %s, target %s, stroke %s" % [i + 1, GroupOrder.NAMES[o.kind], o.target, o.path])
	await _shot("06_attack_given")
	await _wait(12.0)
	await _shot("06b_later")
	await _key(KEY_P)
	await _frames(4)
	var tick: int = sim.tick
	_say("P: clock stands still %s, menu shown %s" % [_main.paused, _main._menu.visible])
	sel.select_ids(PackedInt32Array([pair[1].id]))
	await _look(pair[1], 30.0)
	await _click(Vector2(1000, 300), MOUSE_BUTTON_RIGHT)
	await _click(Vector2(1150, 380), MOUSE_BUTTON_RIGHT, true)
	await _wait(0.5)
	_say("paused: %d orders wait, ticks run %d" % [PendingOrders.count(sim, 0), sim.tick - tick])
	await _shot("07_paused")
	await _key(KEY_ESCAPE)
	await _frames(3)
	_say("Esc: menu %s" % _main._menu.visible)
	await _shot("07b_menu")
	await _key(KEY_ESCAPE)
	_say("Esc again: menu %s, still paused %s" % [_main._menu.visible, _main.paused])
	await _key(KEY_P)
	await _wait(0.4)
	_say("P again: running %s, orders left %d, queued %d" % [not _main.paused, PendingOrders.count(sim, 0), sim.world_orders.legs(pair[1].id).size()])
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_say("Esc twice while running: running %s" % (not _main.paused))
	await _key(KEY_F1)
	await _hover(Vector2(1050, 450))
	await _wait(0.4)
	await _shot("08_card")
	await _key(KEY_ESCAPE)
	_step(60.0)
	_say("a minute later the retreating squad is off the field %s" % (sim.world_unit(pair[0].id) == null))
	await _frames(5)
	_main.view.fit()
	await _frames(20)
	await _shot("09_far")
	_say("notes: %s" % [_notes])
	quit()


func _say(t: String) -> void:
	print("PROBE ", t)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _step(sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		_main.sim.step()
		_main.ai.update()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._hud.set_battle(_main.sim)


func _look(sq: Squad, ppc: float) -> void:
	_main._battle3d.camera.zoom_at(ppc, Vector2(800, 450))
	_main._battle3d.camera.center_on(sq.center / _main.map.config.meters_per_cell)
	await _frames(4)


func _spot(sq: Squad) -> Vector2:
	for s: Soldier in sq.soldiers:
		if s.state != Soldier.State.DEAD:
			return _main.view.world_to_screen(s.ground_pos() / _main.map.config.meters_per_cell * float(_main.style.cell_px))
	return Vector2.ZERO


func _hover(at: Vector2) -> void:
	var m: InputEventMouseMotion = InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	Input.flush_buffered_events()
	await _frames(2)


func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	await _hover(at)
	for down: bool in [true, false]:
		var b: InputEventMouseButton = InputEventMouseButton.new()
		b.button_index = button
		b.pressed = down
		b.shift_pressed = shift
		b.position = at
		b.global_position = at
		Input.parse_input_event(b)
		Input.flush_buffered_events()
		await _frames(1)
	await _frames(2)


## Drags with the right button and takes a picture before letting go.
func _drag(from: Vector2, to: Vector2) -> void:
	await _hover(from)
	for down: bool in [true, false]:
		var b: InputEventMouseButton = InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_RIGHT
		b.pressed = down
		b.position = from if down else to
		b.global_position = b.position
		Input.parse_input_event(b)
		Input.flush_buffered_events()
		if down:
			await _hover(from.lerp(to, 0.5))
			await _hover(to)
			await _shot("03e_line_drag")
	await _frames(3)


## Draws with the left button through `pts`, with a picture before letting go.
func _stroke(pts: Array[Vector2], shot: String) -> void:
	await _hover(pts[0])
	for down: bool in [true, false]:
		var b: InputEventMouseButton = InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.position = pts[0] if down else pts.back()
		b.global_position = b.position
		Input.parse_input_event(b)
		Input.flush_buffered_events()
		if down:
			for i: int in range(1, pts.size()):
				for k: int in range(1, 5):
					await _hover(pts[i - 1].lerp(pts[i], k / 4.0))
			await _shot(shot)
	await _frames(3)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var k: InputEventKey = InputEventKey.new()
		k.physical_keycode = code
		k.keycode = code
		k.pressed = down
		Input.parse_input_event(k)
		Input.flush_buffered_events()
		await _frames(1)
	await _frames(1)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
