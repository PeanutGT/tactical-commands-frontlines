class_name DeployPicker
extends PanelContainer
## Pops up when a deploy order (docs/core_redesign.md section 7) is dropped
## on the map: the groups in use, 新群組 and 閒置 and the unit
## types the side brought for that order, as cards (UnitButton).
## Picking a type plays the order (`chosen`), which trains it at the point; right-click, Esc or 取消 calls
## it off (`cancelled`). Reads the simulation, never changes it.

signal chosen(unit_type: StringName, group: int)
signal cancelled

## The group buttons wrap at this width.
const GROUPS_W: float = 480.0
const UNIT_CARD: Vector2 = Vector2(238, 78)

var side: int = GameMap.Side.PLAYER
var _sim: Simulation
var _card: StringName = &""
var _cell: Vector2i = Vector2i.ZERO
var _slot: int = -1
var group: int = Army.IDLE
var _box: VBoxContainer
var _groups: HFlowContainer
var _title: Label
var _types: GridContainer


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_box = VBoxContainer.new()
	add_child(_box)
	_title = Label.new()
	_box.add_child(_title)
	_groups = HFlowContainer.new()
	_groups.custom_minimum_size.x = GROUPS_W
	_box.add_child(_groups)
	_types = GridContainer.new()
	_types.columns = 2
	_box.add_child(_types)
	var cancel: Button = Button.new()
	cancel.text = "取消（右鍵）"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(func() -> void: cancelled.emit())
	_box.add_child(cancel)


## Opens for hand slot `slot` holding deploy order `card`, dropped at `cell`,
## next to screen point `at`; starts on group `g`.
func open(sim: Simulation, slot: int, card: StringName, cell: Vector2i, g: int, at: Vector2) -> void:
	_sim = sim
	_slot = slot
	_card = card
	_cell = cell
	group = g if PendingOrders.groups_in_use(sim, side).has(g) else Army.IDLE
	_rebuild()
	visible = true
	reset_size()
	# The parent may be drawn at another size than the screen.
	var shown: float = get_global_transform().get_scale().x
	var view: Vector2 = get_viewport_rect().size / shown
	position = (at / shown + Vector2(16, -size.y * 0.5)).clamp(Vector2(8, 8), view - size - Vector2(8, 8))


func close() -> void:
	visible = false
	_sim = null


## [unit type, Simulation.Deploy] for each type `card` may field for group
## `g` at `cell` now.
static func options(sim: Simulation, side: int, slot: int, card: StringName, cell: Vector2i, g: int) -> Array:
	var out: Array = []
	for id: StringName in DeployOrder.choices(card, sim.armies[side], g, sim.sides[side].roster):
		out.append([id, sim.can_deploy(side, slot, card, cell, Vector2i(-1, -1), id, g)])
	return out


func _rebuild() -> void:
	for c: Node in _groups.get_children():
		c.queue_free()
	for c: Node in _types.get_children():
		c.queue_free()
	var a: Army = _sim.armies[side]
	_title.text = "%s：在%s訓練 %d 秒" % [Card.display_name(_card),
		TrainingList.place_name(_sim, Training.place_at(_sim, side, _cell)), roundi(Training.seconds(_card))]
	if a != null:
		for g: int in PendingOrders.groups_in_use(_sim, side):
			_groups.add_child(_group_button(Army.group_name(g), g))
		var free: int = PendingOrders.free_group(_sim, side)
		if free >= 0:
			_groups.add_child(_group_button("＋ 新群組", free))
	_groups.add_child(_group_button("閒置", Army.IDLE))
	var opts: Array = options(_sim, side, _slot, _card, _cell, group)
	if opts.is_empty():
		var none: Label = Label.new()
		none.text = "沒有帶這一級的兵種"
		_types.add_child(none)
	for o: Array in opts:
		var t: UnitType = UnitType.of(o[0])
		var b: UnitButton = UnitButton.make(o[0], a.weight_of(t) if a != null else t.weight, UNIT_CARD)
		if o[1] != Simulation.Deploy.OK:
			b.disabled = true
			b.refusal = REFUSED.get(o[1], "不能出")
		var id: StringName = o[0]
		b.pressed.connect(func() -> void: chosen.emit(id, group))
		_types.add_child(b)


const REFUSED: Dictionary = {
	Simulation.Deploy.NO_SUPPLY: "補給不足",
	Simulation.Deploy.OVER_WEIGHT: "超過權重上限",
	Simulation.Deploy.BAD_PLACE: "這裡不能出",
	Simulation.Deploy.POINT_FULL: "這裡訓練已滿",
}


func _group_button(text: String, g: int) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.button_pressed = g == group
	b.pressed.connect(func() -> void:
		group = g
		_rebuild())
	return b


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		cancelled.emit()
		accept_event()
