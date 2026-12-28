class_name SkillMarks
extends RefCounted
## Which squads and vehicles a skill card or command skill is working on: a
## ring on the ground round each man or vehicle, and a small icon per effect
## over them. Zoomed out, where the figures are a few pixels, one ring per
## squad. Reads the simulation, changes nothing; Overlay3D draws it.

## SPEED: 強行軍、裝甲突擊、緊急撤退、突破. RAPID: 火力壓制. APS: 主動防護.
## SHIELD: 附加裝甲. AMBUSH: 伏擊. MEND: 戰地修復、空投補給、戰場維修.
enum Kind { SPEED, RAPID, APS, SHIELD, AMBUSH, MEND }

const COLORS: Array[Color] = [Color("9cf06a"), Color("ffb04a"), Color("6fc8ff"), Color("d8e4f0"), Color("d79bff"), Color("6af0b4")]
## How long a mended unit shows it.
const MEND_TICKS: int = 4 * Simulation.TICK_RATE
const MAN_RING_M: float = 2.2
const SQUAD_RING_M: float = 16.0
const RING_POINTS: int = 20
const ICON: float = 7.0
## Icons stand this far over the unit: pixels, plus cells of height. When its
## map symbol (WorldMarks) shows they stand to the right of that instead.
const LIFT_PX: float = 14.0
const LIFT_CELLS: float = 0.5
const STEP: float = ICON * 2.6


## What works on `u` now. An ambush shows only to its own side (`own`).
static func active(sim: Simulation, u: GroupUnit, own: bool) -> Array[Kind]:
	var out: Array[Kind] = []
	if sim.tick < u.boost_until or _breaking_through(sim, u.side):
		out.append(Kind.SPEED)
	if sim.tick < u.rapid_until:
		out.append(Kind.RAPID)
	if sim.tick < u.aps_until:
		out.append(Kind.APS)
	if u is CombatVehicle and (u as CombatVehicle).shield > 0.0:
		out.append(Kind.SHIELD)
	if own and u.ambush_armed:
		out.append(Kind.AMBUSH)
	if sim.tick - u.mended_tick < MEND_TICKS:
		out.append(Kind.MEND)
	return out


static func _breaking_through(sim: Simulation, side: int) -> bool:
	var a: Army = sim.armies[side]
	if a == null:
		return false
	for i: int in a.generals.size():
		if a.generals[i].skill.id == GeneralSkills.BREAKTHROUGH and a.skill_active(i, sim.tick):
			return true
	return false


## `to_screen`: Callable(cells) -> screen pixels.
static func draw_all(c: CanvasItem, sim: Simulation, viewer: int, to_screen: Callable, px_per_cell: float, marks: WorldMarks) -> void:
	if sim.soldier_world == null:
		return
	var view: Rect2 = c.get_viewport_rect().grow(40.0)
	var near: bool = px_per_cell >= WorldMarks.GONE_PPC
	var mpc: float = sim.map.config.meters_per_cell
	var lift: float = LIFT_PX + LIFT_CELLS * px_per_cell
	var units: Array[GroupUnit] = []
	units.append_array(sim.soldier_world.squads)
	units.append_array(sim.soldier_world.vehicles)
	for u: GroupUnit in units:
		if not u.is_alive() or (u is Squad and (u as Squad).riding != null) or not Viewer.sees_id(sim.vision, viewer, u.id, u.side):
			continue
		var kinds: Array[Kind] = active(sim, u, Viewer.owns(viewer, u.side))
		if kinds.is_empty():
			continue
		var at: Vector2 = to_screen.call(sim.world_cells(u))
		if not view.has_point(at):
			continue
		var color: Color = Color(COLORS[kinds[0]], 0.85)
		if u is CombatVehicle:
			_ring(c, to_screen, sim.world_cells(u), ((u as CombatVehicle).half.length() + 1.0) / mpc, color)
		elif near:
			for s: Soldier in (u as Squad).soldiers:
				if s.is_ok():
					_ring(c, to_screen, s.ground_pos() / mpc, MAN_RING_M / mpc, color)
		else:
			_ring(c, to_screen, sim.world_cells(u), SQUAD_RING_M / mpc, color)
		var symbol: Rect2 = marks.rect_of(u.id)
		var first: Vector2 = at + Vector2((kinds.size() - 1) * -0.5 * STEP, -lift)
		if symbol.has_area():
			first = Vector2(symbol.end.x + ICON + 8.0, symbol.get_center().y)
		elif not near:
			continue  # the section's first vehicle carries the icons
		for i: int in kinds.size():
			draw_icon(c, first + Vector2(i * STEP, 0.0), kinds[i])


static func _ring(c: CanvasItem, to_screen: Callable, at: Vector2, r: float, color: Color) -> void:
	var line: PackedVector2Array = PackedVector2Array()
	for i: int in RING_POINTS + 1:
		line.append(to_screen.call(at + Vector2.from_angle(TAU * i / RING_POINTS) * r))
	c.draw_polyline(line, color, 2.0, true)


static func draw_icon(c: CanvasItem, at: Vector2, kind: Kind) -> void:
	var col: Color = COLORS[kind]
	c.draw_circle(at, ICON + 3.0, Color(UnitSymbol.INK, 0.8))
	c.draw_arc(at, ICON + 3.0, 0.0, TAU, 24, col, 1.2, true)
	match kind:
		Kind.SPEED:  # two chevrons
			for x: float in [-3.5, 1.5]:
				c.draw_polyline(PackedVector2Array([at + Vector2(x, -4), at + Vector2(x + 4, 0), at + Vector2(x, 4)]), col, 2.0, true)
		Kind.RAPID:  # three rounds
			for x: float in [-4.0, 0.0, 4.0]:
				c.draw_line(at + Vector2(x, 4), at + Vector2(x, -2), col, 2.4)
				c.draw_circle(at + Vector2(x, -3), 1.2, col)
		Kind.APS:  # a dome over the vehicle
			c.draw_arc(at + Vector2(0, 3), 6.0, PI, TAU, 16, col, 2.0, true)
			c.draw_rect(Rect2(at + Vector2(-2.5, 0), Vector2(5, 3)), col)
		Kind.SHIELD:
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-4.5, -5), at + Vector2(4.5, -5), at + Vector2(4.5, 0), at + Vector2(0, 5.5), at + Vector2(-4.5, 0)]), col)
		Kind.AMBUSH:  # crosshair
			c.draw_arc(at, 4.0, 0.0, TAU, 16, col, 1.5, true)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				c.draw_line(at + d * 2.0, at + d * 6.5, col, 1.5)
		Kind.MEND:
			c.draw_rect(Rect2(at + Vector2(-1.5, -5), Vector2(3, 10)), col)
			c.draw_rect(Rect2(at + Vector2(-5, -1.5), Vector2(10, 3)), col)
