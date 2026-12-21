class_name GroupBar
extends Control
## Bottom general bar (docs/core_redesign.md section 6, laid out like HOI4's
## army cards): one GeneralCard per general with weight / cap, unit count,
## the order, the plan (and its switch countdown), how many members are under
## the player's own orders, and weight and strength bars. Works on the
## card-unit Simulation (setup) or the SoldierWorld (setup_world). Click a
## card (or press 1–5 / Tab) to pick that group and select its units (click it
## again to jump to it); right-click a card to put the selected units under
## that general. The panel above the cards gives the picked group an order,
## switches its plan, uses its general's command skill, changes its weight
## cap, or moves the selection in or out of it. Reads the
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
const CARD_SIZE: Vector2 = Vector2(156, 74)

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

var _rows: HBoxContainer
var _title: Label
var _orders: HBoxContainer
var _plans: HBoxContainer
var _skill: Button
var _cap_text: Label

var _sim: Simulation
var _world: SoldierWorld
var _row_buttons: Array[GeneralCard] = []
## The picked group's members, one line per squad, section or card unit.
var _members: VBoxContainer
var _member_buttons: Array[Button] = []
var _member_ids: Array[PackedInt32Array] = []
var _member_wait: float = 0.0
var _plan_buttons: Array[Button] = []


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
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = CARD_SIZE
		b.clip_text = true
		b.specialty = army.generals[g].specialty
		b.tooltip_text = "左鍵：選這一部（再點跳過去）\n右鍵：把選取的單位編入%s部" % army.generals[g].display_name
		b.pressed.connect(_on_row.bind(g))
		b.assign_requested.connect(func() -> void: assign_pressed.emit(g))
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
	_skill.pressed.connect(func() -> void: skill_pressed.emit(active))
	(%CapDown as Button).pressed.connect(func() -> void: cap_pressed.emit(active, -_cap_step()))
	(%CapUp as Button).pressed.connect(func() -> void: cap_pressed.emit(active, _cap_step()))
	(%Assign as Button).pressed.connect(func() -> void: assign_pressed.emit(active))
	(%Unassign as Button).pressed.connect(func() -> void: assign_pressed.emit(Army.IDLE))
	_members = VBoxContainer.new()
	_members.name = "Members"
	_members.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_members.add_theme_constant_override(&"separation", 0)
	(%Title as Control).get_parent().add_child(_members)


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
	if _sim != null and _member_wait <= 0.0:
		_member_wait = MEMBER_REFRESH_SEC
		_refresh_members()
	var army: Army = _army()
	var units: Array[GroupUnit] = _units()
	for g: int in _row_buttons.size():
		var text: String = card_text_for(army, units, _tick(), g)
		if _row_buttons[g].text != text:
			_row_buttons[g].text = text
		_row_buttons[g].set_bars(float(army.group_weight(g, units)) / maxi(1, army.caps[g]), strength(army, units, g))
	var title: String = "%s部" % army.generals[active].display_name
	if _title.text != title:
		_title.text = title
	for i: int in PLAN_BUTTONS.size():
		_plan_buttons[i].set_pressed_no_signal(army.plans[active] == PLAN_BUTTONS[i])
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


## The member list of the picked group: squads, sections and card units with
## their state (member_lines).
func _refresh_members() -> void:
	var lines: Array[Array] = member_lines(_sim, _army(), active)
	while _member_buttons.size() < lines.size():
		var b: Button = _small_button("")
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var i: int = _member_buttons.size()
		b.pressed.connect(func() -> void: member_pressed.emit(_member_ids[i]))
		_members.add_child(b)
		_member_buttons.append(b)
	_member_ids.clear()
	for i: int in _member_buttons.size():
		var on: bool = i < lines.size()
		_member_buttons[i].visible = on
		if on:
			_member_ids.append(lines[i][0])
			if _member_buttons[i].text != lines[i][1]:
				_member_buttons[i].text = lines[i][1]


## One [ids, text] per card in group `g`: a squad "步兵班　7/9人　彈 80%　交戰",
## a section of vehicles "主戰坦克　3/4輛　彈 60%　移動", a card unit by its
## health; "　手動" when the player has taken it over.
static func member_lines(sim: Simulation, army: Army, g: int) -> Array[Array]:
	var out: Array[Array] = []
	for u: SimUnit in sim.group_members(army.side, g):
		var t: String = "%s　%d%%" % [u.type.display_name, roundi(u.strength() * 100.0)]
		out.append([PackedInt32Array([u.id]), t + ("　手動" if army.is_manual(u.id) else "")])
	var sections: Dictionary[int, Array] = {}
	var order: Array[int] = []
	for e: GroupUnit in sim.world_members(army.side, g):
		var key: int = e.section_key()
		if not sections.has(key):
			sections[key] = []
			order.append(key)
		sections[key].append(e)
	for key: int in order:
		var parts: Array = sections[key]
		var ids: PackedInt32Array = PackedInt32Array()
		for e: GroupUnit in parts:
			ids.append(e.id)
		var manual: bool = false
		for e: GroupUnit in parts:
			manual = manual or army.is_manual(e.id)
		var text: String = squad_text(parts[0]) if parts[0] is Squad else section_text(sim, parts)
		out.append([ids, text + ("　手動" if manual else "")])
	return out


static func squad_text(sq: Squad) -> String:
	var ammo: float = 0.0
	var n: int = 0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			ammo += s.weapon.ammo_share()
			n += 1
	var state: String = "搭車" if sq.riding != null else ("壓制" if SquadLeader.is_pinned(sq) else ("交戰" if sq.in_contact \
		else ("移動" if sq.moving else "待命")))
	return "%s　%d/%d人　彈 %d%%　%s" % [sq.type.display_name, sq.alive_count(), sq.soldiers.size(),
		roundi(ammo / maxi(1, n) * 100.0), state]


static func section_text(sim: Simulation, parts: Array) -> String:
	var first: CombatVehicle = parts[0]
	var all: Array[CombatVehicle] = sim.soldier_world.section(first.section)
	var alive: int = 0
	var ammo: float = 0.0
	var contact: bool = false
	var moving: bool = false
	for v: CombatVehicle in all:
		if v.dead:
			continue
		alive += 1
		ammo += v.weapon.ammo_share() if v.weapon != null else 1.0
		contact = contact or v.in_contact
		moving = moving or v.moving
	var state: String = "交戰" if contact else ("移動" if moving else "待命")
	return "%s　%d/%d輛　彈 %d%%　%s" % [first.type.display_name, alive, all.size(), roundi(ammo / maxi(1, alive) * 100.0), state]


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
	_row_buttons[g].set_pressed_no_signal(true)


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
	group_pressed.emit(g, again)


func _on_plan(plan: BattlePlan.Plan) -> void:
	plan_pressed.emit(active, plan)


func _small_button(text: String) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.theme_type_variation = &"SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	return b
