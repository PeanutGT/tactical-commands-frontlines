class_name SetupPanel
extends PanelContainer
## The pre-battle deployment panel (BattleSetup): the weight placed so far
## against the limit, which group new units go into (閒置 or
## 1–9), a button for every unit type the side brought, 復原, 全部收回, 自動布陣 and 開戰.
## Drag a unit type onto the map or pick it and click the map; types that no
## longer fit the weight are dimmed. Reads the simulation; SetupController does
## the dragging, placing and taking back.

signal auto_pressed
signal undo_pressed
signal clear_pressed
signal start_pressed

const REFUSED: Dictionary[BattleSetup.Result, String] = {
	BattleSetup.Result.BAD_UNIT: "沒有帶這個兵種",
	BattleSetup.Result.OVER_WEIGHT: "超過布陣權重（地圖上限的一半）",
	BattleSetup.Result.BAD_PLACE: "只能放在自己的補給範圍內",
}
## Height of the scrolling unit list; leaves the selection readout free below.
const ROWS_H: float = 384.0
## Room for the longest note, so the list does not shift under the mouse.
const NOTE_H: float = 122.0
const DIMMED: Color = Color(1, 1, 1, 0.4)
const HELP: String = "把兵種拖到藍色範圍放下，或點選後連續點地圖（按住再拉可定朝向）。\n拖部隊：移動，選取多支會一起動；拖回這裡收回\n右鍵拖曳：轉向　　拖曳中滾輪：旋轉\n右鍵點擊或 Delete：收回　　Ctrl+Z：復原\n選取部隊按 Ctrl＋1～9：編成群組"

var side: int = GameMap.Side.PLAYER
## [unit type, group] being placed, or empty.
var picked: Array = []
## Where units placed from here go (Army.IDLE: into no group).
var group: int = 0

var _sim: Simulation
var _title: Label
var _note: Label
var _rows: VBoxContainer
var _group_buttons: Dictionary[int, Button] = {}
var _undo: Button
## Each unit button's [unit type, group].
var _entries: Dictionary[UnitButton, Array] = {}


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
	_note.custom_minimum_size = Vector2(290, NOTE_H)
	box.add_child(_note)
	_build_groups(box)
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
	_undo = _small_button(bottom, "復原", undo_pressed)
	_small_button(bottom, "全部收回", clear_pressed)
	_small_button(bottom, "自動布陣", auto_pressed)
	var start: Button = Button.new()
	start.text = "開戰"
	start.theme_type_variation = &"StartButton"
	start.custom_minimum_size = Vector2(90, 32)
	start.pressed.connect(func() -> void: start_pressed.emit())
	bottom.add_child(start)


static func _small_button(box: Container, text: String, pressed: Signal) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.theme_type_variation = &"SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: pressed.emit())
	box.add_child(b)
	return b


## "編入" and a small button for each place a new unit can go.
func _build_groups(box: Container) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 2)
	box.add_child(line)
	var label: Label = Label.new()
	label.text = "放入"
	label.add_theme_font_size_override("font_size", 13)
	line.add_child(label)
	for g: int in range(Army.IDLE, GeneralRules.MAX_GROUPS):
		var b: Button = Button.new()
		b.text = "閒置" if g == Army.IDLE else str(g + 1)
		b.tooltip_text = "不編組，可專心蓋工事" if g == Army.IDLE else "放下的部隊編入%s" % Army.group_name(g)
		b.theme_type_variation = &"SmallButton"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(set_group.bind(g))
		line.add_child(b)
		_group_buttons[g] = b


## Units placed from now on go into group `g`.
func set_group(g: int) -> void:
	group = g
	for b: UnitButton in _entries:
		_entries[b][1] = g
	if not picked.is_empty():
		picked = [picked[0], g]
	refresh()


func setup(sim: Simulation) -> void:
	_sim = sim
	picked = []
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_entries.clear()
	group = Army.IDLE if sim.armies[side] == null else 0
	for g: int in _group_buttons:
		_group_buttons[g].visible = sim.armies[side] != null
	var flow: HFlowContainer = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 3)
	_rows.add_child(flow)
	for id: StringName in BattleSetup.unit_ids():
		if not sim.sides[side].brings(id):
			continue
		var t: UnitType = UnitType.of(id)
		var b: UnitButton = UnitButton.make(id, "%s %d" % [t.display_name, sim.armies[side].weight_of(t) if sim.armies[side] != null else t.weight])
		b.theme_type_variation = &"SmallButton"
		b.toggle_mode = true
		b.tooltip_text = FormationScreen.card_details(id)
		flow.add_child(b)
		_entries[b] = [id, group]
	refresh()


## "布陣　已放權重 12/50　維護費 1.4/分": weight placed against the limit,
## and what it will cost to keep.
static func title_text(sim: Simulation, p_side: int) -> String:
	return "布陣　已放權重 %d/%d　維護費 %.1f/分" % [sim.field_weight(p_side), BattleSetup.limit(sim), Upkeep.of_side(sim, p_side)]


func refresh() -> void:
	if _sim == null:
		return
	_title.text = title_text(_sim, side)
	_note.text = HELP if picked.is_empty() else "放置：%s（%s）\n點地圖放下，按住再拉可定朝向（右鍵或 Esc 取消選取）" % [UnitType.of(picked[0]).display_name,
		"閒置" if picked[1] == Army.IDLE else Army.group_name(picked[1])]
	for g: int in _group_buttons:
		_group_buttons[g].set_pressed_no_signal(g == group)
	for b: UnitButton in _entries:
		var r: BattleSetup.Result = BattleSetup.check(_sim, side, _entries[b][0], _entries[b][1], SetupMoves.NONE)
		b.modulate = Color.WHITE if r == BattleSetup.Result.BAD_PLACE else DIMMED


func set_can_undo(on: bool) -> void:
	_undo.disabled = not on


func flash(text: String) -> void:
	_note.text = text


func clear_pick() -> void:
	_pick([])


## [unit type, group] of the unit button `c`, or empty for anything else.
func entry_of(c: Control) -> Array:
	return _entries.get(c as UnitButton, []) if c is UnitButton else []


## Picks `entry` for placing by clicks, or puts it away when it is picked.
func toggle(entry: Array) -> void:
	_pick([] if entry == picked else entry.duplicate())


func _pick(entry: Array) -> void:
	picked = entry
	for b: UnitButton in _entries:
		b.set_pressed_no_signal(_entries[b] == picked)
	refresh()


## Why `result` refused a placement, for the note.
static func refused_text(result: BattleSetup.Result) -> String:
	return REFUSED.get(result, "")
