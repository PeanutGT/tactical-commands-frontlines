class_name BattlePanel
extends Control
## Top-of-screen battle panel (docs/core_redesign.md section 3), drawn in
## code: the clock with the phase and shield state (or the hold countdown),
## each HQ's health, the battle index as one bar from −100 to +100 with the
## ±80 marks, then one line with its number in the middle and two parts on
## each side (control as a fuzzy level with a trend arrow, the rest as small
## bars). The newest events hang below for a while and then go, so a quiet
## panel covers little of the map. The player's side is on
## the left, so a lead fills from the middle toward the side that has it.
## Reads the simulation; never changes it.

const PANEL_SIZE: Vector2 = Vector2(660, 102)
const PAD: float = 12.0
const BAR_Y: float = 52.0
const BAR_H: float = 10.0
const ROWS_Y: float = 70.0
const COLUMNS: int = 5
## Column of each part; the middle one is the index's number.
const PART_COLUMN: Array[int] = [0, 1, 3, 4]
const COLUMN_GAP: float = 16.0
const EVENT_H: float = 17.0
const EVENTS_SHOWN: int = 2
## How long an event stays on screen.
const EVENT_SEC: float = 25.0
const PART_NAMES: Array[String] = ["控制區域", "戰果", "補給與戰線", "目標"]

var _sim: Simulation
var _site_names: PackedStringArray = PackedStringArray()
var _hq_max: Array[float] = [0.0, 0.0]
## Control part once a second, newest last, for the trend arrow.
var _control_history: PackedFloat32Array = PackedFloat32Array()
var _last_second: int = -1


func _init() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Call whenever the simulation has stepped.
func set_battle(sim: Simulation) -> void:
	if sim != _sim:
		_sim = sim
		_site_names = BattleText.site_names(sim.battle, sim.map)
		_hq_max = [sim.hq_hp(0), sim.hq_hp(1)]
		_control_history.clear()
		_last_second = -1
	var second: int = sim.tick / Simulation.TICK_RATE
	if second != _last_second:
		_last_second = second
		_control_history.append(sim.battle.index.parts[BattleIndex.Part.CONTROL])
		if _control_history.size() > BattleText.TREND_SEC + 1:
			_control_history.remove_at(0)
	queue_redraw()


func _draw() -> void:
	var fresh: Array[BattleEvent] = recent_events(_sim) if _sim != null else [] as Array[BattleEvent]
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, PANEL_SIZE + Vector2(0.0, EVENT_H * fresh.size())))
	if _sim == null:
		return
	var w: float = PANEL_SIZE.x
	var battle: Battle = _sim.battle
	# Clock (time left, or time gone by without a limit), phase and shields.
	var t: float = _sim.time_left_sec()
	var urgent: bool = t >= 0.0 and t < 60.0
	draw_string(UiTheme.stencil(800), Vector2(0.0, 28.0), BattleText.clock(t if t >= 0.0 else floorf(float(_sim.tick) / Simulation.TICK_RATE)), HORIZONTAL_ALIGNMENT_CENTER, w, 26, UiTheme.UNKNOWN if urgent else UiTheme.TEXT)
	var deploy_left: float = float(battle.deploy_ticks - _sim.tick) / Simulation.TICK_RATE
	var index: BattleIndex = battle.index
	if index.leader != BattleIndex.NO_SIDE:
		var left: float = float(BattleRules.WIN_HOLD_TICKS - index.hold_ticks) / Simulation.TICK_RATE
		var who: String = SideNames.of(index.leader)
		draw_string(UiTheme.text_font(), Vector2(0.0, 45.0), "%s維持中，剩 %s" % [who, BattleText.clock(left)], HORIZONTAL_ALIGNMENT_CENTER, w, 13, UiTheme.side_color(index.leader))
	else:
		draw_string(UiTheme.text_font(), Vector2(0.0, 44.0), BattleText.phase_line(_sim.phase(), deploy_left), HORIZONTAL_ALIGNMENT_CENTER, w, 12, UiTheme.TEXT_DIM.lightened(0.25))
	for side: int in 2:
		_draw_hq(side)
	_draw_total(battle.index)
	for i: int in BattleIndex.Part.size():
		_draw_part(i, battle.index.parts[i])
	_draw_events(fresh)


## Side name and HQ health in the top corner on that side.
func _draw_hq(side: int) -> void:
	var color: Color = UiTheme.side_color(side)
	var left: bool = side == GameMap.Side.PLAYER
	var x: float = PAD if left else PANEL_SIZE.x - PAD - 150.0
	var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	var hp: float = _sim.hq_hp(side)
	draw_string(UiTheme.text_font(), Vector2(x, 22.0), "%s總部 %d" % [SideNames.of(side), ceili(hp)], align, 150.0, 13, color)
	var track: Rect2 = Rect2(x, 28.0, 150.0, 3.0)
	draw_rect(track, Color(color, 0.15))
	var share: float = hp / _hq_max[side] if _hq_max[side] > 0.0 else 0.0
	var fill: float = track.size.x * share
	draw_rect(Rect2(x if left else x + track.size.x - fill, 28.0, fill, 3.0), Color(color, 0.75))


## The whole index: fill from the middle, ±80 marks, the number.
func _draw_total(index: BattleIndex) -> void:
	var bar: Rect2 = Rect2(PAD, BAR_Y, PANEL_SIZE.x - 2.0 * PAD, BAR_H)
	_draw_signed_bar(bar, index.total, BattleRules.MAX_INDEX)
	var mid: float = bar.position.x + bar.size.x * 0.5
	for s: float in [-1.0, 1.0]:
		var x: float = mid - s * bar.size.x * 0.5 * BattleRules.WIN_INDEX / BattleRules.MAX_INDEX
		draw_line(Vector2(x, BAR_Y - 3.0), Vector2(x, BAR_Y + BAR_H + 3.0), UiTheme.UNKNOWN, 2.0)
	var lead: int = _lead_side(index.total)
	var color: Color = UiTheme.side_color(lead) if lead >= 0 else UiTheme.TEXT
	var col: Rect2 = _column(2)
	draw_string(UiTheme.text_font(), col.position + Vector2(0.0, 22.0), "戰局", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.TEXT)
	draw_string(UiTheme.stencil(800), col.position + Vector2(0.0, 25.0), BattleText.signed(index.total), HORIZONTAL_ALIGNMENT_RIGHT, col.size.x, 26, color)


static func _column(i: int) -> Rect2:
	var w: float = (PANEL_SIZE.x - 2.0 * PAD - COLUMN_GAP * (COLUMNS - 1)) / COLUMNS
	return Rect2(PAD + i * (w + COLUMN_GAP), ROWS_Y, w, PANEL_SIZE.y - ROWS_Y)


## One part: its name and, for control, a level in words with an arrow, for
## the rest the number and a bar.
func _draw_part(i: int, value: float) -> void:
	var col: Rect2 = _column(PART_COLUMN[i])
	draw_string(UiTheme.text_font(), col.position + Vector2(0.0, 11.0), PART_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, col.size.x, 12, UiTheme.TEXT_DIM.lightened(0.25))
	var lead: int = _lead_side(value)
	var color: Color = UiTheme.side_color(lead) if lead >= 0 else UiTheme.TEXT
	if i == BattleIndex.Part.CONTROL:
		var level: int = _sim.battle.control_level
		color = UiTheme.side_color(_lead_side(float(level))) if level != 0 else UiTheme.TEXT
		var before: float = _control_history[0] if not _control_history.is_empty() else value
		draw_string(UiTheme.text_font(), col.position + Vector2(0.0, 26.0), BattleText.control_level(level) + BattleText.trend(value, before), HORIZONTAL_ALIGNMENT_LEFT, col.size.x, 13, color)
		return
	draw_string(UiTheme.stencil(700), col.position + Vector2(0.0, 11.0), BattleText.signed(value), HORIZONTAL_ALIGNMENT_RIGHT, col.size.x, 15, color)
	_draw_signed_bar(Rect2(col.position + Vector2(0.0, 18.0), Vector2(col.size.x, 6.0)), value, BattleRules.CAPS[i])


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
func _draw_events(events: Array[BattleEvent]) -> void:
	for k: int in events.size():
		var e: BattleEvent = events[k]
		var y: float = PANEL_SIZE.y + k * EVENT_H + 10.0
		var lead: int = _lead_side(e.delta)
		var color: Color = UiTheme.side_color(lead) if lead >= 0 else UiTheme.TEXT
		var when: String = BattleText.clock(float(e.tick) / Simulation.TICK_RATE)
		draw_string(UiTheme.text_font(), Vector2(PAD, y), "%s　%s" % [when, BattleText.event_text(e, _site_names)], HORIZONTAL_ALIGNMENT_CENTER, PANEL_SIZE.x - 2.0 * PAD, 13, color if k == 0 else Color(color, 0.7))


## Track from −cap to +cap: the player's lead fills leftward from the middle.
func _draw_signed_bar(r: Rect2, value: float, cap: float) -> void:
	draw_rect(r, UiTheme.GRAPHITE_LIGHT)
	var mid: float = r.position.x + r.size.x * 0.5
	var share: float = clampf(value / cap, -1.0, 1.0) if cap > 0.0 else 0.0
	var fill: float = absf(share) * r.size.x * 0.5
	if share > 0.0:
		draw_rect(Rect2(mid - fill, r.position.y, fill, r.size.y), UiTheme.side_color(GameMap.Side.PLAYER))
	elif share < 0.0:
		draw_rect(Rect2(mid, r.position.y, fill, r.size.y), UiTheme.side_color(GameMap.Side.ENEMY))
	draw_line(Vector2(mid, r.position.y - 2.0), Vector2(mid, r.end.y + 2.0), UiTheme.TEXT_DIM, 1.0)


## GameMap.Side a value favours, or -1 at 0.
static func _lead_side(v: float) -> int:
	if v > 0.0:
		return GameMap.Side.PLAYER
	if v < 0.0:
		return GameMap.Side.ENEMY
	return -1
