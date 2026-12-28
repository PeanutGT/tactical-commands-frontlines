class_name FormationScreen
extends Control
## Pre-match 編成 screen (docs/core_redesign.md section 2): pick the
## generals (one of each specialty), the unit types each deploy order may
## field (section 7: DeployOrder.PICKS for each) and the map's deck size of
## skill cards (any mix of factions, each once). Three pages switched by the step buttons on
## top. Also picks the AI's difficulty, the way to win and the map. Edits a Loadout; the
## layout lives in formation_screen.tscn, the lists are built from the data.

## 返回 was pressed; the picks stay on the screen.
signal back_requested
signal formation_confirmed(loadout: Loadout, difficulty: AiPlayer.Difficulty, mode: VictoryScore.Mode)
## Another map was picked; the screen reloads on it, keeping the picks,
## the difficulty and the way to win.
signal map_changed(map_dir: String, loadout: Loadout, difficulty: AiPlayer.Difficulty, mode: VictoryScore.Mode)

enum Page { GENERALS, UNITS, SKILLS }

const PAGE_HINTS: Array[String] = [
	"四種專長各選一位將領，共 %d 位，整場就這幾位；同一欄點另一位就換人。專長、特質和指揮技都作用於全軍。",
	"每張部署令帶 %d 種兵種，開戰後只能出這些。點兵種可以裝備或看詳情。",
	"挑 %d 張技能牌組成牌庫，手牌 4 張輪替，用過回牌庫底部再抽；可跨勢力混搭，每張限一張。",
]
## Skill page column for cards outside Card.FACTIONS.
const OTHER_CARDS: StringName = &"other"
const OTHER_CARDS_TITLE: String = "其他"
const GENERAL_MIN_HEIGHT: float = 84.0
const HEADER_MIN_HEIGHT: float = 96.0
const UNIT_CARD: Vector2 = Vector2(230, 82)

var loadout: Loadout = Loadout.new()
var page: Page = Page.GENERALS

var _deck_size: int = 0
var _catalog: GeneralCatalog
var _general_buttons: Dictionary[StringName, Button] = {}
var _card_buttons: Dictionary[StringName, Button] = {}
var _unit_buttons: Dictionary[StringName, UnitButton] = {}
## Unit type waiting for one of the picked ones to make room; &"" for none.
var swapping: StringName = &""
var _unit_menu: PopupPanel
var _menu_for: StringName = &""
var _menu_equip: Button
var _menu_details: Button
var _details: UnitDetails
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
var _victory: OptionButton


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
	_victory.clear()
	for i: int in BattleText.MODE_NAMES.size():
		_victory.add_item(BattleText.MODE_NAMES[i])
		_victory.set_item_tooltip(i, BattleText.MODE_HINTS[i])
	_victory.item_selected.connect(pick_mode)
	pick_mode(VictoryScore.Mode.FRONT)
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


## Picks the way to win (VictoryScore.Mode).
func pick_mode(mode: int) -> void:
	_victory.select(mode)
	_victory.tooltip_text = BattleText.MODE_HINTS[mode]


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
	_victory = %Victory


func show_page(p: Page) -> void:
	page = p
	swapping = &""
	_hint.remove_theme_color_override("font_color")
	for i: int in _pages.size():
		_pages[i].visible = i == p
		_step_buttons[i].set_pressed_no_signal(i == p)
	match p:
		Page.GENERALS:
			_hint.text = PAGE_HINTS[p] % GeneralRules.GENERALS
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
		var grid: GridContainer = GridContainer.new()
		grid.columns = 2
		col.add_child(grid)
		for id: StringName in DeployOrder.class_types(order):
			var b: UnitButton = UnitButton.make(id, Card.weight(id), UNIT_CARD)
			b.toggle_mode = true
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(_on_unit.bind(id))
			grid.add_child(b)
			_unit_buttons[id] = b
	_build_legend()


## What the signs on the unit cards mean, in one line under them.
func _build_legend() -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	(%UnitPage as Control).add_child(line)
	var roles: Dictionary[int, bool] = {}
	for id: StringName in _unit_buttons:
		roles[UnitRatings.of(id).role] = true
	for role: int in UnitRatings.ROLE_NAMES.size():
		if not roles.has(role):
			continue
		_legend_entry(line, UnitGlyph.role(role as UnitRatings.Role, 18.0), UnitRatings.ROLE_NAMES[role])
	_legend_entry(line, UnitGlyph.mark(true, 11.0), "剋制")
	for target: int in UnitRatings.TARGET_NAMES.size():
		_legend_entry(line, UnitGlyph.target(target as UnitRatings.Target, 18.0, UiTheme.GOOD), UnitRatings.TARGET_NAMES[target])
	_legend_entry(line, UnitGlyph.mark(false, 11.0), "劣")


static func _legend_entry(line: HBoxContainer, icon: UnitGlyph, text: String) -> void:
	line.add_child(icon)
	var l: Label = Label.new()
	l.text = text
	l.theme_type_variation = &"Dim"
	l.add_theme_font_size_override("font_size", 14)
	line.add_child(l)
	l.custom_minimum_size.x = l.get_minimum_size().x + 6.0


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


## One row per specialty: who is picked for it, or that nobody is yet.
func _rebuild_group_rows() -> void:
	for c: Node in _group_rows.get_children():
		_group_rows.remove_child(c)
		c.queue_free()
	for spec: int in General.Specialty.size():
		var g: General = loadout.general_of(spec, _catalog)
		var line: Label = Label.new()
		line.text = "%s　%s" % [_catalog.specialty_name(spec), "尚未選擇" if g == null else g.display_name]
		if g == null:
			line.add_theme_color_override("font_color", UiTheme.BAD)
		_group_rows.add_child(line)
	_refresh()


# --- Text ---------------------------------------------------------------------

## Specialty column header: passive and command skill.
static func specialty_header(g: General) -> String:
	return "被動：%s\n指揮技：%s（冷卻 %d 秒）" % [g.passive_text, g.skill.display_name, roundi(g.skill_cooldown_sec())]


## Button text: name, then the two traits. The name says nothing
## about the traits; they are spelled out under it.
static func general_text(g: General) -> String:
	var lines: PackedStringArray = PackedStringArray([g.display_name])
	for t: GeneralTrait in g.traits:
		lines.append("%s %s：%s" % ["優點" if t.kind == GeneralTrait.Kind.UPSIDE else "取捨", t.display_name, t.text])
	return "\n".join(lines)


## Tooltip: specialty, passive and command skill.
static func general_details(g: General) -> String:
	return "專長：%s\n被動：%s\n指揮技：%s（%s，冷卻 %d 秒）" % [
		g.specialty_name, g.passive_text, g.skill.display_name, g.skill.text,
		roundi(g.skill_cooldown_sec())]


const RECON_TEXT: String = "偵察：靜止且沒開火時，敵人要靠近一半距離才看得到；看到的敵人會被標定，我方火砲落點更準；視野內開火的敵人藏不住"
## What a unit can do besides fighting, for its tooltip.
const ABILITIES: Dictionary[StringName, String] = {
	&"recovery_vehicle": "停下時每秒修理 180 m 內受損最重的一輛友軍車輛（對方也要停下，且 5 秒內沒被打）",
	&"scout_car": RECON_TEXT, &"sf_recon": RECON_TEXT,
}


## How far a card's weapon reaches on the field: riflemen carry rifles.
static func _reach_m(t: UnitType) -> float:
	return SoldierRules.RIFLE_RANGE_M if SquadLoadout.is_rifle_card(t.id) else t.weapon.range_m * SoldierRules.CARD_RANGE_SCALE


## One-line stats for tooltips.
static func card_details(id: StringName) -> String:
	if Card.is_deploy(id):
		return Card.text(id) + "\n一直可用；打出後選群組與兵種"
	if not Card.is_unit(id):
		return Card.text(id) + "\n效果結束回牌庫底部"
	var t: UnitType = UnitType.of(id)
	var text: String = "血 %d｜裝甲 %d｜速度 %.1f m/s｜視野 %d m" % [t.max_hp, t.armor, t.field_mps(), roundi(t.vision_m * Vision.VISION_SCALE)]
	if t.weapon != null:
		text += "\n傷害 %d｜射程 %d m｜穿甲 %d｜壓制 %d" % [t.weapon.damage, roundi(_reach_m(t)), t.weapon.penetration, t.weapon.suppression]
	if t.transport_capacity > 0:
		text += "\n可載步兵權重 %d" % t.transport_capacity
	if ABILITIES.has(id):
		text += "\n" + ABILITIES[id]
	text += "\n維護費 %s" % Upkeep.text(id)
	return text


static func _names(ids: Array[StringName], name_of: Callable) -> String:
	return "、".join(PackedStringArray(ids.map(func(id: StringName) -> String: return name_of.call(id))))


# --- Changes ------------------------------------------------------------------

func _on_general(id: StringName) -> void:
	loadout.toggle_general(id, _catalog)
	_rebuild_group_rows()


func _on_card(id: StringName) -> void:
	loadout.toggle_card(id, _deck_size)
	_refresh()


## A click on a unit card: what to do with it, or, while a type waits for a
## place (`swapping`), the one that makes room.
func _on_unit(id: StringName) -> void:
	var waiting: StringName = swapping
	stop_swapping()
	if waiting != &"" and is_equipped(id) and DeployOrder.order_for(id) == DeployOrder.order_for(waiting):
		loadout.toggle_unit(id)
		loadout.toggle_unit(waiting)
		_refresh()
		return
	_refresh()
	_open_menu(id)


func is_equipped(id: StringName) -> bool:
	return (loadout.roster.get(DeployOrder.order_for(id), []) as Array).has(id)


## Takes unit type `id` along or leaves it out; with no place left, the next
## click picks which one it replaces.
func equip(id: StringName) -> void:
	var picks: Array = loadout.roster.get(DeployOrder.order_for(id), [])
	if not is_equipped(id) and picks.size() >= DeployOrder.PICKS:
		swapping = id
		_hint.text = "選一種換下，換成%s（右鍵取消）" % Card.display_name(id)
		_hint.add_theme_color_override("font_color", UiTheme.GOOD)
	else:
		loadout.toggle_unit(id)
	_refresh()


func stop_swapping() -> void:
	if swapping == &"":
		return
	show_page(page)


## 裝備 (or 卸下) and 詳情, under the unit's card.
func _open_menu(id: StringName) -> void:
	if _unit_menu == null:
		_unit_menu = PopupPanel.new()
		add_child(_unit_menu)
		var row: HBoxContainer = HBoxContainer.new()
		_unit_menu.add_child(row)
		_menu_equip = _menu_button(row, func() -> void: equip(_menu_for))
		_menu_details = _menu_button(row, func() -> void: _details.open(_menu_for, is_equipped(_menu_for)))
		_menu_details.text = "詳情"
		_details = UnitDetails.new()
		add_child(_details)
		_details.equip_pressed.connect(equip)
	_menu_for = id
	_menu_equip.text = "卸下" if is_equipped(id) else "裝備"
	if not is_inside_tree() or not is_visible_in_tree():
		return
	var card: Rect2 = _unit_buttons[id].get_global_rect()
	var wide: Vector2 = Vector2(card.size.x, 48.0)
	var at: Rect2 = get_viewport().get_screen_transform() * Rect2(Vector2(card.position.x, card.end.y + 2.0), wide)
	if not get_window().gui_embed_subwindows:
		at.position += Vector2(get_window().position)
	else:
		at = Rect2(Vector2(card.position.x, card.end.y + 2.0), wide)
	_unit_menu.popup(Rect2i(at))


func _menu_button(row: HBoxContainer, action: Callable) -> Button:
	var b: Button = Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		_unit_menu.hide()
		action.call())
	row.add_child(b)
	return b


func _input(event: InputEvent) -> void:
	if swapping == &"" or not is_visible_in_tree():
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	var key: InputEventKey = event as InputEventKey
	if (mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT) \
			or (key != null and key.pressed and key.physical_keycode == KEY_ESCAPE):
		stop_swapping()
		_refresh()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	for id: StringName in _general_buttons:
		_general_buttons[id].set_pressed_no_signal(loadout.generals.has(id))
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
		var button: UnitButton = _unit_buttons[id]
		# While one waits for a place, only what it may replace stands out.
		button.pale = not picks.has(id) if swapping == &"" else id != swapping and (not picks.has(id) \
				or DeployOrder.order_for(id) != DeployOrder.order_for(swapping))
	_step_buttons[Page.GENERALS].text = "1 將領 %d/%d" % [loadout.generals.size(), GeneralRules.GENERALS]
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
	map_changed.emit(_map_dirs[i], loadout.copy(), _difficulty.selected as AiPlayer.Difficulty, _victory.selected as VictoryScore.Mode)


func _on_start() -> void:
	if problem_text() != "":
		return
	visible = false
	formation_confirmed.emit(loadout.copy(), _difficulty.selected as AiPlayer.Difficulty, _victory.selected as VictoryScore.Mode)
