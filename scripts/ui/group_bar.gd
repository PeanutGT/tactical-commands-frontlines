class_name GroupBar
extends Control
## Bottom group bar (docs/core_redesign.md section 6, laid out like HOI4's
## army cards): one GroupCard per group the player has made, with its unit
## count, the order, the plan (and its switch countdown), how many members
## are under the player's own orders, a symbol per member and a strength bar;
## the ＋ card at the end makes a new group of the selection. Groups with
## nobody in them have no card. The cards get narrower as there are more,
## then the row scrolls. Works on the card-unit Simulation (setup) or the
## SoldierWorld (setup_world). Click a card (or press its number / Tab) to
## pick that group and select its units (click it again to jump to it);
## right-click a card to put the selected units in. The flat panel above the
## cards gives the picked group an order, switches its plan, moves the
## selection in or out of it and has a MemberChip for each of its squads,
## sections and card units; it also has the generals' command skills, which
## work on the whole army. Reads the simulation, never changes it:
## everything goes out as signals. Layout lives in group_bar.tscn.

signal group_pressed(group: int, again: bool)
signal order_pressed(group: int, kind: GroupOrder.Kind)
signal plan_pressed(group: int, plan: BattlePlan.Plan)
## Army.IDLE takes the selection out of its group.
signal assign_pressed(group: int)
## Command skill of the side's general number `general`.
signal skill_pressed(general: int)
## Make a new group of the selection.
signal new_group_pressed
## A line of the member list: select these squads, vehicles or card units.
signal member_pressed(ids: PackedInt32Array)

## Seconds between member list refreshes.
const MEMBER_REFRESH_SEC: float = 0.25

## Each group's card in the bottom bar; it narrows to MIN_CARD_W when the
## row gets full.
const CARD_SIZE: Vector2 = Vector2(172, 82)
## Rows of member chips in sight at once, and the gap between chips.
const MEMBER_ROWS: int = 3
const CHIP_GAP: float = 4.0
const MIN_CARD_W: float = 108.0
const PLUS_W: float = 74.0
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
## Heights of a card and an order button when the bar is folded.
const FOLDED_CARD_H: float = 38.0
const FOLDED_ORDER_H: float = 40.0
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

## Folded: low cards, the orders without names and the command skills.
var folded: bool = false:
	set(on):
		folded = on
		for b: GroupCard in _row_buttons:
			b.custom_minimum_size.y = FOLDED_CARD_H if on else CARD_SIZE.y
		if _plus != null:
			_plus.custom_minimum_size.y = FOLDED_CARD_H if on else CARD_SIZE.y
		for c: UnitActions.Cell in _order_cells:
			c.custom_minimum_size.y = FOLDED_ORDER_H if on else ORDER_CELL.y
		_member_wait = 0.0

var _rows: HBoxContainer
var _title: Label
var _orders: HBoxContainer
var _plans: HBoxContainer
var _skills: HBoxContainer
var _skill_buttons: Array[Button] = []

var _sim: Simulation
var _world: SoldierWorld
## Every group's card, shown while the group is in use.
var _row_buttons: Array[GroupCard] = []
var _row_scroll: ScrollContainer
var _row_group: ButtonGroup = ButtonGroup.new()
## The ＋ card.
var _plus: Button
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
	# The soldier world has no command skills, and makes its groups itself.
	(%SkillLine as Control).visible = false
	if _plus != null:
		_plus.visible = false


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
	_skills = %Skills
	_row_scroll = %RowScroll
	visible = army != null
	if army == null:
		return
	_build_plus()
	_build_cards()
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
	for i: int in army.generals.size():
		var gen: General = army.generals[i]
		var b: Button = _small_button(gen.skill.display_name)
		b.tooltip_text = "%s：全軍%s（冷卻 %d 秒）" % [gen.display_name, gen.skill.text, roundi(gen.skill_cooldown_sec())]
		b.pressed.connect(func() -> void: skill_pressed.emit(i))
		_skills.add_child(b)
		_skill_buttons.append(b)
	(%Assign as Button).pressed.connect(func() -> void: assign_pressed.emit(active))
	(%Unassign as Button).pressed.connect(func() -> void: assign_pressed.emit(Army.IDLE))
	_members = %Members
	_members.custom_minimum_size.x = MEMBERS_W


func _build_cards() -> void:
	for g: int in GeneralRules.MAX_GROUPS:
		var b: GroupCard = GroupCard.new()
		b.theme_type_variation = &"SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_group = _row_group
		b.number = g + 1
		b.custom_minimum_size = CARD_SIZE
		b.clip_text = true
		b.colour = GroupCard.colour_of(g)
		b.visible = false
		b.tooltip_text = "左鍵或 %d：選這一組（再點跳過去）\n右鍵或 Ctrl＋%d：把選取的部隊編入%s" % [g + 1, g + 1, Army.group_name(g)]
		b.pressed.connect(_on_row.bind(g))
		b.assign_requested.connect(func() -> void: assign_pressed.emit(g))
		_rows.add_child(b)
		_row_buttons.append(b)


func _build_plus() -> void:
	_plus = _small_button("＋ 群組")
	_plus.custom_minimum_size = Vector2(PLUS_W, CARD_SIZE.y)
	_plus.tooltip_text = "把選取的部隊編成新的群組（或按 Ctrl＋1～9），最多 %d 組" % GeneralRules.MAX_GROUPS
	_plus.pressed.connect(new_group_pressed.emit)
	# Beside the scrolling row, so it is always in sight.
	_plus.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	%RowLine.add_child(_plus)


## The groups with a card: in use, or about to be (PendingOrders). `groups`
## is Army.by_group.
func _in_use(groups: Array[Array]) -> Array[int]:
	if _sim != null:
		return PendingOrders.groups_in_use(_sim, side)
	var out: Array[int] = []
	for g: int in groups.size():
		if not groups[g].is_empty():
			out.append(g)
	return out


## Width of each of `count` cards with `room` px for the whole row, the ＋ card
## included.
static func card_width(count: int, room: float) -> float:
	return clampf((room - PLUS_W) / maxi(1, count) - ROW_GAP, MIN_CARD_W, CARD_SIZE.x)


## Fits `count` cards between the bar's left edge and its neighbours.
func _lay_out_row(count: int) -> void:
	var from: Vector2 = _row_scroll.global_position
	# Screen pixels for each of the bar's own.
	var shown: float = get_global_transform().get_scale().x
	var right: float = get_viewport_rect().size.x - ROW_GAP * shown
	for c: Control in neighbours:
		if c.is_visible_in_tree() and c.size.x > 0.0 and c.get_global_rect().end.y > from.y and c.global_position.x > from.x:
			right = minf(right, c.global_position.x - ROW_GAP * shown)
	var room: float = maxf((right - from.x) / shown, MIN_CARD_W + ROW_GAP + PLUS_W)
	var w: float = card_width(count, room)
	for b: GroupCard in _row_buttons:
		if b.custom_minimum_size.x != w:
			b.custom_minimum_size.x = w
	var full: float = maxf(0.0, count * (w + ROW_GAP) - ROW_GAP)
	var for_cards: float = room - PLUS_W - ROW_GAP
	var want: Vector2 = Vector2(minf(full, for_cards), (FOLDED_CARD_H if folded else CARD_SIZE.y) + (SCROLLBAR_H if full > for_cards else 0.0))
	if _row_scroll.custom_minimum_size != want:
		_row_scroll.custom_minimum_size = want


## Two lines per group: "第 1 組　3 支", then the order, the plan and how
## many members the player has taken over.
static func row_text(sim: Simulation, army: Army, g: int) -> String:
	return card_text_for(army, sim.group_units(), sim.tick, g)


## row_text for any list of group units (card units or squads and vehicles).
static func card_text_for(army: Army, units: Array[GroupUnit], tick: int, g: int) -> String:
	var manual: int = 0
	for u: GroupUnit in army.members(g, units):
		if army.is_manual(u.id):
			manual += 1
	var line2: String = "%s　%s" % [GroupOrder.NAMES[army.orders[g].kind], GroupText.plan_text(army, g, tick)]
	if manual > 0:
		line2 += "　手動 %d" % manual
	return "%s　%d 支\n%s" % [Army.group_name(g), army.card_count(g, units), line2]


func _process(delta: float) -> void:
	if (_sim == null and _world == null) or not visible:
		return
	_member_wait -= delta
	if _member_wait <= 0.0:
		_member_wait = MEMBER_REFRESH_SEC
		_refresh_members()
	var army: Army = _army()
	var groups: Array[Array] = army.by_group(_units())
	var used: Array[int] = _in_use(groups)
	for g: int in _row_buttons.size():
		var b: GroupCard = _row_buttons[g]
		b.visible = used.has(g)
		if not b.visible:
			continue
		var units: Array[GroupUnit] = groups[g]
		var text: String = card_text_for(army, units, _tick(), g)
		if b.text != text:
			b.text = text
		b.set_words("%d 支" % army.card_count(g, units), text.get_slice("\n", 1))
		b.set_strength(strength(army, units, g))
	_lay_out_row(used.size())
	_plus.disabled = used.size() == GeneralRules.MAX_GROUPS
	_refresh_skills(army)
	# With no such group there is nobody to give orders to.
	for c: Control in [_orders, %PlanLine, %UnitLine] as Array[Control]:
		c.visible = used.has(active) and (c == _orders or not folded)
	var title: String = Army.group_name(active)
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


func _refresh_skills(army: Army) -> void:
	if _sim == null:
		return
	for i: int in _skill_buttons.size():
		var text: String = skill_text(army, i, _sim.tick)
		if _skill_buttons[i].text != text:
			_skill_buttons[i].text = text
		_skill_buttons[i].disabled = army.skill_cooldown_left(i, _sim.tick) > 0.0


## The symbols on every group's card and the picked group's chips.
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
	# A big group's list scrolls instead of growing over the map.
	var per_row: int = maxi(1, floori((MEMBERS_W + CHIP_GAP) / (MemberChip.CHIP_SIZE.x + CHIP_GAP)))
	var rows: int = mini(MEMBER_ROWS, ceili(float(list.size()) / per_row))
	(%MemberScroll as Control).custom_minimum_size = Vector2(MEMBERS_W + SCROLLBAR_H, rows * (MemberChip.CHIP_SIZE.y + CHIP_GAP) - CHIP_GAP)
	(%MemberScroll as Control).visible = not list.is_empty() and not folded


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


## General `i`'s skill button: its name, "突破 生效 8" while it runs, the
## seconds of cooldown left.
static func skill_text(army: Army, i: int, tick: int) -> String:
	var skill: CommandSkill = army.generals[i].skill
	if army.skill_active(i, tick):
		return "%s 生效 %d" % [skill.display_name, ceili(float(army.skill_until_tick[i] - tick) / Simulation.TICK_RATE)]
	var left: float = army.skill_cooldown_left(i, tick)
	if left > 0.0:
		return "%s %d 秒" % [skill.display_name, ceili(left)]
	return skill.display_name


## Highlights group `g`'s card as the current one (number keys, Tab).
func set_active(g: int) -> void:
	if g < 0 or g >= _row_buttons.size():
		return
	active = g
	# Without the signal the button group does not let go of the others.
	for i: int in _row_buttons.size():
		_row_buttons[i].set_pressed_no_signal(i == g)
	_row_scroll.ensure_control_visible(_row_buttons[g])
	_member_wait = 0.0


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
