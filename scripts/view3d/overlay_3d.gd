class_name Overlay3D
extends Control
## Screen-space layer over the 3D view: strength and organization bars,
## selection boxes, control-group numbers, hold brackets, work and buff
## rings, passenger pips, white flags, forced-target lines, tracers, blasts,
## bullet sparks and vehicle explosions. Everything is placed by projecting
## its ground point with the view (camera.unproject_position), and sized from
## the camera's pixels per cell like the 2D UnitLayer sizes from its zoom.

## Smallest unit size used for bars and rings, in screen pixels, so they stay
## readable when zoomed out.
const MIN_UNIT_PX: float = 18.0
const GROUP_FONT_SIZE: int = 12
## A built object with a model of its own has its symbol this much smaller,
## and this far above it (unit cells).
const MODEL_SYMBOL: float = 0.6
const MODEL_SYMBOL_UP: float = 0.75

var _sim: Simulation
var _layer: UnitLayer
var _units: Units3D
var _view: View3D
var _style: StylePack
var _selection: SelectionController
var _time: float = 0.0
## Map symbols over squads and vehicle sections.
var marks: WorldMarks = WorldMarks.new()


func setup(sim: Simulation, layer: UnitLayer, units: Units3D, view: View3D, style: StylePack, selection: SelectionController) -> void:
	_sim = sim
	_layer = layer
	_units = units
	_view = view
	_style = style
	_selection = selection
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_time += delta
	if _sim != null and is_visible_in_tree():
		marks.update(_sim, _layer.view_side, delta)
		queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	var ppc: float = _view.camera.px_per_cell
	var s: float = maxf(ppc * _layer.unit_scale(), MIN_UNIT_PX)
	_draw_booms(ppc)
	for u: SimUnit in _sim.units:
		if not _layer.selected.has(u.id) or not u.forced_target:
			continue
		var t: SimUnit = _sim.unit(u.target_id)
		if t != null and _layer.shows(t):
			draw_line(_at(u), _at(t), Color(_style.unit_colors[GameMap.Side.ENEMY], 0.6), 1.0)
	for u: SimUnit in _sim.units:
		if u.type.is_object() and _layer.shows(u):
			if (Works3D.OBJECT_KIND.has(u.type.object_id) or Objects3D.MODEL_OF.has(u.type.object_id)) and not u.is_blueprint():
				ObjectArt.draw(self, u, _at(u) - Vector2(0.0, MODEL_SYMBOL_UP * s), _style.unit_colors[u.side], s * MODEL_SYMBOL)
			else:
				ObjectArt.draw(self, u, _at(u), _style.unit_colors[u.side], s)
	for u: SimUnit in _sim.units:
		if not _layer.shows(u) or u.type.structure:
			continue
		var p: Vector2 = _at(u)
		if u.routing:
			_draw_white_flag(p, s)
		if u.hold != SimUnit.Hold.NONE:
			_draw_hold(u, p, s)
		if not u.passengers.is_empty():
			_draw_passengers(u, p, s)
		if u.work != SimUnit.Work.NONE:
			var total: int = Simulation.work_total_ticks(u)
			var done: float = 1.0 - float(u.work_ticks) / total
			draw_arc(p, 0.75 * s, -PI * 0.5, -PI * 0.5 + TAU * done, 32, UnitLayer.WORK, 2.5, true)
		if u.aps_ticks > 0 or u.boost_ticks > 0:
			draw_arc(p, 0.85 * s, 0.0, TAU, 32, Color(UnitLayer.BUFF, 0.7), 1.5, true)
		var selected: bool = _layer.selected.has(u.id)
		if selected:
			var r: float = maxf(_layer.pick_radius(u) / float(_style.cell_px) * ppc, s * 0.4) + 3.0
			_draw_box(p, r)
		if selected or u.hp < u.max_hp() or u.org < u.max_org():
			_draw_bars(u, p, s)
		var group: int = _selection.group_of(u.id) if _selection != null else -1
		if group >= 0:
			UnitLayer.draw_group_tag(self, p + Vector2(0.5, 0.42) * s, group, maxf(s * 0.32, GROUP_FONT_SIZE), _style.selection)
	var armies: Array[Army] = [null, null]
	for side: int in 2:
		if not Viewer.owns(_layer.view_side, side):
			continue
		armies[side] = _sim.armies[side]
		for sq: Squad in _sim.squads_of(side):
			var share: float = _sim.squad_works.bridge_done(sq)
			if share >= 0.0:
				draw_arc(_view.world_to_screen(_sim.world_cells(sq) * float(_style.cell_px)), 0.75 * s, -PI * 0.5, -PI * 0.5 + TAU * share, 32,
					UnitLayer.WORK, 2.5, true)
	_draw_shots(ppc)
	_draw_flashes(s)
	var to_screen: Callable = func(cells: Vector2) -> Vector2: return _view.world_to_screen(cells * float(_style.cell_px))
	HqSigns.draw(self, _sim, to_screen, ppc, _view.camera.yaw)
	SightingMarks.draw_all(self, _sim, _layer.view_side, to_screen)
	TrainingMarks.draw_all(self, _sim, _layer.view_side, to_screen)
	marks.draw(self, to_screen, ppc * _sim.std_cells(1.0), _layer.selected, armies)
	SkillMarks.draw_all(self, _sim, _layer.view_side, to_screen, ppc * _sim.std_cells(1.0), marks)


## Muzzle flashes of the guns Units3D saw fire this frame.
func _draw_flashes(s: float) -> void:
	for f: Array in _units.flashes:
		var infantry: bool = f[2]
		var r: float = (0.04 if infantry else 0.08) * s
		var tip: float = float(f[1])
		for q: Vector2 in f[0]:
			var at: Vector2 = _view.world_to_screen(q * float(_style.cell_px))
			var ahead: Vector2 = _view.world_to_screen((q + Vector2.from_angle(tip) * 0.3) * float(_style.cell_px))
			var dir: Vector2 = (ahead - at).normalized()
			var side: Vector2 = dir.orthogonal()
			draw_colored_polygon(PackedVector2Array([at + side * r * 0.6, at + dir * r * 2.4, at - side * r * 0.6]), Color(UnitLayer.FLASH, 0.9))
			draw_circle(at, r, UnitLayer.FLASH)


func _at(u: SimUnit) -> Vector2:
	return _view.world_to_screen(_layer.world_pos(u))


## Selection: corner brackets around the unit.
func _draw_box(p: Vector2, r: float) -> void:
	var l: float = r * 0.45
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q: Vector2 = p + corner * r
		draw_line(q, q - Vector2(corner.x * l, 0.0), _style.selection, 1.5)
		draw_line(q, q - Vector2(0.0, corner.y * l), _style.selection, 1.5)


func _draw_bars(u: SimUnit, p: Vector2, s: float) -> void:
	var size: Vector2 = UnitLayer.HP_BAR * s
	var org_h: float = maxf(UnitLayer.ORG_BAR_H * s, 2.0)
	size.y = maxf(size.y, 3.0)
	var top: Vector2 = p + Vector2(-size.x * 0.5, -0.9 * s)
	var back: Rect2 = Rect2(top - Vector2.ONE, Vector2(size.x, size.y + org_h + 1.0) + Vector2(2, 2))
	draw_rect(back, UnitLayer.HP_BG)
	var f: float = clampf(u.hp / u.max_hp(), 0.0, 1.0)
	var hc: Color = UnitLayer.HP_GOOD if f > UnitLayer.HP_MID_AT else (UnitLayer.HP_MID if f > UnitLayer.HP_LOW_AT else UnitLayer.HP_BAD)
	draw_rect(Rect2(top, Vector2(size.x * f, size.y)), hc)
	for i: int in range(1, u.type.figures):
		var x: float = top.x + size.x * i / u.type.figures
		draw_line(Vector2(x, top.y), Vector2(x, top.y + size.y), UnitLayer.HP_BG, 1.0)
	var otop: Vector2 = top + Vector2(0.0, size.y + 1.0)
	var o: float = clampf(u.org / u.max_org(), 0.0, 1.0)
	var oc: Color = UnitLayer.ORG_ROUTING if u.routing else (UnitLayer.ORG_SUPPRESSED if u.is_suppressed() else UnitLayer.ORG_GOOD)
	draw_rect(Rect2(otop, Vector2(size.x * o, org_h)), oc)
	if u.routing:
		draw_rect(back, UnitLayer.ORG_ROUTING, false, 1.0)
	if u.shield > 0.0:
		var stop: Vector2 = top - Vector2(0.0, size.y * 0.5 + 2.0)
		draw_rect(Rect2(stop, Vector2(size.x * clampf(u.shield / Support.ADDON_SHIELD, 0.0, 1.0), size.y * 0.5)), UnitLayer.SHIELD)


func _draw_hold(u: SimUnit, p: Vector2, s: float) -> void:
	var c: Color = _style.unit_outline if u.hold == SimUnit.Hold.HELD else Color(_style.unit_outline, 0.4)
	var h: float = 0.6 * s
	var l: float = 0.22 * s
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var q: Vector2 = p + corner * h
		draw_line(q, q - Vector2(corner.x * l, 0.0), c, 2.0)
		draw_line(q, q - Vector2(0.0, corner.y * l), c, 2.0)


func _draw_passengers(u: SimUnit, p: Vector2, s: float) -> void:
	var pip: float = UnitLayer.PASSENGER_PIP * s
	var start: Vector2 = p + Vector2(-0.5 * s, 0.55 * s)
	for i: int in u.passengers.size():
		var r: Rect2 = Rect2(start + Vector2(i * pip * 1.4, 0.0), Vector2(pip, pip))
		draw_rect(r, _style.selection)
		draw_rect(r, _style.unit_outline, false, 1.0)
	if u.unload_ticks > 0:
		var done: float = 1.0 - float(u.unload_ticks) / Simulation.UNLOAD_TICKS
		draw_arc(p, 0.7 * s, -PI * 0.5, -PI * 0.5 + TAU * done, 24, _style.selection, 2.0, true)


func _draw_white_flag(p: Vector2, s: float) -> void:
	var foot: Vector2 = p + Vector2(0.55, -0.1) * s
	var top: Vector2 = foot - Vector2(0.0, 0.75 * s)
	draw_line(foot, top, _style.unit_outline, 2.0)
	var wave: float = sin(_time * 6.0) * 0.05 * s
	var flag: PackedVector2Array = PackedVector2Array([top, top + Vector2(0.42 * s, wave), top + Vector2(0.42 * s, 0.26 * s + wave), top + Vector2(0.0, 0.26 * s)])
	draw_colored_polygon(flag, UnitLayer.FLAG)


## Tracers, blasts and sparks the 2D layer keeps (world pixels), projected;
## those that Rounds3D draws already are left out.
func _draw_shots(ppc: float) -> void:
	var k: float = ppc / float(_style.cell_px)
	for e: Array in _layer.shot_effects():
		if e[5]:
			continue
		var to: Vector2 = _view.world_to_screen(e[1])
		if float(e[2]) > 0.0:
			var a: float = float(e[3]) / UnitLayer.BLAST_SEC
			var r: float = float(e[2]) * k
			draw_circle(to, r, Color(UnitLayer.BLAST_COLOR, a * 0.5))
			draw_arc(to, r, 0.0, TAU, 24, Color(UnitLayer.BLAST_COLOR, a), 1.5, true)
		else:
			var from: Vector2 = _view.world_to_screen(e[0])
			var t: float = 1.0 - float(e[3]) / UnitLayer.TRACER_SEC
			draw_line(from.lerp(to, maxf(t - 0.3, 0.0)), from.lerp(to, t), _style.unit_colors[e[4]].lightened(0.6), 1.5)
	for sp: Array in _layer.spark_effects():
		if sp[3] or float(sp[1]) > UnitLayer.SPARK_SEC:
			continue
		var f: float = 1.0 - float(sp[1]) / UnitLayer.SPARK_SEC
		var at: Vector2 = _view.world_to_screen(sp[0])
		var len: float = ppc * 0.35
		for i: int in 4:
			var d: Vector2 = Vector2.from_angle(float(sp[2]) + i * TAU / 4.0 + i * 0.4)
			draw_line(at + d * len * f * 0.5, at + d * len * (0.2 + f), Color(UnitLayer.SPARK, 1.0 - f), 1.2)


## Fireball and smoke when a vehicle is lost.
func _draw_booms(ppc: float) -> void:
	for h: Array in _units.hulks:
		var age: float = h[3]
		var art: UnitArt = h[1]
		if age >= UnitLayer.BOOM_SEC or art.infantry:
			continue
		var xf: Transform2D = h[0]
		var at: Vector2 = _view.world_to_screen(xf.origin * float(_style.cell_px))
		var f: float = age / UnitLayer.BOOM_SEC
		var r: float = float(h[2]) * ppc * lerpf(0.2, 0.7, sqrt(f))
		draw_circle(at, r, Color(UnitLayer.SMOKE, 0.6 * (1.0 - f)))
		draw_circle(at, r * 0.7, Color(UnitLayer.BLAST_COLOR, 1.0 - f))
		draw_circle(at, r * 0.35, Color(UnitLayer.FLASH, maxf(1.0 - f * 2.0, 0.0)))
