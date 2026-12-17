class_name BattlePanel
extends Control
## Top-of-screen battle panel (docs/core_redesign.md section 3), drawn in
## code: the clock with the phase and shield state, each HQ's health, the
## battle index as one bar from −100 to +100 with the ±80 marks and the hold
## countdown, the four parts (control as a fuzzy level with a trend arrow,
## the rest as small bars) and the recent events. The player's side is on
## the left, so a lead fills from the middle toward the side that has it.
## Reads the simulation; never changes it.

const PANEL_SIZE: Vector2 = Vector2(660, 150)
const PAD: float = 12.0
const BAR_Y: float = 52.0
const BAR_H: float = 12.0
const ROWS_Y: float = 92.0
const ROW_H: float = 14.0
const LABEL_W: float = 82.0
const PARTS_W: float = 300.0
const EVENTS_SHOWN: int = 4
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
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, PANEL_SIZE))
	if _sim == null:
		return
	var w: float = PANEL_SIZE.x
	var battle: Battle = _sim.battle
	# Clock, phase and shields.
	var t: float = _sim.time_left_sec()
	var urgent: bool = t >= 0.0 and t < 60.0
	draw_string(UiTheme.stencil(800), Vector2(0.0, 28.0), BattleText.clock(t) if t >= 0.0 else "--:--", HORIZONTAL_ALIGNMENT_CENTER, w, 26, UiTheme.UNKNOWN if urgent else UiTheme.TEXT)
	var deploy_left: float = float(battle.deploy_ticks - _sim.tick) / Simulation.TICK_RATE
	draw_string(UiTheme.text_font(), Vector2(0.0, 44.0), BattleText.phase_line(_sim.phase(), deploy_left), HORIZONTAL_ALIGNMENT_CENTER, w, 12, UiTheme.TEXT_DIM)
	for side: int in 2:
		_draw_hq(side)
	_draw_total(battle.index)
	for i: int in BattleIndex.Part.size():
		_draw_part(i, battle.index.parts[i])
	_draw_events(battle.events)


## Side name and HQ health in the top corner on that side.
func _draw_hq(side: int) -> void:
	var color: Color = UiTheme.side_color(side)
	var left: bool = side == GameMap.Side.PLAYER
	var x: float = PAD if left else PANEL_SIZE.x - PAD - 150.0
	var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	var hp: float = _sim.hq_hp(side)
	draw_string(UiTheme.text_font(), Vector2(x, 22.0), "%s總部%d" % ["我方" if left else "敵方", ceili(hp)], align, 150.0, 13, color)
	var track: Rect2 = Rect2(x, 28.0, 150.0, 3.0)
	draw_rect(track, Color(color, 0.15))
	var share: float = hp / _hq_max[side] if _hq_max[side] > 0.0 else 0.0
	var fill: float = track.size.x * share
	draw_rect(Rect2(x if left else x + track.size.x - fill, 28.0, fill, 3.0), Color(color, 0.75))


## The whole index: fill from the middle, ±80 marks, the number, the hold.
func _draw_total(index: BattleIndex) -> void:
	var bar: Rect2 = Rect2(PAD, BAR_Y, PANEL_SIZE.x - 2.0 * PAD, BAR_H)
	_draw_signed_bar(bar, index.total, BattleRules.MAX_INDEX)
	var mid: float = bar.position.x + bar.size.x * 0.5
	for s: float in [-1.0, 1.0]:
		var x: float = mid - s * bar.size.x * 0.5 * BattleRules.WIN_INDEX / BattleRules.MAX_INDEX
		draw_line(Vector2(x, BAR_Y - 3.0), Vector2(x, BAR_Y + BAR_H + 3.0), UiTheme.UNKNOWN, 2.0)
	var lead: int = _lead_side(index.total)
	var color: Color = UiTheme.side_color(lead) if lead >= 0 else UiTheme.TEXT
	draw_string(UiTheme.stencil(700), Vector2(0.0, BAR_Y + BAR_H + 18.0), "戰局" + BattleText.signed(index.total), HORIZONTAL_ALIGNMENT_CENTER, PANEL_SIZE.x, 16, color)
	if index.leader != BattleIndex.NO_SIDE:
		var left: float = float(BattleRules.WIN_HOLD_TICKS - index.hold_ticks) / Simulation.TICK_RATE
		var who: String = "我方" if index.leader == GameMap.Side.PLAYER else "敵方"
		draw_string(UiTheme.text_font(), Vector2(0.0, BAR_Y + BAR_H + 18.0), "%s維持中，剩%s" % [who, BattleText.clock(left)],
			HORIZONTAL_ALIGNMENT_RIGHT, PANEL_SIZE.x - PAD, 12, UiTheme.side_color(index.leader))


## One part: its name, then control as words and an arrow, the rest as bars.
func _draw_part(i: int, value: float) -> void:
	var y: float = ROWS_Y + i * ROW_H
	draw_string(UiTheme.text_font(), Vector2(PAD, y + 11.0), PART_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, LABEL_W, 12, UiTheme.TEXT_DIM)
	var x: float = PAD + LABEL_W
	var lead: int = _lead_side(value)
	var color: Color = UiTheme.side_color(lead) if lead >= 0 else UiTheme.TEXT
	if i == BattleIndex.Part.CONTROL:
		var level: int = _sim.battle.control_level
		var level_color: Color = UiTheme.side_color(_lead_side(float(level))) if level != 0 else UiTheme.TEXT
		var before: float = _control_history[0] if not _control_history.is_empty() else value
		var words: String = BattleText.control_level(level) + BattleText.trend(value, before)
		color = level_color
		draw_string(UiTheme.text_font(), Vector2(x, y + 11.0), words, HORIZONTAL_ALIGNMENT_LEFT, PARTS_W - LABEL_W, 12, color)
		return
	var cap: float = BattleRules.CAPS[i]
	_draw_signed_bar(Rect2(x, y + 3.0, PARTS_W - LABEL_W - 40.0, 7.0), value, cap)
	draw_string(UiTheme.text_font(), Vector2(PAD + PARTS_W - 36.0, y + 11.0), BattleText.signed(value), HORIZONTAL_ALIGNMENT_RIGHT, 36.0, 12, color)


## Newest first, each with the match time it happened at.
func _draw_events(events: Array[BattleEvent]) -> void:
	var x: float = PAD + PARTS_W + 16.0
	var width: float = PANEL_SIZE.x - x - PAD
	var shown: int = mini(EVENTS_SHOWN, events.size())
	for k: int in shown:
		var e: BattleEvent = events[events.size() - 1 - k]
		var y: float = ROWS_Y + k * ROW_H + 11.0
		var lead: int = _lead_side(e.delta)
		var color: Color = UiTheme.side_color(lead) if lead >= 0 else UiTheme.TEXT
		var when: String = BattleText.clock(float(e.tick) / Simulation.TICK_RATE)
		draw_string(UiTheme.text_font(), Vector2(x, y), when, HORIZONTAL_ALIGNMENT_LEFT, 40.0, 11, UiTheme.TEXT_DIM)
		draw_string(UiTheme.text_font(), Vector2(x + 40.0, y), BattleText.event_text(e, _site_names), HORIZONTAL_ALIGNMENT_LEFT, width - 40.0, 12, color if k == 0 else Color(color, 0.7))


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
