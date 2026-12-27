class_name SelectionPanel
extends Control
## Bottom-left readout of the selected units. One unit: name, strength,
## health and organization bars with numbers, status and weapon. One squad or
## vehicle: its symbol, strength and ammunition bars and how its men are.
## Several: one row per squad, vehicle section or card unit with small bars. Reads the simulation, never changes it.

## Ammunition bar of squads and vehicles.
const AMMO_COLOR: Color = Color(0.85, 0.75, 0.35)
const WIDTH: float = 300.0
const PAD: float = 10.0
const ROW_H: float = 22.0
const MAX_ROWS: int = 8
## While the deployment panel stands above it (SetupPanel.ROWS_H leaves room for this many).
const SETUP_ROWS: int = 4
const BAR_H: float = 6.0

## Rows shown before the rest is only counted.
var max_rows: int = MAX_ROWS
var _sim: Simulation
var _units: UnitLayer
## What is selected, one entry per squad, section or card unit.
var _cards: Array[MemberStatus] = []


func setup(sim: Simulation, units: UnitLayer) -> void:
	_sim = sim
	_units = units


func _process(_delta: float) -> void:
	if _sim == null:
		return
	_cards = _selected_cards()
	visible = not _cards.is_empty()
	if not visible:
		return
	var n: int = _cards.size()
	var h: float = 116.0 if n == 1 else PAD * 2.0 + 24.0 + ROW_H * mini(n, max_rows) + (16.0 if n > max_rows else 0.0)
	# Anchored to the bottom edge: grow upwards from offset_bottom.
	offset_top = offset_bottom - h
	offset_right = offset_left + WIDTH
	queue_redraw()


func _selected_cards() -> Array[MemberStatus]:
	var ids: Array[int] = []
	ids.assign(_units.selected.keys())
	ids.sort()
	var units: Array[GroupUnit] = []
	for id: int in ids:
		var e: GroupUnit = _sim.any_unit(id)
		if e != null:
			units.append(e)
	return MemberStatus.list(units, _sim.soldier_world, _sim.map.config.meters_per_cell)


func _draw() -> void:
	if _sim == null or _cards.is_empty():
		return
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, size))
	if _cards.size() > 1:
		_draw_many()
	elif _sim.unit(_cards[0].ids[0]) != null:
		_draw_one(_sim.unit(_cards[0].ids[0]))
	else:
		_draw_member(_cards[0])


## One squad or vehicle section.
func _draw_member(m: MemberStatus) -> void:
	var font: Font = UiTheme.text_font()
	var w: float = WIDTH - PAD * 2.0
	draw_rect(Rect2(0, 0, 4, size.y), UiTheme.faction_color(m.type.faction))
	UnitSymbol.draw(self, Vector2(PAD + 15.0, 21.0), 18.0, m.type.id, m.side)
	draw_string(font, Vector2(PAD + 38.0, 27), m.type.display_name, HORIZONTAL_ALIGNMENT_LEFT, w * 0.6, 17, UiTheme.TEXT)
	draw_string(font, Vector2(PAD, 108), "維護費 %.2f/分" % upkeep(_sim, [m] as Array[MemberStatus]), HORIZONTAL_ALIGNMENT_RIGHT, w, 12, UiTheme.TEXT_DIM)
	draw_string(UiTheme.stencil(700), Vector2(PAD, 27), "%d/%d" % [m.count, m.full], HORIZONTAL_ALIGNMENT_RIGHT, w, 18, UiTheme.TEXT)
	_bar_line(Vector2(PAD, 44), w, "兵力", m.strength * 100.0, 100.0, MemberStatus.strength_color(m.strength))
	_bar_line(Vector2(PAD, 64), w, "彈藥", m.ammo * 100.0, 100.0, AMMO_COLOR)
	draw_string(font, Vector2(PAD, 92), "、".join([MemberStatus.DOING_NAMES[m.doing]] + orders_text(_sim, m.ids[0])), HORIZONTAL_ALIGNMENT_LEFT, w, 13, MemberStatus.DOING_COLORS[m.doing])
	var sq: Squad = _sim.any_unit(m.ids[0]) as Squad
	if sq != null:
		draw_string(font, Vector2(PAD, 108), SquadMarks.summary(sq), HORIZONTAL_ALIGNMENT_LEFT, w, 12, UiTheme.TEXT_DIM)


## Supply a minute `cards` cost to keep as they stand.
static func upkeep(sim: Simulation, cards: Array[MemberStatus]) -> float:
	var sum: float = 0.0
	for m: MemberStatus in cards:
		for id: int in m.ids:
			var e: GroupUnit = sim.any_unit(id)
			if e != null and e.is_alive():
				sum += Upkeep.of_unit(e)
	return sum


## What squad or vehicle `id` was told beyond a plain move.
static func orders_text(sim: Simulation, id: int) -> Array[String]:
	var out: Array[String] = []
	if sim.world_orders.retreating(id):
		out.append("撤退中")
	if sim.world_orders.attacking(id):
		out.append("攻擊移動")
	var n: int = sim.world_orders.legs(id).size()
	if n > 0:
		out.append("排隊 %d 點" % n)
	var sq: Squad = sim.squad(id)
	var b: SimUnit = sim.build_queue.current(id)
	if sq != null and b != null and b.is_blueprint():
		var name: String = FieldObject.display_name(b.type.object_id)
		if sim.build_queue.at_work.get(id, 0) == b.id:
			out.append("建造%s %d%%" % [name, floori(ObjectWorks.done_share(b) * 100.0)])
		elif sq.in_contact:
			out.append("交戰中，%s停工" % name)
		else:
			out.append("前往建造%s" % name)
		if sim.build_queue.count(id) > 1:
			out.append("還有 %d 個待建" % (sim.build_queue.count(id) - 1))
	if sq != null and sim.squad_works.bridge_done(sq) >= 0.0:
		out.append("橋樑作業 %d%%" % roundi(sim.squad_works.bridge_done(sq) * 100.0))
	return out


func _draw_one(u: SimUnit) -> void:
	var t: UnitType = u.type
	var font: Font = UiTheme.text_font()
	var x: float = PAD
	var w: float = WIDTH - PAD * 2.0
	draw_rect(Rect2(0, 0, 4, size.y), UiTheme.faction_color(t.faction))
	draw_string(font, Vector2(x, 26), t.display_name, HORIZONTAL_ALIGNMENT_LEFT, w * 0.6, 17, UiTheme.TEXT)
	draw_string(UiTheme.stencil(700), Vector2(x, 26), "%d/%d" % [u.figures(), t.figures], HORIZONTAL_ALIGNMENT_RIGHT, w, 18, UiTheme.TEXT_DIM)
	_bar_line(Vector2(x, 44), w, "兵力", u.hp, u.max_hp(), MemberStatus.strength_color(u.hp / u.max_hp()))
	_bar_line(Vector2(x, 64), w, "組織", u.org, u.max_org(), _org_color(u))
	draw_string(font, Vector2(x, 92), _status(u), HORIZONTAL_ALIGNMENT_LEFT, w, 13, UiTheme.UNKNOWN if u.routing or u.is_suppressed() else UiTheme.TEXT)
	var weapon: String = "無武裝"
	if t.weapon != null:
		weapon = "傷害 %d｜射程 %.0f 格｜穿甲 %d｜裝甲 %d" % [t.weapon.damage, t.weapon.range_m / MapScale.STANDARD_METERS_PER_CELL, t.weapon.penetration, t.armor]
	draw_string(font, Vector2(x, 108), weapon, HORIZONTAL_ALIGNMENT_LEFT, w, 12, UiTheme.TEXT_DIM)


## Label, a bar and "value / max" on one line, `top` at the bar's top edge.
func _bar_line(top: Vector2, w: float, label: String, v: float, vmax: float, col: Color) -> void:
	var font: Font = UiTheme.text_font()
	draw_string(font, top + Vector2(0, 9), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT_DIM)
	var bar: Rect2 = Rect2(top + Vector2(34, 1), Vector2(w - 34 - 70, BAR_H + 2))
	_bar(bar, clampf(v / vmax, 0.0, 1.0), col)
	draw_string(UiTheme.stencil(600), top + Vector2(0, 11), "%d / %d" % [ceili(v), roundi(vmax)], HORIZONTAL_ALIGNMENT_RIGHT, w, 14, UiTheme.TEXT)


func _draw_many() -> void:
	var font: Font = UiTheme.text_font()
	var w: float = WIDTH - PAD * 2.0
	draw_string(font, Vector2(PAD, 24), "已選 %d 支　維護費 %.2f/分" % [_cards.size(), upkeep(_sim, _cards)], HORIZONTAL_ALIGNMENT_LEFT, w, 15, UiTheme.TEXT)
	var y: float = PAD + 24.0
	for i: int in mini(_cards.size(), max_rows):
		var m: MemberStatus = _cards[i]
		UnitSymbol.draw(self, Vector2(PAD + 10.0, y + 10.0), 12.0, m.type.id, m.side)
		draw_string(font, Vector2(PAD + 27, y + 15), m.type.display_name, HORIZONTAL_ALIGNMENT_LEFT, 112, 13, UiTheme.TEXT)
		draw_string(UiTheme.stencil(700), Vector2(PAD + 120, y + 15), "%d/%d" % [m.count, m.full], HORIZONTAL_ALIGNMENT_RIGHT, 44, 14, UiTheme.TEXT)
		var second: float = m.ammo
		var second_color: Color = AMMO_COLOR
		var u: SimUnit = _sim.unit(m.ids[0])
		if u != null:
			second = u.org / u.max_org()
			second_color = _org_color(u)
		var bx: float = PAD + 176.0
		_bar(Rect2(bx, y + 5, w - 176.0, BAR_H), clampf(m.strength, 0.0, 1.0), MemberStatus.strength_color(m.strength))
		_bar(Rect2(bx, y + 5 + BAR_H + 2, w - 176.0, BAR_H - 2), clampf(second, 0.0, 1.0), second_color)
		y += ROW_H
	if _cards.size() > max_rows:
		draw_string(font, Vector2(PAD, y + 12), "還有 %d 支" % (_cards.size() - max_rows), HORIZONTAL_ALIGNMENT_LEFT, w, 12, UiTheme.TEXT_DIM)


func _bar(r: Rect2, f: float, col: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), col)


func _status(u: SimUnit) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if u.routing:
		parts.append("潰退中")
	elif u.is_suppressed():
		parts.append("受壓制")
	if u.retreating:
		parts.append("撤退中")
	match u.hold:
		SimUnit.Hold.ENTERING:
			parts.append("進入駐守")
		SimUnit.Hold.HELD:
			parts.append("駐守")
		SimUnit.Hold.LEAVING:
			parts.append("離開駐守")
	if not u.passengers.is_empty():
		parts.append("載員 %d 班" % u.passengers.size())
	if u.forced_target:
		parts.append("強制攻擊")
	elif u.attack_move:
		parts.append("攻擊移動")
	if not u.waypoints.is_empty():
		parts.append("排隊 %d 點" % u.waypoints.size())
	if u.stance != SimUnit.Stance.FREE:
		parts.append(SelectionController.STANCE_NAMES[u.stance])
	return "、".join(parts) if not parts.is_empty() else "待命"


static func _org_color(u: SimUnit) -> Color:
	return UiTheme.HOSTILE if u.routing else (Color("f0a050") if u.is_suppressed() else UiTheme.TEXT)
