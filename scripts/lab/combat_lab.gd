class_name CombatLab
extends RefCounted
## The combat research grounds (lab/combat_lab, drawn by
## tools/make_combat_lab.py): each Ground is one situation, set up the same
## way every time inside an ordinary match, so what squads and vehicles do
## can be measured (tools/measure_combat.gd) and watched (scenes/lab). The
## player's side stands west, the enemy east.

const MAP_DIR: String = "res://lab/combat_lab"
## The grounds' columns are counted from this one (X0 in the map's generator).
const X0: int = 45
## Every group has room for whatever a ground puts in it.
const GROUP_CAP: int = 100
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


class Ground:
	var id: StringName
	var title: String
	## What to look for, for whoever watches.
	var about: String
	## Middle of the fight, in cells.
	var at: Vector2
	var seconds: float
	## The same ground and forces for both sides.
	var even: bool
	## [card, side, x, y, group] with group -1 for units nobody leads.
	var units: Array
	## [side, group, GroupOrder.Kind, x, y]
	var orders: Array

	func _init(p_id: StringName, p_title: String, p_about: String, p_at: Vector2, p_seconds: float, p_even: bool,
			p_units: Array, p_orders: Array) -> void:
		id = p_id
		title = p_title
		about = p_about
		at = p_at + Vector2(X0, 0)
		seconds = p_seconds
		even = p_even
		units = p_units
		orders = p_orders


static func grounds() -> Array[Ground]:
	var attack: int = GroupOrder.Kind.ATTACK
	var defend: int = GroupOrder.Kind.DEFEND
	return [
		Ground.new(&"cover", "掩體", "一班步兵停在空地上，旁邊有矮牆與沙包；兩班敵軍攻過來。", Vector2(30, 18), 90.0, false,
			[[&"infantry", P, 23, 18, -1], [&"infantry", E, 40, 16, 0], [&"infantry", E, 40, 20, 0]],
			[[E, 0, attack, 24, 18]]),
		Ground.new(&"tank_hunt", "步兵遇上戰車", "沒有反戰車武器的步兵在空地上遇到戰車，旁邊有房子可以躲。", Vector2(59, 18), 90.0, false,
			[[&"infantry", P, 53, 17, -1], [&"infantry", P, 53, 22, -1], [&"tank", E, 74, 18, 0]],
			[[E, 0, attack, 64, 18]]),
		Ground.new(&"anti_tank", "戰車遭伏擊", "停著的戰車與運兵車被樹林邊的標槍組攻擊，後方有房子可以倒車躲避。", Vector2(91, 18), 90.0, false,
			[[&"tank", P, 88, 17, -1], [&"apc", P, 88, 21, -1], [&"javelin", E, 98, 15, -1], [&"javelin", E, 98, 21, -1]], []),
		Ground.new(&"assault", "攻擊陣地", "將領帶四班步兵、一組戰車和標槍組，攻擊三班步兵守的沙包線。", Vector2(29, 53), 240.0, false,
			[[&"infantry", P, 13, 47, 0], [&"infantry", P, 13, 51, 0], [&"infantry", P, 13, 55, 0], [&"infantry", P, 13, 59, 0],
			[&"tank", P, 10, 53, 0], [&"javelin", P, 10, 57, 0],
			[&"infantry", E, 37, 50, 0], [&"infantry", E, 37, 53, 0], [&"infantry", E, 37, 57, 0], [&"javelin", E, 39, 53, 0]],
			[[P, 0, attack, 37, 53], [E, 0, defend, 37, 53]]),
		Ground.new(&"village", "村落遭遇戰", "兩邊兵力和地形完全一樣，隔著村子互攻。", Vector2(60, 54), 200.0, true,
			_both([[&"infantry", 15, 47], [&"infantry", 15, 51], [&"infantry", 15, 57], [&"infantry", 15, 61],
				[&"apc", 18, 54], [&"javelin", 18, 58]], 60),
			[[P, 0, attack, 66, 54], [E, 0, attack, 53, 54]]),
		Ground.new(&"field", "開闊地混合戰", "兩邊兵力和地形完全一樣，步兵、戰車、標槍組在開闊地對攻。", Vector2(90, 54), 200.0, true,
			_both([[&"infantry", 16, 47], [&"infantry", 16, 51], [&"infantry", 16, 57], [&"infantry", 16, 61],
				[&"tank", 19, 51], [&"tank", 19, 57], [&"javelin", 19, 54]], 90),
			[[P, 0, attack, 96, 54], [E, 0, attack, 83, 54]]),
	]


static func ground(id: StringName) -> Ground:
	for g: Ground in grounds():
		if g.id == id:
			return g
	return null


## [card, cells from the middle, y] on both sides of column `middle`.
static func _both(half: Array, middle: int) -> Array:
	var out: Array = []
	for u: Array in half:
		out.append([u[0], P, middle - 1 - u[1], u[2], 0])
		out.append([u[0], E, middle + u[1], u[2], 0])
	return out


## Puts `g`'s units into `sim` (a match on MAP_DIR with nothing fielded) and
## gives their generals their orders. Both sides get the same generals.
static func place(sim: Simulation, g: Ground) -> void:
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	var caps: PackedInt32Array = Army.even_caps(GROUP_CAP * GeneralRules.GENERALS_PER_SIDE, GeneralRules.GENERALS_PER_SIDE)
	for side: int in 2:
		sim.setup_army(side, Army.default_lineup(catalog), caps, catalog)
	for u: Array in g.units:
		sim.field_card(u[0], u[1], Vector2i(X0 + u[2], u[3]), u[4])
	for o: Array in g.orders:
		sim.issue(SimCommand.group_order(o[0], o[1], o[2], Vector2i(X0 + o[3], o[4])))


## A match with only `g` in it, for tests and measurements.
static func make(g: Ground, seed_value: int) -> Simulation:
	var sim: Simulation = Simulation.new(MapLoader.load_map(MAP_DIR), seed_value)
	place(sim, g)
	return sim
