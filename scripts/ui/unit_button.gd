class_name UnitButton
extends Button
## A unit type to pick, as a small card with next to no words: the colour and
## sign of its role, its name and weight, then what it beats (green) and what
## beats it (red). Everything else is in the tooltip (UnitTip). All of it
## comes from UnitRatings, so it follows the unit's real numbers.

## COUNTERS is the plain one; BARS shows its attack on each target and four
## bars instead (two looks for Peanut to choose from).
enum Look { COUNTERS, BARS }

const CARD: Vector2 = Vector2(140, 58)
const BAND_W: float = 28.0
const SIGN_MOST: float = 23.0
## From this height on there is room for its picture.
const PICTURE_FROM: float = 72.0
const BAR_STATS: Array[UnitGlyph.Stat] = [UnitGlyph.Stat.TOUGH, UnitGlyph.Stat.RANGE, UnitGlyph.Stat.SIGHT, UnitGlyph.Stat.SPEED]

static var look: Look = Look.COUNTERS
static var _art: Dictionary[StringName, UnitArt] = {}

var unit_type: StringName = &""
var weight: int = 0
## Why it cannot be picked right now, instead of the signs; "" for none.
var refusal: String = "":
	set(value):
		refusal = value
		queue_redraw()


static func make(id: StringName, p_weight: int, card_size: Vector2 = CARD) -> UnitButton:
	var b: UnitButton = UnitButton.new()
	b.unit_type = id
	b.weight = p_weight
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = card_size
	b.tooltip_text = UnitType.of(id).display_name
	return b


func _ready() -> void:
	var picked: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT, UiTheme.FRIEND, 2)
	add_theme_stylebox_override("pressed", picked)
	add_theme_stylebox_override("hover_pressed", picked)


func _make_custom_tooltip(_for_text: String) -> Object:
	return UnitTip.make(unit_type, weight)


## Share of the best type's value, 0 to 1.
static func share(r: UnitRatings, s: UnitGlyph.Stat) -> float:
	var value: Callable = func(u: UnitRatings) -> float: return u.health
	match s:
		UnitGlyph.Stat.RANGE:
			value = func(u: UnitRatings) -> float: return u.range_m
		UnitGlyph.Stat.SIGHT:
			value = func(u: UnitRatings) -> float: return u.sight_m
		UnitGlyph.Stat.SPEED:
			value = func(u: UnitRatings) -> float: return u.speed_mps
	return value.call(r) / maxf(0.001, UnitRatings.most(value))


func _draw() -> void:
	var r: UnitRatings = UnitRatings.of(unit_type)
	if r == null:
		return
	var fade: float = 0.6 if disabled else 1.0
	var role_col: Color = Color(UnitGlyph.ROLE_COLORS[r.role], fade)
	draw_rect(Rect2(2, 2, BAND_W, size.y - 4), Color(role_col, 0.2 * fade))
	draw_rect(Rect2(2, 2, 3, size.y - 4), role_col)
	UnitGlyph.draw_role(self, r.role, Vector2(3.5 + BAND_W * 0.5, size.y * 0.5), 20.0, role_col)
	var x: float = BAND_W + 9.0
	if size.y >= PICTURE_FROM:
		_picture(Vector2(x + 26.0, size.y * 0.5), 62.0, fade)
		x += 60.0
	var top: float = size.y * 0.29
	var low: float = size.y * 0.71
	var ink: Color = Color(UiTheme.TEXT, fade)
	var font: Font = get_theme_font("font")
	var big: bool = size.y >= PICTURE_FROM
	var px: int = 16 if big else 14
	var number: String = str(weight)
	var num_font: Font = UiTheme.stencil(700)
	var num_w: float = num_font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var right: float = size.x - 8.0
	draw_string(num_font, Vector2(right - num_w, top + px * 0.36), number, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
	UnitGlyph.draw_stat(self, UnitGlyph.Stat.WEIGHT, Vector2(right - num_w - 8.0, top), 10.0, Color(UiTheme.TEXT_DIM, fade))
	var room: float = right - num_w - 16.0 - x
	var name_text: String = UnitType.of(unit_type).display_name
	while px > 10 and font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	draw_string(font, Vector2(x, top + px * 0.36), name_text, HORIZONTAL_ALIGNMENT_LEFT, room, px, ink)
	if refusal != "":
		draw_string(font, Vector2(x, low + 5.0), refusal, HORIZONTAL_ALIGNMENT_LEFT, right - x, 13, UiTheme.BAD)
	elif look == Look.COUNTERS:
		_counters(r, x, low, right - x, fade)
	else:
		_bars(r, x, low, right, fade)


## ▲ what it beats, ▼ what beats it; very good: a second mark. As big as
## `room` allows, up to SIGN_MOST.
func _counters(r: UnitRatings, x: float, y: float, room: float, fade: float) -> void:
	var beats: Array[int] = []
	for t: int in r.good.size():
		if r.good[t] > 0:
			beats.append(t)
	# In signs: each sign and its gap, each mark, and the space between the two.
	var wide: float = (beats.size() + r.weak_to.size()) * 1.15
	wide += (0.75 if not beats.is_empty() else 0.0) + (0.75 if not r.weak_to.is_empty() else 0.0) + 0.3
	var px: float = minf(SIGN_MOST, minf(size.y * 0.3, room / wide))
	var good: Color = Color(UiTheme.GOOD, fade)
	if not beats.is_empty():
		UnitGlyph.draw_mark(self, true, Vector2(x + px * 0.28, y), px * 0.55)
		x += px * 0.75
	for t: int in beats:
		UnitGlyph.draw_target(self, t as UnitRatings.Target, Vector2(x + px * 0.5, y - 1.0), px * 0.92, good)
		for i: int in r.good[t]:
			draw_rect(Rect2(x + px * 0.5 - r.good[t] * 3.5 + i * 7.0 + 0.5, y + px * 0.55, 6.0, 2.0), good)
		x += px * 1.15
	if r.weak_to.is_empty():
		return
	x += px * 0.3 if not beats.is_empty() else 0.0
	UnitGlyph.draw_mark(self, false, Vector2(x + px * 0.28, y), px * 0.55)
	x += px * 0.75
	for kind: UnitRatings.Role in r.weak_to:
		UnitGlyph.draw_role(self, kind, Vector2(x + px * 0.5, y - 1.0), px * 0.92, Color(UiTheme.BAD, fade))
		x += px * 1.15


func _bars(r: UnitRatings, x: float, y: float, right: float, fade: float) -> void:
	var step: float = (right - x) / BAR_STATS.size()
	for i: int in BAR_STATS.size():
		var at: float = x + step * i
		UnitGlyph.draw_stat(self, BAR_STATS[i], Vector2(at + 5.0, y), 10.0, Color(UiTheme.TEXT_DIM, fade))
		var bar: Rect2 = Rect2(at + 12.0, y - 2.5, step - 16.0, 5.0)
		draw_rect(bar, Color(0, 0, 0, 0.45))
		bar.size.x *= share(r, BAR_STATS[i])
		draw_rect(bar, Color(UiTheme.FRIEND, fade))


func _picture(at: Vector2, px: float, fade: float) -> void:
	if _art.is_empty():
		_art = UnitArt.load_all()
	var a: UnitArt = _art.get(unit_type)
	if a == null:
		return
	var tint: Color = Color(UiTheme.FRIEND.lerp(Color.WHITE, 0.35), fade)
	var box: Rect2 = Rect2(at - Vector2(px, px) * 0.5, Vector2(px, px))
	draw_texture_rect(a.body, box, false, tint)
	if a.turret != null:
		draw_texture_rect(a.turret, box, false, tint)
