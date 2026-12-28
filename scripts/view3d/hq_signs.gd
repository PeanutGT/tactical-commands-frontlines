class_name HqSigns
extends RefCounted
## Whose headquarters stands where, over the 3D view. Zoomed out: the map
## symbol of an HQ, bigger than any unit's, on the staff that marks a
## headquarters on military maps, its foot on the spot. Close up the model
## says it (Hq3D) and only the health bar stays. Overlay3D draws it.

const SYMBOL_H: float = 24.0
const STAFF: float = 20.0
const NAME: String = "總部"
const NAME_SIZE: int = 14
const BAR_H: float = 5.0
## Width of the bar close up, in cells, and its least width on screen.
const BAR_CELLS: float = 2.6
## The bar hangs over the bunker, not over the whole site.
const BUNKER: Vector2 = Vector2(2.0, 3.0)
const BUNKER_HIGH: float = 1.0


## `to_screen`: Callable(cells) -> screen pixels.
static func draw(c: CanvasItem, sim: Simulation, to_screen: Callable, px_per_cell: float, yaw: float, tilt: float) -> void:
	var far: float = WorldMarks.opacity(px_per_cell * sim.std_cells(1.0))
	for hq: CellGroup in sim.map.hqs:
		var h: SimUnit = sim.hq[hq.owner]
		var share: float = clampf(h.hp / h.max_hp(), 0.0, 1.0) if h != null else 0.0
		var foot: Vector2 = to_screen.call(hq.center)
		if not c.get_viewport_rect().grow(200.0).has_point(foot):
			continue
		if far > 0.0:
			_symbol(c, foot, hq.owner, share, far)
		if far < 1.0:
			var down: float = deg_to_rad(tilt)
			var tall: float = (ViewMath3D.turned_extent(BUNKER, yaw).y * 0.5 * sin(down) + BUNKER_HIGH * cos(down)) * px_per_cell
			var width: float = BAR_CELLS * px_per_cell
			_bar(c, foot + Vector2(-width * 0.5, -tall - 16.0), width, share, 1.0 - far)


static func _symbol(c: CanvasItem, foot: Vector2, side: int, share: float, alpha: float) -> void:
	var ink: Color = Color(UnitSymbol.INK, alpha)
	var half: Vector2 = Vector2(SYMBOL_H * UnitSymbol.RATIO, SYMBOL_H) * 0.5
	var at: Vector2 = foot + Vector2(half.x, -STAFF - half.y)
	# The staff runs down from the left edge of the frame.
	var top: Vector2 = Vector2(foot.x, at.y)
	c.draw_line(foot, top, ink, 5.0)
	c.draw_line(foot, top, Color(UiTheme.side_color(side), alpha), 2.4)
	c.draw_circle(foot, 3.5, ink)
	UnitSymbol.draw(c, at, SYMBOL_H, &"hq", side, alpha)
	var over: float = half.y * (1.0 if side == GameMap.Side.PLAYER else UnitSymbol.DIAMOND)
	_bar(c, at + Vector2(-half.x, over + 3.0), half.x * 2.0, share, alpha)
	var font: Font = UiTheme.text_font()
	var w: float = font.get_string_size(NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var text: Vector2 = Vector2(at.x - w * 0.5, at.y - over - 6.0)
	c.draw_string_outline(font, text, NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 6, ink)
	c.draw_string(font, text, NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(UiTheme.TEXT, alpha))


static func _bar(c: CanvasItem, at: Vector2, width: float, share: float, alpha: float) -> void:
	var r: Rect2 = Rect2(at, Vector2(width, BAR_H))
	c.draw_rect(r.grow(1.5), Color(UnitSymbol.INK, 0.85 * alpha))
	c.draw_rect(Rect2(at, Vector2(width * share, BAR_H)), Color(MemberStatus.strength_color(share), alpha))
