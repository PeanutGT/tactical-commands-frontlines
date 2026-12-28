class_name WatchSetup
extends Control
## Before watching two AIs: the map in the middle, blue's commander on the
## left and red's on the right, each with a difficulty and the four generals
## it brings (換一組 draws others). Edits a WatchPlan; built in code.

signal back_requested
signal watch_requested(map_dir: String, plan: WatchPlan)
## Any of its buttons, for the click sound.
signal button_pressed

const SIDE_W: float = 350.0

var plan: WatchPlan = WatchPlan.new()
var map_dir: String = ""

var _map: GameMap
var _style: StylePack
var _preview: MapPreview
var _story: Label
var _maps: HFlowContainer
var _dirs: Array[String] = []
var _levels: Array[Array] = [[], []]
var _modes: Array[Button] = []
var _generals: Array[VBoxContainer] = [null, null]
var _start: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var back: Panel = Panel.new()
	back.theme_type_variation = &"Backdrop"
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var root: VBoxContainer = VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	root.add_theme_constant_override("separation", 16)
	add_child(root)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	root.add_child(head)
	_button(head, "返回（Esc）", back_requested.emit).custom_minimum_size = Vector2(120, 40)
	_label(head, "觀看 AI 對戰", 30, UiTheme.TEXT).add_theme_font_override("font", UiTheme.stencil(800))
	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root.add_child(cols)
	_build_side(cols, GameMap.Side.PLAYER)
	_build_middle(cols)
	_build_side(cols, GameMap.Side.ENEMY)


## Opens on `map` (already loaded, from `dir`) with `initial`.
func setup(initial: WatchPlan, maps: Array[MapCatalog.Entry], dir: String, map: GameMap, style: StylePack) -> void:
	plan = initial
	map_dir = dir
	_style = style
	_dirs.clear()
	var group: ButtonGroup = ButtonGroup.new()
	for e: MapCatalog.Entry in maps:
		var b: Button = _button(_maps, e.name, pick_map.bind(e.dir))
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(120, 40)
		b.add_theme_stylebox_override("pressed", UiTheme.panel(UiTheme.GRAPHITE_LIGHT, UiTheme.TEXT, 2))
		b.set_pressed_no_signal(e.dir == dir)
		_dirs.append(e.dir)
	_show_map(map)


func open() -> void:
	visible = true
	if is_inside_tree():
		_start.grab_focus()


func pick_map(dir: String) -> void:
	if dir == map_dir:
		return
	var map: GameMap = MapLoader.load_map(dir)
	if map == null:
		return
	map_dir = dir
	_show_map(map)


func set_difficulty(side: int, level: int) -> void:
	plan.difficulty[side] = level
	_refresh()


func set_mode(mode: VictoryScore.Mode) -> void:
	plan.mode = mode
	_refresh()


func reroll(side: int) -> void:
	plan.reroll(side, _map.config)
	_refresh()


## Names of `side`'s generals as listed.
func general_names(side: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for id: StringName in plan.loadout(side, _map.config).generals:
		out.append(GeneralCatalog.shared().find(id).display_name)
	return out


func _show_map(map: GameMap) -> void:
	_map = map
	_preview.show_map(map, _style)
	_story.text = WorldNames.map_line(map.config.name)
	_refresh()


func _refresh() -> void:
	for i: int in _modes.size():
		_modes[i].set_pressed_no_signal(i == plan.mode)
	for side: int in 2:
		for i: int in _levels[side].size():
			(_levels[side][i] as Button).set_pressed_no_signal(i == plan.difficulty[side])
		for c: Node in _generals[side].get_children():
			_generals[side].remove_child(c)
			c.queue_free()
		var l: Loadout = plan.loadout(side, _map.config)
		for i: int in l.generals.size():
			_generals[side].add_child(_general(i, GeneralCatalog.shared().find(l.generals[i]), side))


func _build_side(parent: Control, side: int) -> void:
	var colour: Color = UiTheme.side_color(side)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size.x = SIDE_W
	var look: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE, colour)
	look.border_width_top = 6
	look.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", look)
	parent.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_label(box, SideNames.COLOURS[side] + " AI", 26, colour)
	_label(box, "難度", 14, UiTheme.TEXT_DIM)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var group: ButtonGroup = ButtonGroup.new()
	for i: int in AiPlayer.NAMES.size():
		var b: Button = _button(row, AiPlayer.NAMES[i], set_difficulty.bind(side, i))
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.y = 40.0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", UiTheme.panel(UiTheme.GRAPHITE_LIGHT, colour, 2))
		_levels[side].append(b)
	var head: HBoxContainer = HBoxContainer.new()
	box.add_child(head)
	_label(head, "將領", 14, UiTheme.TEXT_DIM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, "換一組", reroll.bind(side)).theme_type_variation = &"SmallButton"
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	box.add_child(list)
	_generals[side] = list


func _build_middle(parent: Control) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	parent.add_child(box)
	_preview = MapPreview.new()
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_preview)
	_story = _label(box, "", 14, UiTheme.TEXT_DIM)
	_story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_maps = HFlowContainer.new()
	_maps.alignment = FlowContainer.ALIGNMENT_CENTER
	_maps.add_theme_constant_override("h_separation", 8)
	_maps.add_theme_constant_override("v_separation", 8)
	box.add_child(_maps)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_label(row, "勝利條件", 14, UiTheme.TEXT_DIM)
	var group: ButtonGroup = ButtonGroup.new()
	for i: int in BattleText.MODE_NAMES.size():
		var b: Button = _button(row, BattleText.MODE_NAMES[i], set_mode.bind(i))
		b.toggle_mode = true
		b.button_group = group
		b.tooltip_text = BattleText.MODE_HINTS[i]
		b.custom_minimum_size = Vector2(120, 40)
		b.add_theme_stylebox_override("pressed", UiTheme.panel(UiTheme.GRAPHITE_LIGHT, UiTheme.TEXT, 2))
		_modes.append(b)
	_start = _button(box, "開始觀戰", func() -> void: watch_requested.emit(map_dir, plan))
	_start.theme_type_variation = &"StartButton"
	_start.custom_minimum_size = Vector2(260, 54)
	_start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## Number, name and specialty of one general.
func _general(i: int, g: General, side: int) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	var look: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT)
	look.set_content_margin_all(10.0)
	panel.add_theme_stylebox_override("panel", look)
	panel.tooltip_text = FormationScreen.general_details(g)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	_label(row, str(i + 1), 26, UiTheme.side_color(side)).add_theme_font_override("font", UiTheme.stencil(800))
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	_label(words, g.display_name, 17, UiTheme.TEXT)
	_label(words, g.specialty_name, 13, UiTheme.TEXT_DIM)
	return panel


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.pressed.connect(func() -> void:
		button_pressed.emit()
		action.call())
	parent.add_child(b)
	return b


static func _label(parent: Control, text: String, font_size: int, colour: Color) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	parent.add_child(l)
	return l
