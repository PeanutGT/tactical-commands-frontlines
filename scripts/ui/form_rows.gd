class_name FormRows
extends RefCounted
## Rows of a form built in code (SettingsPanel, DebugPanel): a name on the
## left and what sets the value on the right.

const NAME_W: float = 110.0
const VALUE_W: float = 58.0


## A slider from `low` to `high`; `show` (Callable (float) -> String) writes
## the value beside it and `changed` (Callable (float)) hears of every change
## the user makes.
static func slider(parent: Control, text: String, low: float, high: float, step: float, value: float, show: Callable, changed: Callable) -> HSlider:
	var row: HBoxContainer = _row(parent, text)
	var s: HSlider = HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var l: Label = Label.new()
	l.text = show.call(s.value)
	l.custom_minimum_size.x = VALUE_W
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(l)
	s.value_changed.connect(func(v: float) -> void:
		l.text = show.call(v)
		changed.call(v))
	return s


## A check box; `changed` is Callable (bool).
static func check(parent: Control, text: String, value: bool, changed: Callable) -> CheckBox:
	var b: CheckBox = CheckBox.new()
	b.text = text
	b.button_pressed = value
	b.focus_mode = Control.FOCUS_NONE
	b.toggled.connect(changed)
	parent.add_child(b)
	return b


## One of `options` ([text, value] each); `changed` (Callable (Variant)) gets
## the value picked.
static func choice(parent: Control, text: String, options: Array, value: Variant, changed: Callable) -> OptionButton:
	var row: HBoxContainer = _row(parent, text)
	var b: OptionButton = OptionButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i: int in options.size():
		b.add_item(options[i][0])
		if options[i][1] == value:
			b.select(i)
	b.item_selected.connect(func(i: int) -> void: changed.call(options[i][1]))
	row.add_child(b)
	return b


static func title(parent: Control, text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	parent.add_child(l)
	return l


static func button(parent: Control, text: String, pressed: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(pressed)
	parent.add_child(b)
	return b


static func _row(parent: Control, text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l: Label = Label.new()
	l.text = text
	l.custom_minimum_size.x = NAME_W
	row.add_child(l)
	return row
