class_name GroupBar
extends Control
## Bottom general bar (docs/core_redesign.md section 6, laid out like HOI4's
## army cards): one GeneralCard per general with his unit count,
## the order, the plan (and its switch countdown), how many members are under
## the player's own orders, a symbol per member, and unit count and strength bars; the ＋ card at the end
## recruits another general (RecruitPanel). The cards get narrower as there
## are more, then the row scrolls. Works on the
## card-unit Simulation (setup) or the SoldierWorld (setup_world). Click a
## card (or press its number / Tab) to pick that group and select its units (click it
## again to jump to it); right-click a card to put the selected units under
## that general. The flat panel above the cards gives the picked group an
## order, switches its plan, uses its general's command skill, moves the selection in or out of it, and has a MemberChip for
## each of its squads, sections and card units. Reads the
## simulation, never changes it:
## everything goes out as signals. Layout lives in group_bar.tscn.

signal group_pressed(group: int, again: bool)
signal order_pressed(group: int, kind: GroupOrder.Kind)
signal plan_pressed(group: int, plan: BattlePlan.Plan)
## Army.IDLE takes the selection out of its group.
signal assign_pressed(group: int)
signal skill_pressed(group: int)
## General `id` should be recruited.
signal recruit_pressed(id: StringName)
## A line of the member list: select these squads, vehicles or card units.
signal member_pressed(ids: PackedInt32Array)

## Seconds between member list refreshes.
const MEMBER_REFRESH_SEC: float = 0.25

## Each general's card in the bottom bar; it narrows to MIN_CARD_W when the
## row gets full.
const CARD_SIZE: Vector2 = Vector2(172, 82)
const MIN_CARD_W: float = 124.0
const RECRUIT_W: float = 74.0
const ROW_GAP: float = 6.0
const SCROLLBAR_H: float = 12.0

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
## Controls at the bottom right the row of cards must stop short of.
var neighbours: Array[Control] = []

var _rows: HBoxContainer
var _title: Label
var _orders: HBoxContainer
var _plans: HBoxContainer
var _skill: Button

var _sim: Simulation
var _world: SoldierWorld
var _row_buttons: Array[GeneralCard] = []
var _row_scroll: ScrollContainer
var _row_group: ButtonGroup = ButtonGroup.new()
## The ＋ card; not in the soldier world, which has no supply.
var _recruit: Button
var _recruit_panel: RecruitPanel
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
	# The soldier world has no command skills or supply.
	(%Skill as Control).get_parent().visible = false
	if _recruit != null:
		_recruit.visible = false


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
	_row_scroll = %RowScroll
	visible = army != null
	if army == null:
		return
	_build_recruit()
	_add_cards(army)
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
	(%Assign as Button).pressed.connect(func() -> void: assign_pressed.emit(active))
	(%Unassign as Button).pressed.connect(func() -> void: assign_pressed.emit(Army.IDLE))
	_members = %Members
	_members.custom_minimum_size.x = MEMBERS_W


## A card for each general who has none yet, before the ＋ card.
func _add_cards(army: Army) -> void:
	for g: int in range(_row_buttons.size(), army.group_count()):
		var b: GeneralCard = GeneralCard.new()
		b.theme_type_variation = &"SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_group = _row_group
		b.number = g + 1
		b.general_name = army.generals[g].display_name
		b.custom_minimum_size = CARD_SIZE
		b.clip_text = true
		b.colour = GeneralCard.colour_of(army, g)
		var key: String = Hotkeys.general_key_text(g)
		b.tooltip_text = "左鍵%s：選這一部（再點跳過去）\n右鍵：把選取的單位編入%s部" % ["" if key == "" else "或 " + key, army.generals[g].display_name]
		b.pressed.connect(_on_row.bind(g))
		b.assign_requested.connect(func() -> void: assign_pressed.emit(g))
		_rows.add_child(b)
		_row_buttons.append(b)
	_member_wait = 0.0


func _build_recruit() -> void:
	_recruit = _small_button("＋ 將領\n補給 %d" % GeneralRules.RECRUIT_COST)
	_recruit.custom_minimum_size = Vector2(RECRUIT_W, CARD_SIZE.y)
	_recruit.pressed.connect(func() -> void:
		if _recruit_panel.visible:
			_recruit_panel.hide()
		else:
			_recruit_panel.open(_army()))
	# Beside the scrolling row, so it is always in sight.
	_recruit.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	%RowLine.add_child(_recruit)
	_recruit_panel = RecruitPanel.new()
	# Floats over the bar instead of being laid out in it.
	_recruit_panel.top_level = true
	_recruit_panel.chosen.connect(func(id: StringName) -> void:
		_recruit_panel.hide()
		recruit_pressed.emit(id))
	add_child(_recruit_panel)


## Width of each of `count` cards with `room` px for the whole row, the ＋ card
## included.
static func card_width(count: int, room: float) -> float:
	return clampf((room - RECRUIT_W) / maxi(1, count) - ROW_GAP, MIN_CARD_W, CARD_SIZE.x)


## Fits the cards between the bar's left edge and its neighbours.
func _lay_out_row() -> void:
	var from: Vector2 = _row_scroll.global_position
	var right: float = get_viewport_rect().size.x - ROW_GAP
	for c: Control in neighbours:
		if c.is_visible_in_tree() and c.size.x > 0.0 and c.get_global_rect().end.y > from.y and c.global_position.x > from.x:
			right = minf(right, c.global_position.x - ROW_GAP)
	var room: float = maxf(right - from.x, MIN_CARD_W + ROW_GAP + RECRUIT_W)
	var w: float = card_width(_row_buttons.size(), room)
	for b: GeneralCard in _row_buttons:
		if b.custom_minimum_size.x != w:
			b.custom_minimum_size.x = w
	var full: float = _row_buttons.size() * (w + ROW_GAP) - ROW_GAP
	var for_cards: float = room - RECRUIT_W - ROW_GAP
	var want: Vector2 = Vector2(minf(full, for_cards), CARD_SIZE.y + (SCROLLBAR_H if full > for_cards else 0.0))
	if _row_scroll.custom_minimum_size != want:
		_row_scroll.custom_minimum_size = want


func _refresh_recruit() -> void:
	var waiting: bool = PendingOrders.recruiting(_sim, side)
	var supply: float = _sim.sides[side].supply
	var tip: String = "招募一位將領，花 %d 補給（現有 %d），人數不限" % [GeneralRules.RECRUIT_COST, floori(supply)]
	if BattleSetup.open(_sim):
		tip = "開戰後才能招募將領"
	_recruit.disabled = BattleSetup.open(_sim) or waiting
	_recruit.modulate.a = 1.0 if supply >= GeneralRules.RECRUIT_COST else 0.6
	if _recruit.tooltip_text != tip:
		_recruit.tooltip_text = tip
	if _recruit_panel.visible:
		_recruit_panel.show_supply(supply)
		var top: float = _row_scroll.global_position.y
		var x: float = _recruit.global_position.x + RECRUIT_W - _recruit_panel.size.x
		_recruit_panel.global_position = Vector2(maxf(x, ROW_GAP), top - _recruit_panel.size.y - ROW_GAP)


## One line per row: "1 賀蘭策・裝甲 3/10支" then the order, the plan and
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
	return "%d %s・%s　%d/%d支\n%s" % [g + 1, gen.display_name, gen.specialty_name, army.card_count(g, units), GeneralRules.MAX_UNITS, line2]


func _process(delta: float) -> void:
	if (_sim == null and _world == null) or not visible:
		return
	if _army().group_count() > _row_buttons.size():
		_add_cards(_army())
	_lay_out_row()
	_member_wait -= delta
	if _member_wait <= 0.0:
		_member_wait = MEMBER_REFRESH_SEC
		_refresh_members()
	var army: Army = _army()
	var groups: Array[Array] = army.by_group(_units())
	for g: int in _row_buttons.size():
		var units: Array[GroupUnit] = groups[g]
		var text: String = card_text_for(army, units, _tick(), g)
		if _row_buttons[g].text != text:
			_row_buttons[g].text = text
		var cards: int = army.card_count(g, units)
		_row_buttons[g].set_words("%d/%d" % [cards, GeneralRules.MAX_UNITS], text.get_slice("\n", 2))
		_row_buttons[g].set_bars(float(cards) / GeneralRules.MAX_UNITS, strength(army, units, g))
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
	_refresh_recruit()


## The symbols on every general's card and the picked group's chips.
func _refresh_members() -> void:
	var army: Army = _army()
	var groups: Array[Array] = army.by_group(_units())
	for g: int in _row_buttons.size():
		var units: Array[GroupUnit] = groups[g]
		var list: Array[MemberStatus] = MemberStatus.list(units, _soldier_world(), _mpc())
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


## Highlights general `g`'s card as the current one (number keys, Tab).
func set_active(g: int) -> void:
	if g < 0 or g >= _row_buttons.size():
		return
	active = g
	# Without the signal the button group does not let go of the others.
	for i: int in _row_buttons.size():
		_row_buttons[i].set_pressed_no_signal(i == g)
	_row_scroll.ensure_control_visible(_row_buttons[g])
	_member_wait = 0.0


## The card's text: "1 賀蘭策", "裝甲　3/10支", then the order and plan (and
## how many members the player has taken over).
static func card_text_for(army: Army, units: Array[GroupUnit], tick: int, g: int) -> String:
	var lines: PackedStringArray = row_text_for(army, units, tick, g).split("\n")
	var gen: General = army.generals[g]
	return "%d %s\n%s　%d/%d支\n%s" % [g + 1, gen.display_name, gen.specialty_name,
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
