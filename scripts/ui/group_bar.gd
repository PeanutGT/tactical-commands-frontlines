class_name GroupBar
extends Control
## Bottom general bar (docs/core_redesign.md section 6, laid out like HOI4's
## army cards): one GeneralCard per general with weight / cap, unit count,
## the order, the plan (and its switch countdown), how many members are under
## the player's own orders, a symbol per member, and weight and strength bars. Works on the
## card-unit Simulation (setup) or the SoldierWorld (setup_world). Click a
## card (or press 1–5 / Tab) to pick that group and select its units (click it
## again to jump to it); right-click a card to put the selected units under
## that general. The flat panel above the cards gives the picked group an
## order, switches its plan, uses its general's command skill, changes its
## weight cap, moves the selection in or out of it, and has a MemberChip for
## each of its squads, sections and card units. Reads the
## simulation, never changes it:
## everything goes out as signals. Layout lives in group_bar.tscn.

signal group_pressed(group: int, again: bool)
signal order_pressed(group: int, kind: GroupOrder.Kind)
signal plan_pressed(group: int, plan: BattlePlan.Plan)
## Army.IDLE takes the selection out of its group.
signal assign_pressed(group: int)
signal skill_pressed(group: int)
## The picked group's weight cap should change by `delta`.
signal cap_pressed(group: int, delta: int)
## A line of the member list: select these squads, vehicles or card units.
signal member_pressed(ids: PackedInt32Array)

## Seconds between member list refreshes.
const MEMBER_REFRESH_SEC: float = 0.25

## Shift + −／＋ changes the cap this much.
const CAP_STEP_SHIFT: int = 5

## Each general's card in the bottom bar.
const CARD_SIZE: Vector2 = Vector2(172, 82)

## Order buttons in the order section 6 lists them.
const ORDER_BUTTONS: Array[GroupOrder.Kind] = [
	GroupOrder.Kind.ATTACK, GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN, GroupOrder.Kind.FLANK, GroupOrder.Kind.STANDBY,
]
const ORDER_ICONS: Array[StringName] = [&"order_attack", &"order_defend", &"order_screen", &"order_flank", &"order_standby"]
const ORDER_TIPS: Array[String] = [
	"攻擊：點目標，或按住左鍵在地圖上畫箭頭，部隊沿箭頭推進",
	"防守：點位置，或按住左鍵畫一條防線，部隊沿線分布",
	"掩護：點位置，或按住左鍵畫一條警戒線，部隊沿線拉開",
	"迂迴：點目標，或按住左鍵畫繞過去的路，最後一段攻擊",
	"待命：停在原地",
]
const ORDER_CELL: Vector2 = Vector2(62, 76)
## The member chips take three columns beside the orders.
const MEMBERS_W: float = 260.0
const PLAN_BUTTONS: Array[BattlePlan.Plan] = [
	BattlePlan.Plan.ASSAULT, BattlePlan.Plan.HOLD, BattlePlan.Plan.FLANK, BattlePlan.Plan.SUPPLY,
]
const PLAN_TIPS: Array[String] = [
	"", "移動＋15%，對建築傷害＋20%", "受到傷害－20%，移動－15%", "視野＋15%，火力－10%", "補給範圍＋40%，移動－10%",
]

var side: int = GameMap.Side.PLAYER
## The group the buttons act on.
var active: int = 0

var _rows: HBoxContainer
var _title: Label
var _orders: HBoxContainer
var _plans: HBoxContainer
var _skill: Button
var _cap_text: Label

var _sim: Simulation
var _world: SoldierWorld
var _row_buttons: Array[GeneralCard] = []
## The picked group's members, one chip per squad, section or card unit.
var _members: HFlowContainer
var _chips: Array[MemberChip] = []
var _member_wait: float = 0.0
var _plan_buttons: Array[Button] = []
var _order_cells: Array[UnitActions.Cell] = []


func setup(sim: Simulation) -> void:
	_sim = sim
	_build(sim.armies[side])


func setup_world(world: SoldierWorld) -> void:
	_world = world
	_build(world.armies[side])
	# The soldier world has no command skills or in-match cap changes yet.
	(%Skill as Control).get_parent().visible = false
	(%CapText as Control).get_parent().visible = false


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
	_skill = %Skill
	_cap_text = %CapText
	visible = army != null
	if army == null:
		return
	var rows: ButtonGroup = ButtonGroup.new()
	for g: int in army.group_count():
		var b: GeneralCard = GeneralCard.new()
		b.theme_type_variation = &"SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_group = rows
		b.number = g + 1
		b.general_name = army.generals[g].display_name
		b.custom_minimum_size = CARD_SIZE
		b.clip_text = true
		b.colour = GeneralCard.colour_of(army, g)
		b.tooltip_text = "左鍵：選這一部（再點跳過去）\n右鍵：把選取的單位編入%s部" % army.generals[g].display_name
		b.pressed.connect(_on_row.bind(g))
		b.assign_requested.connect(func() -> void: assign_pressed.emit(g))
		_rows.add_child(b)
		_row_buttons.append(b)
	_row_buttons[0].set_pressed_no_signal(true)
	for i: int in ORDER_BUTTONS.size():
		var kind: GroupOrder.Kind = ORDER_BUTTONS[i]
		var b: UnitActions.Cell = UnitActions.Cell.new()
		b.action = ORDER_ICONS[i]
		b.title = GroupOrder.NAMES[kind]
		b.key = OS.get_keycode_string(Hotkeys.ORDER_KEYS.find_key(kind))
		b.tooltip_text = ORDER_TIPS[i]
		b.theme_type_variation = &"SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = ORDER_CELL
		b.pressed.connect(func() -> void: order_pressed.emit(active, kind))
		_orders.add_child(b)
		_order_cells.append(b)
	for plan: BattlePlan.Plan in PLAN_BUTTONS:
		var b: Button = _small_button(BattlePlan.NAMES[plan])
		b.toggle_mode = true
		b.tooltip_text = "%s（切換要 %d 秒）" % [PLAN_TIPS[plan], GeneralRules.PLAN_TRANSITION_SEC]
		b.pressed.connect(_on_plan.bind(plan))
		_plans.add_child(b)
		_plan_buttons.append(b)
	_skill.pressed.connect(func() -> void: skill_pressed.emit(active))
	(%CapDown as Button).pressed.connect(func() -> void: cap_pressed.emit(active, -_cap_step()))
	(%CapUp as Button).pressed.connect(func() -> void: cap_pressed.emit(active, _cap_step()))
	(%Assign as Button).pressed.connect(func() -> void: assign_pressed.emit(active))
	(%Unassign as Button).pressed.connect(func() -> void: assign_pressed.emit(Army.IDLE))
	_members = %Members
	_members.custom_minimum_size.x = MEMBERS_W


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


func _process(delta: float) -> void:
	if (_sim == null and _world == null) or not visible:
		return
	_member_wait -= delta
	if _member_wait <= 0.0:
		_member_wait = MEMBER_REFRESH_SEC
		_refresh_members()
	var army: Army = _army()
	var units: Array[GroupUnit] = _units()
	for g: int in _row_buttons.size():
		var text: String = card_text_for(army, units, _tick(), g)
		if _row_buttons[g].text != text:
			_row_buttons[g].text = text
		_row_buttons[g].set_words("%d/%d" % [army.group_weight(g, units), army.caps[g]], text.get_slice("\n", 2))
		_row_buttons[g].set_bars(float(army.group_weight(g, units)) / maxi(1, army.caps[g]), strength(army, units, g))
	var title: String = "%s部" % army.generals[active].display_name
	if _title.text != title:
		_title.text = title
	for i: int in PLAN_BUTTONS.size():
		_plan_buttons[i].set_pressed_no_signal(army.plans[active] == PLAN_BUTTONS[i])
	var order: GroupOrder = OrderMarks.order_of(_sim, side, active) if _sim != null else army.orders[active]
	for i: int in _order_cells.size():
		var on: bool = order.kind == ORDER_BUTTONS[i]
		if _order_cells[i].on != on:
			_order_cells[i].on = on
			_order_cells[i].queue_redraw()
	if _sim == null:
		return
	var skill: String = skill_text(army, active, _sim.tick)
	if _skill.text != skill:
		_skill.text = skill
		_skill.tooltip_text = "%s（冷卻 %d 秒）" % [army.generals[active].skill.text, roundi(army.generals[active].skill_cooldown_sec())]
	_skill.disabled = army.skill_cooldown_left(active, _sim.tick) > 0.0
	var cap: String = cap_text(army, active)
	if _cap_text.text != cap:
		_cap_text.text = cap


## The symbols on every general's card and the picked group's chips.
func _refresh_members() -> void:
	var army: Army = _army()
	var units: Array[GroupUnit] = _units()
	for g: int in _row_buttons.size():
		var list: Array[MemberStatus] = MemberStatus.list(army.members(g, units), _soldier_world(), _mpc())
		_row_buttons[g].set_members(list)
		if g == active:
			_show_chips(list, army)


func _show_chips(list: Array[MemberStatus], army: Army) -> void:
	while _chips.size() < list.size():
		var b: MemberChip = MemberChip.new()
		b.pressed.connect(func() -> void: member_pressed.emit(b.status.ids))
		_members.add_child(b)
		_chips.append(b)
	for i: int in _chips.size():
		_chips[i].visible = i < list.size()
		if i < list.size():
			_chips[i].show_member(list[i], _any_manual(army, list[i].ids))
	_members.visible = not list.is_empty()


func _soldier_world() -> SoldierWorld:
	return _sim.soldier_world if _sim != null else _world


func _mpc() -> float:
	return (_sim.map if _sim != null else _world.map).config.meters_per_cell


static func _any_manual(army: Army, ids: PackedInt32Array) -> bool:
	for id: int in ids:
		if army.is_manual(id):
			return true
	return false


## One [ids, text] per card in group `g` (MemberStatus.text): "步兵班　7/9人
## 兵力 78%　彈 80%　交戰", and "　手動" when the player has taken it over.
static func member_lines(sim: Simulation, army: Army, g: int) -> Array[Array]:
	var out: Array[Array] = []
	for m: MemberStatus in MemberStatus.list(army.members(g, sim.group_units()), sim.soldier_world, sim.map.config.meters_per_cell):
		out.append([m.ids, m.text() + ("　手動" if _any_manual(army, m.ids) else "")])
	return out


## Skill button: its name, "生效中 N 秒" while it runs, the cooldown left.
static func skill_text(army: Army, g: int, tick: int) -> String:
	var skill: CommandSkill = army.generals[g].skill
	if army.skill_active(g, tick):
		return "%s 生效中 %d 秒" % [skill.display_name, ceili(float(army.skill_until_tick[g] - tick) / Simulation.TICK_RATE)]
	var left: float = army.skill_cooldown_left(g, tick)
	if left > 0.0:
		return "%s 冷卻 %d 秒" % [skill.display_name, ceili(left)]
	return skill.display_name


## "24（可分 6）": the group's cap and how much of the map's cap is unassigned.
static func cap_text(army: Army, g: int) -> String:
	var used: int = 0
	for c: int in army.caps:
		used += c
	return "%d（可分 %d）" % [army.caps[g], army.total_cap - used]


func _cap_step() -> int:
	return CAP_STEP_SHIFT if Input.is_key_pressed(KEY_SHIFT) else 1


## Highlights general `g`'s card as the current one (1–5, Tab).
func set_active(g: int) -> void:
	if g < 0 or g >= _row_buttons.size():
		return
	active = g
	# Without the signal the button group does not let go of the others.
	for i: int in _row_buttons.size():
		_row_buttons[i].set_pressed_no_signal(i == g)
	_member_wait = 0.0


## The card's text: "1 賀蘭策", "裝甲　6/8　3/10支", then the order and plan (and
## how many members the player has taken over).
static func card_text_for(army: Army, units: Array[GroupUnit], tick: int, g: int) -> String:
	var lines: PackedStringArray = row_text_for(army, units, tick, g).split("\n")
	var gen: General = army.generals[g]
	return "%d %s\n%s　%d/%d　%d/%d支\n%s" % [g + 1, gen.display_name, gen.specialty_name, army.group_weight(g, units), army.caps[g],
		army.card_count(g, units), GeneralRules.MAX_UNITS, lines[1]]


## Members' average strength (GroupUnit.strength), 0 with no members.
static func strength(army: Army, units: Array[GroupUnit], g: int) -> float:
	var members: Array[GroupUnit] = army.members(g, units)
	if members.is_empty():
		return 0.0
	var sum: float = 0.0
	for u: GroupUnit in members:
		sum += u.strength()
	return sum / members.size()


func _on_row(g: int) -> void:
	var again: bool = g == active
	active = g
	_member_wait = 0.0
	group_pressed.emit(g, again)


func _on_plan(plan: BattlePlan.Plan) -> void:
	plan_pressed.emit(active, plan)


func _small_button(text: String) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.theme_type_variation = &"SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	return b
