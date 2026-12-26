class_name FormationScreen
extends Control
## Pre-match 編成 screen (docs/core_redesign.md section 2): pick the
## generals to start with (any mix), the unit types each deploy order may
## field (section 7: DeployOrder.PICKS for each) and the map's deck size of
## skill cards (any mix of factions, each once). Three pages switched by the step buttons on
## top. Also picks the AI's difficulty and the map. Edits a Loadout; the
## layout lives in formation_screen.tscn, the lists are built from the data.

## 返回 was pressed; the picks stay on the screen.
signal back_requested
signal formation_confirmed(loadout: Loadout, difficulty: AiPlayer.Difficulty)
## Another map was picked; the screen reloads on it, keeping the picks and
## the difficulty.
signal map_changed(map_dir: String, loadout: Loadout, difficulty: AiPlayer.Difficulty)

enum Page { GENERALS, UNITS, SKILLS }

const PAGE_HINTS: Array[String] = [
	"點將領加入或移除（開場 %d 位，開戰後可再招募）；欄位標題是專長與編制，名字下是兩個特質。右邊的組號就是對局裡的數字鍵，按 ↑ 調整順序。",
	"輕、中、重三張部署令一直可用，各帶 %d 種兵種；開戰後和布陣時只能出這裡選的。兵種下方是哪些專長的將領能直接帶，其他的可以進閒置欄位。",
	"挑 %d 張技能牌組成牌庫，手牌 4 張輪替，用過回牌庫底部再抽；可跨勢力混搭，每張限一張。",
]
## Skill page column for cards outside Card.FACTIONS.
const OTHER_CARDS: StringName = &"other"
const OTHER_CARDS_TITLE: String = "其他"
const GENERAL_MIN_HEIGHT: float = 84.0
const HEADER_MIN_HEIGHT: float = 96.0

var loadout: Loadout = Loadout.new()
var page: Page = Page.GENERALS

var _deck_size: int = 0
var _catalog: GeneralCatalog
var _general_buttons: Dictionary[StringName, Button] = {}
var _card_buttons: Dictionary[StringName, Button] = {}
var _unit_buttons: Dictionary[StringName, Button] = {}
var _order_titles: Dictionary[StringName, Label] = {}
var _step_buttons: Array[Button] = []
var _map_dirs: PackedStringArray = PackedStringArray()

var _steps: HBoxContainer
var _hint: Label
var _pages: Array[Control]
var _roster: HBoxContainer
var _group_rows: VBoxContainer
var _columns: HBoxContainer
var _list: Label
var _orders: HBoxContainer
var _problem: Label
var _start: Button
var _difficulty: OptionButton
var _map: OptionButton


## Fills the screen for a map with `deck_size` cards, starting from `initial` (kept as it is, even when illegal).
func setup(initial: Loadout, deck_size: int, difficulty: int = AiPlayer.Difficulty.NORMAL,
		maps: Array[MapCatalog.Entry] = [], map_dir: String = "",
		catalog: GeneralCatalog = GeneralCatalog.shared()) -> void:
	_grab_nodes()
	loadout = initial.copy()
	_deck_size = deck_size
	_catalog = catalog
	_build_steps()
	_build_roster()
	_build_units()
	_build_cards()
	_difficulty.clear()
	for n: String in AiPlayer.NAMES:
		_difficulty.add_item(n)
	_difficulty.select(clampi(difficulty, 0, AiPlayer.NAMES.size() - 1))
	_map.clear()
	_map_dirs.clear()
	for e: MapCatalog.Entry in maps:
		_map.add_item(e.name)
		_map_dirs.append(e.dir)
	if not _map_dirs.is_empty():
		_map.select(maxi(0, _map_dirs.find(map_dir)))
	_map.item_selected.connect(_on_map_selected)
	_start.pressed.connect(_on_start)
	(%Back as Button).pressed.connect(back_requested.emit)
	_rebuild_group_rows()
	show_page(Page.GENERALS)


## Looked up here rather than with @onready, so setup() also works on a
## screen that is not in a running tree yet (tests).
func _grab_nodes() -> void:
	_steps = %Steps
	_hint = %Hint
	_pages = [%GeneralsPage as Control, %UnitPage as Control, %SkillPage as Control]
	_roster = %Roster
	_group_rows = %GroupRows
	_columns = %Columns
	_list = %List
	_orders = %Orders
	_problem = %Problem
	_start = %Start
	_difficulty = %Difficulty
	_map = %Map


func show_page(p: Page) -> void:
	page = p
	for i: int in _pages.size():
		_pages[i].visible = i == p
		_step_buttons[i].set_pressed_no_signal(i == p)
	match p:
		Page.GENERALS:
			_hint.text = PAGE_HINTS[p] % GeneralRules.START_GENERALS
		Page.UNITS:
			_hint.text = PAGE_HINTS[p] % DeployOrder.PICKS
		Page.SKILLS:
			_hint.text = PAGE_HINTS[p] % _deck_size


# --- Building -----------------------------------------------------------------

func _build_steps() -> void:
	var group: ButtonGroup = ButtonGroup.new()
	for p: int in Page.size():
		var b: Button = Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(170, 36)
		b.pressed.connect(show_page.bind(p))
		_steps.add_child(b)
		_step_buttons.append(b)


## One column per specialty: its name, passive and command skill on top,
## then its generals.
func _build_roster() -> void:
	for spec: int in General.Specialty.size():
		var members: Array[General] = []
		for g: General in _catalog.generals:
			if g.specialty == spec:
				members.append(g)
		if members.is_empty():
			continue
		var col: VBoxContainer = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 8)
		_roster.add_child(col)
		var title: Label = Label.new()
		title.text = members[0].specialty_name
		title.theme_type_variation = &"FactionTitle"
		col.add_child(title)
		var passive: Label = Label.new()
		passive.text = specialty_header(members[0])
		passive.theme_type_variation = &"Dim"
		passive.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# Same height in every column, so the generals line up.
		passive.custom_minimum_size.y = HEADER_MIN_HEIGHT
		col.add_child(passive)
		for g: General in members:
			col.add_child(_general_button(g))


func _general_button(g: General) -> Button:
	var b: Button = _toggle_button(UiTheme.FRIEND)
	b.text = general_text(g)
	b.tooltip_text = general_details(g)
	b.custom_minimum_size.y = GENERAL_MIN_HEIGHT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.toggled.connect(func(_on: bool) -> void: _on_general(g.id))
	_general_buttons[g.id] = b
	return b


## One column per deploy order: its name, cost and training time, then every
## unit type of its class.
func _build_units() -> void:
	for order: StringName in Card.deploy_ids():
		var col: VBoxContainer = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_orders.add_child(col)
		var title: Label = Label.new()
		title.theme_type_variation = &"FactionTitle"
		col.add_child(title)
		_order_titles[order] = title
		for id: StringName in DeployOrder.class_types(order):
			var b: Button = _toggle_button(UiTheme.FRIEND)
			b.text = unit_button_text(id, _catalog)
			b.tooltip_text = card_details(id)
			b.toggled.connect(func(_on: bool) -> void: _on_unit(id))
			col.add_child(b)
			_unit_buttons[id] = b


## Unit page label: name, weight and upkeep, then the specialties whose generals
## have it in their establishment.
static func unit_button_text(id: StringName, catalog: GeneralCatalog) -> String:
	var who: PackedStringArray = PackedStringArray()
	for g: General in catalog.generals:
		if g.units.has(id) and not who.has(g.specialty_name):
			who.append(g.specialty_name)
	return "%s   權重 %d   維護 %s\n%s" % [Card.display_name(id), Card.weight(id), Upkeep.text(id), "、".join(who) if not who.is_empty() else "只能進閒置欄位"]


## "輕型部署令 3/4   費 2｜訓練 10 秒".
func order_title(order: StringName) -> String:
	return "%s %d/%d   費 %d｜訓練 %d 秒" % [Card.display_name(order), (loadout.roster.get(order, []) as Array).size(),
		DeployOrder.PICKS, Card.cost(order), roundi(Training.seconds(order))]


func _build_cards() -> void:
	for column: Array in deck_columns(Card.pool(), Card.faction):
		var faction: StringName = column[0]
		var col: VBoxContainer = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_columns.add_child(col)
		var title: Label = Label.new()
		title.text = Card.FACTION_NAMES.get(faction, OTHER_CARDS_TITLE)
		title.theme_type_variation = &"FactionTitle"
		title.add_theme_color_override("font_color", UiTheme.faction_color(faction))
		col.add_child(title)
		for id: StringName in column[1]:
			col.add_child(_card_button(id))


## The skill page's columns: [faction, card ids] for each of Card.FACTIONS in
## order, then OTHER_CARDS with every card whose faction is none of them (so
## a new kind of card still shows up); empty columns are left out.
static func deck_columns(ids: Array[StringName], faction_of: Callable) -> Array:
	var by: Dictionary[StringName, Array] = {}
	for f: StringName in Card.FACTIONS + [OTHER_CARDS]:
		by[f] = []
	for id: StringName in ids:
		var f: StringName = faction_of.call(id)
		by[f if Card.FACTIONS.has(f) else OTHER_CARDS].append(id)
	var out: Array = []
	for f: StringName in by:
		if not by[f].is_empty():
			out.append([f, by[f]])
	return out


func _card_button(id: StringName) -> Button:
	var b: Button = _toggle_button(UiTheme.faction_color(Card.faction(id)))
	b.text = card_button_text(id)
	b.tooltip_text = card_details(id)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 14)
	b.toggled.connect(func(_on: bool) -> void: _on_card(id))
	_card_buttons[id] = b
	return b


## Skill page label: name, cost and what it does.
static func card_button_text(id: StringName) -> String:
	return "%s   費 %d\n%s" % [Card.display_name(id), Card.cost(id), Card.text(id)]


func _toggle_button(border: Color) -> Button:
	var b: Button = Button.new()
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Not picked is still worth reading, also when no more can be picked.
	b.add_theme_color_override("font_disabled_color", UiTheme.TEXT_DIM)
	var picked: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT, border, 2)
	b.add_theme_stylebox_override("pressed", picked)
	b.add_theme_stylebox_override("hover_pressed", picked)
	return b


## One row per picked general, in group order (the match's number keys):
## number and name, ↑ (not on the first).
func _rebuild_group_rows() -> void:
	for c: Node in _group_rows.get_children():
		_group_rows.remove_child(c)
		c.queue_free()
	for i: int in loadout.generals.size():
		var g: General = _catalog.find(loadout.generals[i])
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var name_label: Label = Label.new()
		name_label.text = "%d %s" % [i + 1, str(loadout.generals[i]) if g == null else "%s・%s" % [g.display_name, g.specialty_name]]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var up: Button = Button.new()
		up.name = "Up"
		up.text = "↑"
		up.theme_type_variation = &"SmallButton"
		up.custom_minimum_size = Vector2(32, 28)
		up.tooltip_text = "往前移一組（對局中按 %d 選這組）" % i
		up.visible = i > 0
		up.pressed.connect(move_up.bind(i))
		row.add_child(up)
		_group_rows.add_child(row)
	_refresh()


# --- Text ---------------------------------------------------------------------

## Specialty column header: passive, command skill and the establishment
## (編制) its groups deploy from.
static func specialty_header(g: General) -> String:
	return "被動：%s\n指揮技：%s（冷卻 %d 秒）\n編制：%s" % [
		g.passive_text, g.skill.display_name, roundi(g.skill_cooldown_sec()), establishment_text(g)]


static func establishment_text(g: General) -> String:
	var units: PackedStringArray = PackedStringArray()
	for id: StringName in g.units:
		units.append(UnitType.of(id).display_name if UnitType.ids().has(id) else str(id))
	return "、".join(units)


## Button text: name, then the two traits. The name says nothing
## about the traits; they are spelled out under it.
static func general_text(g: General) -> String:
	var lines: PackedStringArray = PackedStringArray([g.display_name])
	for t: GeneralTrait in g.traits:
		lines.append("%s %s：%s" % ["優點" if t.kind == GeneralTrait.Kind.UPSIDE else "取捨", t.display_name, t.text])
	return "\n".join(lines)


## Tooltip: specialty, passive, command skill and establishment.
static func general_details(g: General) -> String:
	return "專長：%s\n被動：%s\n指揮技：%s（%s，冷卻 %d 秒）\n編制：%s" % [
		g.specialty_name, g.passive_text, g.skill.display_name, g.skill.text,
		roundi(g.skill_cooldown_sec()), establishment_text(g)]


## One-line stats for tooltips.
static func card_details(id: StringName) -> String:
	if Card.is_deploy(id):
		return Card.text(id) + "\n一直可用；打出後選編組與兵種"
	if not Card.is_unit(id):
		return Card.text(id) + "\n效果結束回牌庫底部"
	var t: UnitType = UnitType.of(id)
	var text: String = "血 %d｜裝甲 %d｜組織 %d｜速度 %.1f 格/秒" % [t.max_hp, t.armor, t.max_org, t.speed_mps / MapScale.STANDARD_METERS_PER_CELL]
	if t.weapon != null:
		text += "\n傷害 %d｜射程 %.0f 格｜穿甲 %d｜壓制 %d" % [t.weapon.damage, t.weapon.range_m / MapScale.STANDARD_METERS_PER_CELL, t.weapon.penetration, t.weapon.suppression]
	if t.transport_capacity > 0:
		text += "\n可載步兵權重 %d" % t.transport_capacity
	text += "\n維護費 %s" % Upkeep.text(id)
	return text


static func _names(ids: Array[StringName], name_of: Callable) -> String:
	return "、".join(PackedStringArray(ids.map(func(id: StringName) -> String: return name_of.call(id))))


# --- Changes ------------------------------------------------------------------

func _on_general(id: StringName) -> void:
	loadout.toggle_general(id)
	_rebuild_group_rows()


## Moves group `i` one place up, rebuilding the rows.
func move_up(i: int) -> void:
	if loadout.move_up(i):
		_rebuild_group_rows()


func _on_card(id: StringName) -> void:
	loadout.toggle_card(id, _deck_size)
	_refresh()


func _on_unit(id: StringName) -> void:
	loadout.toggle_unit(id)
	_refresh()


func _refresh() -> void:
	var full: bool = loadout.generals.size() >= GeneralRules.START_GENERALS
	for id: StringName in _general_buttons:
		var on: bool = loadout.generals.has(id)
		_general_buttons[id].set_pressed_no_signal(on)
		_general_buttons[id].disabled = not on and full
	var full_deck: bool = loadout.deck.size() >= _deck_size
	for id: StringName in _card_buttons:
		var on: bool = loadout.deck.has(id)
		_card_buttons[id].set_pressed_no_signal(on)
		_card_buttons[id].disabled = not on and full_deck
	var units: int = 0
	for order: StringName in _order_titles:
		_order_titles[order].text = order_title(order)
		units += (loadout.roster.get(order, []) as Array).size()
	for id: StringName in _unit_buttons:
		var picks: Array = loadout.roster.get(DeployOrder.order_for(id), [])
		_unit_buttons[id].set_pressed_no_signal(picks.has(id))
		_unit_buttons[id].disabled = not picks.has(id) and picks.size() >= DeployOrder.PICKS
	_step_buttons[Page.GENERALS].text = "1 將領 %d/%d" % [loadout.generals.size(), GeneralRules.START_GENERALS]
	_step_buttons[Page.UNITS].text = "2 部署令 %d/%d" % [units, DeployOrder.PICKS * Card.deploy_ids().size()]
	_step_buttons[Page.SKILLS].text = "3 技能牌 %d/%d" % [loadout.deck.size(), _deck_size]
	_list.text = "技能牌：" + _names(loadout.deck, Card.display_name)
	var problem: String = problem_text()
	_problem.text = problem if problem != "" else "可以開始"
	_problem.add_theme_color_override("font_color", UiTheme.BAD if problem != "" else UiTheme.GOOD)
	_start.disabled = problem != ""


## Why 開始 is off; "" when it is on.
func problem_text() -> String:
	return loadout.problem(_deck_size, _catalog)


func _on_map_selected(i: int) -> void:
	map_changed.emit(_map_dirs[i], loadout.copy(), _difficulty.selected as AiPlayer.Difficulty)


func _on_start() -> void:
	if problem_text() != "":
		return
	visible = false
	formation_confirmed.emit(loadout.copy(), _difficulty.selected as AiPlayer.Difficulty)
