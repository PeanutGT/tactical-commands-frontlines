class_name DebugPanel
extends PanelContainer
## The debug panel of developer mode (F12), over a running match: how fast
## the game runs, and putting down, changing and removing units, field objects
## and works of either side (DevTools). A window that can be dragged by its
## title. Built in code; main.gd feeds `perf` and shows what was edited.

## The match was changed (DevTools), or its picture has to be drawn anew.
signal edited
signal see_all_changed(on: bool)

enum Tab { PERF, PLACE, ADJUST }
enum Shelf { INFANTRY, VEHICLES, OBJECTS, WORKS }

const TAB_NAMES: Array[String] = ["效能", "放置", "調整"]
const SHELF_NAMES: Array[String] = ["步兵", "載具", "物件", "工事"]
const WIDTH: float = 372.0
const COLUMNS: int = 3
const REFRESH_MS: int = 500
const GRAPH_H: float = 70.0
## The graph's top, and its lines at 60 and 30 frames a second.
const GRAPH_MS: float = 50.0
const GOOD_MS: float = 1000.0 / 60.0
const SLOW_MS: float = 1000.0 / 30.0
const TURN: float = PI / 4.0
const RING_PX: float = 22.0
const SUPPLY_GIFT: float = 50.0
const PART_NAMES: Dictionary[StringName, String] = {
	&"cards+orders": "手牌與命令", &"armies+leaders": "將領", &"card units": "卡牌單位", &"soldier world": "士兵與載具",
	&"objects+points": "物件與據點", &"supply": "補給", &"influence": "控制區", &"battle": "戰況", &"vision": "視野", &"fire+end": "開火與結算",
}
const STAT_NAMES: Array[String] = ["火力", "射程", "速度"]

var perf: PerfLog = PerfLog.new()
## The AIs give no orders (main.gd leaves them out).
var ai_stopped: bool = false

var _sim: Simulation
var _tools: DevTools
var _selection: SelectionController
var _view: WorldView
var _cell_px: float = 1.0
var _tab: Tab = Tab.PERF
var _shelf: Shelf = Shelf.INFANTRY
var _side: int = GameMap.Side.ENEMY
## What the next clicks put down: a unit type or object id, or a Works.Type.
var _item: Variant = null
var _blueprints: bool = false
## Id of what is being changed, 0 for none, and whether the next click moves it.
var _target: int = 0
var _moving: bool = false
## The release belonging to a press used here.
var _swallow: int = 0
var _drag_from: Vector2 = Vector2.INF
var _read_ms: int = 0

var _tabs: Array[Button] = []
var _page: VBoxContainer
var _note: Label
var _numbers: Label
var _graph: Control
var _ring: Control
var _see_all: CheckBox
var _stop_ai: CheckBox
var _strength: HSlider


func setup(sim: Simulation, selection: SelectionController, view: WorldView, cell_px: int) -> void:
	_sim = sim
	_tools = DevTools.new(sim)
	_selection = selection
	_view = view
	_cell_px = cell_px


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.UNKNOWN, 1))
	_ring = Control.new()
	_ring.top_level = true
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head: Label = Label.new()
	head.text = "除錯面板（拖曳移動，F12 關閉）"
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	head.add_theme_color_override("font_color", UiTheme.UNKNOWN)
	head.gui_input.connect(_on_head_input)
	box.add_child(head)
	var world: HBoxContainer = HBoxContainer.new()
	box.add_child(world)
	_see_all = FormRows.check(world, "全圖視野", false, func(on: bool) -> void: see_all_changed.emit(on))
	_stop_ai = FormRows.check(world, "暫停 AI", false, func(on: bool) -> void: ai_stopped = on)
	FormRows.button(world, "補給 +%d" % int(SUPPLY_GIFT), func() -> void:
		_tools.give_supply(GameMap.Side.PLAYER, SUPPLY_GIFT)
		edited.emit()).tooltip_text = "給%s，最多到補給上限" % SideNames.of(GameMap.Side.PLAYER)
	var bar: HBoxContainer = HBoxContainer.new()
	box.add_child(bar)
	for t: int in TAB_NAMES.size():
		_tabs.append(_toggle(bar, TAB_NAMES[t], false, func() -> void: show_tab(t as Tab)))
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 4)
	box.add_child(_page)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_note.custom_minimum_size.x = WIDTH - 12.0
	_note.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(_note)


func toggle() -> void:
	visible = not visible
	_sim.profile = visible
	perf.clear()
	_clear_parts()
	if visible:
		show_tab(_tab)
	else:
		disarm()


## Developer mode was switched off: the match goes on as for any player.
func shut_down() -> void:
	if visible:
		toggle()
	_see_all.button_pressed = false
	_stop_ai.button_pressed = false


## Whether the next click on the map belongs to the panel.
func armed() -> bool:
	return visible and (_moving or _item != null)


## Puts down what is in hand; false when there was nothing.
func disarm() -> bool:
	if not armed() and not _moving and _item == null:
		return false
	_moving = false
	_item = null
	if visible:
		show_tab(_tab)
	return true


func show_tab(tab: Tab) -> void:
	if tab != _tab:
		_item = null
		_moving = false
	_tab = tab
	for i: int in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == tab)
	for c: Node in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	_numbers = null
	_graph = null
	_strength = null
	_note.text = ""
	match tab:
		Tab.PERF:
			_build_perf()
		Tab.PLACE:
			_build_place()
		Tab.ADJUST:
			_build_adjust()
	# Once the wrapped note knows its height.
	reset_size.call_deferred()


# --- Performance --------------------------------------------------------------

func _build_perf() -> void:
	_graph = Control.new()
	_graph.custom_minimum_size.y = GRAPH_H
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph.draw.connect(_draw_graph)
	_page.add_child(_graph)
	_numbers = Label.new()
	_page.add_child(_numbers)
	_note.text = "圖：最近 %d 幀每幀的時間，綠線 60 FPS，黃線 30 FPS" % PerfLog.FRAMES
	_read_perf()


func _draw_graph() -> void:
	var box: Vector2 = _graph.size
	_graph.draw_rect(Rect2(Vector2.ZERO, box), UiTheme.GRAPHITE_LIGHT)
	var w: float = box.x / PerfLog.FRAMES
	for i: int in perf.frames.size():
		var ms: float = perf.frames[i]
		var h: float = minf(ms / GRAPH_MS, 1.0) * box.y
		var col: Color = UiTheme.GOOD if ms <= GOOD_MS * 1.1 else (UiTheme.UNKNOWN if ms <= SLOW_MS * 1.1 else UiTheme.BAD)
		_graph.draw_rect(Rect2(i * w, box.y - h, maxf(w, 1.0), h), col)
	for line: Array in [[GOOD_MS, UiTheme.GOOD], [SLOW_MS, UiTheme.UNKNOWN]]:
		var y: float = box.y * (1.0 - float(line[0]) / GRAPH_MS)
		_graph.draw_line(Vector2(0.0, y), Vector2(box.x, y), Color(line[1], 0.6), 1.0)


func _read_perf() -> void:
	_read_ms = Time.get_ticks_msec()
	_numbers.text = "\n".join(perf_lines())
	_clear_parts()


## The numbers, one line each.
func perf_lines() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var mean: float = PerfLog.average(perf.frames)
	out.append("%d FPS｜每幀平均 %.1f ms，最慢 %.1f ms" % [roundi(1000.0 / mean) if mean > 0.0 else 0, mean, PerfLog.worst(perf.frames)])
	out.append("模擬每步平均 %.1f ms，最慢 %.1f ms（上限 %d ms）" % [PerfLog.average(perf.steps), PerfLog.worst(perf.steps), roundi(Simulation.TICK_SEC * 1000.0)])
	out.append("AI 每步平均 %.1f ms，最慢 %.1f ms" % [PerfLog.average(perf.ai), PerfLog.worst(perf.ai)])
	var parts: Array[Array] = []
	var ticks: int = maxi(1, _sim.tick - _parts_from)
	for p: StringName in _sim.profile_us:
		parts.append([_sim.profile_us[p] / 1000.0 / ticks, PART_NAMES.get(p, String(p))])
	parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for p: Array in parts.slice(0, 4):
		out.append("　%s %.1f ms" % [p[1], p[0]])
	out.append("繪製呼叫 %d｜三角形 %.1f 萬" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 10000.0])
	out.append("顯示記憶體 %d MB｜節點 %d" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	for side: int in 2:
		var men: int = 0
		for sq: Squad in _sim.squads_of(side):
			men += sq.alive_count()
		out.append("%s：班 %d、士兵 %d、車輛 %d" % [SideNames.of(side), _sim.squads_of(side).size(), men, _sim.vehicles_of(side).size()])
	return out


## The tick from which the simulation's parts are being timed.
var _parts_from: int = 0


func _clear_parts() -> void:
	_sim.profile_us.clear()
	_sim.profile_worst_us.clear()
	_parts_from = _sim.tick


# --- Putting things down --------------------------------------------------------

func _build_place() -> void:
	var sides: HBoxContainer = HBoxContainer.new()
	_page.add_child(sides)
	for s: int in 2:
		var b: Button = _toggle(sides, SideNames.of(s), s == _side, func() -> void:
			_side = s
			show_tab(Tab.PLACE))
		b.add_theme_color_override("font_pressed_color", UiTheme.side_color(s))
	var shelves: HBoxContainer = HBoxContainer.new()
	_page.add_child(shelves)
	for k: int in SHELF_NAMES.size():
		_toggle(shelves, SHELF_NAMES[k], k == _shelf, func() -> void:
			_shelf = k as Shelf
			_item = null
			show_tab(Tab.PLACE))
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	_page.add_child(grid)
	for row: Array in shelf_items(_shelf):
		var b: Button = _toggle(grid, row[1], is_same(_item, row[0]) or _item == row[0], func() -> void:
			_item = null if _item == row[0] else row[0]
			show_tab(Tab.PLACE))
		b.add_theme_font_size_override("font_size", 13)
		b.clip_text = true
		b.tooltip_text = row[1]
	if _shelf == Shelf.OBJECTS:
		FormRows.check(_page, "只放藍圖（要步兵來蓋）", _blueprints, func(on: bool) -> void: _blueprints = on)
	_note.text = "選一種，再點地圖放下，可以連點；右鍵或 Esc 取消。" if _item == null else "點地圖放下，右鍵或 Esc 取消。"


## [what, name] of everything on `shelf`.
static func shelf_items(shelf: Shelf) -> Array[Array]:
	var out: Array[Array] = []
	match shelf:
		Shelf.INFANTRY, Shelf.VEHICLES:
			for id: StringName in BattleSetup.unit_ids():
				var t: UnitType = UnitType.of(id)
				if t.vehicle == (shelf == Shelf.VEHICLES):
					out.append([id, t.display_name])
		Shelf.OBJECTS:
			for id: StringName in FieldObject.ids():
				out.append([id, FieldObject.display_name(id)])
		Shelf.WORKS:
			for kind: int in DevTools.WORKS + ([Works.Type.NONE] as Array[Works.Type]):
				out.append([kind, DevTools.WORKS_NAMES[kind]])
	return out


## Puts what is in hand on `cell`; false where it cannot go.
func place_at(cell: Vector2i) -> bool:
	var done: bool = false
	match _shelf:
		Shelf.INFANTRY, Shelf.VEHICLES:
			done = _tools.place_unit(_item, _side, cell) != null
		Shelf.OBJECTS:
			done = _tools.place_object(_item, _side, cell, _blueprints) != null
		Shelf.WORKS:
			done = _tools.place_works(_item, cell)
	_note.text = "已放在 (%d, %d)，可以繼續點。右鍵或 Esc 取消。" % [cell.x, cell.y] if done else "這裡放不下。"
	if done:
		edited.emit()
	return done


# --- Changing what is there -----------------------------------------------------

func _build_adjust() -> void:
	var e: GroupUnit = _sim.any_unit(_target) if _target != 0 else null
	if e == null or not e.is_alive():
		_target = 0
		_note.text = "點地圖上的單位或物件（兩邊都可以），在這裡調整。看不到的敵人先開「全圖視野」。"
		return
	var name_line: Label = FormRows.title(_page, "%s｜%s" % [SideNames.of(e.side), e.type.display_name])
	name_line.add_theme_color_override("font_color", UiTheme.side_color(e.side))
	_strength = FormRows.slider(_page, "人數" if e is Squad else "血量", 5, 100, 5, _tools.strength(e) * 100.0,
		func(v: float) -> String: return "%d%%" % roundi(v), func(v: float) -> void: _change(func(u: GroupUnit) -> void: _tools.set_strength(u, v / 100.0)))
	for s: int in STAT_NAMES.size():
		if s == DevTools.Stat.SPEED and e is SimUnit or s != DevTools.Stat.SPEED and not _has_gun(e):
			continue
		FormRows.slider(_page, STAT_NAMES[s], 0.25, 5.0, 0.25, _tools.tuned(e, s as DevTools.Stat),
			func(v: float) -> String: return "×%.2f" % v, func(v: float) -> void: _change(func(u: GroupUnit) -> void: _tools.tune(u, s as DevTools.Stat, v)))
	if _tools.has_armour(e):
		FormRows.slider(_page, "裝甲", 0, 40, 1, _tools.armour(e),
			func(v: float) -> String: return "%d" % roundi(v), func(v: float) -> void: _change(func(u: GroupUnit) -> void: _tools.set_armour(u, roundi(v))))
	var buttons: HFlowContainer = HFlowContainer.new()
	_page.add_child(buttons)
	if _tools.can_move(e):
		_toggle(buttons, "移動", _moving, func() -> void:
			_moving = not _moving
			show_tab(Tab.ADJUST))
		if e is not SimUnit:
			FormRows.button(buttons, "左轉", func() -> void: _change(func(u: GroupUnit) -> void: _tools.turn(u, -TURN)))
			FormRows.button(buttons, "右轉", func() -> void: _change(func(u: GroupUnit) -> void: _tools.turn(u, TURN)))
	if e is SimUnit and (e as SimUnit).is_blueprint():
		FormRows.button(buttons, "完工", func() -> void:
			_change(func(u: GroupUnit) -> void: ObjectWorks.finish(_sim, u as SimUnit))
			show_tab(Tab.ADJUST))
	FormRows.button(buttons, "擊毀", func() -> void:
		_change(func(u: GroupUnit) -> void: _tools.destroy(u))
		pick(null))
	if e.type.id != &"hq":
		FormRows.button(buttons, "移除", func() -> void:
			_change(func(u: GroupUnit) -> void: _tools.remove(u))
			pick(null))
	_note.text = "點地圖上要移到的地方，右鍵或 Esc 取消。" if _moving else "載具會整班一起調整。擊毀算損失，移除不算。"


static func _has_gun(e: GroupUnit) -> bool:
	return (e as CombatVehicle).is_armed() if e is CombatVehicle else (e is Squad or e.type.weapon != null)


## Changes `e` from now on (null: nothing).
func pick(e: GroupUnit) -> void:
	_target = e.id if e != null else 0
	_moving = false
	show_tab(Tab.ADJUST)


## Moves what is being changed to `cell`; false when it cannot go there.
func move_to(cell: Vector2i) -> bool:
	var e: GroupUnit = _sim.any_unit(_target)
	var there: GroupUnit = _tools.move(e, cell) if e != null else null
	if there == null:
		_note.text = "不能移到這裡。"
		return false
	pick(there)
	edited.emit()
	return true


## Runs `what` (Callable (GroupUnit)) on what is being changed, if it is still there.
func _change(what: Callable) -> void:
	var e: GroupUnit = _sim.any_unit(_target)
	if e == null or not e.is_alive():
		pick(null)
		return
	what.call(e)
	edited.emit()


# --- Input and picture ------------------------------------------------------------

func _input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not visible:
		return
	if not mb.pressed:
		if mb.button_index == _swallow:
			_swallow = 0
			get_viewport().set_input_as_handled()
		return
	if get_viewport().gui_get_hovered_control() != null or Input.is_physical_key_pressed(KEY_SPACE):
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and armed():
		disarm()
	elif mb.button_index == MOUSE_BUTTON_LEFT and armed():
		var cell: Vector2i = Vector2i((_view.screen_to_world(mb.position) / _cell_px).floor())
		if _moving:
			move_to(cell)
		else:
			place_at(cell)
	else:
		if mb.button_index == MOUSE_BUTTON_LEFT and _tab == Tab.ADJUST:
			# The click selects as well, as it always does.
			var hit: GroupUnit = _selection.any_at(mb.position)
			if hit != null:
				pick(hit)
		return
	_swallow = mb.button_index
	get_viewport().set_input_as_handled()


func _on_head_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_drag_from = get_global_mouse_position() - position if mb.pressed else Vector2.INF
	elif event is InputEventMouseMotion and _drag_from.is_finite():
		position = (get_global_mouse_position() - _drag_from).clamp(Vector2.ZERO, get_viewport_rect().size - Vector2(80.0, 30.0))


func _process(_delta: float) -> void:
	if not visible:
		return
	_ring.queue_redraw()
	if _tab == Tab.PERF:
		_graph.queue_redraw()
		if Time.get_ticks_msec() - _read_ms >= REFRESH_MS:
			_read_perf()
	elif _tab == Tab.ADJUST and _target != 0:
		var e: GroupUnit = _sim.any_unit(_target)
		if e == null or not e.is_alive():
			pick(null)


func _draw_ring() -> void:
	var e: GroupUnit = _sim.any_unit(_target) if _tab == Tab.ADJUST and _target != 0 else null
	if e == null:
		return
	for m: GroupUnit in _tools.members(e):
		var at: Vector2 = Vector2((m as SimUnit).pos) / float(Simulation.SUBCELL) if m is SimUnit else _sim.world_cells(m)
		_ring.draw_arc(_view.world_to_screen(at * _cell_px), RING_PX, 0.0, TAU, 32, UiTheme.UNKNOWN, 2.0, true)


func _toggle(parent: Control, text: String, on: bool, pressed: Callable) -> Button:
	var b: Button = FormRows.button(parent, text, pressed)
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b
