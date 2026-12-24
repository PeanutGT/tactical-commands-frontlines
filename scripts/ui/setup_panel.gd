class_name SetupPanel
extends PanelContainer
## The pre-battle deployment panel (BattleSetup): the weight placed so far
## against the limit, one row of unit buttons per general (his establishment)
## and one for engineers in the idle slot, 自動布陣 and 開戰. Pick a unit type,
## then click the map inside the supply range to place it (as often as the
## weight allows); right-click one of your units to take it back. Reads the
## simulation; main.gd places and removes through BattleSetup.

## The player picked `unit_type` for `group` (Army.IDLE: the idle slot).
signal unit_picked(unit_type: StringName, group: int)
signal auto_pressed
signal start_pressed

const REFUSED: Dictionary[BattleSetup.Result, String] = {
	BattleSetup.Result.BAD_UNIT: "不在編制內",
	BattleSetup.Result.OVER_WEIGHT: "超過布陣權重（地圖上限的一半）",
	BattleSetup.Result.GROUP_FULL: "編組已滿（權重上限或最多 10 支）",
	BattleSetup.Result.BAD_PLACE: "只能放在自己的補給範圍內",
}
const IDLE_UNITS: Array[StringName] = [&"engineer"]
## Height of the scrolling unit list.
const ROWS_H: float = 560.0

var side: int = GameMap.Side.PLAYER
## [unit type, group] being placed, or empty.
var picked: Array = []

var _sim: Simulation
var _title: Label
var _note: Label
var _rows: VBoxContainer
var _buttons: Array[Button] = []


func _ready() -> void:
	theme_type_variation = &"HudBox"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(300, 0)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_title = Label.new()
	box.add_child(_title)
	_note = Label.new()
	_note.theme_type_variation = &"Dim"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 290
	box.add_child(_note)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(296, ROWS_H)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(bottom)
	var auto: Button = Button.new()
	auto.text = "自動布陣"
	auto.theme_type_variation = &"SmallButton"
	auto.pressed.connect(func() -> void: auto_pressed.emit())
	bottom.add_child(auto)
	var start: Button = Button.new()
	start.text = "開戰"
	start.theme_type_variation = &"StartButton"
	start.custom_minimum_size = Vector2(90, 32)
	start.pressed.connect(func() -> void: start_pressed.emit())
	bottom.add_child(start)


func setup(sim: Simulation) -> void:
	_sim = sim
	picked = []
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_buttons.clear()
	for row: Array in rows(sim, side):
		var label: Label = Label.new()
		label.text = row[1]
		label.add_theme_font_size_override("font_size", 13)
		_rows.add_child(label)
		var flow: HFlowContainer = HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 3)
		flow.add_theme_constant_override("v_separation", 3)
		_rows.add_child(flow)
		for id: StringName in row[2]:
			var t: UnitType = UnitType.of(id)
			var b: UnitButton = UnitButton.make(id, "%s %d" % [t.display_name, t.weight])
			b.theme_type_variation = &"SmallButton"
			b.toggle_mode = true
			b.tooltip_text = FormationScreen.card_details(id)
			var g: int = row[0]
			b.pressed.connect(_on_pick.bind(id, g, b))
			flow.add_child(b)
			_buttons.append(b)
	refresh()


## [group, label, unit types] per general, then the idle slot.
static func rows(sim: Simulation, p_side: int) -> Array:
	var out: Array = []
	var a: Army = sim.armies[p_side]
	if a == null:
		return [[Army.IDLE, "閒置", BattleSetup.unit_ids()]]
	var engineers: bool = false
	for g: int in a.group_count():
		var gen: General = a.generals[g]
		out.append([g, "%d %s（%s）" % [g + 1, gen.display_name, gen.specialty_name], gen.units])
		engineers = engineers or gen.has_engineers()
	if engineers:
		out.append([Army.IDLE, "閒置欄位（工兵專心蓋工事）", IDLE_UNITS])
	return out


## "布陣　已放 12/50": weight placed against the limit.
static func title_text(sim: Simulation, p_side: int) -> String:
	return "布陣　已放權重 %d/%d" % [sim.field_weight(p_side), BattleSetup.limit(sim)]


func refresh() -> void:
	if _sim == null:
		return
	_title.text = title_text(_sim, side)
	if picked.is_empty():
		_note.text = "選一種兵，再點地圖上補給範圍內放下（可連續放）；右鍵點自己的兵收回。布陣不花補給，按「開戰」開始。"
	else:
		_note.text = "放置：%s（右鍵或 Esc 取消選取）" % UnitType.of(picked[0]).display_name


func flash(text: String) -> void:
	_note.text = text


func clear_pick() -> void:
	picked = []
	for b: Button in _buttons:
		b.set_pressed_no_signal(false)
	refresh()


func _on_pick(id: StringName, g: int, b: Button) -> void:
	for other: Button in _buttons:
		other.set_pressed_no_signal(other == b)
	picked = [id, g]
	refresh()
	unit_picked.emit(id, g)


## Why `result` refused a placement, for the note.
static func refused_text(result: BattleSetup.Result) -> String:
	return REFUSED.get(result, "")
