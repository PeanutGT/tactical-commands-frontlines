class_name UnitDetails
extends Control
## The details page of a unit type, over the 編成 screen: its models on a
## turntable (UnitPreview), its bars (UnitTip) and a piece of real fighting
## (ClipStage). Esc, ✕ or a click beside the page closes it.
##
## Nodes made here:
## - UnitDetails (Control, whole screen)
##   - Shade (ColorRect)
##   - Page (PanelContainer: centred)
##     - Row (HBoxContainer)
##       - Left (VBoxContainer): preview, bars
##       - Right (VBoxContainer): close, clip, caption, ability, equip

signal equip_pressed(id: StringName)

const PREVIEW: Vector2 = Vector2(400, 300)
const CLIP: Vector2 = Vector2(800, 450)

var unit_type: StringName = &""
var _preview: UnitPreview
var _stage: ClipStage
var _tip_box: MarginContainer
var _caption: Label
var _ability: Label
var _equip: Button


func _init() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.65)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			close())
	add_child(shade)
	var middle: CenterContainer = CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	var page: PanelContainer = PanelContainer.new()
	var look: StyleBoxFlat = UiTheme.panel(Color(UiTheme.GRAPHITE, 1.0), UiTheme.EDGE, 1)
	look.set_content_margin_all(18.0)
	page.add_theme_stylebox_override("panel", look)
	middle.add_child(page)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	page.add_child(row)
	var left: VBoxContainer = _column(row)
	_preview = UnitPreview.new()
	_preview.custom_minimum_size = PREVIEW
	left.add_child(_preview)
	_tip_box = MarginContainer.new()
	left.add_child(_tip_box)
	var right: VBoxContainer = _column(row)
	var top: HBoxContainer = HBoxContainer.new()
	right.add_child(top)
	var title: Label = Label.new()
	title.text = "實戰片段"
	title.theme_type_variation = &"FactionTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var shut: Button = Button.new()
	shut.text = "✕"
	shut.custom_minimum_size = Vector2(36, 32)
	shut.focus_mode = Control.FOCUS_NONE
	shut.pressed.connect(close)
	top.add_child(shut)
	_stage = ClipStage.new()
	_stage.custom_minimum_size = CLIP
	right.add_child(_stage)
	_caption = Label.new()
	right.add_child(_caption)
	_ability = Label.new()
	_ability.theme_type_variation = &"Dim"
	_ability.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_ability.custom_minimum_size.x = CLIP.x
	_ability.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_ability)
	_equip = Button.new()
	_equip.theme_type_variation = &"StartButton"
	_equip.custom_minimum_size = Vector2(160, 40)
	_equip.size_flags_horizontal = Control.SIZE_SHRINK_END
	_equip.focus_mode = Control.FOCUS_NONE
	_equip.pressed.connect(func() -> void:
		var id: StringName = unit_type
		close()
		equip_pressed.emit(id))
	right.add_child(_equip)


static func _column(row: HBoxContainer) -> VBoxContainer:
	var out: VBoxContainer = VBoxContainer.new()
	out.add_theme_constant_override("separation", 10)
	row.add_child(out)
	return out


func open(id: StringName, equipped: bool) -> void:
	unit_type = id
	visible = true
	_preview.show_type(id)
	for c: Node in _tip_box.get_children():
		_tip_box.remove_child(c)
		c.queue_free()
	_tip_box.add_child(UnitTip.make(id, Card.weight(id)))
	var clip: UnitClip = UnitClip.of(id)
	_caption.text = clip.caption
	_ability.text = FormationScreen.ABILITIES.get(id, "")
	_equip.text = "卸下" if equipped else "裝備"
	_stage.play(clip)


func close() -> void:
	visible = false
	_stage.stop()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if is_visible_in_tree() and key != null and key.pressed and key.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
