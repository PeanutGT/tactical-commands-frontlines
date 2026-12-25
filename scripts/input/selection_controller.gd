class_name SelectionController
extends Node2D
## PC unit control (section 3): left-click selects the squad or vehicle
## section (again: the one soldier or vehicle, then its general's whole
## group), left-drag box-selects,
## Shift adds, right-click moves (dragged: the selection lines up along the
## drag, facing its left-hand side; or attacks the enemy under the cursor),
## Ctrl+right-click force-attacks any unit, right-click on an own transport
## boards the selected infantry. Keys (section 12, listed in Hotkeys):
## 1–5 select a general's group and make it the current one (twice quickly
## also centres the camera; Ctrl puts the selection in that group, Shift
## adds the group to the selection), 0 selects the idle units (Ctrl+0 takes
## the selection out of its group), 6–9 are the player's own control groups
## (Ctrl stores, Shift adds), Tab moves on to the next general. Z / X / C /
## V / B give a general's order (攻擊 / 防守 / 掩護 / 迂迴 / 待命) to the
## selection's group, or the current general when the selection is not all
## in one group; every order but 待命 then waits for a left click on the map
## as its target (right-click or Esc calls it off). H hands group members
## back to their general (section 6) and toggles hold position for the
## rest. F5–F7 make that skill card the active one (section 7; switching
## takes 15 s) and get it ready; Space then fires it: at once for the
## selection's group (or the current general's), or after a left click on
## the map for a skill aimed at a place (right-click or Esc calls it off). K
## stops, R retreats, U unloads, Q then a click attack-moves there,
## Shift+right-click (or Shift with Q) queues the move after the current
## ones, E cycles the fire stance (free / return fire / hold fire),
## Alt+right-click sends the selection forward as one attack arrow. Formation
## shapes, infantry's bridge / wire job and field works also have
## buttons (do_action): T with infantry selected: drag a line with the left
## button to dig a trench along it; a field object's button (FieldObject),
## then a click on its place, has the nearest two selected squads build it
## for its supply cost (right-click or Esc calls it off, Shift places more).
## Double-click selects every own unit of that type on screen; Ctrl+A
## selects all. HQs and supply trucks cannot be selected. Orders go to the simulation as
## commands; selection itself is presentation and never enters the sim.

signal selection_changed(count: int)
## A short note for the player about an order (some units cannot hurt the target).
signal order_note(text: String)
## An order went out from a mouse click (for the acknowledgement sound).
signal ordered
## Ask the camera to centre on a world point (double-tapped control group).
signal focus_requested(world: Vector2)
## 1–5, Tab or the group bar made general `group` the current one.
signal active_group_changed(group: int)
## Field object `id` now waits for a click on its place (SideState.EMPTY: none).
signal object_armed(id: StringName)

## Shown when a move or arrow target lies outside the playable area.
const OUTSIDE_NOTE: String = "超出作戰區域，無法前往"
## Screen pixels the mouse must travel before a press becomes a box.
const DRAG_THRESHOLD: float = 6.0
const MARKER_SEC: float = 0.6
## Buttons (UnitActions) and what they do: do_action.
const ACTION_SHAPES: Dictionary[StringName, Formation.Shape] = {
	&"line": Formation.Shape.LINE, &"wedge": Formation.Shape.WEDGE, &"column": Formation.Shape.COLUMN,
}
const ACTION_WORKS: Dictionary[StringName, int] = {
	&"trench": Works.Type.TRENCH,
}
const STANCE_NAMES: Array[String] = ["自由開火", "只還擊", "禁止開火"]
const BUILD_NAMES: Dictionary = {
	Works.Type.TRENCH: "挖戰壕",
}
## Why a field object cannot go up on the clicked cell.
const OBJECT_REFUSED: Dictionary[Simulation.Deploy, String] = {
	Simulation.Deploy.BAD_UNIT: "要先選步兵",
	Simulation.Deploy.NO_SUPPLY: "補給不足",
	Simulation.Deploy.BAD_PLACE: "要蓋在己方出兵區或控制區域的空地，離其他物件 30 m 以上",
}

## Callable(screen) -> GroupUnit or null: the unit whose map symbol is there.
var mark_under: Callable
var side: int = GameMap.Side.PLAYER
## Converts between the screen and the map; set by setup.
var view: WorldView

var _sim: Simulation
var _layer: UnitLayer
var _style: StylePack
var _pressing: bool = false
var _press_screen: Vector2 = Vector2.ZERO
var _boxing: bool = false
var _drag_screen: Vector2 = Vector2.ZERO
var _marker_pos: Vector2 = Vector2.ZERO
var _marker_left: float = 0.0
var _groups: ControlGroups = ControlGroups.new()
## Unit id -> Formation.Shape it moves in; missing = free.
var _formation: Dictionary = {}
## Works.Type the next left drag lays out, NONE when not placing works.
var _build_kind: int = Works.Type.NONE
## Field object (FieldObject id) the next left click places, EMPTY for none.
var _object: StringName = SideState.EMPTY
## Line being dragged out (cells); _line_from.x < 0 before the press.
var _line_from: Vector2i = Vector2i(-1, -1)
var _line_to: Vector2i = Vector2i(-1, -1)
## Q pressed: the next click attack-moves there.
var _attack_armed: bool = false
## The 移動 button: the next click moves there.
var _move_armed: bool = false
## Mouse button held down on a move order (0: none): letting go gives it,
## dragging first draws the line to stand on.
var _held_button: int = 0
var _held_from: Vector2 = Vector2.ZERO
var _held_to: Vector2 = Vector2.ZERO
var _held_queued: bool = false
var _held_attack: bool = false
var _lining: bool = false
## The left press under way was a double-click.
var _double: bool = false
## A general's order waiting for its target click: [group, GroupOrder.Kind].
var _group_order: Array = []
## The stroke that order is being drawn with (cells), empty before the press,
## and how far it has gone on screen.
var _stroke: PackedVector2Array = PackedVector2Array()
var _stroke_px: float = 0.0
## Draws the generals' orders on the map; shows the stroke meanwhile.
var marks: OrderMarks
var _marker_attack: bool = false
## The current general (1–5, Tab, the group bar): order keys go to it when
## the selection is not all in one group.
var active_group: int = 0
## Skill slot F5–F7 got ready for Space, -1 for none.
var skill_slot: int = -1
## The one soldier picked at the second click level (his squad is what is
## selected and takes orders); 0 for none.
var focus_soldier: int = 0
## Pick radius around a soldier or vehicle, in cells.
const WORLD_PICK_CELLS: float = 0.6
## Drawing a general's order: pixels between the points kept, how far (cells)
## the hand may stray from a straight line, and how near the troops an arrow
## starts from them.
const STROKE_STEP_PX: float = 6.0
const STROKE_SLACK_CELLS: float = 1.2
const STROKE_FROM_CELLS: float = 5.0
## Space pressed on a skill aimed at a place: the next left click fires it.
var _skill_aim: bool = false
## The clock stands still: draw where the orders given meanwhile will go.
var show_pending: bool = false:
	set(on):
		show_pending = on
		queue_redraw()


## Pointer for the mouse at `screen`: what a click there would do.
func cursor_mode(screen: Vector2) -> int:
	if _sim == null:
		return Cursors.Mode.NORMAL
	if _placing():
		return Cursors.Mode.BUILD
	if not _group_order.is_empty() or _skill_aim:
		return Cursors.Mode.TARGET
	if _attack_armed:
		return Cursors.Mode.ATTACK_MOVE
	if _move_armed or _lining:
		return Cursors.Mode.MOVE
	var world: Vector2 = _pick_world(screen)
	var has_sel: bool = not _layer.selected.is_empty()
	if has_sel and (_unit_at(world, 1 - side) != null or _world_at(world, 1 - side) != null):
		return Cursors.Mode.ATTACK
	var own: SimUnit = _unit_at(world, side)
	if (own != null and _selectable(own)) or _world_at(world, side) != null:
		return Cursors.Mode.SELECT
	return Cursors.Mode.MOVE if has_sel else Cursors.Mode.NORMAL


## In an order mode that Esc calls off (placing works, attack-move armed, a
## general's order waiting for its target, a skill picked).
func busy() -> bool:
	return _placing() or _attack_armed or _move_armed or _held_button != 0 \
		or not _group_order.is_empty() or skill_slot >= 0 or _skill_aim


## Works or a field object wait for their place.
func _placing() -> bool:
	return _build_kind != Works.Type.NONE or _object != SideState.EMPTY


func setup(sim: Simulation, layer: UnitLayer, style: StylePack, p_view: WorldView) -> void:
	_sim = sim
	_layer = layer
	_style = style
	view = p_view


## Control group (0-based) unit `id` belongs to, or -1.
func group_of(id: int) -> int:
	return _groups.group_of(id)


## Selects general `g`'s group; `focus` also centres the camera on it.
## Returns whether the group has anyone to select.
func select_group(g: int, focus: bool) -> bool:
	var army: Army = _sim.armies[side]
	if army == null or not army.valid_group(g):
		return false
	return _select_general(g, focus, false)


func _select_general(g: int, focus: bool, add: bool) -> bool:
	var army: Army = _sim.armies[side]
	set_active_group(g)
	if not add:
		_layer.selected.clear()
	for u: SimUnit in _sim.group_members(army.side, g):
		if _selectable(u):
			_layer.selected[u.id] = true
	for e: GroupUnit in _sim.world_members(army.side, g):
		_layer.selected[e.id] = true
	focus_soldier = 0
	selection_changed.emit(_layer.selected.size())
	if focus:
		_focus_selection()
	return not _layer.selected.is_empty()


## Makes general `g` the current one (order keys without a one-group
## selection go to it).
func set_active_group(g: int) -> void:
	if g != active_group:
		active_group = g
		active_group_changed.emit(g)


## 0: every own idle unit (no group); `add` keeps the selection.
func select_idle(add: bool) -> void:
	var army: Army = _sim.armies[side]
	if not add:
		_layer.selected.clear()
	for u: SimUnit in _sim.units:
		if u.side == side and _selectable(u) and (army == null or army.group(u.id) == Army.IDLE):
			_layer.selected[u.id] = true
	for e: GroupUnit in _world_own():
		if army == null or army.group(e.id) == Army.IDLE:
			_layer.selected[e.id] = true
	selection_changed.emit(_layer.selected.size())


## Standby goes out at once; any other order waits for a click on the map.
func arm_group_order(g: int, kind: GroupOrder.Kind) -> void:
	var army: Army = _sim.armies[side]
	if army == null or not army.valid_group(g):
		order_note.emit("這場沒有將領")
		return
	_end_stroke()
	if not GroupOrder.needs_target(kind):
		_group_order = []
		_sim.issue(SimCommand.group_order(side, g, kind))
		order_note.emit("%s部：待命" % _general_name(g))
		ordered.emit()
		return
	_group_order = [g, kind]
	order_note.emit("%s部%s：%s（右鍵或 Esc 取消）" % [_general_name(g), GroupOrder.NAMES[kind],
		"點位置，或按住左鍵畫一條線" if GroupOrder.is_line_kind(kind) else "點目標，或按住左鍵畫箭頭"])


func set_group_plan(g: int, plan: BattlePlan.Plan) -> void:
	_sim.issue(SimCommand.set_plan(side, g, plan))
	var army: Army = _sim.armies[side]
	if army != null and army.valid_group(g) and army.plans[g] != plan:
		order_note.emit("%s部改為%s，%d 秒後生效" % [_general_name(g), BattlePlan.NAMES[plan], GeneralRules.PLAN_TRANSITION_SEC])


## Uses group `g`'s general's command skill.
func use_group_skill(g: int) -> void:
	var army: Army = _sim.armies[side]
	if army == null or not army.valid_group(g):
		return
	if army.skill_cooldown_left(g, _sim.tick) > 0.0:
		order_note.emit("%s還在冷卻" % army.generals[g].skill.display_name)
		return
	_sim.issue(SimCommand.general_skill(side, g))
	order_note.emit("%s部：%s" % [_general_name(g), army.generals[g].skill.display_name])


## Changes group `g`'s weight cap by `delta`, as far as it can go: not below
## what the group holds, and the caps together within the map's cap.
func change_group_cap(g: int, delta: int) -> void:
	var army: Army = _sim.armies[side]
	if army == null or not army.valid_group(g):
		return
	var now: int = PendingOrders.cap(_sim, side, g)
	var cap: int = now + delta
	while cap != now and not army.can_set_cap(g, cap, _sim.group_units()):
		cap -= signi(delta)
	if cap == now:
		order_note.emit("上限不能再低於編組現有權重" if delta < 0 else "地圖權重上限已分完")
		return
	_sim.issue(SimCommand.set_cap(side, g, cap))


## Puts the selection in group `g` (Army.IDLE takes it out of its group).
func assign_selection(g: int) -> void:
	var ids: PackedInt32Array = selected_ids()
	if ids.is_empty():
		order_note.emit("先選取要編入的單位")
		return
	_sim.issue(SimCommand.assign(side, ids, g))
	order_note.emit("移出編組" if g == Army.IDLE else "編入%s部" % _general_name(g))


func _general_name(g: int) -> String:
	var army: Army = _sim.armies[side]
	return army.generals[g].display_name if army != null and army.valid_group(g) else ""


## Units the player took over do not follow their general's order.
func _taken_over_note(g: int) -> String:
	var army: Army = _sim.armies[side]
	var n: int = 0
	for u: GroupUnit in army.members(g, _sim.group_units()):
		n += 1 if army.is_manual(u.id) else 0
	return "" if n == 0 else "。有 %d 支由你直接指揮，不會跟著走；選取後按 H 交還將領" % n


## Left button down: the order's stroke starts here.
func _start_stroke(at: Vector2) -> void:
	_stroke = PackedVector2Array([_cells_under(at)])
	_stroke_px = 0.0
	_press_screen = at


func _extend_stroke(at: Vector2) -> void:
	var step: float = at.distance_to(_press_screen)
	if step < STROKE_STEP_PX:
		return
	_press_screen = at
	_stroke_px += step
	_stroke.append(_cells_under(at))
	if marks != null:
		var path: Array[Vector2i] = _stroke_path()
		marks.preview_group = _group_order[0]
		marks.preview = GroupOrder.make(_group_order[1], path.back(), _sim.tick, path) if not path.is_empty() else null


func _end_stroke() -> void:
	_stroke = PackedVector2Array()
	if marks != null:
		marks.preview = null


## The stroke's corners. An arrow drawn from the troops themselves starts
## with its next corner, so nobody walks back to where it began.
func _stroke_path() -> Array[Vector2i]:
	var pts: PackedVector2Array = PackedVector2Array()
	var limit: Vector2 = Vector2(_sim.map.width, _sim.map.height) - Vector2(0.01, 0.01)
	for p: Vector2 in _stroke:
		pts.append(p.clamp(Vector2.ZERO, limit))
	var path: Array[Vector2i] = GroupOrder.simplify(pts, STROKE_SLACK_CELLS)
	if not GroupOrder.is_line_kind(_group_order[1]):
		while path.size() > 1 and _near_group(path[0], _group_order[0]):
			path.pop_front()
	return path


func _near_group(cell: Vector2i, g: int) -> bool:
	for p: Vector2 in OrderMarks.places(_sim, side, g):
		if p.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= STROKE_FROM_CELLS:
			return true
	return false


func _cells_under(screen: Vector2) -> Vector2:
	return _to_world(screen) / float(_style.cell_px)


## Left button up (or right down): gives the general's order, clicked or
## drawn, or calls it off.
func _group_target_click(mb: InputEventMouseButton) -> void:
	if mb.button_index == MOUSE_BUTTON_LEFT:
		var path: Array[Vector2i] = []
		if not _stroke.is_empty() and _stroke_px >= DRAG_THRESHOLD * 2.0:
			path = _stroke_path()
		var cell: Vector2i = path.back() if not path.is_empty() else _cell_at(mb.position)
		if path.size() < 2:
			path.clear()
		if _sim.map.in_bounds(cell):
			_sim.issue(SimCommand.group_order(side, _group_order[0], _group_order[1], cell, path))
			_marker_pos = (Vector2(cell) + Vector2(0.5, 0.5)) * float(_style.cell_px)
			_marker_attack = _group_order[1] != GroupOrder.Kind.SCREEN and _group_order[1] != GroupOrder.Kind.DEFEND
			_marker_left = MARKER_SEC
			order_note.emit("%s部：%s，目標已指定" % [_general_name(_group_order[0]), GroupOrder.NAMES[_group_order[1]]] + _taken_over_note(_group_order[0]))
			ordered.emit()
	else:
		order_note.emit("取消命令")
	_group_order = []
	_end_stroke()


# --- Skill cards (section 7) ---------------------------------------------------

## F5–F7 or a skill bar row: makes skill slot `slot` the active one and gets
## it ready for Space; the same slot again puts it away.
func pick_skill(slot: int) -> void:
	_skill_aim = false
	var s: SideState = _sim.sides[side]
	if slot < 0 or slot >= s.skills.size():
		return
	if slot == skill_slot:
		skill_slot = -1
		order_note.emit("收起技能")
		return
	var id: StringName = s.skills[slot]
	if not SkillCard.is_ready(id):
		order_note.emit(SkillText.refusal(SkillPlay.Use.NOT_READY, id, s))
		return
	if slot != s.active_skill and s.skill_switch > 0:
		order_note.emit(SkillText.refusal(SkillPlay.Use.SWITCHING, id, s))
		return
	skill_slot = slot
	if slot != s.active_skill:
		_sim.issue(SimCommand.pick_skill(side, slot))
		var wait: String = "" if s.active_skill < 0 else "，%d 秒後可發動" % roundi(SkillCard.SWITCH_SEC)
		order_note.emit("啟用%s%s（Space 發動）" % [SkillCard.display_name(id), wait])
	else:
		order_note.emit("%s（Space 發動）" % SkillCard.display_name(id))


## Space: fires the ready skill for the order group, or waits for a click
## on the map when it is aimed at a place.
func fire_skill() -> void:
	var s: SideState = _sim.sides[side]
	var id: StringName = s.active_skill_id()
	var g: int = Hotkeys.order_group(_sim.armies[side], selected_ids(), active_group)
	var r: SkillPlay.Use = SkillPlay.can_use(_sim, side, Vector2i(-1, -1), g)
	var aimed: bool = id != &"" and SkillCard.target(id) == SkillCard.Target.SEEN_CELL
	if aimed and r == SkillPlay.Use.BAD_TARGET:
		r = SkillPlay.Use.OK  # the place comes with the click
	if r != SkillPlay.Use.OK:
		order_note.emit(SkillText.refusal(r, id, s))
		return
	if aimed:
		_skill_aim = true
		order_note.emit(SkillText.fire_prompt(id))
		return
	_sim.issue(SimCommand.use_skill(side, Vector2i(-1, -1), g))
	order_note.emit("%s：%s部" % [SkillCard.display_name(id), _general_name(g)])
	skill_slot = -1
	ordered.emit()


func _skill_target_click(mb: InputEventMouseButton) -> void:
	_skill_aim = false
	if mb.button_index != MOUSE_BUTTON_LEFT:
		order_note.emit("取消技能")
		return
	var cell: Vector2i = _cell_at(mb.position)
	var s: SideState = _sim.sides[side]
	var r: SkillPlay.Use = SkillPlay.can_use(_sim, side, cell, -1)
	if r != SkillPlay.Use.OK:
		order_note.emit(SkillText.refusal(r, s.active_skill_id(), s))
		return
	_sim.issue(SimCommand.use_skill(side, cell))
	_marker_pos = _to_world(mb.position)
	_marker_attack = true
	_marker_left = MARKER_SEC
	skill_slot = -1
	ordered.emit()


func selected_ids() -> PackedInt32Array:
	var ids: PackedInt32Array = PackedInt32Array()
	for id: int in _layer.selected:
		ids.append(id)
	ids.sort()
	return ids


func _unhandled_input(event: InputEvent) -> void:
	if _sim == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if _placing() and _build_click(mb):
			get_viewport().set_input_as_handled()
			return
		if _held_button != 0 and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			if mb.button_index == _held_button and not mb.pressed:
				_held_to = mb.position
				_give_held_order()
			elif mb.pressed:
				_drop_held_order()
				order_note.emit("取消命令")
			get_viewport().set_input_as_handled()
			return
		if _skill_aim and mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			_skill_target_click(mb)
			get_viewport().set_input_as_handled()
			return
		if not _group_order.is_empty() and mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT) \
				and not Input.is_physical_key_pressed(KEY_SPACE):
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_start_stroke(mb.position)
			else:
				_group_target_click(mb)
			get_viewport().set_input_as_handled()
			return
		if not _stroke.is_empty() and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_extend_stroke(mb.position)
			_group_target_click(mb)
			get_viewport().set_input_as_handled()
			return
		if (_attack_armed or _move_armed) and mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT) \
				and not Input.is_physical_key_pressed(KEY_SPACE):
			_hold_order(mb, _attack_armed)
			if not mb.shift_pressed:
				_attack_armed = false
				_move_armed = false
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not Input.is_physical_key_pressed(KEY_SPACE):
				_pressing = true
				_boxing = false
				_double = mb.double_click
				_press_screen = mb.position
				_drag_screen = mb.position
				get_viewport().set_input_as_handled()
			elif not mb.pressed and _pressing:
				_pressing = false
				if _boxing:
					_select_box(Rect2(_press_screen, Vector2.ZERO).expand(mb.position), mb.shift_pressed)
				elif _double:
					_select_same_type(_pick_world(mb.position), mb.shift_pressed)
				else:
					_select_click(_pick_world(mb.position), mb.shift_pressed)
				_boxing = false
				_double = false
				queue_redraw()
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var world: Vector2 = _pick_world(mb.position)
			var t: SimUnit = _unit_at(world, -1 if mb.ctrl_pressed else 1 - side)
			var ride: SimUnit = null if mb.ctrl_pressed else _unit_at(world, side)
			var foe: GroupUnit = _world_at(world, 1 - side)
			var own_car: GroupUnit = null if mb.ctrl_pressed else _world_at(world, side)
			if foe != null and t == null and not mb.alt_pressed:
				_order_world_attack(foe)
			elif own_car is CombatVehicle and (own_car as CombatVehicle).type.transport_capacity > 0 and _selected_squads().size() > 0:
				_order_world_board(own_car as CombatVehicle)
			elif t != null and not mb.alt_pressed:
				_order_attack(t)
			elif mb.alt_pressed:
				_order_arrow(_to_world(mb.position))
			elif ride != null and ride.type.transport_capacity > 0:
				_order_board(ride)
			else:
				_hold_order(mb, false)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _build_kind != Works.Type.NONE:
		var mm_build: InputEventMouseMotion = event
		_line_to = _cell_at(mm_build.position)
		queue_redraw()
	elif event is InputEventMouseMotion and not _stroke.is_empty():
		_extend_stroke((event as InputEventMouseMotion).position)
	elif event is InputEventMouseMotion and _held_button != 0:
		_held_to = (event as InputEventMouseMotion).position
		_lining = _lining or _held_to.distance_to(_held_from) >= DRAG_THRESHOLD * 2.0
		if _lining:
			queue_redraw()
	elif event is InputEventMouseMotion and _pressing:
		var mm: InputEventMouseMotion = event
		if not _boxing and mm.position.distance_to(_press_screen) >= DRAG_THRESHOLD:
			_boxing = true
		_drag_screen = mm.position
		if _boxing:
			queue_redraw()
	elif event is InputEventKey:
		var key: InputEventKey = event
		if not key.pressed or key.echo:
			return
		if _on_number_key(key):
			get_viewport().set_input_as_handled()
			return
		var ids: PackedInt32Array = selected_ids()
		if Hotkeys.BUILD_KEYS.has(key.physical_keycode):
			_start_build(Hotkeys.BUILD_KEYS[key.physical_keycode])
			get_viewport().set_input_as_handled()
			return
		var kind: int = Hotkeys.order_kind(key.physical_keycode)
		if kind >= 0 and not key.is_command_or_control_pressed():
			arm_group_order(Hotkeys.order_group(_sim.armies[side], ids, active_group), kind as GroupOrder.Kind)
			get_viewport().set_input_as_handled()
			return
		var slot: int = Hotkeys.skill_slot(key.physical_keycode)
		if slot >= 0:
			pick_skill(slot)
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_ESCAPE and _placing():
			end_build()
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_ESCAPE and not _group_order.is_empty():
			_group_order = []
			_end_stroke()
			order_note.emit("取消命令")
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_ESCAPE and (skill_slot >= 0 or _skill_aim):
			skill_slot = -1
			_skill_aim = false
			order_note.emit("取消技能")
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_ESCAPE and (_attack_armed or _move_armed or _held_button != 0):
			_attack_armed = false
			_move_armed = false
			_drop_held_order()
			order_note.emit("取消移動命令")
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_A and key.is_command_or_control_pressed():
			_select_all()
			get_viewport().set_input_as_handled()
			return
		match key.physical_keycode:
			Hotkeys.FIRE_SKILL_KEY:
				if skill_slot >= 0 and not _skill_aim:
					fire_skill()
					get_viewport().set_input_as_handled()
			Hotkeys.NEXT_GENERAL_KEY:
				var army: Army = _sim.armies[side]
				if army != null:
					var next: int = Hotkeys.next_general(active_group, army.group_count())
					_select_general(next, true, false)
					order_note.emit("%s部" % _general_name(next))
				get_viewport().set_input_as_handled()
			Hotkeys.STOP_KEY:
				do_action(&"stop")
				get_viewport().set_input_as_handled()
			Hotkeys.HAND_BACK_KEY:
				do_action(&"hand_back")
				get_viewport().set_input_as_handled()
			Hotkeys.RETREAT_KEY:
				do_action(&"retreat")
				get_viewport().set_input_as_handled()
			Hotkeys.UNLOAD_KEY:
				do_action(&"unload")
				get_viewport().set_input_as_handled()
			Hotkeys.ATTACK_MOVE_KEY:
				do_action(&"attack_move")
				get_viewport().set_input_as_handled()
			Hotkeys.FIRE_STANCE_KEY:
				do_action(&"stance")
				get_viewport().set_input_as_handled()


## A button of the command panel (UnitActions) or its key.
func do_action(action: StringName) -> void:
	var ids: PackedInt32Array = selected_ids()
	if ACTION_WORKS.has(action):
		_start_build(ACTION_WORKS[action])
		return
	if FieldObject.is_object(action):
		_start_object(action)
		return
	if ids.is_empty():
		return
	if ACTION_SHAPES.has(action):
		# A squad's own formation: Formation's shapes minus NONE are Squad's.
		var squads: PackedInt32Array = _selected_squads()
		if not squads.is_empty():
			_sim.issue(SimCommand.squad_formation(side, squads, int(ACTION_SHAPES[action]) - 1))
			order_note.emit("隊形：%s" % Formation.NAMES[ACTION_SHAPES[action]])
			return
		_set_formation(ids, ACTION_SHAPES[action])
		return
	if action == &"retreat":
		_note_retreat(ids)
	elif action == &"field_job":
		order_note.emit(job_note(_sim, ids))
	match action:
		&"move", &"attack_move":
			_move_armed = action == &"move"
			_attack_armed = not _move_armed
			order_note.emit("%s：點目的地，拖一條線可決定排法與朝向（按住 Shift 可排隊；Esc 取消）" % ("移動" if _move_armed else "攻擊移動"))
		&"stance":
			_cycle_stance(ids)
		&"hand_back":
			var parts: Array[PackedInt32Array] = split_hand_back(_sim.armies[side], ids)
			if not parts[0].is_empty():
				_sim.issue(SimCommand.release(side, parts[0]))
				order_note.emit("交還將領指揮")
			if not parts[1].is_empty():
				_sim.issue(SimCommand.hold(side, parts[1]))
		&"stop":
			_sim.issue(SimCommand.stop(side, ids))
		&"retreat":
			_sim.issue(SimCommand.retreat(side, ids))
		&"unload":
			_sim.issue(SimCommand.unload(side, ids))
		&"field_job":
			_sim.issue(SimCommand.field_job(side, ids))


## What the command panel shows for `action` with the present selection:
## [why it can do nothing now ("" when it can), whether it is on, its label
## ("" for the usual one)].
func action_state(action: StringName) -> Array:
	var ids: PackedInt32Array = selected_ids()
	var squads: PackedInt32Array = _selected_squads()
	var card: bool = not _any_world(ids)
	var going_home: bool = not ids.is_empty()
	for id: int in ids:
		var u: SimUnit = _sim.unit(id)
		going_home = going_home and (u.retreating if u != null else _sim.world_orders.retreating(id))
	if going_home:
		return ["撤退中的部隊不再接受命令", action == &"retreat", ""]
	if FieldObject.is_object(action):
		var why: String = "要先選步兵" if _digger_ids().is_empty() else ""
		if why == "" and not _affords(action):
			why = "補給不足（要 %d）" % FieldObject.cost(action)
		return [why, _object == action, ""]
	match action:
		&"build":
			return ["要先選步兵" if _digger_ids().is_empty() else "", false, ""]
		&"move":
			return ["", _move_armed, ""]
		&"attack_move":
			return ["", _attack_armed, ""]
		&"retreat":
			return ["這張地圖沒有出兵區" if (_sim.map.player_spawn if side == GameMap.Side.PLAYER else _sim.map.enemy_spawn) == null else "", false, ""]
		&"line", &"wedge", &"column":
			if squads.is_empty():
				return ["" if card else "選到的都是車輛，沒有隊形", card and _formation.get(ids[0] if not ids.is_empty() else 0, 0) == ACTION_SHAPES[action], ""]
			var shape: int = PendingOrders.stance(_sim, side, SimCommand.Kind.SQUAD_FORMATION, squads[0], _sim.squad(squads[0]).formation)
			return ["", shape == int(ACTION_SHAPES[action]) - 1, ""]
		&"stance":
			if squads.is_empty():
				return ["" if card else "車輛沒有姿勢可以切換", false, ""]
			var p: int = PendingOrders.stance(_sim, side, SimCommand.Kind.SQUAD_POSTURE, squads[0], _sim.squad(squads[0]).posture)
			return ["", p != int(Squad.Posture.AUTO), "姿勢：%s" % POSTURE_NAMES[p].left(1) if p != 0 else ""]
		&"unload":
			for id: int in ids:
				var v: CombatVehicle = _sim.world_unit(id) as CombatVehicle
				if (v != null and v.passengers != null) or (_sim.unit(id) != null and not _sim.unit(id).passengers.is_empty()):
					return ["", false, ""]
				if _sim.squad(id) != null and _sim.squad(id).housed != null:
					return ["", false, "離開建築"]
			return ["選到的車上沒有載人，也沒有步兵在建築裡", false, ""]
		&"field_job":
			var site: SquadWorks.Site = job_site(_sim, ids)
			if site == SquadWorks.Site.NONE and not card:
				return [job_note(_sim, ids), false, ""]
			return ["", false, SITE_LABELS[site]]
		&"trench":
			return ["要先選步兵" if _digger_ids().is_empty() else "", _build_kind == Works.Type.TRENCH, ""]
		&"hand_back":
			var army: Army = _sim.armies[side]
			var led: bool = army != null
			var member: bool = false
			for id: int in ids:
				led = led and army.under_general(id)
				member = member or (army != null and army.group(id) != Army.IDLE)
			return ["已經由將領指揮" if led else "", false, "" if member else "駐守"]
	return ["", false, ""]


## The field job button by what the squad stands at (SquadWorks.Site order).
const SITE_LABELS: Array[String] = ["", "炸橋", "修橋", "剪鐵絲"]


## The first job the infantry among `ids` can do where they stand.
static func job_site(sim: Simulation, ids: PackedInt32Array) -> SquadWorks.Site:
	var best: SquadWorks.Site = SquadWorks.Site.NONE
	for id: int in ids:
		var sq: Squad = sim.squad(id)
		if sq != null and sq.type.can_dig():
			var site: SquadWorks.Site = sim.squad_works.site_of(sq)
			if site != SquadWorks.Site.NONE and (best == SquadWorks.Site.NONE or site < best):
				best = site
	return best


## H: [group members, which go back to their general; everyone else, who
## toggle hold position]. With no army every unit holds.
static func split_hand_back(army: Army, ids: PackedInt32Array) -> Array[PackedInt32Array]:
	var back: PackedInt32Array = PackedInt32Array()
	var hold: PackedInt32Array = PackedInt32Array()
	for id: int in ids:
		if army != null and army.group(id) != Army.IDLE:
			back.append(id)
		else:
			hold.append(id)
	return [back, hold]


## Squads' posture names (Squad.Posture order).
const POSTURE_NAMES: Array[String] = ["自動", "站姿", "蹲姿", "臥姿"]


## Next posture after the first selected squad's, for every selected squad.
func _cycle_posture(ids: PackedInt32Array) -> void:
	var squads: PackedInt32Array = _selected_squads()
	if squads.is_empty():
		order_note.emit("車輛沒有姿勢可以切換")
		return
	var now: int = PendingOrders.stance(_sim, side, SimCommand.Kind.SQUAD_POSTURE, squads[0], _sim.squad(squads[0]).posture)
	var next: int = (now + 1) % POSTURE_NAMES.size()
	_sim.issue(SimCommand.squad_posture(side, squads, next))
	order_note.emit("姿勢：%s" % POSTURE_NAMES[next])


func _note_retreat(ids: PackedInt32Array) -> void:
	var zone: CellGroup = _sim.map.player_spawn if side == GameMap.Side.PLAYER else _sim.map.enemy_spawn
	if zone == null:
		order_note.emit("這張地圖沒有出兵區，不能撤退回收")
	elif not _all_retreating(ids):
		order_note.emit("撤退回收：回到出兵區後離場，退回一半費用（途中不再接受命令）")


## Whether every one of `ids` is on its way home, so orders do nothing; says so.
func _all_retreating(ids: PackedInt32Array) -> bool:
	for id: int in ids:
		var u: SimUnit = _sim.unit(id)
		if not (u.retreating if u != null else _sim.world_orders.retreating(id)):
			return false
	order_note.emit("撤退中的部隊不再接受命令")
	return true


## What a FIELD_JOB order for `ids` is about to do, or why nothing happens.
static func job_note(sim: Simulation, ids: PackedInt32Array) -> String:
	var found: bool = false
	var own: int = GameMap.Side.PLAYER
	for id: int in ids:
		var sq: Squad = sim.squad(id)
		if sq != null and sq.type.can_dig():
			found = true
			own = sq.side
		elif sim.unit(id) != null and sim.unit(id).type.can_dig():
			return "工程作業"
	if not found:
		return "要選步兵才能炸橋、修橋或剪鐵絲網"
	match job_site(sim, ids):
		SquadWorks.Site.DEMOLISH:
			return "裝炸藥 %d 秒，步兵會自己離開橋，再過 %d 秒爆炸" % [Bridges.PLANT_TICKS / Simulation.TICK_RATE, Bridges.FUSE_TICKS / Simulation.TICK_RATE]
		SquadWorks.Site.REPAIR:
			if sim.sides[own].supply < Bridges.REPAIR_COST:
				return "修橋要 %d 補給，現在不夠" % int(Bridges.REPAIR_COST)
			return "修橋：花 %d 補給，中斷會退還" % int(Bridges.REPAIR_COST)
		SquadWorks.Site.WIRE:
			return "剪掉身邊的鐵絲網"
	if ids.size() == 1 and sim.squad(ids[0]) != null and sim.squad(ids[0]).housed != null:
		return "在建築裡不能施工，要先離開建築"
	return "這裡沒有工程可做：炸橋要站在橋上或橋頭，修橋要靠近斷橋，剪鐵絲網要在旁邊"


## Next fire stance after the first selected unit's, for every selected unit.
func _cycle_stance(ids: PackedInt32Array) -> void:
	if ids.is_empty():
		return
	var first: SimUnit = null
	for id: int in ids:
		first = _sim.unit(id)
		if first != null:
			break
	if first == null:
		_cycle_posture(ids)
		return
	var next: int = (PendingOrders.stance(_sim, side, SimCommand.Kind.STANCE, first.id, first.stance) + 1) % STANCE_NAMES.size()
	_sim.issue(SimCommand.set_stance(side, ids, next))
	order_note.emit("開火姿態：%s" % STANCE_NAMES[next])


## Every own selectable unit (Ctrl+A).
func _select_all() -> void:
	_layer.selected.clear()
	for u: SimUnit in _sim.units:
		if u.side == side and _selectable(u) and _layer.shows(u):
			_layer.selected[u.id] = true
	for e: GroupUnit in _world_own():
		_layer.selected[e.id] = true
	focus_soldier = 0
	selection_changed.emit(_layer.selected.size())


## Double-click: every own unit of the clicked unit's type that shows on
## screen, squads and vehicles too.
func _select_same_type(world: Vector2, add: bool) -> void:
	var hit: GroupUnit = _world_at(world, side)
	if hit != null:
		_select_type(hit.type.id, get_viewport().get_visible_rect(), add)
		return
	var picked: SimUnit = _unit_at(world, side)
	if picked == null or not _selectable(picked):
		_select_click(world, add)
		return
	if not add:
		_layer.selected.clear()
	var screen: Rect2 = get_viewport().get_visible_rect()
	for u: SimUnit in _sim.units:
		if u.side == side and u.type.id == picked.type.id and _selectable(u) and _layer.shows(u) \
				and screen.has_point(view.world_to_screen(_layer.world_pos(u))):
			_layer.selected[u.id] = true
	selection_changed.emit(_layer.selected.size())


## Own squads and vehicles of type `id` that show inside `screen`.
func _select_type(id: StringName, screen: Rect2, add: bool) -> void:
	if not add:
		_layer.selected.clear()
	focus_soldier = 0
	for e: GroupUnit in _world_own():
		if e.type.id == id and not (e is Squad and (e as Squad).riding != null) \
				and screen.has_point(view.world_to_screen(_px(_sim.world_cells(e)))):
			_layer.selected[e.id] = true
	selection_changed.emit(_layer.selected.size())


## 1–5, 0 and 6–9; true when `key` was one of them.
func _on_number_key(key: InputEventKey) -> bool:
	var code: Key = key.physical_keycode
	var g: int = Hotkeys.general_group(code)
	var army: Army = _sim.armies[side]
	if g >= 0:
		if army == null or not army.valid_group(g):
			order_note.emit("這場沒有將領")
		elif key.is_command_or_control_pressed():
			assign_selection(g)
		else:
			var again: bool = _groups.tap(100 + g, Time.get_ticks_msec())
			_select_general(g, again and not key.shift_pressed, key.shift_pressed)
		return true
	if code == Hotkeys.IDLE_KEY:
		if key.is_command_or_control_pressed():
			if army != null:
				assign_selection(Army.IDLE)
		else:
			select_idle(key.shift_pressed)
			if _groups.tap(100 + Army.IDLE, Time.get_ticks_msec()) and not key.shift_pressed:
				_focus_selection()
		return true
	var n: int = Hotkeys.control_group(code)
	if n >= 0:
		_on_group_key(n, key)
		return true
	return false


func _on_group_key(group: int, key: InputEventKey) -> void:
	var label: String = str(group + 1)
	if key.is_command_or_control_pressed():
		var ids: PackedInt32Array = selected_ids()
		_groups.store(group, ids)
		order_note.emit("編組 %s：%d 個單位" % [label, ids.size()] if not ids.is_empty() else "編組 %s 已清除" % label)
		return
	var members: PackedInt32Array = _groups.members(group, func(id: int) -> bool:
		var e: GroupUnit = _sim.any_unit(id)
		return e != null and e.is_alive())
	if not key.shift_pressed:
		_layer.selected.clear()
	for id: int in members:
		var u: SimUnit = _sim.unit(id)
		if u == null or _selectable(u):
			_layer.selected[id] = true
	selection_changed.emit(_layer.selected.size())
	if _groups.tap(group, Time.get_ticks_msec()) and not key.shift_pressed:
		_focus_selection()


## Infantry among the selected units.
func _digger_ids() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for id: int in selected_ids():
		var u: SimUnit = _sim.unit(id)
		var sq: Squad = _sim.squad(id)
		if (u != null and u.type.can_dig()) or (sq != null and sq.type.can_dig()):
			out.append(id)
	return out


## T: the next left drag lays out a line of `kind` for the selected infantry.
func _start_build(kind: int) -> void:
	if _digger_ids().is_empty():
		order_note.emit("要先選步兵")
		return
	end_build()
	_build_kind = kind
	_line_from = Vector2i(-1, -1)
	_line_to = _cell_at(get_viewport().get_mouse_position())
	if FieldWorks.is_line_kind(kind):
		order_note.emit("%s：按住左鍵拖出一條線（最長 %d m；右鍵或 Esc 取消）" % [BUILD_NAMES[kind], int(FieldWorks.LINE_MAX_M)])
	else:
		order_note.emit("%s：左鍵點一格（右鍵或 Esc 取消）" % BUILD_NAMES[kind])
	queue_redraw()


## The next left click has the selected infantry build field object `id` there.
func _start_object(id: StringName) -> void:
	if _digger_ids().is_empty():
		order_note.emit(OBJECT_REFUSED[Simulation.Deploy.BAD_UNIT])
		return
	end_build()
	_object = id
	object_armed.emit(id)
	order_note.emit("%s（補給 %d）：左鍵點位置（按住 Shift 可連續放；右鍵或 Esc 取消）" % [FieldObject.display_name(id), FieldObject.cost(id)])


## Whether the side can pay for object `id` on top of the orders still waiting.
func _affords(id: StringName) -> bool:
	return _sim.sides[side].supply >= PendingOrders.supply(_sim, side) + FieldObject.cost(id)


## Orders the armed object built at `cell`, or says why not and keeps waiting.
func _place_object(cell: Vector2i, more: bool) -> void:
	var ids: PackedInt32Array = _digger_ids()
	var r: Simulation.Deploy = ObjectWorks.can_order(_sim, side, ids, _object, cell)
	if r == Simulation.Deploy.OK and not _affords(_object):
		r = Simulation.Deploy.NO_SUPPLY
	if r != Simulation.Deploy.OK:
		order_note.emit(OBJECT_REFUSED[r])
		return
	ordered.emit()
	_sim.issue(SimCommand.build_object(side, ObjectWorks.builders(_sim, side, ids, cell), _object, cell))
	if not more:
		end_build()


## Mouse buttons while placing works; true when the click was used.
func _build_click(mb: InputEventMouseButton) -> bool:
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		end_build()
		return true
	if mb.button_index != MOUSE_BUTTON_LEFT or Input.is_physical_key_pressed(KEY_SPACE):
		return false
	var c: Vector2i = _cell_at(mb.position)
	if _object != SideState.EMPTY:
		if mb.pressed:
			_place_object(c, mb.shift_pressed)
		return true
	if mb.pressed:
		_line_from = c
		_line_to = c
	elif _line_from.x >= 0:
		_line_to = c
		var ids: PackedInt32Array = _digger_ids()
		if not ids.is_empty() and _sim.map.in_bounds(_line_from):
			_sim.issue(SimCommand.build(side, ids, _line_from, _line_to, _build_kind))
		end_build()
	queue_redraw()
	return true


## Calls off placing works or an object.
func end_build() -> void:
	if _object != SideState.EMPTY:
		_object = SideState.EMPTY
		object_armed.emit(SideState.EMPTY)
	_build_kind = Works.Type.NONE
	_line_from = Vector2i(-1, -1)
	queue_redraw()


func _cell_at(screen: Vector2) -> Vector2i:
	return Vector2i((_to_world(screen) / float(_style.cell_px)).floor())


## Gives `ids` the formation `shape`, or frees them when they all have it.
func _set_formation(ids: PackedInt32Array, shape: Formation.Shape) -> void:
	if ids.is_empty():
		return
	var all_same: bool = true
	for id: int in ids:
		all_same = all_same and _formation.get(id, Formation.Shape.NONE) == shape
	var next: Formation.Shape = Formation.Shape.NONE if all_same else shape
	for id: int in ids:
		if next == Formation.Shape.NONE:
			_formation.erase(id)
		else:
			_formation[id] = next
	order_note.emit("陣形：%s" % Formation.NAMES[next])


## Centres the camera on the middle of the selected units.
func _focus_selection() -> void:
	if _layer.selected.is_empty():
		return
	var sum: Vector2 = Vector2.ZERO
	for id: int in _layer.selected:
		var u: SimUnit = _sim.unit(id)
		var e: GroupUnit = _sim.any_unit(id)
		if u != null:
			sum += _layer.world_pos(u)
		elif e != null:
			sum += _px(_sim.world_cells(e))
	focus_requested.emit(sum / float(_layer.selected.size()))


func _process(delta: float) -> void:
	if _held_button != 0 and not Input.is_mouse_button_pressed(_held_button as MouseButton):
		_drop_held_order()  # let go over a panel
	if not _stroke.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_end_stroke()  # let go over a panel; the order still waits
	if _marker_left > 0.0:
		_marker_left -= delta
		queue_redraw()
	elif _build_kind != Works.Type.NONE or show_pending or _lining:
		# The camera may pan under what is drawn on the ground.
		queue_redraw()


## Drawn in this node's canvas, whichever view is showing: screen points are
## mapped back through the canvas transform.
func _draw() -> void:
	var inv: Transform2D = get_canvas_transform().affine_inverse()
	if _boxing:
		var rect: Rect2 = Rect2(_press_screen, Vector2.ZERO).expand(_drag_screen)
		var fill: Color = _style.selection
		fill.a = 0.12
		draw_set_transform_matrix(inv)
		draw_rect(rect, fill)
		draw_rect(rect, _style.selection, false, 1.0)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	if _build_kind != Works.Type.NONE:
		_draw_build_line(inv)
	if show_pending and _sim != null:
		_draw_pending(inv)
	if _lining:
		_draw_line_order(inv)
	if _marker_left > 0.0:
		var t: float = _marker_left / MARKER_SEC
		var c: Color = UnitLayer.ATTACK_MOVE if _marker_attack else _style.order_marker
		c.a = t
		var k: float = view.screen_scale() / get_canvas_transform().get_scale().x
		draw_arc(inv * view.world_to_screen(_marker_pos), float(_style.cell_px) * (0.3 + 0.5 * t) * k, 0.0, TAU, 24, c, 2.0, true)


## Orders given while the clock stands still: a dashed line per squad or
## vehicle to where it will go, with a ring at each stop.
func _draw_pending(inv: Transform2D) -> void:
	var ways: Dictionary[int, PackedVector3Array] = PendingOrders.routes(_sim, side)
	var fresh: Dictionary[int, bool] = PendingOrders.replaced(_sim, side)
	for id: int in ways:
		var e: GroupUnit = _sim.any_unit(id)
		if e == null:
			continue
		var start: Vector2 = _layer.world_pos(e as SimUnit) if e is SimUnit else _px(_sim.world_cells(e))
		if not (e is SimUnit) and not fresh.has(id):
			start = _px(_sim.world_orders.last_stop(e) / _sim.map.config.meters_per_cell)
		var from: Vector2 = inv * view.world_to_screen(start)
		for p: Vector3 in ways[id]:
			var to: Vector2 = inv * view.world_to_screen(_px(Vector2(p.x, p.y)))
			var c: Color = UnitLayer.ATTACK_MOVE if p.z > 0.0 else _style.order_marker
			draw_dashed_line(from, to, c, 3.0, 10.0, true, true)
			draw_arc(to, 8.0, 0.0, TAU, 20, c, 3.0, true)
			from = to


## The line being drawn for a move order: a ring where each squad or vehicle
## will stand and an arrow the way they will face.
func _draw_line_order(inv: Transform2D) -> void:
	var a: Vector2i = _cell_at(_held_from)
	var b: Vector2i = _cell_at(_held_to)
	var parts: Array[PackedInt32Array] = _line_parts(selected_ids())
	var n: int = parts[0].size()
	if a == b or parts[0].size() + parts[1].size() == 0:
		return
	var mpc: float = _sim.map.config.meters_per_cell
	var from: Vector2 = (Vector2(a) + Vector2(0.5, 0.5)) * mpc
	var to: Vector2 = (Vector2(b) + Vector2(0.5, 0.5)) * mpc
	var c: Color = UnitLayer.ATTACK_MOVE if _held_attack else _style.order_marker
	var at: Callable = func(m: Vector2) -> Vector2: return inv * view.world_to_screen(_px(m / mpc))
	draw_line(at.call(from), at.call(to), c, 3.0, true)
	var spots: Array[Vector2] = WorldOrders.line_spots(from, to, n) if n > 0 else [] as Array[Vector2]
	if not parts[1].is_empty():
		spots.append((Vector2(_behind_line(a, b, n == 0)) + Vector2(0.5, 0.5)) * mpc)
	for spot: Vector2 in spots:
		draw_arc(at.call(spot), 8.0, 0.0, TAU, 20, c, 3.0, true)
	var mid: Vector2 = at.call((from + to) * 0.5)
	var ahead: Vector2 = (at.call((from + to) * 0.5 + WorldOrders.line_facing(from, to) * mpc) as Vector2 - mid).normalized()
	var tip: Vector2 = mid + ahead * 60.0
	draw_line(mid, tip, c, 4.0, true)
	draw_colored_polygon(PackedVector2Array([tip + ahead * 14.0, tip + ahead.orthogonal() * 9.0, tip - ahead.orthogonal() * 9.0]), c)


## The cells the dragged line will cover: filled where works can go,
## outlined where they cannot.
func _draw_build_line(inv: Transform2D) -> void:
	var cells: Array[Vector2i] = []
	if _line_from.x >= 0 and FieldWorks.is_line_kind(_build_kind):
		cells = _sim.works_line(_line_from, _line_to)
	elif _line_from.x >= 0:
		cells = [_line_from]
	elif _sim.map.in_bounds(_line_to):
		cells = [_line_to]
	var half: float = float(_style.cell_px) * 0.35
	var col: Color = Color(0.85, 0.62, 0.25)
	for c: Vector2i in cells:
		# On the ground, so the squares turn with the camera.
		var mid: Vector2 = (Vector2(c) + Vector2(0.5, 0.5)) * float(_style.cell_px)
		var quad: PackedVector2Array = PackedVector2Array()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			quad.append(inv * view.world_to_screen(mid + corner * half))
		if FieldWorks.can_build(_sim.map, c):
			var fill: Color = col
			fill.a = 0.45
			draw_colored_polygon(quad, fill)
		quad.append(quad[0])
		draw_polyline(quad, col, 1.5)


func _to_world(screen: Vector2) -> Vector2:
	return view.screen_to_world(screen)


## Where a click at `screen` lands: on the squad or vehicle whose map symbol
## is there, else on the ground.
func _pick_world(screen: Vector2) -> Vector2:
	var e: GroupUnit = mark_under.call(screen) if mark_under.is_valid() else null
	if e is Squad:
		for s: Soldier in (e as Squad).soldiers:
			if s.state != Soldier.State.DEAD:
				return _px(s.ground_pos() / _sim.map.config.meters_per_cell)
	elif e != null:
		return _px(_sim.world_cells(e))
	return _to_world(screen)


## Drops dead units from the selection; call after simulation ticks.
func prune_dead() -> void:
	var before: int = _layer.selected.size()
	for id: int in _formation.keys():
		if _sim.unit(id) == null:
			_formation.erase(id)
	for id: int in _layer.selected.keys():
		var e: GroupUnit = _sim.any_unit(id)
		if e == null or not e.is_alive():
			_layer.selected.erase(id)
	if _layer.selected.size() != before:
		selection_changed.emit(_layer.selected.size())


# --- Squads and vehicles (Peanut 2026-12-21: group > squad > unit) ----------

## Own squads and vehicles still fighting (passengers too).
func _world_own() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	out.append_array(_sim.squads_of(side))
	out.append_array(_sim.vehicles_of(side))
	return out


## A point in cells as view pixels.
func _px(cells: Vector2) -> Vector2:
	return cells * float(_style.cell_px)


## The squad (by its nearest soldier) or vehicle of `of_side` under `world`
## (view pixels), or null; enemies only when seen.
func _world_at(world: Vector2, of_side: int) -> GroupUnit:
	if _sim.soldier_world == null:
		return null
	var at: Vector2 = world / float(_style.cell_px) * _sim.map.config.meters_per_cell
	var reach: float = MapScale.standard_cells_to_meters(WORLD_PICK_CELLS)
	var best: GroupUnit = null
	var best_d: float = reach
	for v: CombatVehicle in _sim.soldier_world.vehicles:
		if v.side != of_side or v.dead or not _sim.vision.sees_id(side, v.id, v.side):
			continue
		var d: float = v.ground_pos().distance_to(at)
		if d <= best_d * 1.5:
			best = v
			best_d = d / 1.5
	for sq: Squad in _sim.soldier_world.squads:
		if sq.side != of_side or sq.riding != null or not _sim.vision.sees_id(side, sq.id, sq.side) \
				or sq.center.distance_to(at) > SoldierRules.COHESION_M * 2.0 + reach:
			continue
		for s: Soldier in sq.soldiers:
			if s.state == Soldier.State.DEAD:
				continue
			var d: float = s.ground_pos().distance_to(at)
			if d < best_d:
				best = sq
				best_d = d
	return best


## The soldier of `e` (a squad) nearest `world`, or null.
func _soldier_at(world: Vector2, e: GroupUnit) -> Soldier:
	if not (e is Squad):
		return null
	var at: Vector2 = world / float(_style.cell_px) * _sim.map.config.meters_per_cell
	var best: Soldier = null
	var best_d: float = INF
	for s: Soldier in (e as Squad).soldiers:
		if s.state != Soldier.State.DEAD and s.ground_pos().distance_to(at) < best_d:
			best = s
			best_d = s.ground_pos().distance_to(at)
	return best


## The levels a click on `e` steps through, each [ids, one soldier]: its
## squad or section (the card), the single soldier (his squad stays what
## takes orders) or vehicle, then its general's whole group. Repeats dropped.
func world_levels(e: GroupUnit) -> Array[Array]:
	var levels: Array[Array] = []
	_add_level(levels, _card_ids(e), false)
	_add_level(levels, PackedInt32Array([e.id]), e is Squad)
	var army: Army = _sim.armies[side]
	var g: int = army.group(e.id) if army != null else Army.IDLE
	if g != Army.IDLE:
		var all: PackedInt32Array = PackedInt32Array()
		for u: SimUnit in _sim.group_members(side, g):
			if _selectable(u):
				all.append(u.id)
		for m: GroupUnit in _sim.world_members(side, g):
			all.append(m.id)
		all.sort()
		if all != levels[0][0]:
			_add_level(levels, all, false)
	return levels


static func _add_level(levels: Array[Array], ids: PackedInt32Array, one_soldier: bool) -> void:
	if levels.is_empty() or levels.back()[0] != ids or levels.back()[1] != one_soldier:
		levels.append([ids, one_soldier])


## A click on own `e` (soldier `s` of a squad) steps on from what is
## selected now (world_levels), back to the first after the last; anything
## else selected starts with its squad or section. `add` (Shift) puts just his
## squad or section in the selection, or takes it out again.
func _drill(e: GroupUnit, s: Soldier, add: bool) -> void:
	if add:
		_toggle_card(e)
		return
	var levels: Array[Array] = world_levels(e)
	var now: PackedInt32Array = selected_ids()
	var next: int = 0
	for i: int in levels.size():
		if levels[i][0] == now and levels[i][1] == (focus_soldier != 0):
			next = (i + 1) % levels.size()
			break
	_layer.selected.clear()
	for id: int in levels[next][0]:
		_layer.selected[id] = true
	focus_soldier = s.id if levels[next][1] and s != null else 0
	var army: Army = _sim.armies[side]
	if army != null and army.group(e.id) != Army.IDLE:
		set_active_group(army.group(e.id))
	selection_changed.emit(_layer.selected.size())


## Shift + click: `e`'s squad or section joins the selection or leaves it.
func _toggle_card(e: GroupUnit) -> void:
	var card: PackedInt32Array = _card_ids(e)
	var had: bool = _layer.selected.has(e.id)
	for id: int in card:
		if had:
			_layer.selected.erase(id)
		else:
			_layer.selected[id] = true
	focus_soldier = 0
	selection_changed.emit(_layer.selected.size())


## Everyone who came in on the same card as `e`: the squad, or the
## section's vehicles still running.
func _card_ids(e: GroupUnit) -> PackedInt32Array:
	var card: PackedInt32Array = PackedInt32Array()
	if e is CombatVehicle:
		for v: CombatVehicle in _sim.soldier_world.section((e as CombatVehicle).section):
			if not v.dead:
				card.append(v.id)
	else:
		card.append(e.id)
	card.sort()
	return card


## Selects exactly `ids` (a line of the general bar's member list).
func select_ids(ids: PackedInt32Array) -> void:
	_layer.selected.clear()
	focus_soldier = 0
	for id: int in ids:
		var e: GroupUnit = _sim.any_unit(id)
		if e != null and e.side == side and e.is_alive():
			_layer.selected[id] = true
	selection_changed.emit(_layer.selected.size())


func _any_world(ids: PackedInt32Array) -> bool:
	for id: int in ids:
		if _sim.world_unit(id) != null:
			return true
	return false


func _selected_squads() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for id: int in selected_ids():
		if _sim.squad(id) != null:
			out.append(id)
	return out


func _order_world_attack(t: GroupUnit) -> void:
	var ids: PackedInt32Array = selected_ids()
	if ids.is_empty():
		return
	ordered.emit()
	_sim.issue(SimCommand.attack(side, ids, t.id))
	_marker_pos = _px(_sim.world_cells(t))
	_marker_left = MARKER_SEC
	_marker_attack = true
	queue_redraw()


func _order_world_board(v: CombatVehicle) -> void:
	ordered.emit()
	_sim.issue(SimCommand.board(side, _selected_squads(), v.id))
	_marker_pos = _px(_sim.world_cells(v))
	_marker_left = MARKER_SEC
	queue_redraw()


## Closest unit of `of_side` under `world` (-1 = any side), or null.
func _unit_at(world: Vector2, of_side: int) -> SimUnit:
	var best: SimUnit = null
	var best_d: float = INF
	for u: SimUnit in _sim.units:
		if not _layer.shows(u) or (of_side >= 0 and u.side != of_side):
			continue
		var d: float = _layer.click_distance(u, world)
		if d <= _layer.pick_radius(u) and d < best_d:
			best_d = d
			best = u
	return best


func _select_click(world: Vector2, add: bool) -> void:
	var hit: GroupUnit = _world_at(world, side)
	if hit != null:
		_drill(hit, _soldier_at(world, hit), add)
		return
	focus_soldier = 0
	var best: SimUnit = _unit_at(world, side)
	if best != null and not _selectable(best):
		best = null
	if not add:
		_layer.selected.clear()
	if best != null:
		if add and _layer.selected.has(best.id):
			_layer.selected.erase(best.id)
		else:
			_layer.selected[best.id] = true
	selection_changed.emit(_layer.selected.size())


## Selects own units whose ground point shows inside the screen rectangle.
func _select_box(screen_rect: Rect2, add: bool) -> void:
	if not add:
		_layer.selected.clear()
	focus_soldier = 0
	for u: SimUnit in _sim.units:
		if u.side == side and _selectable(u) and screen_rect.has_point(view.world_to_screen(_layer.world_pos(u))):
			_layer.selected[u.id] = true
	for e: GroupUnit in _world_own():
		if screen_rect.has_point(view.world_to_screen(_px(_sim.world_cells(e)))):
			_layer.selected[e.id] = true
	selection_changed.emit(_layer.selected.size())


func _selectable(u: SimUnit) -> bool:
	return u.on_map() and not u.type.structure and not u.is_convoy()


func _order_attack(t: SimUnit) -> void:
	if not _layer.selected.is_empty():
		ordered.emit()
	var ids: PackedInt32Array = selected_ids()
	if ids.is_empty():
		return
	_sim.issue(SimCommand.attack(side, ids, t.id))
	var unable: PackedStringArray = PackedStringArray()
	for id: int in ids:
		var u: SimUnit = _sim.unit(id)
		if u == null or u == t:
			continue
		var note: String = ""
		if u.type.weapon == null or not u.type.weapon.may_target(t.type.kind):
			note = "%s打不了%s" % [u.type.display_name, t.type.display_name]
		elif _sim.pen_factor(u, t) <= 0.0:
			note = "%s打不穿%s" % [u.type.display_name, t.type.display_name]
		if note != "" and not unable.has(note):
			unable.append(note)
	if not unable.is_empty():
		order_note.emit("、".join(unable))
	_marker_pos = _layer.world_pos(t)
	_marker_left = MARKER_SEC
	_marker_attack = true
	queue_redraw()


## Attack arrow: the selection attack-moves to `world` together.
func _order_arrow(world: Vector2) -> void:
	if not _layer.selected.is_empty():
		ordered.emit()
	var ids: PackedInt32Array = selected_ids()
	var cell: Vector2i = Vector2i((world / float(_style.cell_px)).floor())
	if ids.is_empty() or not _sim.map.in_bounds(cell):
		return
	if not _sim.map.is_playable(cell):
		order_note.emit(OUTSIDE_NOTE)
		return
	if _all_retreating(ids):
		return
	_sim.issue(SimCommand.arrow_move(side, ids, cell))
	if ids.size() > 1:
		order_note.emit("攻擊箭頭：%d 個單位一起推進" % ids.size())
	_marker_pos = (Vector2(cell) + Vector2(0.5, 0.5)) * float(_style.cell_px)
	_marker_left = MARKER_SEC
	_marker_attack = true
	queue_redraw()


## Selected infantry boards `t`; anything else selected moves next to it.
func _order_board(t: SimUnit) -> void:
	if not _layer.selected.is_empty():
		ordered.emit()
	var riders: PackedInt32Array = PackedInt32Array()
	var others: PackedInt32Array = PackedInt32Array()
	for id: int in selected_ids():
		if id == t.id:
			continue
		var u: SimUnit = _sim.unit(id)
		if u != null and u.type.kind == UnitType.Kind.INFANTRY:
			riders.append(id)
		else:
			others.append(id)
	if not riders.is_empty():
		_sim.issue(SimCommand.board(side, riders, t.id))
	if not others.is_empty():
		_sim.issue(SimCommand.move(side, others, t.cell()))
	_marker_pos = _layer.world_pos(t)
	_marker_left = MARKER_SEC
	queue_redraw()


## A button went down on a move order: it is given when the button comes up.
func _hold_order(mb: InputEventMouseButton, attack: bool) -> void:
	_held_button = mb.button_index
	_held_from = mb.position
	_held_to = mb.position
	_held_queued = mb.shift_pressed
	_held_attack = attack
	_lining = false


func _drop_held_order() -> void:
	_held_button = 0
	_lining = false
	queue_redraw()


func _give_held_order() -> void:
	var line: bool = _lining and _cell_at(_held_from) != _cell_at(_held_to)
	_drop_held_order()
	if line:
		_order_line(_cell_at(_held_from), _cell_at(_held_to), _held_queued, _held_attack)
	elif not (_held_attack or _held_queued) and _order_garrison(_cell_at(_held_from)):
		return
	else:
		_order_move(_to_world(_held_from), _held_queued, _held_attack)


## The infantry selected goes into the building on `cell`; false when there is
## none standing there or no infantry on foot is selected.
func _order_garrison(cell: Vector2i) -> bool:
	var squads: PackedInt32Array = _selected_squads()
	if squads.is_empty() or _sim.soldier_world == null or not _sim.map.is_playable(cell) or Garrison.house_at(_sim.soldier_world, cell) == null \
			or _all_retreating(selected_ids()):
		return false
	ordered.emit()
	_sim.issue(SimCommand.garrison(side, selected_ids(), cell))
	order_note.emit("進駐建築（一棟一班）")
	_marker_pos = (Vector2(cell) + Vector2(0.5, 0.5)) * float(_style.cell_px)
	_marker_left = MARKER_SEC
	_marker_attack = false
	queue_redraw()
	return true


## [the squads and vehicles that line up, the trucks that wait behind them];
## a squad on board goes with its vehicle.
func _line_parts(ids: PackedInt32Array) -> Array[PackedInt32Array]:
	var front: PackedInt32Array = PackedInt32Array()
	var rear: PackedInt32Array = PackedInt32Array()
	for id: int in ids:
		var sq: Squad = _sim.squad(id)
		if _sim.unit(id) != null:
			rear.append(id)
		elif sq == null or sq.riding == null:
			front.append(id)
	return [front, rear]


const REAR_CELLS: float = 4.0


## Where trucks go on a line order: behind its middle, or on it when `alone`.
func _behind_line(from: Vector2i, to: Vector2i, alone: bool) -> Vector2i:
	var at: Vector2 = (Vector2(from) + Vector2(to)) * 0.5 + Vector2(0.5, 0.5)
	var back: Vector2i = Vector2i((at - WorldOrders.line_facing(Vector2(from), Vector2(to)) * _sim.std_cells(REAR_CELLS)).floor())
	if alone or not _sim.map.in_bounds(back) or not _sim.map.is_playable(back):
		return Vector2i(at.floor())
	return back


## The selection lines up from `from` to `to`, facing the line's left-hand side.
func _order_line(from: Vector2i, to: Vector2i, queued: bool, attack: bool) -> void:
	var ids: PackedInt32Array = selected_ids()
	if ids.is_empty():
		return
	ordered.emit()
	for c: Vector2i in [from, to] as Array[Vector2i]:
		if not _sim.map.in_bounds(c) or not _sim.map.is_playable(c):
			order_note.emit(OUTSIDE_NOTE)
			return
	if _all_retreating(ids):
		return
	var parts: Array[PackedInt32Array] = _line_parts(ids)
	if not parts[0].is_empty():
		_sim.issue(SimCommand.line_move(side, parts[0], from, to, queued, attack))
	if not parts[1].is_empty():
		_sim.issue(SimCommand.move(side, parts[1], _behind_line(from, to, parts[0].is_empty()), queued, attack))
	_marker_pos = _px((Vector2(from) + Vector2(to)) * 0.5 + Vector2(0.5, 0.5))
	_marker_left = MARKER_SEC
	_marker_attack = attack
	queue_redraw()


## `queued` (Shift) runs the move after the current ones; `attack` makes it
## an attack-move.
func _order_move(world: Vector2, queued: bool = false, attack: bool = false) -> void:
	if not _layer.selected.is_empty():
		ordered.emit()
	var ids: PackedInt32Array = selected_ids()
	var cell: Vector2i = Vector2i((world / float(_style.cell_px)).floor())
	if ids.is_empty() or not _sim.map.in_bounds(cell):
		return
	if not _sim.map.is_playable(cell):
		order_note.emit(OUTSIDE_NOTE)
		return
	if _all_retreating(ids):
		return
	var shape: Formation.Shape = _formation.get(ids[0], Formation.Shape.NONE)
	# Squads and vehicles spread out by themselves (Simulation._run_world).
	if _any_world(ids):
		shape = Formation.Shape.NONE
	for id: int in ids:
		if _formation.get(id, Formation.Shape.NONE) != shape:
			shape = Formation.Shape.NONE
	if shape == Formation.Shape.NONE or ids.size() < 2:
		_sim.issue(SimCommand.move(side, ids, cell, queued, attack))
	else:
		_order_formation_move(ids, cell, shape, queued, attack)
	_marker_pos = (Vector2(cell) + Vector2(0.5, 0.5)) * float(_style.cell_px)
	_marker_left = MARKER_SEC
	_marker_attack = attack
	queue_redraw()


## One move per unit to its slot of `shape` around `cell`, facing away from
## where the group is now. Slots on ground the unit cannot cross shift to
## the nearest free cell it can.
func _order_formation_move(ids: PackedInt32Array, cell: Vector2i, shape: Formation.Shape, queued: bool = false, attack: bool = false) -> void:
	var cell_size: float = float(_style.cell_px)
	var at: Array[Vector2] = []
	var centre: Vector2 = Vector2.ZERO
	for id: int in ids:
		var p: Vector2 = _layer.world_pos(_sim.unit(id)) / cell_size
		at.append(p)
		centre += p
	centre /= float(ids.size())
	var target: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	var slot_pos: Array[Vector2] = Formation.slots(shape, ids.size(), target, target - centre)
	var pick: PackedInt32Array = Formation.assign(at, slot_pos)
	var used: Dictionary = {}
	for i: int in ids.size():
		var u: SimUnit = _sim.unit(ids[i])
		var dest: Vector2i = _free_cell(Vector2i(slot_pos[pick[i]].floor()), u.type.vehicle, used)
		used[dest] = true
		_sim.issue(SimCommand.move(side, PackedInt32Array([ids[i]]), dest, queued, attack))


## `want`, or the closest in-bounds cell within a few steps that `vehicle`
## can stand on and no other slot took; `want` clamped to the map otherwise.
func _free_cell(want: Vector2i, vehicle: bool, used: Dictionary) -> Vector2i:
	for r: int in 4:
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c: Vector2i = want + Vector2i(dx, dy)
				if not used.has(c) and Movement.passable(_sim.map, c, vehicle):
					return c
	return want.clamp(Vector2i.ZERO, Vector2i(_sim.map.width - 1, _sim.map.height - 1))


# --- For the pre-battle deployment (SetupController) ------------------------

## The player's own squad, vehicle or card unit under `screen`, or null.
func own_at(screen: Vector2) -> GroupUnit:
	var world: Vector2 = _pick_world(screen)
	var e: GroupUnit = _world_at(world, side)
	if e != null:
		return e
	var u: SimUnit = _unit_at(world, side)
	return u if u != null and _selectable(u) else null


## A plain left click (or double click) at `screen`.
func click(screen: Vector2, add: bool, double: bool) -> void:
	if double:
		_select_same_type(_pick_world(screen), add)
	else:
		_select_click(_pick_world(screen), add)
