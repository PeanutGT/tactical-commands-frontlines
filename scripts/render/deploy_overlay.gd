class_name DeployOverlay
extends Node2D
## While a card is dragged (or a field object waits for its click): for a
## deploy order, rings the points (or the HQ) it may train at, the one under
## the cursor brighter; for a unit card, lights up own spawn and control zone; for a support card, shows its reach
## around the cursor. The cell under the cursor is marked green or red. While
## a 運補車隊 waits for its destination, rings the places it may drive to.

const ZONE: Color = Color(0.6, 1.0, 0.5, 0.16)
const OK: Color = Color(0.5, 1.0, 0.4, 0.8)
const BAD: Color = Color(1.0, 0.35, 0.3, 0.8)
const REACH: Color = Color(1.0, 0.85, 0.4, 0.22)
## Radius drawn around the cursor per support card, in standard cells.
const RADIUS: Dictionary[StringName, float] = {
	&"smoke": Support.SMOKE_RADIUS, &"artillery": Support.ARTILLERY_RADIUS,
	&"drone_recon": Support.DRONE_RADIUS, &"aps": Support.APS_RADIUS,
	&"armored_assault": Support.ASSAULT_RADIUS, &"forced_march": Support.BUFF_RADIUS,
	&"fire_suppression": Support.BUFF_RADIUS, &"field_mend": Support.BUFF_RADIUS,
}

var side: int = GameMap.Side.PLAYER
## Card being dragged or FieldObject being placed, SideState.EMPTY for none.
var card: StringName = SideState.EMPTY

var _sim: Simulation
var _style: StylePack
var _spawn_cells: Array[Vector2i] = []
var _cursor: Vector2i = Vector2i(-1, -1)
## Start cell of a 運補車隊 waiting for its destination, (-1, -1) for none.
var _convoy: Vector2i = Vector2i(-1, -1)
## First point of a 彈幕射擊 waiting for its far end, (-1, -1) for none.
var _line: Vector2i = Vector2i(-1, -1)


func setup(sim: Simulation, style: StylePack) -> void:
	_sim = sim
	_style = style
	var t: int = Terrain.Type.PLAYER_SPAWN if side == GameMap.Side.PLAYER else Terrain.Type.ENEMY_SPAWN
	for y: int in sim.map.height:
		for x: int in sim.map.width:
			if sim.map.terrain_at(Vector2i(x, y)) == t:
				_spawn_cells.append(Vector2i(x, y))


func set_card(id: StringName) -> void:
	card = id
	queue_redraw()


func set_convoy(start: Vector2i) -> void:
	_convoy = start
	queue_redraw()


func set_line(start: Vector2i) -> void:
	_line = start
	queue_redraw()


## Cell under the mouse (main.gd works it out through the active view).
func set_cursor(c: Vector2i) -> void:
	if c == _cursor:
		return
	_cursor = c
	if card != SideState.EMPTY or _convoy != Vector2i(-1, -1) or _line != Vector2i(-1, -1):
		queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	var s: float = float(_style.cell_px)
	if _convoy != Vector2i(-1, -1):
		_draw_convoy_goals(s)
		return
	if _line != Vector2i(-1, -1):
		_draw_barrage(_line, _cursor if _sim.map.in_bounds(_cursor) else Vector2i(-1, -1), s)
		return
	if card == SideState.EMPTY:
		return
	if Card.is_support(card):
		_draw_support(s)
		return
	if Card.is_deploy(card):
		_draw_training_places(s)
		return
	if FieldObject.is_object(card):
		_draw_object(s)
		return
	for c: Vector2i in _spawn_cells:
		draw_rect(Rect2(Vector2(c) * s, Vector2(s, s)), ZONE)
	_draw_own_zone(s)
	if _sim.map.in_bounds(_cursor):
		draw_rect(Rect2(Vector2(_cursor) * s, Vector2(s, s)), OK if unit_cell_ok(_cursor) else BAD, false, 2.0)


## Every place a deploy order may go: red when it already trains as many
## units as it can.
func _draw_training_places(s: float) -> void:
	var on: int = Training.place_at(_sim, side, _cursor)
	for p: int in Training.places(_sim, side):
		var full: bool = Training.count_at(_sim, side, p) >= Training.MAX_PER_PLACE
		var at: Vector2 = Training.centre(_sim, side, p) * s
		var r: float = Training.reach_cells(_sim, p) * s
		draw_circle(at, r, Color(BAD if full else OK, 0.34 if p == on else 0.16))
		draw_arc(at, r, 0.0, TAU, 64, BAD if full else OK, 5.0 if p == on else 2.5, true)
	if _sim.map.in_bounds(_cursor):
		draw_rect(Rect2(Vector2(_cursor) * s, Vector2(s, s)), OK if unit_cell_ok(_cursor) else BAD, false, 2.0)


## Whether the dragged unit card or deploy order may be dropped on `c`. A
## deploy order has no unit type until one is picked, so as in
## Simulation.can_deploy it only needs ground a foot unit can stand on.
func unit_cell_ok(c: Vector2i) -> bool:
	if Card.is_deploy(card):
		return Training.check_place(_sim, side, c, false) == Simulation.Deploy.OK
	return _sim.deploy_cell_ok(side, c, Card.is_unit(card) and UnitType.of(card).vehicle)


## Where an object blueprint may go (spawn and control zone), how far its
## infantry must stand, and whether the cursor cell is free.
func _draw_object(s: float) -> void:
	for c: Vector2i in _spawn_cells:
		draw_rect(Rect2(Vector2(c) * s, Vector2(s, s)), ZONE)
	_draw_own_zone(s)
	if not _sim.map.in_bounds(_cursor):
		return
	var at: Vector2 = (Vector2(_cursor) + Vector2(0.5, 0.5)) * s
	draw_arc(at, _sim.map.meters_to_cells(FieldObject.BUILD_REACH_M) * s, 0.0, TAU, 32, REACH, 1.5, true)
	var ok: bool = ObjectWorks.can_place(_sim, side, card, _cursor)
	draw_rect(Rect2(Vector2(_cursor) * s, Vector2(s, s)), OK if ok else BAD, false, 2.0)


## The side's control zone, one square per coarse cell it controls.
func _draw_own_zone(s: float) -> void:
	var inf: InfluenceMap = _sim.influence
	var block: Vector2 = Vector2(inf.step, inf.step) * s
	for r: int in inf.rows:
		for c: int in inf.cols:
			var at: Vector2i = Vector2i(c * inf.step, r * inf.step)
			if _sim.in_own_zone(side, at):
				draw_rect(Rect2(Vector2(at) * s, block), ZONE)


func _draw_support(s: float) -> void:
	if card == &"supply_convoy":
		for i: int in _sim.map.pois.size():
			if _sim.poi_owner[i] == side and not _sim.points.under_attack(i, side):
				draw_circle(_sim.map.pois[i].center * s, _sim.std_cells(Simulation.DEPLOY_NEAR_POINT_CELLS) * s, ZONE)
	if not _sim.map.in_bounds(_cursor):
		return
	var at: Vector2 = (Vector2(_cursor) + Vector2(0.5, 0.5)) * s
	if RADIUS.has(card):
		draw_circle(at, _sim.std_cells(RADIUS[card]) * s, REACH)
	elif card == &"line_barrage":
		var e: SupportEffect = SupportEffect.new()
		e.side = side
		e.cell = _cursor
		SkillPlay.aim_line(_sim, e)
		draw_line((e.at - e.dir * e.half) * s, (e.at + e.dir * e.half) * s, Color(REACH, 0.6), _sim.std_cells(Support.LINE_HALF_WIDTH) * 2.0 * s)
	elif card == &"barrage":
		draw_circle(at, 0.35 * s, Color(REACH, 0.8))
	var ok: bool = Support.can_aim(_sim, side, card, _cursor)
	draw_rect(Rect2(Vector2(_cursor) * s, Vector2(s, s)), OK if ok else BAD, false, 2.0)


## The barrage line from `a` towards `b` as it would land (cut at 200 m).
func _draw_barrage(a: Vector2i, b: Vector2i, s: float) -> void:
	var line: Array = Support.barrage_line(_sim, side, a, b)
	var d: Vector2 = line[1] * line[2] * s
	var mid: Vector2 = line[0] * s
	draw_line(mid - d, mid + d, Color(REACH, 0.6), _sim.std_cells(Support.LINE_HALF_WIDTH) * 2.0 * s)
	draw_circle((Vector2(a) + Vector2(0.5, 0.5)) * s, 0.35 * s, OK)


## Rings every held point (but the start) and the HQ a truck may drive to.
func _draw_convoy_goals(s: float) -> void:
	var from: int = _sim.near_own_point(side, _convoy)
	for i: int in _sim.map.pois.size():
		if _sim.poi_owner[i] == side and i != from:
			draw_arc(_sim.map.pois[i].center * s, _sim.points.radius_cells * s, 0.0, TAU, 48, OK, 3.0, true)
	var h: SimUnit = _sim.hq[side]
	if h != null:
		draw_arc(Vector2(h.pos) / Simulation.SUBCELL * s, _sim.std_cells(Simulation.CONVOY_HQ_REACH_CELLS) * s, 0.0, TAU, 48, OK, 3.0, true)
	draw_circle((Vector2(_convoy) + Vector2(0.5, 0.5)) * s, 0.4 * s, OK)
