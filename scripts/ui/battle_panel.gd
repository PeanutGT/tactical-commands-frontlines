class_name BattlePanel
extends Control
## Top-of-screen battle panel, drawn in code: the clock, and only what counts
## towards the match's goals (VictoryScore.goals). 摧毀總部: each HQ's health
## beside the clock. 據點戰線: one cell per point, as wide as it is worth, the
## player's from the left and the enemy's from the right, with a yellow line
## for each side to get past and the countdown once one has. 雙方士氣: what each
## side has left, points held, and who is being worn down. With both, one
## below the other. The newest events hang below for a while.
## Reads the simulation; never changes it.

const WIDTH: float = 660.0
## The clock and the HQs, and each score below them.
const HEAD_H: float = 38.0
const SCORE_H: float = 64.0
## A score without its figures.
const FOLDED_SCORE_H: float = 30.0
## Deployment's countdown when there is no score to put it in.
const PHASE_H: float = 20.0
const PAD: float = 12.0
const BAR_Y: float = 42.0
const BAR_H: float = 18.0
const LOW_Y: float = 90.0
const HQ_BAR: Vector2 = Vector2(170, 6)
const MORALE_W: float = 58.0
const EVENT_H: float = 17.0
const EVENTS_SHOWN: int = 2
## How long an event stays on screen.
const EVENT_SEC: float = 25.0
const EMPTY: Color = Color("5c636b")

## Only the bars; the figures come back by themselves while a side is counting
## down to victory.
var folded: bool = false:
	set(on):
		folded = on
		queue_redraw()
var _sim: Simulation
var _names: PackedStringArray = PackedStringArray()
var _hq_max: Array[float] = [0.0, 0.0]
## Point indices from the player's home to the enemy's.
var _order: Array[int] = []


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, HEAD_H + SCORE_H)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Call whenever the simulation has stepped.
func set_battle(sim: Simulation) -> void:
	if sim != _sim:
		_sim = sim
		_names = BattleText.point_names(sim.map)
		_hq_max = [sim.hq_hp(0), sim.hq_hp(1)]
		_order = home_to_home(sim)
	queue_redraw()


func _is_slim() -> bool:
	return folded and _sim != null and _sim.battle.score.leader == VictoryScore.NO_SIDE


## The panel as drawn now, events not counted.
func shown_size() -> Vector2:
	if _sim == null:
		return size
	var high: float = height(_sim)
	return Vector2(WIDTH, HEAD_H + (high - HEAD_H) * FOLDED_SCORE_H / SCORE_H if _is_slim() and high >= HEAD_H + SCORE_H else high)


## How high the panel is for `sim`, events not counted.
static func height(sim: Simulation) -> float:
	var s: VictoryScore = sim.battle.score
	var scores: int = int(s.has(VictoryScore.Goal.FRONT)) + int(s.has(VictoryScore.Goal.MORALE))
	if scores == 0:
		return HEAD_H + (PHASE_H if sim.phase() == Battle.Phase.DEPLOY else 0.0)
	return HEAD_H + SCORE_H * scores


## Points in order from the player's home to the enemy's.
static func home_to_home(sim: Simulation) -> Array[int]:
	var way: Vector2 = sim.home_centre(GameMap.Side.ENEMY) - sim.home_centre(GameMap.Side.PLAYER)
	var out: Array[int] = []
	out.assign(range(sim.map.pois.size()))
	out.sort_custom(func(a: int, b: int) -> bool:
		var da: float = sim.map.pois[a].center.dot(way)
		var db: float = sim.map.pois[b].center.dot(way)
		return da < db or (da == db and a < b))
	return out


## The bar's cells from the left: [owner, share of the bar], the player's
## points first, then nobody's, then the enemy's.
static func cells(sim: Simulation, order: Array[int]) -> Array[Array]:
	var worth: PackedFloat32Array = sim.battle.point_worth
	var all: float = 0.0
	for w: float in worth:
		all += w
	var out: Array[Array] = []
	for owner_id: int in [GameMap.Side.PLAYER, CellGroup.NO_OWNER, GameMap.Side.ENEMY]:
		for i: int in order:
			if sim.poi_owner[i] == owner_id and worth[i] > 0.0:
				out.append([owner_id, worth[i] / all])
	return out


func _draw() -> void:
	if _sim == null:
		draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, size))
		return
	var fresh: Array[BattleEvent] = recent_events(_sim)
	var high: float = shown_size().y
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(0.0, 0.0, WIDTH, high + (EVENT_H * fresh.size())))
	# Clock: time left, or time gone by without a limit.
	var t: float = _sim.time_left_sec()
	var urgent: bool = t >= 0.0 and t < 60.0
	_middle(BattleText.clock(t if t >= 0.0 else floorf(float(_sim.tick) / Simulation.TICK_RATE)), 31.0, UiTheme.stencil(800), 28, UiTheme.UNKNOWN if urgent else UiTheme.TEXT)
	var s: VictoryScore = _sim.battle.score
	for side: int in 2 if s.has(VictoryScore.Goal.HQ) else 0:
		_draw_hq(side)
	var top: float = 0.0
	if s.has(VictoryScore.Goal.FRONT):
		_draw_front(s)
		top += FOLDED_SCORE_H if _is_slim() else SCORE_H
	if s.has(VictoryScore.Goal.MORALE):
		draw_set_transform(Vector2(0.0, top))
		_draw_morale(s)
		draw_set_transform(Vector2.ZERO)
	if _sim.phase() == Battle.Phase.DEPLOY and not (_is_slim() and height(_sim) >= HEAD_H + SCORE_H):
		var left: float = float(_sim.battle.deploy_ticks - _sim.tick) / Simulation.TICK_RATE
		var y: float = LOW_Y - 4.0 if high >= HEAD_H + SCORE_H else HEAD_H + 11.0
		_middle("展開期　%s" % BattleText.clock(left), y, UiTheme.text_font(), 14, UiTheme.TEXT_DIM.lightened(0.25))
	_draw_events(fresh, high)


func _draw_front(s: VictoryScore) -> void:
	var bar: Rect2 = Rect2(PAD, BAR_Y, WIDTH - 2.0 * PAD, BAR_H)
	var x: float = bar.position.x
	for c: Array in cells(_sim, _order):
		var w: float = float(c[1]) * bar.size.x
		draw_rect(Rect2(x, bar.position.y, maxf(1.0, w - 2.0), bar.size.y), EMPTY if c[0] == CellGroup.NO_OWNER else UiTheme.side_color(c[0]))
		x += w
	# Each side fills from its own end, so its line is towards the other.
	for share: float in [BattleRules.WIN_SHARE, 1.0 - BattleRules.WIN_SHARE]:
		var at: float = bar.position.x + bar.size.x * share
		draw_line(Vector2(at, bar.position.y - 4.0), Vector2(at, bar.end.y + 4.0), UiTheme.GRAPHITE, 6.0)
		draw_line(Vector2(at, bar.position.y - 4.0), Vector2(at, bar.end.y + 4.0), UiTheme.UNKNOWN, 3.0)
	if _is_slim():
		return
	for side: int in 2:
		_corner(side, LOW_Y, "%d%%" % floori(s.share[side] * 100.0 + 0.001), UiTheme.stencil(800), 24, UiTheme.side_color(side))
	# The one counting now, else whichever still has some of its count left.
	var who: int = s.leader if s.leader != VictoryScore.NO_SIDE else (0 if s.hold_ticks[0] >= s.hold_ticks[1] else 1)
	if s.hold_ticks[who] <= 0:
		return
	var col: Color = Color(UiTheme.side_color(who), 1.0 if s.leader != VictoryScore.NO_SIDE else 0.5)
	var text: String = BattleText.clock(s.hold_left_sec(who))
	var tw: float = UiTheme.stencil(800).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	_draw_stopwatch(Vector2((WIDTH - tw) * 0.5 - 14.0, LOW_Y - 9.0), 8.0, col)
	_middle(text, LOW_Y, UiTheme.stencil(800), 26, col)


func _draw_morale(s: VictoryScore) -> void:
	var half: float = WIDTH * 0.5 - PAD - MORALE_W - 4.0
	for side: int in 2:
		var col: Color = UiTheme.side_color(side)
		_corner(side, BAR_Y + 18.0, str(ceili(s.morale[side])), UiTheme.stencil(800), 24, col)
		var left: bool = side == GameMap.Side.PLAYER
		var track: Rect2 = Rect2(PAD + MORALE_W if left else WIDTH * 0.5 + 4.0, BAR_Y, half, BAR_H)
		draw_rect(track, Color(col, 0.2))
		var fill: float = half * s.morale[side] / BattleRules.MORALE_START
		draw_rect(Rect2(track.end.x - fill if left else track.position.x, BAR_Y, fill, BAR_H), col)
		if _is_slim():
			continue
		var fx: float = PAD + 5.0 if left else WIDTH - PAD - 34.0
		draw_flag(self, Vector2(fx, LOW_Y - 6.0), 13.0, UiTheme.TEXT_DIM)
		draw_string(UiTheme.stencil(700), Vector2(fx + 12.0, LOW_Y), str(_sim.points_held(side)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiTheme.TEXT)
	if _is_slim() or _sim.phase() == Battle.Phase.DEPLOY:
		return
	for side: int in 2:
		var drain: float = s.drain_per_min(side)
		if drain >= 0.05:
			_middle("%s據點較少　每分鐘 %s%s" % [SideNames.of(side), BattleText.MINUS, String.num(drain, 1)], LOW_Y - 2.0, UiTheme.text_font(), 14, UiTheme.side_color(side))


## A house and its health bar in the top corner on that side.
func _draw_hq(side: int) -> void:
	var col: Color = UiTheme.side_color(side)
	var left: bool = side == GameMap.Side.PLAYER
	var c: Vector2 = Vector2(PAD + 9.0 if left else WIDTH - PAD - 9.0, 20.0)
	draw_polyline(PackedVector2Array([c + Vector2(-8, -1), c + Vector2(0, -8), c + Vector2(8, -1), c + Vector2(8, 8), c + Vector2(-8, 8), c + Vector2(-8, -1)]), col, 2.0, true)
	draw_rect(Rect2(c + Vector2(-2, 2), Vector2(4, 6)), col)
	var track: Rect2 = Rect2(Vector2(PAD + 26.0 if left else WIDTH - PAD - 26.0 - HQ_BAR.x, 18.0), HQ_BAR)
	draw_rect(track, Color(col, 0.2))
	var share: float = clampf(_sim.hq_hp(side) / _hq_max[side], 0.0, 1.0) if _hq_max[side] > 0.0 else 0.0
	draw_rect(Rect2(track.position.x if left else track.end.x - HQ_BAR.x * share, track.position.y, HQ_BAR.x * share, HQ_BAR.y), col)


## Events of the last EVENT_SEC, newest first, at most EVENTS_SHOWN.
static func recent_events(sim: Simulation) -> Array[BattleEvent]:
	var out: Array[BattleEvent] = []
	var events: Array[BattleEvent] = sim.battle.events
	for k: int in range(events.size() - 1, -1, -1):
		if out.size() >= EVENTS_SHOWN or sim.tick - events[k].tick > EVENT_SEC * Simulation.TICK_RATE:
			break
		out.append(events[k])
	return out


## Newest first, each with the match time it happened at.
func _draw_events(events: Array[BattleEvent], top: float) -> void:
	for k: int in events.size():
		var e: BattleEvent = events[k]
		var color: Color = UiTheme.TEXT if e.delta == 0.0 else UiTheme.side_color(0 if e.delta > 0.0 else 1)
		var when: String = BattleText.clock(float(e.tick) / Simulation.TICK_RATE)
		_middle("%s　%s" % [when, BattleText.event_text(e, _names)], top + k * EVENT_H + 10.0, UiTheme.text_font(), 13, color if k == 0 else Color(color, 0.7))


func _middle(text: String, y: float, font: Font, px: int, col: Color) -> void:
	draw_string(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, px, col)


func _corner(side: int, y: float, text: String, font: Font, px: int, col: Color) -> void:
	draw_string(font, Vector2(PAD, y), text, HORIZONTAL_ALIGNMENT_LEFT if side == GameMap.Side.PLAYER else HORIZONTAL_ALIGNMENT_RIGHT, WIDTH - 2.0 * PAD, px, col)


func _draw_stopwatch(c: Vector2, r: float, col: Color) -> void:
	draw_arc(c, r, 0.0, TAU, 24, col, 2.0, true)
	draw_line(c, c + Vector2(0.0, -r * 0.6), col, 2.0, true)
	draw_line(c + Vector2(-3.0, -r - 3.0), c + Vector2(3.0, -r - 3.0), col, 2.0)


## A flag `h` pixels high centred on `c`.
static func draw_flag(on: CanvasItem, c: Vector2, h: float, col: Color) -> void:
	var top: Vector2 = c + Vector2(-h * 0.35, -h * 0.5)
	on.draw_line(top, top + Vector2(0.0, h), col, 2.0)
	on.draw_rect(Rect2(top, Vector2(h * 0.8, h * 0.55)), col)
