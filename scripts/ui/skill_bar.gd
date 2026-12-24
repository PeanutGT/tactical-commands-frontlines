class_name SkillBar
extends VBoxContainer
## The three skill cards (docs/core_redesign.md section 7), kept outside the
## hand: one row per card with its key (F5–F7), name, supply cost and state
## (SkillText.state). The active one is framed, and turns solid when Space
## would fire it; a cooling one fills up again from the left. Clicking a row
## picks it, like its key. Reads the simulation, never changes it; main adds
## it to the HUD.

signal picked(slot: int)

const KEYS: Array[String] = ["F5", "F6", "F7"]
const ROW_SIZE: Vector2 = Vector2(212, 38)


## One skill card's row.
class Row:
	extends Button
	var key: String = ""
	var title: String = ""
	var cost: int = 0
	var state: String = ""
	var ready_now: bool = false
	## 0..1 of its cooldown or switch still to wait.
	var wait: float = 0.0
	var affordable: bool = true

	func _draw() -> void:
		var font: Font = UiTheme.text_font()
		var dim: bool = disabled or not button_pressed
		if wait > 0.0:
			draw_rect(Rect2(1, size.y - 4, (size.x - 2) * (1.0 - wait), 3), UiTheme.UNKNOWN)
		if ready_now:
			draw_rect(Rect2(1, 1, 4, size.y - 2), UiTheme.GOOD)
		draw_string(UiTheme.stencil(700), Vector2(11, 25), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.TEXT_DIM)
		draw_string(font, Vector2(36, 24), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.TEXT_DIM.lightened(0.3) if dim else UiTheme.TEXT)
		draw_string(font, Vector2(0, 23), state, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 34.0, 12, UiTheme.GOOD if ready_now else (UiTheme.UNKNOWN if wait > 0.0 else UiTheme.TEXT_DIM))
		draw_string(UiTheme.stencil(800), Vector2(0, 27), str(cost), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 10.0, 21, UiTheme.FRIEND if affordable else UiTheme.HOSTILE)


var side: int = GameMap.Side.PLAYER
var _sim: Simulation
var _rows: Array[Row] = []


func setup(sim: Simulation) -> void:
	_sim = sim
	for b: Row in _rows:
		b.queue_free()
	_rows.clear()
	var s: SideState = sim.sides[side]
	for i: int in s.skills.size():
		var b: Row = Row.new()
		b.custom_minimum_size = ROW_SIZE
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.key = KEYS[i] if i < KEYS.size() else ""
		b.title = SkillCard.display_name(s.skills[i])
		b.cost = SkillCard.cost(s.skills[i])
		b.pressed.connect(func() -> void: picked.emit(i))
		add_child(b)
		_rows.append(b)


## Row `slot` in words, for its tooltip.
static func row_text(s: SideState, slot: int) -> String:
	var key: String = KEYS[slot] if slot < KEYS.size() else ""
	return "%s %s %d｜%s" % [key, SkillCard.display_name(s.skills[slot]), SkillCard.cost(s.skills[slot]), SkillText.state(s, slot)]


## Share of the wait (switching or cooling) left for `slot`, 0 when none.
static func wait_share(s: SideState, slot: int) -> float:
	if slot == s.active_skill and s.skill_switch > 0:
		return clampf(float(s.skill_switch) / (SkillCard.SWITCH_SEC * Simulation.TICK_RATE), 0.0, 1.0)
	var full: float = SkillCard.cooldown_sec(s.skills[slot]) * Simulation.TICK_RATE
	return clampf(s.skill_cooldowns[slot] / full, 0.0, 1.0) if full > 0.0 else 0.0


func _process(_delta: float) -> void:
	if _sim == null:
		return
	var s: SideState = _sim.sides[side]
	for i: int in _rows.size():
		var r: Row = _rows[i]
		r.set_pressed_no_signal(i == s.active_skill)
		r.disabled = not SkillCard.is_ready(s.skills[i])
		var state: String = SkillText.state(s, i)
		var wait: float = wait_share(s, i)
		var affordable: bool = s.supply >= r.cost
		var ready_now: bool = i == s.active_skill and wait == 0.0 and affordable and not r.disabled
		if state == r.state and is_equal_approx(wait, r.wait) and affordable == r.affordable and ready_now == r.ready_now:
			continue
		r.state = state
		r.wait = wait
		r.affordable = affordable
		r.ready_now = ready_now
		r.tooltip_text = "%s\n冷卻 %d 秒\n%s" % [row_text(s, i), roundi(SkillCard.cooldown_sec(s.skills[i])), SkillCard.text(s.skills[i])]
		r.queue_redraw()
