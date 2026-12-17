class_name GroupBar
extends Control
## Left-side group bar (docs/core_redesign.md section 6): one row per general
## with weight / cap, the order, the plan (and its switch countdown) and how
## many members are under the player's own orders. Click a row to pick that
## group and select its units (click it again to jump to it). The buttons
## under the rows give the picked group an order, switch its plan, or move
## the selection in or out of it. Reads the simulation, never changes it:
## everything goes out as signals. Layout lives in group_bar.tscn.

signal group_pressed(group: int, again: bool)
signal order_pressed(group: int, kind: GroupOrder.Kind)
signal plan_pressed(group: int, plan: BattlePlan.Plan)
## Army.IDLE takes the selection out of its group.
signal assign_pressed(group: int)

## Order buttons in the order section 6 lists them.
const ORDER_BUTTONS: Array[GroupOrder.Kind] = [
	GroupOrder.Kind.ATTACK, GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN, GroupOrder.Kind.FLANK, GroupOrder.Kind.STANDBY,
]
const PLAN_BUTTONS: Array[BattlePlan.Plan] = [
	BattlePlan.Plan.ASSAULT, BattlePlan.Plan.HOLD, BattlePlan.Plan.FLANK, BattlePlan.Plan.SUPPLY,
]
const PLAN_TIPS: Array[String] = [
	"", "移動＋15%，對建築傷害＋20%", "受到傷害－20%，移動－15%", "視野＋15%，火力－10%", "補給範圍＋40%，移動－10%",
]

var side: int = GameMap.Side.PLAYER
## The group the buttons act on.
var active: int = 0

var _rows: VBoxContainer
var _title: Label
var _orders: HBoxContainer
var _plans: HBoxContainer

var _sim: Simulation
var _row_buttons: Array[Button] = []
var _plan_buttons: Array[Button] = []


func setup(sim: Simulation) -> void:
	_sim = sim
	_rows = %Rows
	_title = %Title
	_orders = %Orders
	_plans = %Plans
	var army: Army = sim.armies[side]
	visible = army != null
	if army == null:
		return
	var rows: ButtonGroup = ButtonGroup.new()
	for g: int in army.group_count():
		var b: Button = _small_button("")
		b.toggle_mode = true
		b.button_group = rows
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.x = 250.0
		b.pressed.connect(_on_row.bind(g))
		_rows.add_child(b)
		_row_buttons.append(b)
	_row_buttons[0].set_pressed_no_signal(true)
	for kind: GroupOrder.Kind in ORDER_BUTTONS:
		var b: Button = _small_button(GroupOrder.NAMES[kind])
		b.tooltip_text = "待命：停下原地" if kind == GroupOrder.Kind.STANDBY else "再點地圖指定目標"
		b.pressed.connect(func() -> void: order_pressed.emit(active, kind))
		_orders.add_child(b)
	for plan: BattlePlan.Plan in PLAN_BUTTONS:
		var b: Button = _small_button(BattlePlan.NAMES[plan])
		b.toggle_mode = true
		b.tooltip_text = "%s（切換要 %d 秒）" % [PLAN_TIPS[plan], GeneralRules.PLAN_TRANSITION_SEC]
		b.pressed.connect(_on_plan.bind(plan))
		_plans.add_child(b)
		_plan_buttons.append(b)
	(%Assign as Button).pressed.connect(func() -> void: assign_pressed.emit(active))
	(%Unassign as Button).pressed.connect(func() -> void: assign_pressed.emit(Army.IDLE))


## One line per row: "1 賀蘭策・裝甲 12/24" then the order, the plan and
## how many members the player has taken over.
static func row_text(sim: Simulation, army: Army, g: int) -> String:
	var gen: General = army.generals[g]
	var manual: int = 0
	for u: SimUnit in sim.group_members(army.side, g):
		if army.is_manual(u.id):
			manual += 1
	var line2: String = "%s　%s" % [GroupOrder.NAMES[army.orders[g].kind], GroupText.plan_text(army, g, sim.tick)]
	if manual > 0:
		line2 += "　手動 %d" % manual
	return "%d %s・%s　%d/%d\n%s" % [g + 1, gen.display_name, gen.specialty_name, army.group_weight(g, sim.group_units()), army.caps[g], line2]


func _process(_delta: float) -> void:
	if _sim == null or not visible:
		return
	var army: Army = _sim.armies[side]
	for g: int in _row_buttons.size():
		var text: String = row_text(_sim, army, g)
		if _row_buttons[g].text != text:
			_row_buttons[g].text = text
	var title: String = "%s部" % army.generals[active].display_name
	if _title.text != title:
		_title.text = title
	for i: int in PLAN_BUTTONS.size():
		_plan_buttons[i].set_pressed_no_signal(army.plans[active] == PLAN_BUTTONS[i])


func _on_row(g: int) -> void:
	var again: bool = g == active
	active = g
	group_pressed.emit(g, again)


func _on_plan(plan: BattlePlan.Plan) -> void:
	plan_pressed.emit(active, plan)


func _small_button(text: String) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.theme_type_variation = &"SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	return b
