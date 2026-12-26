class_name SideStatus
extends Control
## One side at a glance for somebody watching: its AI's difficulty, men and
## vehicles still fighting, points held, supply and kills, its generals, then
## each group in use with its order and its troops as map symbols over strength bars. Drawn in
## code twice a second; reads the simulation.

const PANEL_W: float = 430.0
const PAD: float = 12.0
const ROW_Y: float = 90.0
const ROW_H: float = 24.0
const SYMBOL_H: float = 10.0
const SYMBOL_GAP: float = 17.0
const SYMBOLS_X: float = 176.0
const REFRESH_SEC: float = 0.5

var side: int = GameMap.Side.PLAYER

var _sim: Simulation
var _level: String = ""
var _numbers: Dictionary = {}
## The groups in use, and each one's troops.
var _groups: Array[int] = []
var _troops: Array[Array] = []
var _wait: float = 0.0


func _init() -> void:
	_fit(BattleSetup.START_GROUPS)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Room for `count` groups' rows.
func _fit(count: int) -> void:
	custom_minimum_size = Vector2(PANEL_W, ROW_Y + count * ROW_H + 4.0)
	size = custom_minimum_size


func setup(sim: Simulation, p_side: int, difficulty: String) -> void:
	_sim = sim
	side = p_side
	_level = difficulty
	refresh()


func _process(delta: float) -> void:
	_wait -= delta
	if _sim != null and _wait <= 0.0:
		refresh()


func refresh() -> void:
	_wait = REFRESH_SEC
	_numbers = numbers(_sim, side)
	_troops.clear()
	_groups = PendingOrders.groups_in_use(_sim, side)
	for g: int in _groups:
		var units: Array[GroupUnit] = _sim.world_members(side, g)
		for u: SimUnit in _sim.group_members(side, g):
			units.append(u)
		_troops.append(MemberStatus.list(units, _sim.soldier_world, _sim.map.config.meters_per_cell))
	if _troops.size() * ROW_H + ROW_Y + 4.0 != custom_minimum_size.y:
		_fit(_troops.size())
	queue_redraw()


## 士兵, 車輛 (fit to fight), 據點, 補給, 淨收入 and 擊毀 (enemy vehicles) of `p_side`.
static func numbers(sim: Simulation, p_side: int) -> Dictionary:
	var men: int = 0
	var wrecks: int = 0
	var cars: int = sim.vehicles_of(p_side).size()
	if sim.soldier_world != null:
		for s: Soldier in sim.soldier_world.soldiers:
			men += 1 if s.side == p_side and s.is_ok() else 0
		for v: CombatVehicle in sim.soldier_world.vehicles:
			wrecks += 1 if v.side != p_side and v.dead else 0
	return {"士兵": men, "車輛": cars, "據點": sim.points_held(p_side),
		"補給": floori(sim.sides[p_side].supply),
		"淨收入/分": "%+.1f" % (sim.supply_rate(p_side) * 60.0), "擊毀": wrecks}


## "攻擊" and the like.
static func order_text(army: Army, g: int) -> String:
	return GroupOrder.NAMES[army.orders[g].kind]


func _draw() -> void:
	if _sim == null:
		return
	var colour: Color = UiTheme.side_color(side)
	var font: Font = UiTheme.text_font()
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(0.0, 0.0, PANEL_W, 4.0), colour)
	draw_string(font, Vector2(PAD, 30.0), SideNames.of(side), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, colour)
	draw_string(font, Vector2(PAD, 52.0), "AI " + _level, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.TEXT_DIM)
	var w: float = (PANEL_W - 80.0 - PAD) / _numbers.size()
	var x: float = 80.0
	for key: String in _numbers:
		draw_string(UiTheme.stencil(800), Vector2(x, 34.0), str(_numbers[key]), HORIZONTAL_ALIGNMENT_CENTER, w, 24, UiTheme.TEXT)
		draw_string(font, Vector2(x, 52.0), key, HORIZONTAL_ALIGNMENT_CENTER, w, 12, UiTheme.TEXT_DIM)
		x += w
	var army: Army = _sim.armies[side]
	if army != null:
		var names: PackedStringArray = PackedStringArray(army.generals.map(func(g: General) -> String: return g.display_name))
		draw_string(font, Vector2(PAD, 74.0), "將領　" + "、".join(names), HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - PAD * 2.0, 13, UiTheme.TEXT_DIM)
	for i: int in _troops.size():
		var g: int = _groups[i]
		var y: float = ROW_Y + i * ROW_H
		var c: Color = GroupCard.colour_of(g)
		draw_string(UiTheme.stencil(800), Vector2(PAD, y + 15.0), str(g + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, c)
		draw_string(font, Vector2(PAD + 16.0, y + 14.0), Army.group_name(g), HORIZONTAL_ALIGNMENT_LEFT, 92.0, 13, UiTheme.TEXT)
		draw_string(font, Vector2(PAD + 112.0, y + 14.0), order_text(army, g), HORIZONTAL_ALIGNMENT_LEFT, 50.0, 13, c)
		_draw_troops(_troops[i], y)


func _draw_troops(list: Array, y: float) -> void:
	if list.is_empty():
		draw_string(UiTheme.text_font(), Vector2(SYMBOLS_X, y + 14.0), "沒有部隊", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT_DIM)
	var fit: int = int((PANEL_W - SYMBOLS_X - PAD) / SYMBOL_GAP)
	for i: int in mini(list.size(), fit):
		var m: MemberStatus = list[i]
		var at: Vector2 = Vector2(SYMBOLS_X + (i + 0.5) * SYMBOL_GAP, y + 7.0)
		UnitSymbol.draw(self, at, SYMBOL_H, m.type.id, m.side)
		var bar: Rect2 = Rect2(at + Vector2(-7.0, 9.0), Vector2(14.0, 3.0))
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2(14.0 * clampf(m.strength, 0.0, 1.0), 3.0)), MemberStatus.strength_color(m.strength))
