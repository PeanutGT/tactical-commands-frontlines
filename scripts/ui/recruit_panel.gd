class_name RecruitPanel
extends PanelContainer
## The generals who can be recruited now (Army.recruits), one column per
## specialty; pressing one asks for him (`chosen`). Opened by the ＋ card of
## the GroupBar. Reads the army, never changes it.

signal chosen(id: StringName)

const COLUMN_W: float = 190.0

var _title: Label
var _columns: HBoxContainer
var _buttons: Dictionary[StringName, Button] = {}


func _init() -> void:
	theme_type_variation = &"HudBox"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head: HBoxContainer = HBoxContainer.new()
	box.add_child(head)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close: Button = Button.new()
	close.text = "✕"
	close.theme_type_variation = &"SmallButton"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 8)
	box.add_child(_columns)


func open(army: Army) -> void:
	for c: Node in _columns.get_children():
		_columns.remove_child(c)
		c.queue_free()
	_buttons.clear()
	var ids: Array[StringName] = army.recruits()
	for spec: int in General.Specialty.size():
		var col: VBoxContainer = null
		for id: StringName in ids:
			var g: General = army.catalog.find(id)
			if g.specialty != spec:
				continue
			if col == null:
				col = _column(g)
			col.add_child(_button(g))
	reset_size()
	visible = true


## Shows the supply there is and dims everybody while it is short.
func show_supply(supply: float) -> void:
	_title.text = "招募將領　花 %d 補給（現有 %d）" % [GeneralRules.RECRUIT_COST, floori(supply)]
	for id: StringName in _buttons:
		_buttons[id].disabled = supply < GeneralRules.RECRUIT_COST


func _column(g: General) -> VBoxContainer:
	var col: VBoxContainer = VBoxContainer.new()
	col.custom_minimum_size.x = COLUMN_W
	col.add_theme_constant_override("separation", 4)
	_columns.add_child(col)
	var title: Label = Label.new()
	title.text = g.specialty_name
	title.add_theme_color_override("font_color", GeneralCard.SPECIALTY_COLORS[g.specialty])
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.tooltip_text = FormationScreen.specialty_header(g)
	col.add_child(title)
	return col


func _button(g: General) -> Button:
	var b: Button = Button.new()
	b.text = "%s\n%s\n%s" % [g.display_name, g.traits[0].text, g.traits[1].text]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.theme_type_variation = &"SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = FormationScreen.general_details(g)
	b.pressed.connect(func() -> void: chosen.emit(g.id))
	_buttons[g.id] = b
	return b
