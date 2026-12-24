class_name PointState
extends RefCounted
## What the view shows about one point of interest, read from CapturePoints.

const NOBODY: int = CellGroup.NO_OWNER

var name: String = ""
## GameMap.Side holding it, or NOBODY.
var owner: int = NOBODY
## Side taking it (also while contested), or NOBODY.
var taker: int = NOBODY
## 0..1 of the way to being taken.
var share: float = 0.0
## Both sides stand on it, so the count is paused.
var contested: bool = false


static func of(sim: Simulation, i: int) -> PointState:
	var s: PointState = PointState.new()
	s.name = sim.map.poi_name[i] if i < sim.map.poi_name.size() else ""
	s.owner = sim.points.owner[i]
	s.taker = sim.points.taker[i]
	s.share = sim.points.share(i) if s.taker != NOBODY else 0.0
	s.contested = sim.points.presence[i] == 3
	return s


static func color_of(side: int) -> Color:
	return UiTheme.side_color(side) if side >= 0 else UiTheme.UNKNOWN


## Seconds left until the taker has it.
func seconds_left() -> int:
	return ceili((1.0 - share) * CapturePoints.CAPTURE_TICKS / float(Simulation.TICK_RATE))
