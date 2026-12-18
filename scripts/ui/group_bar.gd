class_name GroupBar
extends Control
## Left-side group bar (docs/core_redesign.md section 6): one row per general
## with weight / cap, the order, the plan (and its switch countdown) and how
## many members are under the player's own orders. Works on the card-unit
## Simulation (setup) or the SoldierWorld (setup_world). Click a row (or press
## 1–5 / Tab) to pick that group and select its units (click it again to
## jump to it). The buttons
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
var _world: SoldierWorld
var _row_buttons: Array[Button] = []
var _plan_buttons: Array[Button] = []


func setup(sim: Simulation) -> void:
	_sim = sim
	_build(sim.armies[side])


func setup_world(world: SoldierWorld) -> void:
	_world = world
	_build(world.armies[side])


func _army() -> Army:
	return _sim.armies[side] if _sim != null else _world.armies[side]


func _units() -> Array[GroupUnit]:
	return _sim.group_units() if _sim != null else _world.group_units()


func _tick() -> int:
	return _sim.tick if _sim != null else _world.tick


func _build(army: Army) -> void:
	_rows = %Rows
	_title = %Title
	_orders = %Orders
	_plans = %Plans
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
		var key: String = OS.get_keycode_string(Hotkeys.ORDER_KEYS.find_key(kind))
		b.tooltip_text = ("待命：停下原地（%s）" if kind == GroupOrder.Kind.STANDBY else "再點地圖指定目標（%s）") % key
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
	return row_text_for(army, sim.group_units(), sim.tick, g)


## row_text for any list of group units (card units or squads and vehicles).
static func row_text_for(army: Army, units: Array[GroupUnit], tick: int, g: int) -> String:
	var gen: General = army.generals[g]
	var manual: int = 0
	for u: GroupUnit in army.members(g, units):
		if army.is_manual(u.id):
			manual += 1
	var line2: String = "%s　%s" % [GroupOrder.NAMES[army.orders[g].kind], GroupText.plan_text(army, g, tick)]
	if manual > 0:
		line2 += "　手動 %d" % manual
	return "%d %s・%s　%d/%d\n%s" % [g + 1, gen.display_name, gen.specialty_name, army.group_weight(g, units), army.caps[g], line2]


func _process(_delta: float) -> void:
	if (_sim == null and _world == null) or not visible:
		return
	var army: Army = _army()
	var units: Array[GroupUnit] = _units()
	for g: int in _row_buttons.size():
		var text: String = row_text_for(army, units, _tick(), g)
		if _row_buttons[g].text != text:
			_row_buttons[g].text = text
	var title: String = "%s部" % army.generals[active].display_name
	if _title.text != title:
		_title.text = title
	for i: int in PLAN_BUTTONS.size():
		_plan_buttons[i].set_pressed_no_signal(army.plans[active] == PLAN_BUTTONS[i])


## Highlights general `g`'s row as the current one (1–5, Tab).
func set_active(g: int) -> void:
	if g < 0 or g >= _row_buttons.size():
		return
	active = g
	_row_buttons[g].set_pressed_no_signal(true)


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
