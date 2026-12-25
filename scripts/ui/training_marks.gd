class_name TrainingMarks
extends RefCounted
## Units in training drawn on the map at their point or HQ (Training): the
## unit's map symbol, a bar filling up and the seconds left. A side's own
## only; an enemy's training stays unknown.

const SYMBOL_H: float = 16.0
const GAP: float = 36.0
const BAR_W: float = 28.0
const INK: Color = Color("14181c")
## How far below the middle of the place they hang, in screen pixels: clear
## of its name (less in the 2D view, where the name does not show).
const BELOW: float = 66.0
const BELOW_2D: float = 26.0


## `to_screen`: Callable(cells) -> pixels of `c`.
static func draw_all(c: CanvasItem, sim: Simulation, view_side: int, to_screen: Callable, below: float = BELOW) -> void:
	var by_place: Dictionary[Vector2i, Array] = {}
	for t: Training in sim.trainings:
		if Viewer.owns(view_side, t.side):
			var key: Vector2i = Vector2i(t.side, t.place)
			if not by_place.has(key):
				by_place[key] = []
			by_place[key].append(t)
	for key: Vector2i in by_place:
		draw_row(c, (to_screen.call(Training.centre(sim, key.x, key.y)) as Vector2) + Vector2(0.0, below), by_place[key])


## The units `list` (Training) side by side, centred on `at`.
static func draw_row(c: CanvasItem, at: Vector2, list: Array) -> void:
	var x: float = at.x - GAP * (list.size() - 1) * 0.5
	for t: Training in list:
		_draw_one(c, Vector2(x, at.y), t)
		x += GAP


static func _draw_one(c: CanvasItem, at: Vector2, t: Training) -> void:
	c.draw_rect(Rect2(at + Vector2(-GAP * 0.5 + 1.0, -SYMBOL_H * 0.5 - 5.0), Vector2(GAP - 2.0, SYMBOL_H + 29.0)), Color(INK, 0.75))
	UnitSymbol.draw(c, at, SYMBOL_H, t.unit_type, t.side)
	var ink: Color = UiTheme.UNKNOWN if t.paused else UiTheme.GOOD
	var bar: Rect2 = Rect2(at + Vector2(-BAR_W * 0.5, SYMBOL_H * 0.5 + 4.0), Vector2(BAR_W, 4.0))
	c.draw_rect(bar, Color(UiTheme.TEXT, 0.2))
	c.draw_rect(Rect2(bar.position, Vector2(BAR_W * t.share(), bar.size.y)), ink)
	var font: Font = UiTheme.text_font()
	var text: String = "暫停" if t.paused else "%d 秒" % t.seconds_left()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	c.draw_string(font, Vector2(at.x - w * 0.5, bar.end.y + 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
