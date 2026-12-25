class_name FormationScreen
extends Control
## Pre-match 編成 screen (docs/core_redesign.md section 2): pick five generals
## (any mix, at least one carrying engineers) and each group's weight cap,
## the map's deck size of cards (section 7: any mix of factions; each deploy
## order up to Card.DEPLOY_COPIES times, set with its − and + buttons, any
## other card once) and the skill cards. Three pages switched by the step buttons on
## top. Also picks the AI's difficulty and the map. Edits a Loadout; the
## layout lives in formation_screen.tscn, the lists are built from the data.

## 返回 was pressed; the picks stay on the screen.
signal back_requested
signal formation_confirmed(loadout: Loadout, difficulty: AiPlayer.Difficulty)
## Another map was picked; the screen reloads on it, keeping the picks and
## the difficulty.
signal map_changed(map_dir: String, loadout: Loadout, difficulty: AiPlayer.Difficulty)

enum Page { GENERALS, DECK, SKILLS }

const PAGE_HINTS: Array[String] = [
	"點將領加入或移除（%d 位，至少一位帶工兵）；欄位標題是專長與編制，名字下是兩個特質。右邊的組號就是對局裡的數字鍵，按 ↑ 調整順序。",
	"點卡片加入或移除；可跨勢力混搭，部署令最多 3 張（按 －／＋ 調張數），其他卡限一張。物件牌要工兵到場建造。滑鼠停在卡片上看數值。",
	"技能牌放在手牌外，挑 %d 張；對局中 F5～F7 啟用、Space 發動。封鎖、奇襲、破譯情報還沒開放，選了也不能用。",
]
## Deck page column for cards outside Card.FACTIONS.
const OTHER_CARDS: StringName = &"other"
const OTHER_CARDS_TITLE: String = "其他"
## Group cap step per press; Shift-click steps by CAP_BIG_STEP.
const CAP_BIG_STEP: int = 5
const GENERAL_MIN_HEIGHT: float = 84.0
const HEADER_MIN_HEIGHT: float = 96.0

var loadout: Loadout = Loadout.new()
var page: Page = Page.GENERALS

var _deck_size: int = 0
var _total_cap: int = 0
var _catalog: GeneralCatalog
var _general_buttons: Dictionary[StringName, Button] = {}
var _card_buttons: Dictionary[StringName, Button] = {}
## − and + beside cards a deck may hold more than once (deploy orders).
var _minus_buttons: Dictionary[StringName, Button] = {}
var _plus_buttons: Dictionary[StringName, Button] = {}
var _skill_buttons: Dictionary[StringName, Button] = {}
var _step_buttons: Array[Button] = []
var _map_dirs: PackedStringArray = PackedStringArray()

var _steps: HBoxContainer
var _hint: Label
var _pages: Array[Control]
var _roster: HBoxContainer
var _allocated: Label
var _cap_rows: VBoxContainer
var _columns: HBoxContainer
var _list: Label
var _skills: GridContainer
var _skill_list: Label
var _problem: Label
var _start: Button
var _difficulty: OptionButton
var _map: OptionButton


## Fills the screen for a map with `deck_size` cards and weight cap
## `total_cap`, starting from `initial` (kept as it is, even when illegal).
func setup(initial: Loadout, deck_size: int, total_cap: int, difficulty: int = AiPlayer.Difficulty.NORMAL,
		maps: Array[MapCatalog.Entry] = [], map_dir: String = "",
		catalog: GeneralCatalog = GeneralCatalog.shared()) -> void:
	_grab_nodes()
	loadout = initial.copy()
	_deck_size = deck_size
	_total_cap = total_cap
	_catalog = catalog
	_build_steps()
	_build_roster()
	_build_cards()
	_build_skills()
	(%Spread as Button).pressed.connect(_on_spread)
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
	_rebuild_cap_rows()
	show_page(Page.GENERALS)


## Looked up here rather than with @onready, so setup() also works on a
## screen that is not in a running tree yet (tests).
func _grab_nodes() -> void:
	_steps = %Steps
	_hint = %Hint
	_pages = [%GeneralsPage as Control, %DeckPage as Control, %SkillPage as Control]
	_roster = %Roster
	_allocated = %Allocated
	_cap_rows = %CapRows
	_columns = %Columns
	_list = %List
	_skills = %Skills
	_skill_list = %SkillList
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
			_hint.text = PAGE_HINTS[p] % GeneralRules.GENERALS_PER_SIDE
		Page.SKILLS:
			_hint.text = PAGE_HINTS[p] % SkillCard.SKILLS_PER_SIDE
		_:
			_hint.text = PAGE_HINTS[p]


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
			if Card.max_copies(id) > 1:
				col.add_child(_copies_row(id))
			else:
				col.add_child(_card_button(id))


## The deck page's columns: [faction, card ids] for each of Card.FACTIONS in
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
	b.text = card_button_text(id, 0)
	b.tooltip_text = card_details(id)
	b.toggled.connect(func(_on: bool) -> void: _on_card(id))
	_card_buttons[id] = b
	return b


## A card the deck may hold several of: its toggle button (in or out), then
## − and + for one copy less or more.
func _copies_row(id: StringName) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	var b: Button = _card_button(id)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	var minus: Button = Button.new()
	minus.text = "－"
	minus.tooltip_text = "少一張"
	minus.pressed.connect(func() -> void: _on_copies(id, -1))
	row.add_child(minus)
	_minus_buttons[id] = minus
	var plus: Button = Button.new()
	plus.text = "＋"
	plus.tooltip_text = "多一張（最多 %d 張）" % Card.max_copies(id)
	plus.pressed.connect(func() -> void: _on_copies(id, 1))
	row.add_child(plus)
	_plus_buttons[id] = plus
	return row


## Deck page label of card `id` with `count` copies in the deck (×n shown
## from two on): name, cost, then its weight or what kind of card it is.
static func card_button_text(id: StringName, count: int) -> String:
	var copies: String = " ×%d" % count if count > 1 else ""
	if Card.is_unit(id):
		return "%s%s   費 %d｜權重 %d" % [Card.display_name(id), copies, Card.cost(id), Card.weight(id)]
	return "%s%s   費 %d｜%s" % [Card.display_name(id), copies, Card.cost(id), HandCard.KIND_TEXT[Card.kind(id)]]


func _build_skills() -> void:
	for id: StringName in SkillCard.ids():
		var b: Button = _toggle_button(UiTheme.UNKNOWN)
		b.text = "%s   費 %d%s\n%s" % [SkillCard.display_name(id), SkillCard.cost(id),
			"" if SkillCard.is_ready(id) else "（未開放）", SkillCard.text(id)]
		b.tooltip_text = "對局中 F5～F7 啟用、Space 發動" if SkillCard.is_ready(id) else "還沒開放：選了對局中也不能啟用"
		b.custom_minimum_size = Vector2(360, 64)
		b.toggled.connect(func(_on: bool) -> void: _on_skill(id))
		_skills.add_child(b)
		_skill_buttons[id] = b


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
## number and name, ↑ (not on the first), −, cap, +.
func _rebuild_cap_rows() -> void:
	for c: Node in _cap_rows.get_children():
		_cap_rows.remove_child(c)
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
		row.add_child(_cap_step_button("Less", "−", i, -1))
		var value: Label = Label.new()
		value.name = "Cap"
		value.custom_minimum_size.x = 36
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(value)
		row.add_child(_cap_step_button("More", "+", i, 1))
		_cap_rows.add_child(row)
	_refresh()


func _cap_step_button(node_name: String, label: String, i: int, dir: int) -> Button:
	var b: Button = Button.new()
	b.name = node_name
	b.text = label
	b.theme_type_variation = &"SmallButton"
	b.custom_minimum_size = Vector2(32, 28)
	b.tooltip_text = "Shift＋點一次 %d" % CAP_BIG_STEP
	b.pressed.connect(func() -> void:
		step_cap(i, dir * (CAP_BIG_STEP if Input.is_key_pressed(KEY_SHIFT) else 1)))
	return b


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


## Button text: name (and 帶工兵), then the two traits. The name says nothing
## about the traits; they are spelled out under it.
static func general_text(g: General) -> String:
	var lines: PackedStringArray = PackedStringArray([g.display_name + ("　［帶工兵］" if g.has_engineers() else "")])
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
		return "%s\n打出後選編組與兵種，冷卻 %d 秒再回牌庫；最多帶 %d 張" % [Card.text(id), roundi(Card.cooldown_sec(id)), Card.max_copies(id)]
	if Card.is_object(id):
		return "%s\n放下藍圖後要工兵到場建造（%d 秒），未完成沒有效果且容易被毀；被毀後回牌庫底部" % [Card.text(id), roundi(FieldObject.BUILD_SEC)]
	if not Card.is_unit(id):
		return Card.text(id) + "\n效果結束回牌庫底部"
	var t: UnitType = UnitType.of(id)
	var text: String = "血 %d｜裝甲 %d｜組織 %d｜速度 %.1f 格/秒" % [t.max_hp, t.armor, t.max_org, t.speed_mps / MapScale.STANDARD_METERS_PER_CELL]
	if t.weapon != null:
		text += "\n傷害 %d｜射程 %.0f 格｜穿甲 %d｜壓制 %d" % [t.weapon.damage, t.weapon.range_m / MapScale.STANDARD_METERS_PER_CELL, t.weapon.penetration, t.weapon.suppression]
	if t.transport_capacity > 0:
		text += "\n可載步兵權重 %d" % t.transport_capacity
	text += "\n打出後冷卻 %d 秒再回牌庫" % roundi(Card.cooldown_sec(id))
	return text


static func _names(ids: Array[StringName], name_of: Callable) -> String:
	return "、".join(PackedStringArray(ids.map(func(id: StringName) -> String: return name_of.call(id))))


# --- Changes ------------------------------------------------------------------

func _on_general(id: StringName) -> void:
	loadout.toggle_general(id, _total_cap)
	_rebuild_cap_rows()


## Moves group `i`'s cap by `delta`, within what the map's cap allows.
func step_cap(i: int, delta: int) -> void:
	if i >= 0 and i < loadout.caps.size():
		loadout.set_cap(i, loadout.caps[i] + delta, _total_cap)
	_refresh()


## Moves group `i` one place up (its general and cap), rebuilding the rows.
func move_up(i: int) -> void:
	if loadout.move_up(i):
		_rebuild_cap_rows()


func _on_spread() -> void:
	loadout.spread_caps(_total_cap)
	_refresh()


func _on_card(id: StringName) -> void:
	loadout.toggle_card(id, _deck_size)
	_refresh()


## One copy of `id` more (`delta` 1) or less (−1).
func _on_copies(id: StringName, delta: int) -> void:
	if delta > 0:
		loadout.add_card(id, _deck_size)
	else:
		loadout.remove_card(id)
	_refresh()


func _on_skill(id: StringName) -> void:
	loadout.toggle_skill(id)
	_refresh()


func _refresh() -> void:
	var full: bool = loadout.generals.size() >= GeneralRules.GENERALS_PER_SIDE
	for id: StringName in _general_buttons:
		var on: bool = loadout.generals.has(id)
		_general_buttons[id].set_pressed_no_signal(on)
		_general_buttons[id].disabled = not on and full
	var full_deck: bool = loadout.deck.size() >= _deck_size
	for id: StringName in _card_buttons:
		var n: int = loadout.deck.count(id)
		_card_buttons[id].set_pressed_no_signal(n > 0)
		_card_buttons[id].disabled = n == 0 and full_deck
		_card_buttons[id].text = card_button_text(id, n)
	for id: StringName in _plus_buttons:
		var n: int = loadout.deck.count(id)
		_plus_buttons[id].disabled = full_deck or n >= Card.max_copies(id)
		_minus_buttons[id].disabled = n == 0
	for id: StringName in _skill_buttons:
		var on: bool = loadout.skills.has(id)
		_skill_buttons[id].set_pressed_no_signal(on)
		_skill_buttons[id].disabled = not on and loadout.skills.size() >= SkillCard.SKILLS_PER_SIDE
	for i: int in _cap_rows.get_child_count():
		var cap: Label = _cap_rows.get_child(i).get_node("Cap")
		cap.text = str(loadout.caps[i]) if i < loadout.caps.size() else "0"
	var left: int = _total_cap - loadout.allocated()
	_allocated.text = "已分配 %d / %d%s" % [loadout.allocated(), _total_cap, "（未分配 %d）" % left if left > 0 else ""]
	_step_buttons[Page.GENERALS].text = "1 將領與權重 %d/%d" % [loadout.generals.size(), GeneralRules.GENERALS_PER_SIDE]
	_step_buttons[Page.DECK].text = "2 牌組 %d/%d" % [loadout.deck.size(), _deck_size]
	_step_buttons[Page.SKILLS].text = "3 技能牌 %d/%d" % [loadout.skills.size(), SkillCard.SKILLS_PER_SIDE]
	_list.text = "牌組：" + _names(loadout.deck, Card.display_name)
	_skill_list.text = "技能牌：" + _names(loadout.skills, SkillCard.display_name)
	var problem: String = problem_text()
	_problem.text = problem if problem != "" else "可以開始"
	_problem.add_theme_color_override("font_color", UiTheme.BAD if problem != "" else UiTheme.GOOD)
	_start.disabled = problem != ""


## Why 開始 is off; "" when it is on.
func problem_text() -> String:
	return loadout.problem(_deck_size, _total_cap, _catalog)


func _on_map_selected(i: int) -> void:
	map_changed.emit(_map_dirs[i], loadout.copy(), _difficulty.selected as AiPlayer.Difficulty)


func _on_start() -> void:
	if problem_text() != "":
		return
	visible = false
	formation_confirmed.emit(loadout.copy(), _difficulty.selected as AiPlayer.Difficulty)
