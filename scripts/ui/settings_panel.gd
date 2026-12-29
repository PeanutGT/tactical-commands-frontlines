class_name SettingsPanel
extends Control
## The settings (GameSettings) over whatever screen they were opened from:
## the start screen or the Esc menu. Every change works and is kept at once.
## Built in code.

signal closed
## A setting changed.
signal changed(id: StringName)
## Any of its buttons, for the click sound.
signal button_pressed

const WIDTH: float = 520.0
const FPS_CAPS: Array = [["不限", 0], ["30", 30], ["60", 60], ["120", 120], ["144", 144]]
const SCALES: Array = [["200%（最清晰）", 200], ["150%", 150], ["100%", 100], ["75%（較快）", 75], ["50%（最快）", 50]]
const EDGES: Array = [["4 倍", 4], ["2 倍", 2], ["關（較快）", 0]]
const PANEL_STYLES: Array = [["縮小（75%）", false], ["窄條，滑鼠移上去展開", true]]

var _rows: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre: CenterContainer = CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	panel.add_theme_stylebox_override("panel", MatchMenu._panel_box(UiTheme.EDGE))
	centre.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var head: Label = Label.new()
	head.text = "設定"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_override("font", UiTheme.stencil(800))
	head.add_theme_font_size_override("font_size", 36)
	box.add_child(head)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	box.add_child(_rows)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	for b: Button in [
		FormRows.button(buttons, "恢復預設", _on_reset),
		FormRows.button(buttons, "完成（Esc）", close),
	] as Array[Button]:
		b.custom_minimum_size = Vector2(140, 40)
	_build()


func open() -> void:
	_build()
	visible = true


func close() -> void:
	if not visible:
		return
	button_pressed.emit()
	visible = false
	closed.emit()


func _on_reset() -> void:
	button_pressed.emit()
	GameSettings.reset()
	_build()
	changed.emit(&"")


## The rows, showing what is set now.
func _build() -> void:
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	FormRows.title(_rows, "聲音")
	_percent("總音量", &"master_volume")
	_percent("戰場音量", &"battle_volume")
	FormRows.title(_rows, "畫面")
	_check("全螢幕", &"fullscreen")
	_check("垂直同步", &"vsync")
	FormRows.choice(_rows, "更新率上限", FPS_CAPS, GameSettings.number(&"max_fps"), _put.bind(&"max_fps"))
	FormRows.choice(_rows, "3D 解析度", SCALES, GameSettings.number(&"scale_3d"), _put.bind(&"scale_3d"))
	FormRows.choice(_rows, "邊緣平滑", EDGES, GameSettings.number(&"smooth_edges"), _put.bind(&"smooth_edges"))
	FormRows.choice(_rows, "對戰介面", PANEL_STYLES, GameSettings.on(&"slim_panels"), _put.bind(&"slim_panels"))
	_check("顯示更新率（左上角）", &"show_fps")
	FormRows.title(_rows, "鏡頭")
	_check("滑鼠移到畫面邊緣時捲動", &"edge_scroll")
	_percent("捲動速度", &"pan_speed")
	FormRows.title(_rows, "開發")
	_check("開發模式（對戰中按 F12 開除錯面板）", &"dev_mode")


func _percent(text: String, id: StringName) -> void:
	var ends: Vector2i = GameSettings.LIMITS[id]
	FormRows.slider(_rows, text, ends.x, ends.y, 5, GameSettings.number(id),
		func(v: float) -> String: return "%d%%" % roundi(v), func(v: float) -> void: _put(roundi(v), id))


func _check(text: String, id: StringName) -> void:
	FormRows.check(_rows, text, GameSettings.on(id), _put.bind(id))


func _put(value: Variant, id: StringName) -> void:
	GameSettings.put(id, value)
	changed.emit(id)
