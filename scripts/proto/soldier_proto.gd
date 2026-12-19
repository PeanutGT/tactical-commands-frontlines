extends Node3D
## Soldier prototype scene (task 0, docs/soldiers_supply.md): a test battle
## of individual soldiers on a real map, drawn with Soldiers3D. Not part of
## the game; run it on its own:
##   godot --path . res://scenes/proto/soldier_proto.tscn -- --map=hegu --per-side=200 --seed=7
## P pauses, R restarts, F3 hides the readout. The camera pans and zooms
## like the battle view (WASD, wheel, middle-drag).
##
## Generals (task 5, core_redesign.md sections 6 and 12): the player's side
## gets the generals and group caps of the last 編成 (task 6; the default five
## when none is saved), the enemy the default five; their squads and
## vehicles are dealt into the
## groups (what does not fit stays idle). The enemy's generals attack; the
## player's wait for orders. Every squad and vehicle shows a flag with a dot
## per soldier (SquadMarks). Left-click picks an own squad (Shift adds),
## right-click moves the picked ones (taking group members over), 1–5 pick a
## general's group (Ctrl+1–5 puts the selection in it), 0 the idle ones
## (Ctrl+0 takes them out of their group), Tab the next general, Z / X / C / V
## then a left click give 攻擊 / 防守 / 掩護 / 迂迴 there, B 待命, H hands the
## picked ones back. The group bar (top left) also switches plans; the report
## feed (top right) jumps to a group. The buttons at the bottom set the picked
## squads' posture and formation.

const MAX_STEPS_PER_FRAME: int = 4
## Window over which the readout averages tick times (seconds).
const STATS_SEC: float = 5.0

@onready var camera: CameraRig3D = $Camera
@onready var terrain: Terrain3D = $Terrain
@onready var soldiers: Soldiers3D = $Soldiers
@onready var readout: Label = $Hud/Readout

var map_name: String = "hegu"
var per_side: int = 200
var seed_value: int = 7
var paused: bool = false
var world: SoldierWorld
var map: GameMap

var _carry: float = 0.0
var _tick_ms: Array[float] = []
var _view: View3D
var _bar: GroupBar
var _feed: ReportFeed
var _active: int = 0
var _cell_px: float = 16.0
## [group, GroupOrder.Kind] waiting for its target click.
var _armed: Array = []

@onready var overlay: SquadOverlay = $Hud/Overlay
@onready var commands: HBoxContainer = $Hud/Commands

const PICK_PX: float = 20.0
const P: int = GameMap.Side.PLAYER
const POSTURES: Array[Array] = [["自動", Squad.Posture.AUTO], ["站", Squad.Posture.STAND], ["蹲", Squad.Posture.CROUCH], ["臥", Squad.Posture.PRONE]]
const SHAPES: Array[Array] = [["橫排", Squad.Shape.LINE], ["三角", Squad.Shape.WEDGE], ["縱列", Squad.Shape.COLUMN]]


func _ready() -> void:
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_name = arg.trim_prefix("--map=")
		elif arg.begins_with("--per-side="):
			per_side = int(arg.trim_prefix("--per-side="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	map = MapLoader.load_map("res://maps/" + map_name)
	terrain.build(map, StylePack.nato())
	camera.setup(Vector2(map.width, map.height), ViewMath3D.LEVEL_H, StylePack.nato().cell_px)
	_cell_px = StylePack.nato().cell_px
	_view = View3D.new(camera, terrain.field, int(_cell_px))
	overlay.to_screen = func(m: Vector2) -> Vector2: return _view.world_to_screen(_m_to_px(m))
	for b: Array in POSTURES:
		_add_command(b[0], func() -> void: _for_selected(func(id: int) -> void: world.command_posture(P, id, b[1])))
	for b: Array in SHAPES:
		_add_command(b[0], func() -> void: _for_selected(func(id: int) -> void: world.command_formation(P, id, b[1])))
	restart()


func _exit_tree() -> void:
	if world != null:
		world.dispose()


func restart() -> void:
	if world != null:
		world.dispose()
	world = SoldierBattle.make(map, per_side, seed_value)
	_setup_generals()
	soldiers.setup(world, terrain.field)
	overlay.world = world
	overlay.selected.clear()
	_armed = []
	_build_group_ui()
	_tick_ms.clear()
	_carry = 0.0
	var mid: Vector2 = Vector2.ZERO
	for sq: Squad in world.squads:
		mid += sq.anchor
	if not world.squads.is_empty():
		camera.frame(mid / world.squads.size() / map.config.meters_per_cell, 160.0)


## Advances the battle by real time at TICK_RATE and redraws it.
func _process(delta: float) -> void:
	if world == null:
		return
	if not paused:
		_carry += delta
		var steps: int = 0
		while _carry >= SoldierRules.TICK_SEC and steps < MAX_STEPS_PER_FRAME:
			step_once()
			_carry -= SoldierRules.TICK_SEC
			steps += 1
		_carry = minf(_carry, SoldierRules.TICK_SEC)
	soldiers.refresh()
	if readout.visible:
		readout.text = stats_text()


func step_once() -> void:
	var t0: int = Time.get_ticks_usec()
	world.step()
	_tick_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	var keep: int = roundi(STATS_SEC * SoldierRules.TICK_RATE)
	if _tick_ms.size() > keep:
		_tick_ms = _tick_ms.slice(_tick_ms.size() - keep)


func stats_text() -> String:
	var avg: float = 0.0
	var worst: float = 0.0
	for t: float in _tick_ms:
		avg += t
		worst = maxf(worst, t)
	avg /= maxi(1, _tick_ms.size())
	var ok: Array[int] = [0, 0]
	for s: Soldier in world.soldiers:
		if s.is_ok():
			ok[s.side] += 1
	return "%s, %d per side, seed %d%s\ntick avg %.2f ms, worst %.2f ms (last %d s)\nfps %d, draw calls %d, figures %d\nstanding: player %d, enemy %d   [P] pause  [R] restart  [F3] hide" % [
		map_name, per_side, seed_value, "  PAUSED" if paused else "",
		avg, worst, roundi(STATS_SEC), Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		soldiers.drawn(), ok[0], ok[1]]


func _unhandled_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
		_click(mb)
		get_viewport().set_input_as_handled()
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if world.armies[P] != null and _order_key(key):
		get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_P:
			paused = not paused
		KEY_R:
			restart()
		KEY_F3:
			readout.visible = not readout.visible


# --- Generals and orders ---

func _setup_generals() -> void:
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	var caps: PackedInt32Array = Army.even_caps(map.config.weight_cap, GeneralRules.GENERALS_PER_SIDE)
	# The player's side gets the last 編成 picked on the main game's screen.
	var picks: Loadout = DeckStore.load_loadout(map.config.deck_size, map.config.weight_cap, catalog)
	for side: int in 2:
		var ok: Army.Setup = world.setup_army(side, picks.generals, picks.caps) if side == P \
				else world.setup_army(side, Army.default_lineup(catalog), caps)
		if ok != Army.Setup.OK:
			return
		var g: int = 0
		for e: GroupUnit in world.group_units():
			if e.side == side:
				world.assign(side, e.id, g % GeneralRules.GENERALS_PER_SIDE)
				g += 1
	var target: Vector2i = map.cell_of_m(world.home_m(P).lerp(world.home_m(1 - P), 0.35))
	for g: int in GeneralRules.GENERALS_PER_SIDE:
		world.group_order(1 - P, g, GroupOrder.Kind.ATTACK, target)


func _build_group_ui() -> void:
	for n: Node in [_bar, _feed]:
		if n != null:
			n.queue_free()
	_bar = (load("res://scenes/ui/group_bar.tscn") as PackedScene).instantiate() as GroupBar
	_feed = (load("res://scenes/ui/report_feed.tscn") as PackedScene).instantiate() as ReportFeed
	_bar.position = Vector2(12, 120)
	$Hud.add_child(_bar)
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(get_viewport().get_visible_rect().size.x - 340, 12)
	$Hud.add_child(_feed)
	_bar.setup_world(world)
	_feed.setup_world(world)
	_bar.group_pressed.connect(func(g: int, again: bool) -> void: _select_group(g, again))
	_bar.order_pressed.connect(_arm)
	_bar.plan_pressed.connect(func(g: int, plan: BattlePlan.Plan) -> void: world.set_plan(P, g, plan))
	_bar.assign_pressed.connect(_assign_selection)
	_feed.report_pressed.connect(func(r: GroupReport) -> void:
		_select_group(r.group, false)
		camera.center_on(r.at))


func _add_command(text: String, act: Callable) -> void:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(act)
	commands.add_child(b)


func _for_selected(act: Callable) -> void:
	for id: int in overlay.selected:
		act.call(id)


func _m_to_px(m: Vector2) -> Vector2:
	return m / map.config.meters_per_cell * _cell_px


func _px_to_m(px: Vector2) -> Vector2:
	return px / _cell_px * map.config.meters_per_cell


func _select_group(g: int, focus: bool) -> void:
	_active = g
	_bar.set_active(g)
	overlay.selected.clear()
	for e: GroupUnit in world.armies[P].members(g, world.group_units()):
		overlay.selected[e.id] = true
	if focus and not overlay.selected.is_empty():
		camera.center_on(SquadLeader.pos_of(world.group_unit(overlay.selected.keys()[0])) / map.config.meters_per_cell)


func _select_idle() -> void:
	overlay.selected.clear()
	for e: GroupUnit in world.group_units():
		if e.side == P and e.is_alive() and world.armies[P].group(e.id) == Army.IDLE:
			overlay.selected[e.id] = true


func _assign_selection(g: int) -> void:
	for id: int in overlay.selected:
		world.assign(P, id, g)


func _arm(g: int, kind: GroupOrder.Kind) -> void:
	if not GroupOrder.needs_target(kind):
		world.group_order(P, g, kind)
		return
	_armed = [g, kind]
	overlay.prompt = "%s部%s：左鍵點地圖指定目標（右鍵取消）" % [world.armies[P].generals[g].display_name, GroupOrder.NAMES[kind]]


func _selected_ids() -> PackedInt32Array:
	var ids: PackedInt32Array = PackedInt32Array(overlay.selected.keys())
	ids.sort()
	return ids


## Own squad or vehicle whose flag is nearest `screen`, within PICK_PX.
func _pick(screen: Vector2) -> GroupUnit:
	var best: GroupUnit = null
	var best_d: float = PICK_PX
	for e: GroupUnit in world.group_units():
		if e.side != P or not e.is_alive():
			continue
		var d: float = _view.world_to_screen(_m_to_px(SquadLeader.pos_of(e))).distance_to(screen)
		if d < best_d:
			best = e
			best_d = d
	return best


func _click(mb: InputEventMouseButton) -> void:
	var ground_m: Vector2 = _px_to_m(_view.screen_to_world(mb.position))
	if not _armed.is_empty():
		if mb.button_index == MOUSE_BUTTON_LEFT and map.in_bounds(map.cell_of_m(ground_m)):
			world.group_order(P, _armed[0], _armed[1], map.cell_of_m(ground_m))
		_armed = []
		overlay.prompt = ""
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		var e: GroupUnit = _pick(mb.position)
		if not mb.shift_pressed:
			overlay.selected.clear()
		if e != null:
			overlay.selected[e.id] = true
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_for_selected(func(id: int) -> void: world.command_move(P, id, ground_m))


func _order_key(key: InputEventKey) -> bool:
	var code: Key = key.physical_keycode
	var g: int = Hotkeys.general_group(code)
	if g >= 0:
		if key.is_command_or_control_pressed():
			_assign_selection(g)
		else:
			_select_group(g, g == _active)
		return true
	if code == Hotkeys.IDLE_KEY:
		if key.is_command_or_control_pressed():
			_assign_selection(Army.IDLE)
		else:
			_select_idle()
		return true
	var kind: int = Hotkeys.order_kind(code)
	if kind >= 0:
		_arm(Hotkeys.order_group(world.armies[P], _selected_ids(), _active), kind as GroupOrder.Kind)
		return true
	match code:
		Hotkeys.NEXT_GENERAL_KEY:
			_select_group(Hotkeys.next_general(_active, GeneralRules.GENERALS_PER_SIDE), true)
			return true
		Hotkeys.HAND_BACK_KEY:
			world.hand_back(P, _selected_ids())
			return true
	return false
