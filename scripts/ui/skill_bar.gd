class_name SkillBar
extends VBoxContainer
## The three skill cards (docs/core_redesign.md section 7), kept outside the
## hand: one row per card with its key (F5–F7), name, supply cost and state
## (SkillText.state). The active one is marked. Clicking a row picks it, like
## its key. Reads the simulation, never changes it; main adds it to the HUD.

signal picked(slot: int)

const KEYS: Array[String] = ["F5", "F6", "F7"]

var side: int = GameMap.Side.PLAYER
var _sim: Simulation
var _rows: Array[Button] = []


func setup(sim: Simulation) -> void:
	_sim = sim
	for b: Button in _rows:
		b.queue_free()
	_rows.clear()
	var s: SideState = sim.sides[side]
	for i: int in s.skills.size():
		var b: Button = Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.tooltip_text = "%s（%d 補給，冷卻 %d 秒）\n%s" % [SkillCard.display_name(s.skills[i]), SkillCard.cost(s.skills[i]),
			roundi(SkillCard.cooldown_sec(s.skills[i])), SkillCard.text(s.skills[i])]
		b.pressed.connect(func() -> void: picked.emit(i))
		add_child(b)
		_rows.append(b)


## Text of row `slot`.
static func row_text(s: SideState, slot: int) -> String:
	var key: String = KEYS[slot] if slot < KEYS.size() else ""
	return "%s %s %d｜%s" % [key, SkillCard.display_name(s.skills[slot]), SkillCard.cost(s.skills[slot]), SkillText.state(s, slot)]


func _process(_delta: float) -> void:
	if _sim == null:
		return
	var s: SideState = _sim.sides[side]
	for i: int in _rows.size():
		_rows[i].text = row_text(s, i)
		_rows[i].set_pressed_no_signal(i == s.active_skill)
		_rows[i].disabled = not SkillCard.is_ready(s.skills[i])
