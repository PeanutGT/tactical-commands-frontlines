class_name HandCard
extends PanelContainer
## One card in the hand: cost, hotkey, name and weight, with the faction's
## colour on the top band. Layout and look live in hand_card.tscn and the
## project theme; this only fills them in.

## Card.Kind -> the line under the name (unit cards show their weight).
const KIND_TEXT: Array[String] = ["", "部署令", "技能牌", "技能牌"]

@onready var _cost: Label = %Cost
@onready var _key: Label = %Key
@onready var _name: Label = %Name
@onready var _kind: Label = %Kind
@onready var _icon: CardIcon = %Icon


## Only the line with cost, picture and key, or the whole card.
func set_folded(on: bool) -> void:
	_name.visible = not on
	_kind.visible = not on


func set_key(text: String) -> void:
	_key.text = text


## Shows card `id`, or an empty slot for SideState.EMPTY.
func show_card(id: StringName) -> void:
	_icon.card = id
	var box: StyleBoxFlat = get_theme_stylebox("panel", "HandCard").duplicate() as StyleBoxFlat
	if id == SideState.EMPTY:
		_name.text = ""
		_cost.text = ""
		_kind.text = "沒有牌"
		box.border_width_top = box.border_width_bottom
		box.bg_color = Color(box.bg_color, 0.5)
		add_theme_stylebox_override("panel", box)
		tooltip_text = ""
		return
	_name.text = Card.display_name(id)
	_cost.text = str(Card.cost(id))
	_kind.text = KIND_TEXT[Card.kind(id)] if not Card.is_unit(id) else "權重 %d" % Card.weight(id)
	box.border_color = UiTheme.faction_color(Card.faction(id))
	add_theme_stylebox_override("panel", box)
	if Card.is_deploy(id):
		tooltip_text = Card.text(id) + "\n一直可用；打出後選兵種與群組"
	else:
		tooltip_text = FormationScreen.card_details(id)


## Dims the card when it cannot be played; the cost turns red when supply
## is short. `carried` fades the card that is being dragged.
func set_state(affordable: bool, playable: bool, carried: bool) -> void:
	modulate = Color(1, 1, 1, 0.35 if carried else 1.0) if playable else Color(0.6, 0.6, 0.6, 1.0)
	_cost.add_theme_color_override("font_color", UiTheme.FRIEND if affordable else UiTheme.HOSTILE)
