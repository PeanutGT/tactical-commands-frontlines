class_name SetupController
extends Control
## The mouse and keys of the pre-battle deployment (BattleSetup), over
## whichever view shows. From the panel: drag a unit type onto the map, or
## click it and then the map as often as wanted; holding the button and
## pulling sets which way it faces. On the map: drag one of your units to move
## it (all selected ones together when it is among them), back onto the panel
## to take it back; right-drag turns the selection; right-click takes a unit
## back; Delete takes back the selection; the wheel turns what is being
## dragged; Ctrl+Z undoes. Where everything will stand is drawn on the ground
## beforehand, green or red. Everything else (clicks and boxes to select, the
## camera) is left to SelectionController and the cameras.

## Something was placed, moved or taken back.
signal changed

enum Drag { NONE, NEW, PLACE, MOVE, TURN }

const OK: Color = Color(0.5, 1.0, 0.4)
const BAD: Color = Color(1.0, 0.35, 0.3)
const DRAG_PX: float = SelectionController.DRAG_THRESHOLD
## Pulled this far, a unit being placed or turned faces that way.
const TURN_PX: float = 18.0
const WHEEL_TURN: float = PI / 12.0
const UNDO_STEPS: int = 50
## Size on the ground of a squad's and a vehicle's place, and of the arrow
## showing which way a card faces, metres.
const SQUAD_RING_M: float = 13.0
const CAR_RING_M: float = 9.0
const ARROW_M: float = 34.0
const NO_PLACE: String = "這裡不能放：要在藍色補給範圍內的空地"

var side: int = GameMap.Side.PLAYER
var active: bool = false

var _sim: Simulation
var _panel: SetupPanel
var _selection: SelectionController
var _view: WorldView
var _cell_px: float = 1.0
var _drag: Drag = Drag.NONE
## The button held is this one; it has gone far enough to be a drag.
var _button: int = 0
var _pulled: bool = false
var _double: bool = false
var _from: Vector2 = Vector2.ZERO
var _mouse: Vector2 = Vector2.ZERO
## Unit type and group being placed by this drag.
var _entry: Array = []
var _cards: PackedInt32Array = PackedInt32Array()
var _turn: float = 0.0
## The way new units face.
var _facing: Vector2 = Vector2.RIGHT
var _spots: Array[SetupMoves.Spot] = []
## What _spots was worked out for.
var _spots_key: Array = []
var _undo: Array = []


func start(sim: Simulation, panel: SetupPanel, selection: SelectionController, view: WorldView, cell_px: int) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sim = sim
	_panel = panel
	_selection = selection
	_view = view
	_cell_px = cell_px
	_facing = SetupMoves.front(sim, side)
	_undo.clear()
	_end_drag()
	active = true
	visible = true


func finish() -> void:
	_end_drag()
	active = false
	visible = false


# --- Buttons of the panel ------------------------------------------------------

func auto() -> void:
	var before: Array = SetupMoves.layout(_sim, side)
	var had: PackedInt32Array = SetupMoves.all_cards(_sim, side)
	BattleSetup.auto(_sim, side, randi())
	var fresh: PackedInt32Array = PackedInt32Array()
	for id: int in SetupMoves.all_cards(_sim, side):
		if not had.has(id):
			fresh.append(id)
	SetupMoves.apply(_sim, side, _placed(SetupMoves.plan(_sim, side, fresh, Vector2i.ZERO, 0.0, _facing)))
	_done(before)


func clear_all() -> void:
	_take_back(SetupMoves.all_cards(_sim, side))


func undo() -> void:
	if _undo.is_empty():
		return
	_end_drag()
	var last: Array[SetupMoves.Spot] = []
	last.assign(_undo.pop_back())
	SetupMoves.restore(_sim, side, last)
	_refresh()


func can_undo() -> bool:
	return not _undo.is_empty()


# --- Input -------------------------------------------------------------------

## Esc: drops what is being dragged, else the picked unit type; false when
## there was neither.
func cancel() -> bool:
	if _drag != Drag.NONE:
		_end_drag()
	elif not _panel.picked.is_empty():
		_panel.clear_pick()
	else:
		return false
	return true


## Pointer for the mouse at `screen`, or -1 to leave it to the selection.
func cursor_mode(screen: Vector2) -> int:
	if not _spots.is_empty():
		return Cursors.Mode.CARD if _all_ok() and refusal() == "" else Cursors.Mode.CARD_BAD
	if _selection.busy():
		return -1
	return Cursors.Mode.SELECT if _selection.own_at(screen) != null else Cursors.Mode.NORMAL


func _input(event: InputEvent) -> void:
	if not active:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_mouse = motion.position
		if _drag != Drag.NONE:
			_pulled = _pulled or _mouse.distance_to(_from) >= DRAG_PX
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null:
		return
	_mouse = mb.position
	if _drag != Drag.NONE:
		if _on_drag_button(mb):
			get_viewport().set_input_as_handled()
	elif mb.pressed and _on_press(mb):
		_button = mb.button_index
		_from = mb.position
		_pulled = false
		_turn = 0.0
		get_viewport().set_input_as_handled()


## A button or the wheel while something is being dragged; true when used.
func _on_drag_button(mb: InputEventMouseButton) -> bool:
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if mb.pressed:
			_turn += WHEEL_TURN * (-1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
		return true
	if mb.button_index == _button:
		if not mb.pressed:
			_drop(mb)
		return true
	if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_end_drag()
		return true
	return false


## True when the press starts something here.
func _on_press(mb: InputEventMouseButton) -> bool:
	var over: Control = get_viewport().gui_get_hovered_control()
	if over != null:
		_entry = _panel.entry_of(over) if mb.button_index == MOUSE_BUTTON_LEFT else []
		if not _entry.is_empty():
			_drag = Drag.NEW
		return not _entry.is_empty()
	var picking: bool = not _panel.picked.is_empty()
	if Input.is_physical_key_pressed(KEY_SPACE) or (_selection.busy() and not picking):
		return false
	if mb.button_index == MOUSE_BUTTON_LEFT and picking:
		_entry = _panel.picked.duplicate()
		_drag = Drag.PLACE
		return true
	if mb.button_index == MOUSE_BUTTON_RIGHT and picking:
		_panel.clear_pick()
		get_viewport().set_input_as_handled()
		return false
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return false
	var own: GroupUnit = _selection.own_at(mb.position)
	if mb.button_index == MOUSE_BUTTON_LEFT and own == null:
		return false
	_drag = Drag.MOVE if mb.button_index == MOUSE_BUTTON_LEFT else Drag.TURN
	_double = mb.double_click
	var picked: PackedInt32Array = _selection.selected_ids()
	_cards = SetupMoves.cards(_sim, side, picked if own == null or picked.has(own.id) else PackedInt32Array([own.id]))
	return true


## The button came up: does what the drag was for.
func _drop(mb: InputEventMouseButton) -> void:
	var kind: Drag = _drag
	var over: Control = get_viewport().gui_get_hovered_control()
	if kind == Drag.NEW and not _pulled:
		_panel.toggle(_entry)
	elif kind == Drag.MOVE and not _pulled:
		_selection.click(mb.position, mb.shift_pressed, _double)
	elif kind == Drag.TURN and not _pulled:
		var own: GroupUnit = _selection.own_at(mb.position)
		if own != null:
			_take_back(PackedInt32Array([own.id]))
	elif kind == Drag.MOVE and over != null:
		if over == _panel or _panel.is_ancestor_of(over):
			_take_back(_cards)
	elif over == null or kind == Drag.TURN or kind == Drag.PLACE:
		_work_out()
		_commit(kind)
	_end_drag()


func _commit(kind: Drag) -> void:
	if _spots.is_empty():
		return
	var why: String = refusal()
	if why != "" or not _all_ok():
		_panel.flash(why if why != "" else NO_PLACE)
		return
	var before: Array = SetupMoves.layout(_sim, side)
	if kind == Drag.NEW or kind == Drag.PLACE:
		SetupMoves.place(_sim, side, _spots[0])
	else:
		SetupMoves.apply(_sim, side, _spots)
		_selection.select_ids(_member_ids(_cards))
	_done(before)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not active or key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_DELETE:
		_take_back(SetupMoves.cards(_sim, side, _selection.selected_ids()))
	elif key.physical_keycode == KEY_Z and key.is_command_or_control_pressed():
		undo()
	else:
		return
	get_viewport().set_input_as_handled()


func _take_back(ids: PackedInt32Array) -> void:
	if ids.is_empty():
		return
	var before: Array = SetupMoves.layout(_sim, side)
	for id: int in ids:
		BattleSetup.remove(_sim, side, id)
	_end_drag()
	_done(before)


func _done(before: Array) -> void:
	_undo.append(before)
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()
	_refresh()


func _refresh() -> void:
	_spots_key = []
	_selection.prune_dead()
	changed.emit()


func _end_drag() -> void:
	_drag = Drag.NONE
	_button = 0
	_pulled = false
	_cards = PackedInt32Array()
	_entry = []
	_spots = []
	_spots_key = []


# --- Where things will stand ---------------------------------------------------

## Why the unit type being placed cannot come in wherever it goes ("" when it can).
func refusal() -> String:
	var e: Array = _entry if not _entry.is_empty() else _panel.picked
	if _drag == Drag.MOVE or _drag == Drag.TURN or e.is_empty():
		return ""
	var r: BattleSetup.Result = BattleSetup.check(_sim, side, e[0], e[1], SetupMoves.NONE)
	return "" if r == BattleSetup.Result.BAD_PLACE else SetupPanel.refused_text(r)


## Switching to another window drops the drag; its button may come up there.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _drag != Drag.NONE:
		_end_drag()


func _process(_delta: float) -> void:
	if not active:
		return
	_work_out()
	queue_redraw()


## Works out _spots for the mouse as it is now.
func _work_out() -> void:
	var over: bool = get_viewport().gui_get_hovered_control() != null
	var here: Vector2i = _cell_at(_mouse)
	var key: Array = [_drag, _pulled, here, _turn, over, _panel.picked]
	if _drag == Drag.TURN or _drag == Drag.PLACE:
		key.append(_mouse)
	if key == _spots_key:
		return
	_spots_key = key.duplicate(true)
	_spots = []
	match _drag:
		Drag.NONE:
			if not over and not _panel.picked.is_empty() and _sim.map.in_bounds(here):
				_spots = [SetupMoves.plan_new(_sim, side, _panel.picked[0], _panel.picked[1], here, _facing)]
		Drag.NEW:
			if _pulled and not over:
				_spots = [SetupMoves.plan_new(_sim, side, _entry[0], _entry[1], here, _facing.rotated(_turn))]
		Drag.PLACE:
			var way: Vector2 = _way()
			_spots = [SetupMoves.plan_new(_sim, side, _entry[0], _entry[1], _cell_at(_from), (way if way != Vector2.ZERO else _facing).rotated(_turn))]
		Drag.MOVE:
			if _pulled and not over:
				_spots = SetupMoves.plan(_sim, side, _cards, here - _cell_at(_from), _turn)
		Drag.TURN:
			if _pulled and _way() != Vector2.ZERO:
				_spots = SetupMoves.plan(_sim, side, _cards, Vector2i.ZERO, 0.0, _way().rotated(_turn))


## The way the mouse was pulled, on the ground; zero when hardly at all.
func _way() -> Vector2:
	if _mouse.distance_to(_from) < TURN_PX:
		return Vector2.ZERO
	return (_view.screen_to_world(_mouse) - _view.screen_to_world(_from)).normalized()


func _all_ok() -> bool:
	return _spots.all(func(s: SetupMoves.Spot) -> bool: return s.cell != SetupMoves.NONE)


func _cell_at(screen: Vector2) -> Vector2i:
	return Vector2i((_view.screen_to_world(screen) / _cell_px).floor())


func _member_ids(cards: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for id: int in cards:
		for m: GroupUnit in SetupMoves.members(_sim, id):
			out.append(m.id)
	return out


static func _placed(spots: Array[SetupMoves.Spot]) -> Array[SetupMoves.Spot]:
	return spots.filter(func(s: SetupMoves.Spot) -> bool: return s.cell != SetupMoves.NONE)


# --- Drawing -------------------------------------------------------------------

func _draw() -> void:
	if not active:
		return
	if _spots.is_empty():
		for id: int in SetupMoves.cards(_sim, side, _selection.selected_ids()):
			var s: SetupMoves.Spot = SetupMoves.spot_of(_sim, id)
			_draw_arrow(s.cell, s.facing, Color(UiTheme.TEXT, 0.8))
		return
	var why: String = refusal()
	for s: SetupMoves.Spot in _spots:
		var good: bool = s.cell != SetupMoves.NONE and why == ""
		var cell: Vector2i = s.cell
		if cell == SetupMoves.NONE:
			cell = _cell_at(_from if _drag == Drag.PLACE else _mouse)
			if s.id != 0:
				cell = SetupMoves.spot_of(_sim, s.id).cell + (_cell_at(_mouse) - _cell_at(_from) if _drag == Drag.MOVE else Vector2i.ZERO)
		var c: Color = OK if good else BAD
		var ring: float = CAR_RING_M if Simulation.is_section_card(s.unit_type) else SQUAD_RING_M
		for p: Vector2 in SetupMoves.footprint(_sim, s.unit_type, cell, s.facing):
			_draw_ring(p, ring, c)
		_draw_arrow(cell, s.facing, c)
		var at: Vector2 = _screen_m(_middle(cell))
		if s.id != 0 and _drag == Drag.MOVE:
			draw_dashed_line(_screen_m(_middle(SetupMoves.spot_of(_sim, s.id).cell)), at, Color(c, 0.7), 2.0, 8.0)
		UnitSymbol.draw(self, at - Vector2(0, 26), 16.0, s.unit_type, side)
	if why == "" and not _all_ok():
		why = NO_PLACE
	if why != "":
		var at: Vector2 = _mouse + Vector2(20, 28)
		draw_string_outline(ThemeDB.fallback_font, at, why, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(0, 0, 0, 0.85))
		draw_string(ThemeDB.fallback_font, at, why, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BAD.lightened(0.3))


func _middle(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * _sim.map.config.meters_per_cell


func _screen_m(at_m: Vector2) -> Vector2:
	return _view.world_to_screen(at_m / _sim.map.config.meters_per_cell * _cell_px)


func _draw_ring(at_m: Vector2, radius_m: float, c: Color) -> void:
	var line: PackedVector2Array = PackedVector2Array()
	for i: int in 20:
		line.append(_screen_m(at_m + Vector2.from_angle(TAU * i / 20.0) * radius_m))
	draw_colored_polygon(line, Color(c, 0.3))
	line.append(line[0])
	draw_polyline(line, c, 2.0, true)


func _draw_arrow(cell: Vector2i, facing: Vector2, c: Color) -> void:
	var from: Vector2 = _screen_m(_middle(cell))
	var tip: Vector2 = _screen_m(_middle(cell) + facing * ARROW_M)
	var ahead: Vector2 = (tip - from).normalized()
	tip = from + ahead * maxf(from.distance_to(tip), 30.0)
	draw_line(from, tip, c, 3.0, true)
	draw_colored_polygon(PackedVector2Array([tip + ahead * 10.0, tip + ahead.orthogonal() * 6.0, tip - ahead.orthogonal() * 6.0]), c)
