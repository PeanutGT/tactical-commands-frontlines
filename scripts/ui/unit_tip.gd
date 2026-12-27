class_name UnitTip
extends VBoxContainer
## The details of a unit type, shown while the mouse rests on its card: what
## it is for, a bar for its attack on each target and for its armour, range,
## sight and speed, and its costs. Bars are measured against the best type;
## numbers are the match's own (UnitRatings).

const BAR: Vector2 = Vector2(130, 7)
const SIGN: float = 16.0
## By UnitRatings.Target (Peanut's words, 2026-12-27).
const TARGETS: Array[String] = ["對地面步兵", "對輕型裝甲", "對重型裝甲"]
const NAMES: Dictionary[UnitGlyph.Stat, String] = {
	UnitGlyph.Stat.TOUGH: "裝甲", UnitGlyph.Stat.RANGE: "射程", UnitGlyph.Stat.SIGHT: "視野", UnitGlyph.Stat.SPEED: "速度",
}


static func make(id: StringName, weight: int) -> UnitTip:
	var tip: UnitTip = UnitTip.new()
	var r: UnitRatings = UnitRatings.of(id)
	var t: UnitType = UnitType.of(id)
	tip.add_theme_constant_override("separation", 5)
	var head: HBoxContainer = _row(tip)
	head.add_child(UnitGlyph.role(r.role, 20.0))
	_label(head, t.display_name, 17)
	_label(head, UnitRatings.ROLE_NAMES[r.role], 14, UnitGlyph.ROLE_COLORS[r.role])
	for target: int in UnitRatings.Target.size():
		var value: Callable = func(u: UnitRatings) -> float: return u.attack[target]
		tip._bar(UnitGlyph.target(target as UnitRatings.Target, SIGN, UiTheme.GOOD if r.good[target] > 0 else UiTheme.TEXT_DIM),
			TARGETS[target], r.attack[target] / maxf(0.001, UnitRatings.most(value)),
			"" if r.attack[target] > 0.0 else "不能打", UiTheme.GOOD if r.good[target] > 0 else UiTheme.TEXT_DIM)
	var numbers: Dictionary[UnitGlyph.Stat, String] = {
		UnitGlyph.Stat.TOUGH: "%d" % r.armor if r.armor > 0 else "無",
		UnitGlyph.Stat.RANGE: "%d m" % r.range_m if r.range_m > 0.0 else "—",
		UnitGlyph.Stat.SIGHT: "%d m" % r.sight_m,
		UnitGlyph.Stat.SPEED: "%.1f m/s" % r.speed_mps,
	}
	for s: UnitGlyph.Stat in UnitButton.BAR_STATS:
		tip._bar(UnitGlyph.stat(s, SIGN, UiTheme.TEXT_DIM), NAMES[s], UnitButton.share(r, s), numbers[s], UiTheme.FRIEND)
	if not r.weak_to.is_empty():
		var weak: HBoxContainer = _row(tip)
		weak.add_child(UnitGlyph.mark(false, 11.0))
		_label(weak, "劣", 13, UiTheme.BAD)
		for kind: UnitRatings.Role in r.weak_to:
			weak.add_child(UnitGlyph.role(kind, SIGN, UiTheme.BAD))
			_label(weak, UnitRatings.ROLE_NAMES[kind], 13)
	var costs: PackedStringArray = PackedStringArray(["權重 %d" % weight, "維護 %s" % Upkeep.text(id)])
	costs.append("血量 %d" % r.health)
	if t.transport_capacity > 0:
		costs.append("載步兵 %d" % t.transport_capacity)
	_label(_row(tip), "　".join(costs), 13, UiTheme.TEXT_DIM)
	return tip


static func _row(box: Container) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	return row


static func _label(box: Container, text: String, px: int, col: Color = UiTheme.TEXT) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	box.add_child(l)
	return l


func _bar(icon: UnitGlyph, text: String, share: float, number: String, col: Color) -> void:
	var row: HBoxContainer = _row(self)
	row.add_child(icon)
	_label(row, text, 13).custom_minimum_size.x = 80.0
	var back: ColorRect = ColorRect.new()
	back.color = Color(0, 0, 0, 0.5)
	back.custom_minimum_size = BAR
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(back)
	var fill: ColorRect = ColorRect.new()
	fill.color = col
	fill.size = Vector2(BAR.x * clampf(share, 0.0, 1.0), BAR.y)
	back.add_child(fill)
	_label(row, number, 13, UiTheme.TEXT_DIM)
