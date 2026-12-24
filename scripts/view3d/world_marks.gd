class_name WorldMarks
extends RefCounted
## Map symbols floating over squads and vehicle sections in the 3D view: the
## unit's UnitSymbol, a strength bar under it and, on the player's own, the
## group's number. They keep their size at every zoom, so units can be found
## and told apart when the figures are only a few pixels high. Reads the
## simulation, changes nothing; Overlay3D draws it.

const SYMBOL_H: float = 14.0
const BAR_H: float = 3.0
## Gap between the ground point and the symbol: pixels, plus cells of height
## for the figures under it.
const LIFT_PX: float = 14.0
const LIFT_CELLS: float = 0.75
const REFRESH_SEC: float = 0.2
## How quickly marks follow their units (per second).
const GLIDE: float = 10.0
const GROUP_FONT: int = 14

var _list: Array[MemberStatus] = []
var _wait: float = 0.0
## First id of a card -> its drawn place, cells.
var _at: Dictionary[int, Vector2] = {}
## First id -> the mark's rectangle on screen this frame.
var _rects: Dictionary[int, Rect2] = {}


## Call once per frame before draw().
func update(sim: Simulation, viewer: int, delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = REFRESH_SEC
		_list = _seen(sim, viewer)
		var keep: Dictionary[int, Vector2] = {}
		for m: MemberStatus in _list:
			if _at.has(m.ids[0]):
				keep[m.ids[0]] = _at[m.ids[0]]
		_at = keep
	var follow: float = 1.0 - exp(-GLIDE * delta)
	for m: MemberStatus in _list:
		var id: int = m.ids[0]
		_at[id] = _at[id].lerp(m.at, follow) if _at.has(id) else m.at


static func _seen(sim: Simulation, viewer: int) -> Array[MemberStatus]:
	var units: Array[GroupUnit] = []
	if sim.soldier_world == null:
		return []
	for sq: Squad in sim.soldier_world.squads:
		if sq.is_alive() and sq.riding == null and sim.vision.sees_id(viewer, sq.id, sq.side):
			units.append(sq)
	for v: CombatVehicle in sim.soldier_world.vehicles:
		if not v.dead and sim.vision.sees_id(viewer, v.id, v.side):
			units.append(v)
	return MemberStatus.list(units, sim.soldier_world, sim.map.config.meters_per_cell)


## `to_screen`: Callable(cells) -> screen pixels. `selected`: ids picked.
func draw(c: CanvasItem, to_screen: Callable, px_per_cell: float, selected: Dictionary[int, bool], army: Army) -> void:
	_rects.clear()
	var view: Rect2 = c.get_viewport_rect().grow(20.0)
	for m: MemberStatus in _list:
		var at: Vector2 = to_screen.call(_at[m.ids[0]])
		at.y -= LIFT_PX + LIFT_CELLS * px_per_cell
		if not view.has_point(at):
			continue
		var half: Vector2 = Vector2(SYMBOL_H * UnitSymbol.RATIO, SYMBOL_H) * 0.5
		var own: bool = army != null and m.side == army.side
		_rects[m.ids[0]] = Rect2(at - half, half * 2.0 + Vector2(0, BAR_H + 4.0)).grow(2.0)
		if selected.has(m.ids[0]):
			c.draw_rect(Rect2(at - half, half * 2.0).grow(3.5), UiTheme.TEXT, false, 2.0)
		UnitSymbol.draw(c, at, SYMBOL_H, m.type.id, m.side)
		var drop: float = half.y * (1.0 if m.side == GameMap.Side.PLAYER else UnitSymbol.DIAMOND) + 3.0
		var bar: Rect2 = Rect2(at + Vector2(-half.x, drop), Vector2(half.x * 2.0, BAR_H))
		c.draw_rect(bar.grow(1.0), Color(UnitSymbol.INK, 0.85))
		c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(m.strength, 0.0, 1.0), BAR_H)), MemberStatus.strength_color(m.strength))
		if m.doing == MemberStatus.Doing.PINNED or m.doing == MemberStatus.Doing.FIGHTING:
			var dot: Vector2 = at + Vector2(half.x + 5.0, -half.y + 2.0)
			c.draw_circle(dot, 4.0, UnitSymbol.INK)
			c.draw_circle(dot, 3.0, MemberStatus.DOING_COLORS[m.doing])
		if own:
			var g: int = army.group(m.ids[0])
			if g != Army.IDLE:
				var foot: Vector2 = at + Vector2(-half.x - 10.0, 5.0)
				c.draw_string_outline(UiTheme.stencil(800), foot, str(g + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, GROUP_FONT, 5, UnitSymbol.INK)
				c.draw_string(UiTheme.stencil(800), foot, str(g + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, GROUP_FONT, UiTheme.TEXT)


## First id of the card whose mark is under `screen`, or 0.
func id_at(screen: Vector2) -> int:
	for id: int in _rects:
		if _rects[id].has_point(screen):
			return id
	return 0
