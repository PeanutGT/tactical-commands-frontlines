class_name HandBar
extends Control
## Left-side hand (section 7; the generals' cards sit along the bottom, as in
## HOI4): the three deploy orders, always there, over one skill card per hand
## slot two by two, with supply, field weight, the draw pile and running
## cards above them. Press a card and drag it onto the map to play it, or
## press F1-F4 (skill cards) or F5-F7 (deploy orders) to pick one up and click
## the map; right-click or drop it back on the bar to cancel. Reads the
## simulation, never changes it. Layout lives in hand_bar.tscn; one
## hand_card.tscn is added per hand slot.

signal card_dropped(slot: int, card: StringName, screen_pos: Vector2)
## `card` is SideState.EMPTY when the drag ends.
signal drag_changed(card: StringName)
## A unit in training called off, or its place clicked (cells).
signal training_cancelled(training_id: int)
signal training_place_pressed(at: Vector2)

const CARD_SCENE: PackedScene = preload("res://scenes/ui/hand_card.tscn")
const MESSAGE_SEC: float = 2.0
## Top left corner of the list of units in training: beside the hand, under
## the battle panel.
const TRAINING_AT: Vector2 = Vector2(304, 122)
## Keys that pick up hand slots 1-4 (number keys belong to the generals).
const SLOT_KEYS: Array[Key] = [KEY_F1, KEY_F2, KEY_F3, KEY_F4]

## Keys that pick up the deploy orders, and their "slots": DEPLOY_SLOT and up.
const DEPLOY_KEYS: Array[Key] = [KEY_F5, KEY_F6, KEY_F7]
const DEPLOY_SLOT: int = 100
const DEPLOY_CARD_SIZE: Vector2 = Vector2(88, 84)
const CARD_SIZE: Vector2 = Vector2(136, 96)
const FOLDED_H: float = 46.0

var side: int = GameMap.Side.PLAYER
var dragging_slot: int = -1

@onready var _status: Label = %Status
@onready var _queue: Label = %Queue
@onready var _gauge: SupplyGauge = %Gauge
@onready var _bar: GridContainer = %Cards
@onready var _orders: HBoxContainer = %Orders
@onready var _ghost: Label = %Ghost

var _sim: Simulation
var _cards: Array[HandCard] = []
var _order_cards: Array[HandCard] = []
var _drag_card: StringName = SideState.EMPTY
var _message: String = ""
var _message_left: float = 0.0
var _message_bad: bool = false
## Standing instruction (picking a 運補車隊 destination), empty for none.
var _prompt: String = ""
## Last cards shown, so a card is only redrawn when the hand changes.
var _shown: Array[StringName] = []


func setup(sim: Simulation) -> void:
	_sim = sim
	var training: TrainingList = TrainingList.new()
	training.side = side
	training.position = TRAINING_AT
	add_child(training)
	move_child(training, 0)
	training.setup(sim)
	training.cancel_pressed.connect(training_cancelled.emit)
	training.place_pressed.connect(training_place_pressed.emit)
	for i: int in Card.deploy_ids().size():
		var order: HandCard = CARD_SCENE.instantiate() as HandCard
		_orders.add_child(order)
		order.custom_minimum_size = DEPLOY_CARD_SIZE
		order.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order.set_key(OS.get_keycode_string(DEPLOY_KEYS[i]))
		order.show_card(Card.deploy_ids()[i])
		order.gui_input.connect(_on_card_input.bind(DEPLOY_SLOT + i))
		_order_cards.append(order)
	for i: int in sim.sides[side].hand.size():
		var card: HandCard = CARD_SCENE.instantiate() as HandCard
		_bar.add_child(card)
		card.set_key(OS.get_keycode_string(SLOT_KEYS[i]) if i < SLOT_KEYS.size() else "")
		card.gui_input.connect(_on_card_input.bind(i))
		_cards.append(card)
		_shown.append(&"?")


## Shows `text` over the hand for a moment, in red when it says why something
## could not be done (`bad`).
func flash(text: String, bad: bool = false) -> void:
	_message = text
	_message_bad = bad
	_message_left = MESSAGE_SEC


## Shows `text` over the hand until it is cleared with "".
func set_prompt(text: String) -> void:
	_prompt = text


## Folded, the cards show only cost, picture and key, and the draw pile's line
## is away.
func set_folded(on: bool) -> void:
	_queue.visible = not on
	for c: HandCard in _order_cards:
		c.set_folded(on)
		c.custom_minimum_size.y = FOLDED_H if on else DEPLOY_CARD_SIZE.y
	for c: HandCard in _cards:
		c.set_folded(on)
		c.custom_minimum_size.y = FOLDED_H if on else CARD_SIZE.y


## What the bar covers on screen.
func covers() -> Rect2:
	return (_bar.get_parent() as Control).get_global_rect()


func _process(delta: float) -> void:
	if _sim == null:
		return
	_message_left = maxf(0.0, _message_left - delta)
	var s: SideState = _sim.sides[side]
	var cap: int = _sim.map.config.weight_cap
	var weight: int = _sim.committed_weight(side)
	_gauge.supply = s.supply
	_gauge.cap = _sim.map.config.supply_cap
	_gauge.income = _sim.supply_income(side) * 60.0
	_gauge.upkeep = Upkeep.of_side(_sim, side)
	_gauge.broke = _sim.is_broke(side)
	_gauge.weight = weight
	_gauge.weight_cap = cap
	_gauge.pending_cost = Card.cost(_drag_card) if _drag_card != SideState.EMPTY else 0
	_status.visible = _message_left > 0.0 or _prompt != ""
	_status.text = _message if _message_left > 0.0 else _prompt
	_status.add_theme_color_override("font_color", UiTheme.GOOD if _message_left <= 0.0 else (UiTheme.BAD if _message_bad else UiTheme.TEXT))

	var cooling: PackedStringArray = PackedStringArray()
	for c: Array in s.cooldowns:
		cooling.append("%s %d 秒" % [Card.display_name(c[0]), ceili(float(c[1]) / Simulation.TICK_RATE)])
	for e: SupportEffect in _sim.effects:
		if e.side == side and not Card.display_name(e.card).is_empty():
			cooling.append("%s %s" % [Card.display_name(e.card),
				"%d 秒後生效" % ceili(float(e.delay) / Simulation.TICK_RATE) if e.delay > 0 else "生效中"])
	for u: SimUnit in _sim.units:
		if u.side == side and u.is_convoy():
			cooling.append("運補卡車在路上（%d 格）" % floori(u.convoy_cells))
	var next: String = Card.display_name(s.deck[0]) if not s.deck.is_empty() else "（空）"
	_queue.text = "技能牌庫 %d 張，下一張 %s" % [s.deck.size(), next]
	if not cooling.is_empty():
		_queue.text += "｜冷卻 " + "、".join(cooling)
	if GeneralSkills.decrypting(_sim, side):
		_queue.text += "｜" + decrypt_text(_sim.sides[1 - side])

	for i: int in _order_cards.size():
		var can_pay: bool = s.supply >= Card.cost(Card.deploy_ids()[i])
		_order_cards[i].set_state(can_pay, can_pay and weight < cap and _sim.winner == Simulation.NO_WINNER, dragging_slot == DEPLOY_SLOT + i)
	for i: int in s.hand.size():
		var id: StringName = s.hand[i]
		if id != _shown[i]:
			_shown[i] = id
			_cards[i].show_card(id)
		var affordable: bool = id != SideState.EMPTY and s.supply >= Card.cost(id)
		var playable: bool = affordable and weight + Card.weight(id) <= cap and _sim.winner == Simulation.NO_WINNER
		_cards[i].set_state(affordable, playable, i == dragging_slot)
	if dragging_slot >= 0:
		_ghost.position = get_local_mouse_position() + Vector2(14, -10)


## What 破譯 shows of the enemy: the cards in hand and the next one drawn.
static func decrypt_text(enemy: SideState) -> String:
	var hand: PackedStringArray = PackedStringArray()
	for id: StringName in enemy.hand:
		if id != SideState.EMPTY:
			hand.append(Card.display_name(id))
	var next: String = Card.display_name(enemy.deck[0]) if not enemy.deck.is_empty() else "（空）"
	return "破譯：敵方手牌 %s，下一張 %s" % ["、".join(hand) if not hand.is_empty() else "（空）", next]


func _on_card_input(event: InputEvent, slot: int) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _pick_up(slot):
		accept_event()


## The card in hand slot `slot`, or the deploy order from DEPLOY_SLOT on.
func _card_in(slot: int) -> StringName:
	var cards: Array[StringName] = _sim.sides[side].hand
	if slot >= DEPLOY_SLOT:
		cards = Card.deploy_ids()
		slot -= DEPLOY_SLOT
	return cards[slot] if slot < cards.size() else SideState.EMPTY


## Starts carrying the card in `slot`; false when there is none to carry.
func _pick_up(slot: int) -> bool:
	if _sim == null:
		return false
	var id: StringName = _card_in(slot)
	if id == SideState.EMPTY or _sim.winner != Simulation.NO_WINNER:
		return false
	dragging_slot = slot
	_drag_card = id
	_ghost.text = Card.display_name(id)
	_ghost.visible = true
	drag_changed.emit(id)
	return true


## The card being dragged (SideState.EMPTY when none).
func drag_card() -> StringName:
	return _drag_card


## F1-F4 pick up the card in that hand slot, F5-F7 a deploy order (pressing it
## again puts it down). Not while the hand is hidden (布陣).
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null or not key.pressed or key.echo or key.is_command_or_control_pressed() or key.shift_pressed:
		return
	var slot: int = SLOT_KEYS.find(key.physical_keycode)
	if slot < 0 and DEPLOY_KEYS.has(key.physical_keycode):
		slot = DEPLOY_SLOT + DEPLOY_KEYS.find(key.physical_keycode)
	if slot < 0:
		return
	if slot == dragging_slot:
		_end_drag()
	elif _pick_up(slot):
		pass
	else:
		return
	get_viewport().set_input_as_handled()


## Runs before the map's own input, so a drag's release never selects units.
func _input(event: InputEvent) -> void:
	if dragging_slot < 0:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		_end_drag()
	elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		pass  # a card picked up with a key is played on release; keep the press off the map
	elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		var slot: int = dragging_slot
		var card: StringName = _drag_card
		_end_drag()
		# Put away (F11), the bar covers nothing.
		if not is_visible_in_tree() or not (_bar.get_global_rect().has_point(mb.position) or _orders.get_global_rect().has_point(mb.position)):
			card_dropped.emit(slot, card, mb.position)
	else:
		return
	get_viewport().set_input_as_handled()


func _end_drag() -> void:
	dragging_slot = -1
	_drag_card = SideState.EMPTY
	_ghost.visible = false
	drag_changed.emit(SideState.EMPTY)
