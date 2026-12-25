class_name WatchHud
extends Control
## What somebody watching two AIs gets instead of a hand and orders: both
## sides' status in the top corners and one bar at the bottom with whose
## eyes to use, the clock (pause and speed) and a button that jumps from
## fight to fight. Built in code; it only sends signals.

signal view_picked(side: int)
signal pause_pressed
signal speed_picked(index: int)
signal next_fight_pressed

## Whose eyes, in button order; keys 1 to 3.
const VIEWS: Array[int] = [Viewer.ALL, GameMap.Side.PLAYER, GameMap.Side.ENEMY]
const VIEW_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3]
const MARGIN: float = 12.0
## Troops in contact this near each other are one fight (cells).
const FIGHT_CELLS: float = 14.0

var status: Array[SideStatus] = []

var _views: Array[Button] = []
var _speeds: Array[Button] = []
var _pause: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## `speeds`: the game speeds to offer; `levels`: each AI's difficulty in words.
func setup(sim: Simulation, levels: Array[String], speeds: Array[float]) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: int in 2:
		var s: SideStatus = SideStatus.new()
		add_child(s)
		s.setup(sim, side, levels[side])
		var left: bool = side == GameMap.Side.PLAYER
		s.set_anchors_preset(Control.PRESET_TOP_LEFT if left else Control.PRESET_TOP_RIGHT)
		s.offset_left = MARGIN if left else -MARGIN - SideStatus.PANEL_SIZE.x
		s.offset_right = s.offset_left + SideStatus.PANEL_SIZE.x
		s.offset_top = MARGIN
		s.offset_bottom = MARGIN + SideStatus.PANEL_SIZE.y
		status.append(s)
	var bar: PanelContainer = PanelContainer.new()
	bar.theme_type_variation = &"HudBox"
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_top = -MARGIN
	bar.offset_bottom = -MARGIN
	add_child(bar)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)
	_caption(row, "視野")
	var eyes: ButtonGroup = ButtonGroup.new()
	for i: int in VIEWS.size():
		var name_text: String = "全部" if VIEWS[i] == Viewer.ALL else SideNames.COLOURS[VIEWS[i]]
		var edge: Color = UiTheme.TEXT if VIEWS[i] == Viewer.ALL else UiTheme.side_color(VIEWS[i])
		var b: Button = _button(row, "%d %s" % [i + 1, name_text], func() -> void: view_picked.emit(VIEWS[i]), edge)
		b.button_group = eyes
		b.tooltip_text = "看得到雙方所有部隊" if VIEWS[i] == Viewer.ALL else "只看%s看得到的，並顯示它的將領命令與戰報" % name_text
		_views.append(b)
	_caption(row, "　速度")
	_pause = _button(row, "暫停 P", pause_pressed.emit, UiTheme.UNKNOWN)
	var rates: ButtonGroup = ButtonGroup.new()
	for i: int in speeds.size():
		var b: Button = _button(row, "%s×" % String.num(speeds[i]), func() -> void: speed_picked.emit(i), UiTheme.TEXT)
		b.button_group = rates
		b.custom_minimum_size.x = 52.0
		_speeds.append(b)
	_caption(row, "　")
	var jump: Button = _button(row, "下一處交火 J", next_fight_pressed.emit, UiTheme.TEXT)
	jump.toggle_mode = false


func show_view(side: int) -> void:
	for i: int in VIEWS.size():
		_views[i].set_pressed_no_signal(VIEWS[i] == side)


func show_clock(paused: bool, speed_index: int) -> void:
	_pause.set_pressed_no_signal(paused)
	for i: int in _speeds.size():
		_speeds[i].set_pressed_no_signal(i == speed_index)


## The words on the lit buttons, left to right.
func shown() -> Array[String]:
	var out: Array[String] = []
	for b: Button in _views + [_pause] as Array[Button] + _speeds:
		if b.button_pressed:
			out.append(b.text)
	return out


## Middles (cells) of the fights going on, the biggest first.
static func fights(sim: Simulation) -> Array[Vector2]:
	var at: Array[Vector2] = []
	for side: int in 2:
		for sq: Squad in sim.squads_of(side):
			if sq.in_contact and sq.riding == null:
				at.append(sim.world_cells(sq))
		for v: CombatVehicle in sim.vehicles_of(side):
			if v.in_contact and not v.dead:
				at.append(sim.world_cells(v))
	return clusters(at)


## Groups points within FIGHT_CELLS of one with the most neighbours, over and
## over; the middle of each group, the biggest first.
static func clusters(points: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var left: Array[Vector2] = points.duplicate()
	while not left.is_empty():
		var best: Array[Vector2] = []
		for p: Vector2 in left:
			var near: Array[Vector2] = left.filter(func(q: Vector2) -> bool: return q.distance_to(p) <= FIGHT_CELLS)
			if near.size() > best.size():
				best = near
		var sum: Vector2 = Vector2.ZERO
		for p: Vector2 in best:
			sum += p
			left.erase(p)
		out.append(sum / best.size())
	return out


func _button(parent: Control, text: String, action: Callable, edge: Color) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(76, 36)
	var on: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT, edge, 2)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.pressed.connect(func() -> void: action.call())
	parent.add_child(b)
	return b


static func _caption(parent: Control, text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.theme_type_variation = &"Dim"
	parent.add_child(l)
