class_name TrainingList
extends VBoxContainer
## The player's units in training (Training), beside the hand: what, where, how
## long still, and a button that calls it off for its supply. Clicking a row
## asks for the camera to go there. Reads the simulation, never changes it.

signal cancel_pressed(training_id: int)
signal place_pressed(at: Vector2)

const WIDTH: float = 280.0
const ROW_H: float = 26.0
## The rest is only counted, so the list does not cover the map.
const MAX_ROWS: int = 6

var side: int = GameMap.Side.PLAYER
var _sim: Simulation
var _rows: Array[Row] = []
var _more: Label


class Row extends Control:
	var training: Training
	var where: String = ""
	var off: Button

	func _init() -> void:
		custom_minimum_size = Vector2(WIDTH, ROW_H)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		off = Button.new()
		off.text = "✕"
		off.focus_mode = Control.FOCUS_NONE
		off.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		off.offset_left = -ROW_H
		add_child(off)

	func _draw() -> void:
		if training == null:
			return
		var font: Font = UiTheme.text_font()
		var box: Rect2 = Rect2(Vector2.ZERO, Vector2(size.x - ROW_H - 2.0, size.y))
		draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), box)
		var ink: Color = UiTheme.UNKNOWN if training.paused else UiTheme.GOOD
		draw_rect(Rect2(1.0, size.y - 4.0, (box.size.x - 2.0) * training.share(), 3.0), ink)
		UnitSymbol.draw(self, Vector2(16.0, 11.0), 12.0, training.unit_type, training.side)
		draw_string(font, Vector2(32.0, 16.0), "%s　%s" % [UnitType.of(training.unit_type).display_name, where],
			HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 32.0 - 62.0, 13, UiTheme.TEXT)
		draw_string(font, Vector2(box.size.x - 60.0, 16.0), "有敵人" if training.paused else "%d 秒" % training.seconds_left(),
			HORIZONTAL_ALIGNMENT_RIGHT, 54.0, 13, ink)


func setup(sim: Simulation) -> void:
	_sim = sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)
	for i: int in MAX_ROWS:
		var r: Row = Row.new()
		r.off.pressed.connect(func() -> void: cancel_pressed.emit(r.training.id))
		r.gui_input.connect(func(e: InputEvent) -> void:
			var mb: InputEventMouseButton = e as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				place_pressed.emit(Training.centre(_sim, side, r.training.place)))
		add_child(r)
		_rows.append(r)
	_more = Label.new()
	_more.theme_type_variation = &"HudPanelDim"
	add_child(_more)
	refresh()


func _process(_delta: float) -> void:
	if _sim != null:
		refresh()


## The units nearest to done first.
func refresh() -> void:
	var list: Array[Training] = _sim.trainings.filter(func(t: Training) -> bool: return t.side == side)
	list.sort_custom(func(a: Training, b: Training) -> bool:
		return a.ticks_left < b.ticks_left or (a.ticks_left == b.ticks_left and a.id < b.id))
	_more.visible = list.size() > MAX_ROWS
	_more.text = "還有 %d 支在訓練" % (list.size() - MAX_ROWS)
	for i: int in _rows.size():
		var r: Row = _rows[i]
		r.visible = i < list.size()
		r.training = list[i] if i < list.size() else null
		if r.training != null:
			r.where = place_name(_sim, r.training.place)
			r.off.tooltip_text = "取消訓練，退回 %d 補給" % r.training.paid
			r.queue_redraw()


## "石橋", or 據點 for a point with no name, 總部 for the HQ.
static func place_name(sim: Simulation, p: int) -> String:
	if p < 0:
		return "總部"
	var n: String = sim.map.poi_name[p] if p < sim.map.poi_name.size() else ""
	return n if n != "" else "據點"
