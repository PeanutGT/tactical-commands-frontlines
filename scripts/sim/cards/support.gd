class_name Support
extends RefCounted
## What each support card does (section 8 支援卡效果). Distances are standard
## cells (20 m) and scale with the map; damage takes the pacing ×0.7 in
## Simulation.support_strike. Durations, delays and penetration/suppression
## are the doc's starting values; LINE_HALF_WIDTH and the pick distances are
## invented starting values.

## 40 m for 20 s (blend plan, phase 1 b).
const SMOKE_RADIUS: float = 2.0
const SMOKE_SEC: float = 20.0
const ARTILLERY_DELAY_SEC: float = 3.0
const ARTILLERY_RADIUS: float = 3.0
const ARTILLERY_DAMAGE: float = 120.0
const ARTILLERY_PEN: int = 8
const ARTILLERY_SUP: float = 60.0
const DRONE_RADIUS: float = 10.0
const DRONE_SEC: float = 15.0
const MISSILE_DAMAGE: float = 250.0
const MISSILE_PEN: int = 24
const MISSILE_SUP: float = 40.0
const APS_RADIUS: float = 6.0
const APS_SEC: float = 10.0
## Anti-armour hits on a protected vehicle do this share of their damage.
const APS_TAKEN: float = 0.5
const BARRAGE_DELAY_SEC: float = 4.0
## Longest barrage line (200 m); the player draws it between two points.
const BARRAGE_MAX_LENGTH: float = 10.0
## Units this far either side of the barrage line are hit (30 m wide).
const LINE_HALF_WIDTH: float = 0.75
const BARRAGE_DAMAGE: float = 90.0
const BARRAGE_PEN: int = 6
const BARRAGE_SUP: float = 60.0
const ASSAULT_RADIUS: float = 10.0
const ASSAULT_SEC: float = 10.0
const ASSAULT_SPEED: float = 1.4
const REPAIR_HP: float = 300.0
const ADDON_SHIELD: float = 200.0
const ADDON_SEC: float = 30.0
## A unit-targeted card picks the unit nearest the drop within this many cells.
const PICK_CELLS: float = 2.0
## Section 7 增益卡 reach the side's own units within this (200 m).
const BUFF_RADIUS: float = 10.0
## 強行軍: speed +40% (ASSAULT_SPEED) for MARCH_SEC, then no organization
## recovery for MARCH_TIRED_SEC.
const MARCH_SEC: float = 10.0
const MARCH_TIRED_SEC: float = 5.0
## 火力壓制: fire rate +25% for RAPID_FIRE_SEC.
const RAPID_FIRE_RATE: float = 1.25
const RAPID_FIRE_SEC: float = 12.0
## 戰地修復: back this share of full strength (HP).
const MEND_SHARE: float = 0.15


## Whether `card` may be dropped on `cell` by `side` right now.
static func can_aim(sim: Simulation, side: int, card: StringName, cell: Vector2i) -> bool:
	if not sim.map.in_bounds(cell):
		return false
	match Card.aim(card):
		Card.Aim.SEEN:
			return sim.vision.cell_visible(side, cell)
		Card.Aim.OWN_POINT:
			var p: int = sim.near_own_point(side, cell)
			return p >= 0 and not sim.points.under_attack(p, side) and Movement.passable(sim.map, cell, true)
		Card.Aim.ENEMY:
			return missile_target(sim, side, cell) != null or _standing_bridge(sim, cell) >= 0
		Card.Aim.OWN_ARMOR:
			return own_armor_near(sim, side, cell) != null
		Card.Aim.OWN_UNITS:
			return not own_units_within(sim, side, cell, BUFF_RADIUS).is_empty()
	return true


## Starts `card`; returns its running effect, or null when it is over at once.
## 彈幕射擊 runs from `cell` towards `cell2` (see barrage_line).
static func play(sim: Simulation, side: int, card: StringName, cell: Vector2i, cell2: Vector2i = Vector2i(-1, -1)) -> SupportEffect:
	var e: SupportEffect = SupportEffect.new()
	e.card = card
	e.side = side
	e.cell = cell
	match card:
		&"smoke":
			e.ticks_left = _ticks(SMOKE_SEC)
			sim.vision.add_smoke(_centre(cell), sim.std_cells(SMOKE_RADIUS))
		&"artillery":
			e.delay = _ticks(ARTILLERY_DELAY_SEC)
		&"barrage":
			e.delay = _ticks(BARRAGE_DELAY_SEC)
			var line: Array = barrage_line(sim, side, cell, cell2)
			e.at = line[0]
			e.dir = line[1]
			e.half = line[2]
		&"drone_recon":
			e.ticks_left = _ticks(DRONE_SEC)
			sim.vision.add_drone(side, _centre(cell), sim.std_cells(DRONE_RADIUS))
		&"precision_missile":
			var t: SimUnit = missile_target(sim, side, cell)
			if t != null:
				sim.support_strike(side, t, MISSILE_DAMAGE, MISSILE_PEN, MISSILE_SUP, true, Simulation.cell_center(cell))
				sim.add_blast(side, t.pos, 0.5)
			else:
				var b: int = _standing_bridge(sim, cell)
				if b >= 0:
					sim.damage_bridge(b, MISSILE_DAMAGE * Simulation.DAMAGE_SCALE)
					sim.add_blast(side, Simulation.cell_center(cell), 0.5)
			return null
		&"aps":
			e.ticks_left = _ticks(APS_SEC)
			for u: SimUnit in _own_armor_within(sim, side, cell, APS_RADIUS):
				u.aps_ticks = e.ticks_left
		&"armored_assault":
			e.ticks_left = _ticks(ASSAULT_SEC)
			for u: SimUnit in _own_armor_within(sim, side, cell, ASSAULT_RADIUS):
				u.boost_ticks = e.ticks_left
		&"forced_march":
			e.ticks_left = _ticks(MARCH_SEC)
			for u: SimUnit in own_units_within(sim, side, cell, BUFF_RADIUS):
				u.boost_ticks = maxi(u.boost_ticks, e.ticks_left)
				u.tired_ticks = maxi(u.tired_ticks, _ticks(MARCH_SEC + MARCH_TIRED_SEC))
		&"fire_suppression":
			e.ticks_left = _ticks(RAPID_FIRE_SEC)
			for u: SimUnit in own_units_within(sim, side, cell, BUFF_RADIUS):
				u.rapid_ticks = maxi(u.rapid_ticks, e.ticks_left)
		&"field_mend":
			for u: SimUnit in own_units_within(sim, side, cell, BUFF_RADIUS):
				u.hp = minf(u.max_hp(), u.hp + u.max_hp() * MEND_SHARE)
			return null
		&"call_reserves":
			for c: Array in sim.sides[side].cooldowns:
				c[1] = ceili(c[1] * 0.5)
			return null
		&"field_repair":
			var r: SimUnit = own_armor_near(sim, side, cell)
			if r != null:
				r.hp = minf(r.type.max_hp, r.hp + REPAIR_HP)
			return null
		&"addon_armor":
			var a: SimUnit = own_armor_near(sim, side, cell)
			if a == null:
				return null
			a.shield = ADDON_SHIELD
			e.target_id = a.id
			e.ticks_left = _ticks(ADDON_SEC)
		_:
			return null
	return e


## One tick of a running effect; true once it is over.
static func update(sim: Simulation, e: SupportEffect) -> bool:
	if e.delay > 0:
		e.delay -= 1
		if e.delay > 0:
			return false
		_land(sim, e)
		return true
	if e.card == &"addon_armor":
		var a: SimUnit = sim.unit(e.target_id)
		if a == null or a.shield <= 0.0:
			return true
	e.ticks_left -= 1
	if e.ticks_left > 0:
		return false
	_finish(sim, e)
	return true


## Shells arriving: 砲擊 a circle, 彈幕射擊 a line. Both hit friend and foe
## and wear down bridges.
static func _land(sim: Simulation, e: SupportEffect) -> void:
	var at: Vector2 = _centre(e.cell)
	var power: float = artillery_mult(sim, e.side, at if e.card == &"artillery" else e.at)
	if e.card == &"artillery":
		var r: float = sim.std_cells(ARTILLERY_RADIUS)
		for u: SimUnit in sim.ground_units():
			if (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) <= r:
				sim.support_strike(e.side, u, ARTILLERY_DAMAGE * power, ARTILLERY_PEN, ARTILLERY_SUP * power, false, Simulation.cell_center(e.cell))
		sim.cross_fire.blast(e.side, func(p: Vector2) -> bool: return p.distance_to(at) <= r,
			ARTILLERY_DAMAGE * power, ARTILLERY_PEN, ARTILLERY_SUP * power)
		sim.damage_bridges_near(at, r, ARTILLERY_DAMAGE * Simulation.DAMAGE_SCALE)
		sim.damage_works_near(at, r, ARTILLERY_DAMAGE * Simulation.DAMAGE_SCALE)
		sim.add_blast(e.side, Simulation.cell_center(e.cell), r)
		return
	at = e.at
	var half: float = e.half
	var w: float = sim.std_cells(LINE_HALF_WIDTH)
	# 線狀砲擊 (a skill card) is a heavier 彈幕射擊.
	var dmg: float = (SkillPlay.LINE_DAMAGE if e.card == &"line_barrage" else BARRAGE_DAMAGE) * power
	for u: SimUnit in sim.ground_units():
		if _line_distance(Vector2(u.pos) / Simulation.SUBCELL, at, e.dir, half) <= w:
			sim.support_strike(e.side, u, dmg, BARRAGE_PEN, BARRAGE_SUP * power, false, Simulation.cell_center(e.cell))
	var line_at: Vector2 = at
	var dir: Vector2 = e.dir
	sim.cross_fire.blast(e.side, func(p: Vector2) -> bool: return _line_distance(p, line_at, dir, half) <= w,
		dmg, BARRAGE_PEN, BARRAGE_SUP * power)
	var hit: Dictionary[int, bool] = {}
	for k: int in range(-ceili(half), ceili(half) + 1):
		var p: Vector2 = at + e.dir * clampf(k, -half, half)
		for b: int in sim.bridges_near(p, w):
			hit[b] = true
		if k % 2 == 0:
			sim.add_blast(e.side, Vector2i((p * Simulation.SUBCELL).round()), w)
	for b: int in hit:
		sim.damage_bridge(b, dmg * Simulation.DAMAGE_SCALE)
	var reach: float = half + w + 1.0
	var works: Array[Vector2i] = []
	for y: int in range(floori(at.y - reach), ceili(at.y + reach) + 1):
		for x: int in range(floori(at.x - reach), ceili(at.x + reach) + 1):
			if _line_distance(Vector2(x, y) + Vector2(0.5, 0.5), at, e.dir, half) <= w:
				works.append(Vector2i(x, y))
	sim.damage_works_cells(works, dmg * Simulation.DAMAGE_SCALE)


static func _finish(sim: Simulation, e: SupportEffect) -> void:
	match e.card:
		GeneralSkills.DECRYPT_EFFECT:
			sim.vision.reveal[e.side] = maxi(0, sim.vision.reveal[e.side] - 1)
		&"smoke":
			sim.vision.remove_smoke(_centre(e.cell), sim.std_cells(SMOKE_RADIUS))
		&"drone_recon":
			sim.vision.remove_drone(e.side, _centre(e.cell))
		&"addon_armor":
			var a: SimUnit = sim.unit(e.target_id)
			if a != null:
				a.shield = 0.0


## Damage and suppression multiplier of shells landing at `at` (cells):
## each group whose general raises artillery cards (塞巴斯蒂安・洛克伍德, +15%)
## adds its bonus while one of its recon units sees that spot.
static func artillery_mult(sim: Simulation, side: int, at: Vector2) -> float:
	var a: Army = sim.armies[side]
	if a == null:
		return 1.0
	var m: UnitMods = UnitMods.new()
	for g: int in a.group_count():
		var bonus: float = a.generals[g].side_bonus(UnitMods.Stat.ARTILLERY_CARD)
		if bonus == 0.0:
			continue
		for gu: GroupUnit in a.members(g, sim.group_units()):
			var u: SimUnit = gu as SimUnit
			if u != null and FormationBonus.role_of(u.type) == FormationBonus.Role.RECON and u.on_map() \
					and (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) <= sim.vision.sight_cells(u):
				m.add(UnitMods.Stat.ARTILLERY_CARD, bonus)
				break
	return m.mult(UnitMods.Stat.ARTILLERY_CARD)


## Distance from `p` to the segment of half-length `half` through `at` along `dir`.
static func _line_distance(p: Vector2, at: Vector2, dir: Vector2, half: float) -> float:
	var along: float = clampf((p - at).dot(dir), -half, half)
	return p.distance_to(at + dir * along)


## Middle (cells), direction and half-length of a barrage drawn from `a`
## towards `b`, cut to BARRAGE_MAX_LENGTH. Without a second point (or on the
## same cell) it runs across the line from the side's own spawn to `a`,
## like a front, at full length.
static func barrage_line(sim: Simulation, side: int, a: Vector2i, b: Vector2i) -> Array:
	var from: Vector2 = _centre(a)
	var most: float = sim.std_cells(BARRAGE_MAX_LENGTH)
	if b == Vector2i(-1, -1) or b == a:
		return [from, barrage_dir(sim, side, a), most * 0.5]
	var d: Vector2 = _centre(b) - from
	var length: float = minf(d.length(), most)
	var dir: Vector2 = d.normalized()
	return [from + dir * length * 0.5, dir, length * 0.5]


## The barrage runs across the line from the side's own spawn (or HQ) to the
## target, like a front.
static func barrage_dir(sim: Simulation, side: int, cell: Vector2i) -> Vector2:
	var home: Vector2 = sim.home_centre(side)
	var d: Vector2 = _centre(cell) - home
	if d == Vector2.ZERO:
		return Vector2.RIGHT
	return Vector2(-d.y, d.x).normalized()


## The seen enemy nearest `cell` within PICK_CELLS, buildings included.
static func missile_target(sim: Simulation, side: int, cell: Vector2i) -> SimUnit:
	return _nearest(sim, cell, func(u: SimUnit) -> bool:
		return u.side != side and sim.vision.sees(side, u))


## The side's own armoured unit nearest `cell` within PICK_CELLS.
static func own_armor_near(sim: Simulation, side: int, cell: Vector2i) -> SimUnit:
	return _nearest(sim, cell, func(u: SimUnit) -> bool:
		return u.side == side and u.type.kind == UnitType.Kind.ARMOR and not u.type.structure)


static func _nearest(sim: Simulation, cell: Vector2i, ok: Callable) -> SimUnit:
	var at: Vector2 = _centre(cell)
	var best: SimUnit = null
	var best_d: float = sim.std_cells(PICK_CELLS)
	for u: SimUnit in sim.ground_units():
		if not ok.call(u):
			continue
		var reach: float = 1.5 if u.type.structure else 0.0
		var d: float = (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) - reach
		if d <= best_d:
			best_d = d
			best = u
	return best


## The side's own units on the map within `radius` standard cells of `cell`:
## not buildings, supply trucks or passengers.
static func own_units_within(sim: Simulation, side: int, cell: Vector2i, radius: float) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	var r: float = sim.std_cells(radius)
	for u: SimUnit in sim.ground_units():
		if u.side == side and not u.type.structure and not u.is_convoy() and u.on_map() \
				and (Vector2(u.pos) / Simulation.SUBCELL).distance_to(_centre(cell)) <= r:
			out.append(u)
	return out


static func _own_armor_within(sim: Simulation, side: int, cell: Vector2i, radius: float) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	var r: float = sim.std_cells(radius)
	for u: SimUnit in sim.ground_units():
		if u.side == side and u.type.kind == UnitType.Kind.ARMOR and not u.type.structure \
				and (Vector2(u.pos) / Simulation.SUBCELL).distance_to(_centre(cell)) <= r:
			out.append(u)
	return out


static func _standing_bridge(sim: Simulation, cell: Vector2i) -> int:
	var b: int = sim.bridges.at(cell)
	return b if b >= 0 and not sim.bridges.broken[b] else -1


static func _centre(cell: Vector2i) -> Vector2:
	return Vector2(cell) + Vector2(0.5, 0.5)


static func _ticks(sec: float) -> int:
	return roundi(sec * Simulation.TICK_RATE)
