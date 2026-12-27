class_name SightingMarks
extends RefCounted
## 最後目擊標記 drawn on the map: the faded symbol of an enemy where the
## viewing side last saw it (Sightings), a question mark beside it.

const SYMBOL_H: float = 15.0
const FRESH: float = 0.7
const STALE: float = 0.12


static func shown(sim: Simulation, view_side: int) -> Array[Sightings.Mark]:
	return sim.sightings.lost(view_side) if view_side != Viewer.ALL else ([] as Array[Sightings.Mark])


## Fades as the sighting gets older.
static func alpha(sim: Simulation, m: Sightings.Mark) -> float:
	return lerpf(FRESH, STALE, clampf(float(sim.tick - m.tick) / (Sightings.KEEP_SEC * Simulation.TICK_RATE), 0.0, 1.0))


## `to_screen`: Callable(cells) -> pixels of `c`.
static func draw_all(c: CanvasItem, sim: Simulation, view_side: int, to_screen: Callable) -> void:
	for m: Sightings.Mark in shown(sim, view_side):
		var at: Vector2 = to_screen.call(m.at)
		var a: float = alpha(sim, m)
		UnitSymbol.draw(c, at, SYMBOL_H, m.type.id, m.side, a)
		c.draw_string(UiTheme.stencil(800), at + Vector2(SYMBOL_H * 1.3, 6.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(UiTheme.TEXT, a))
