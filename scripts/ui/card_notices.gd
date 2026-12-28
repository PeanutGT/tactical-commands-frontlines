class_name CardNotices
extends VBoxContainer
## Notices of the cards the enemy plays, newest on top: the card's picture,
## its name and the seconds until it works. Click one to read what the card
## does (again, ✕ or Esc to close). It never says where a card was played or
## what a deploy order trains (CardPlay holds neither). Orders of the same
## kind that follow closely share one notice. Reads the simulation, never
## changes it.

const WIDTH: float = 250.0
const HEIGHT: float = 38.0
const SHOWN: int = 5
## A notice stays this long after its card has begun to work.
const STAY_SEC: float = 6.0

## Whose eyes: the other side's cards are shown; nobody's for Viewer.ALL.
var view_side: int = GameMap.Side.PLAYER:
	set(value):
		if value == view_side:
			return
		view_side = value
		close()
		for n: Notice in _notices.duplicate():
			_drop(n)

var _sim: Simulation
## Plays read so far (Simulation.card_plays).
var _read: int = 0
## Newest first.
var _notices: Array[Notice] = []
var _detail: PanelContainer
var _detail_icon: CardIcon
var _detail_name: Label
var _detail_text: Label


## One notice on screen.
class Notice extends Button:
	var play: CardPlay
	var count: int = 1
	var _icon: CardIcon = CardIcon.new()
	var _tick: int = 0

	func _init(p_play: CardPlay) -> void:
		play = p_play
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		focus_mode = Control.FOCUS_NONE
		toggle_mode = true
		theme_type_variation = &"SmallButton"
		tooltip_text = "看這張牌的效果"
		var box: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1)
		var lit: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT, UiTheme.HOSTILE, 1)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			add_theme_stylebox_override(state, box if state == "normal" else lit)
		_icon.card = play.card
		_icon.side = play.side
		_icon.position = Vector2(8, (HEIGHT - 24.0) * 0.5)
		_icon.size = Vector2(36, 24)
		add_child(_icon)

	func show_tick(tick: int) -> void:
		if tick != _tick:
			_tick = tick
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 4, size.y), UiTheme.HOSTILE)
		var title: String = Card.display_name(play.card) + (" ×%d" % count if count > 1 else "")
		var base: float = size.y * 0.5 + 6.0
		draw_string(UiTheme.text_font(), Vector2(52, base), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100.0, 16, UiTheme.TEXT)
		var left: int = play.start_tick - _tick
		if left <= 0:
			return
		var sec: String = str(ceili(float(left) / Simulation.TICK_RATE))
		draw_string(UiTheme.stencil(700), Vector2(size.x - 46.0, base + 2.0), sec, HORIZONTAL_ALIGNMENT_RIGHT, 36.0, 22, UiTheme.UNKNOWN)
		var share: float = float(left) / (play.start_tick - play.tick)
		draw_rect(Rect2(4, size.y - 3.0, (size.x - 4.0) * share, 3), UiTheme.UNKNOWN)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	custom_minimum_size.x = WIDTH


func setup(sim: Simulation) -> void:
	_sim = sim
	_read = sim.card_plays.size()
	_build_detail()


## Whether a card played by `side` is news to a viewer with `viewer`'s eyes.
static func is_news(viewer: int, side: int) -> bool:
	return viewer != Viewer.ALL and side != viewer


func _process(_delta: float) -> void:
	if _sim != null:
		refresh()


## Takes in new plays, counts down and drops notices that are over; the one
## being read stays.
func refresh() -> void:
	while _read < _sim.card_plays.size():
		var p: CardPlay = _sim.card_plays[_read]
		_read += 1
		if is_news(view_side, p.side):
			_add(p)
	for n: Notice in _notices.duplicate():
		if _sim.tick > n.play.start_tick + roundi(STAY_SEC * Simulation.TICK_RATE) and not n.button_pressed:
			_drop(n)
		else:
			n.show_tick(_sim.tick)


func _add(p: CardPlay) -> void:
	if Card.is_deploy(p.card):
		for n: Notice in _notices:
			if n.play.card == p.card:
				n.play = p
				n.count += 1
				n.queue_redraw()
				return
	var n: Notice = Notice.new(p)
	n.pressed.connect(_on_pressed.bind(n))
	_notices.push_front(n)
	add_child(n)
	move_child(n, 0)
	# Room for the new one: the oldest goes, but not one being read.
	var i: int = _notices.size() - 1
	while _notices.size() > SHOWN and i > 0:
		if not _notices[i].button_pressed:
			_drop(_notices[i])
		i -= 1


func _drop(n: Notice) -> void:
	_notices.erase(n)
	remove_child(n)
	n.queue_free()


func _on_pressed(n: Notice) -> void:
	var on: bool = n.button_pressed
	close()
	if on:
		n.button_pressed = true
		_detail_icon.card = n.play.card
		_detail_icon.side = n.play.side
		_detail_name.text = Card.display_name(n.play.card)
		_detail_text.text = effect_text(n.play.card)
		_detail.visible = true


## What the enemy's card does, in the words of the player's own hand.
static func effect_text(card: StringName) -> String:
	if Card.is_deploy(card):
		return "在一個據點訓練一支%s單位，%d 秒後出現；據點有敵人時暫停，失守就取消" % [
			Card.display_name(card).left(2), roundi(Training.seconds(card))]
	return Card.text(card)


## Closes the card being read; false when none is.
func close() -> bool:
	if _detail == null or not _detail.visible:
		return false
	_detail.visible = false
	for n: Notice in _notices:
		n.set_pressed_no_signal(false)
	return true


## The effect panel, last in the list so that it lies under the notices.
func _build_detail() -> void:
	_detail = PanelContainer.new()
	_detail.visible = false
	_detail.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail.add_theme_stylebox_override("panel", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.HOSTILE, 1))
	var box: VBoxContainer = VBoxContainer.new()
	_detail.add_child(box)
	var head: HBoxContainer = HBoxContainer.new()
	box.add_child(head)
	_detail_icon = CardIcon.new()
	head.add_child(_detail_icon)
	_detail_name = Label.new()
	_detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_detail_name)
	var x: Button = Button.new()
	x.text = "✕"
	x.focus_mode = Control.FOCUS_NONE
	x.theme_type_variation = &"SmallButton"
	x.pressed.connect(close)
	head.add_child(x)
	_detail_text = Label.new()
	_detail_text.custom_minimum_size.x = WIDTH - 14.0
	_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_text.add_theme_font_size_override("font_size", 14)
	box.add_child(_detail_text)
	add_child(_detail)
