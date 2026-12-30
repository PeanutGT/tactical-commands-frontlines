class_name Support
extends RefCounted
## What each skill card does (SkillPlay has 攔阻砲擊, 緊急撤退 and 空降增援).
## Distances are standard
## cells (20 m) and scale with the map; damage takes the pacing ×0.7 in
## Simulation.support_strike. Durations and penetration/suppression
## are starting values (raised with the costs on 2026-12-27); LINE_HALF_WIDTH and the pick distances are
## invented starting values.

const SMOKE_RADIUS: float = 4.0
const SMOKE_SEC: float = 35.0
const ARTILLERY_RADIUS: float = 4.0
const ARTILLERY_DAMAGE: float = 200.0
const ARTILLERY_PEN: int = 8
const ARTILLERY_SUP: float = 90.0
const DRONE_RADIUS: float = 16.0
const DRONE_SEC: float = 40.0
const MISSILE_DAMAGE: float = 500.0
## On a building (aimed at one, with no enemy near the spot).
const MISSILE_VS_BUILDING: float = 2.5
const MISSILE_PEN: int = 24
const MISSILE_SUP: float = 40.0
## Blast of a missile, metres.
const MISSILE_SPLASH_M: float = 14.0
const APS_RADIUS: float = 10.0
const APS_SEC: float = 20.0
## Anti-armour hits on a protected vehicle do this share of their damage.
const APS_TAKEN: float = 0.25
## Longest barrage line (200 m); the player draws it between two points.
const BARRAGE_MAX_LENGTH: float = 10.0
## Units this far either side of the barrage line are hit (30 m wide).
const LINE_HALF_WIDTH: float = 0.75
const BARRAGE_DAMAGE: float = 150.0
const BARRAGE_PEN: int = 6
const BARRAGE_SUP: float = 90.0
const ASSAULT_RADIUS: float = 10.0
const ASSAULT_SEC: float = 20.0
## 裝甲突擊, 強行軍 and 緊急撤退.
const ASSAULT_SPEED: float = 1.7
const REPAIR_HP: float = 700.0
const ADDON_SHIELD: float = 450.0
const ADDON_SEC: float = 45.0
## A unit-targeted card picks the unit nearest the drop within this many cells.
const PICK_CELLS: float = 2.0
## The buffs reach the side's own units within this (200 m).
const BUFF_RADIUS: float = 10.0
## 強行軍: faster (ASSAULT_SPEED) for MARCH_SEC, then no organization
## recovery for MARCH_TIRED_SEC.
const MARCH_SEC: float = 20.0
const MARCH_TIRED_SEC: float = 5.0
## 火力壓制: fire rate for RAPID_FIRE_SEC.
const RAPID_FIRE_RATE: float = 1.6
const RAPID_FIRE_SEC: float = 20.0
## 戰地整補: back this share of full strength (HP).
const MEND_SHARE: float = 0.35


## Whether `card` may be dropped on `cell` by `side` right now.
static func can_aim(sim: Simulation, side: int, card: StringName, cell: Vector2i) -> bool:
	if not sim.map.in_bounds(cell):
		return false
	match Card.aim(card):
		Card.Aim.SEEN:
			return sim.vision.cell_visible(side, cell) \
				and (card != &"airborne_reinforce" or SkillPlay.airborne_cells(sim, cell).size() == SkillPlay.AIRBORNE_SQUADS)
		Card.Aim.OWN_POINT:
			var p: int = sim.near_own_point(side, cell)
			return p >= 0 and not sim.points.under_attack(p, side) and Movement.passable(sim.map, cell, true)
		Card.Aim.ENEMY:
			return missile_target(sim, side, cell) != null or world_missile_target(sim, side, cell) != null \
				or _standing_bridge(sim, cell) >= 0 or _standing_building(sim, cell)
		Card.Aim.OWN_ARMOR:
			return own_armor_near(sim, side, cell) != null or own_section_near(sim, side, cell) != null
		Card.Aim.OWN_UNITS:
			return not own_units_within(sim, side, cell, BUFF_RADIUS).is_empty() \
				or not world_within(sim, side, cell, BUFF_RADIUS, false).is_empty()
		Card.Aim.OWN_GROUP:
			return SkillPlay.group_at(sim, side, cell) != Army.IDLE
		Card.Aim.TRAINING:
			return sim.trainings.any(func(t: Training) -> bool: return t.side == side)
	return true


## Plays `card`: aims it and starts its wait (Card.WAIT_SEC); `begin` does
## the rest once that is over. 彈幕射擊 runs from `cell` towards `cell2` (see
## barrage_line). A card on one unit or group keeps to it wherever it goes; a
## card on an area reaches whoever is there when it begins.
static func play(sim: Simulation, side: int, card: StringName, cell: Vector2i, cell2: Vector2i = Vector2i(-1, -1)) -> SupportEffect:
	var e: SupportEffect = SupportEffect.new()
	e.card = card
	e.side = side
	e.cell = cell
	e.delay = _ticks(Card.wait_sec(card))
	match card:
		&"barrage":
			var line: Array = barrage_line(sim, side, cell, cell2)
			e.at = line[0]
			e.dir = line[1]
			e.half = line[2]
		&"line_barrage":
			SkillPlay.aim_line(sim, e)
		&"emergency_withdraw":
			e.group = SkillPlay.group_at(sim, side, cell)
		&"precision_missile":
			var t: SimUnit = missile_target(sim, side, cell)
			var wt: GroupUnit = world_missile_target(sim, side, cell)
			if wt != null and (t == null or sim.world_cells(wt).distance_to(_centre(cell))
					< (Vector2(t.pos) / Simulation.SUBCELL).distance_to(_centre(cell))):
				e.unit_id = wt.id
			elif t != null:
				e.unit_id = t.id
		&"field_repair", &"addon_armor":
			var a: SimUnit = own_armor_near(sim, side, cell)
			if a != null:
				e.unit_id = a.id
			else:
				var v: CombatVehicle = own_section_near(sim, side, cell)
				e.section = v.section if v != null else 0
	return e


## The wait is over: the effect begins. True when it is over at once.
static func begin(sim: Simulation, e: SupportEffect) -> bool:
	var side: int = e.side
	var cell: Vector2i = e.cell
	match e.card:
		&"smoke":
			e.ticks_left = _ticks(SMOKE_SEC)
			sim.vision.add_smoke(_centre(cell), sim.std_cells(SMOKE_RADIUS))
		&"artillery", &"barrage", &"line_barrage":
			_land(sim, e)
			return true
		&"emergency_withdraw":
			if sim.armies[side] != null and sim.armies[side].valid_group(e.group):
				SkillPlay.withdraw(sim, side, e.group)
			return true
		&"airborne_reinforce":
			SkillPlay.drop_squads(sim, side, cell)
			return true
		&"drone_recon":
			e.ticks_left = _ticks(DRONE_SEC)
			sim.vision.add_drone(side, _centre(cell), sim.std_cells(DRONE_RADIUS))
		&"precision_missile":
			_missile(sim, e)
			return true
		&"aps":
			e.ticks_left = _ticks(APS_SEC)
			for u: SimUnit in _own_armor_within(sim, side, cell, APS_RADIUS):
				u.aps_ticks = e.ticks_left
			for w: GroupUnit in world_within(sim, side, cell, APS_RADIUS, true):
				w.aps_until = sim.tick + e.ticks_left
		&"armored_assault":
			e.ticks_left = _ticks(ASSAULT_SEC)
			for u: SimUnit in _own_armor_within(sim, side, cell, ASSAULT_RADIUS):
				u.boost_ticks = e.ticks_left
			for w: GroupUnit in world_within(sim, side, cell, ASSAULT_RADIUS, true):
				w.boost_until = sim.tick + e.ticks_left
		&"forced_march":
			e.ticks_left = _ticks(MARCH_SEC)
			for u: SimUnit in own_units_within(sim, side, cell, BUFF_RADIUS):
				u.boost_ticks = maxi(u.boost_ticks, e.ticks_left)
				u.tired_ticks = maxi(u.tired_ticks, _ticks(MARCH_SEC + MARCH_TIRED_SEC))
			for w: GroupUnit in world_within(sim, side, cell, BUFF_RADIUS, false):
				w.boost_until = maxi(w.boost_until, sim.tick + e.ticks_left)
				w.tired_until = maxi(w.tired_until, w.boost_until + _ticks(MARCH_TIRED_SEC))
		&"fire_suppression":
			e.ticks_left = _ticks(RAPID_FIRE_SEC)
			for u: SimUnit in own_units_within(sim, side, cell, BUFF_RADIUS):
				u.rapid_ticks = maxi(u.rapid_ticks, e.ticks_left)
			for w: GroupUnit in world_within(sim, side, cell, BUFF_RADIUS, false):
				w.rapid_until = maxi(w.rapid_until, sim.tick + e.ticks_left)
		&"field_mend":
			for u: SimUnit in own_units_within(sim, side, cell, BUFF_RADIUS):
				u.hp = minf(u.max_hp(), u.hp + u.max_hp() * MEND_SHARE)
			for w: GroupUnit in world_within(sim, side, cell, BUFF_RADIUS, false):
				if w is Squad:
					mend_squad(sim.soldier_world, w as Squad)
				else:
					mend_vehicle(w as CombatVehicle, sim.tick)
			return true
		&"call_reserves":
			for t: Training in sim.trainings:
				if t.side == side:
					t.ticks_left = 1
			return true
		&"field_repair":
			var r: SimUnit = sim.unit(e.unit_id)
			if r != null:
				r.hp = minf(r.type.max_hp, r.hp + REPAIR_HP)
			for v: CombatVehicle in _section_of(sim, e.section):
				v.hp = minf(v.max_hp, v.hp + _per_vehicle(v, REPAIR_HP))
				v.mended_tick = sim.tick
			return true
		&"addon_armor":
			var a: SimUnit = sim.unit(e.unit_id)
			var sec: Array[CombatVehicle] = _section_of(sim, e.section)
			if a == null and sec.is_empty():
				return true
			if a != null:
				a.shield = ADDON_SHIELD
				e.target_id = a.id
			else:
				for v: CombatVehicle in sec:
					v.shield = _per_vehicle(v, ADDON_SHIELD)
				e.target_id = e.section
			e.ticks_left = _ticks(ADDON_SEC)
		_:
			return true
	return false


## One tick of an effect in play; true once it is over.
static func update(sim: Simulation, e: SupportEffect) -> bool:
	if e.delay > 0:
		if e.card == &"precision_missile":
			_follow(sim, e)
		e.delay -= 1
		return e.delay == 0 and begin(sim, e)
	if e.card == &"addon_armor" and sim.unit(e.target_id) != null:
		var a: SimUnit = sim.unit(e.target_id)
		if a.shield <= 0.0:
			return true
	elif e.card == &"addon_armor" and sim.soldier_world != null \
			and not sim.soldier_world.section(e.target_id).any(func(v: CombatVehicle) -> bool: return not v.dead and v.shield > 0.0):
		return true
	e.ticks_left -= 1
	if e.ticks_left > 0:
		return false
	_finish(sim, e)
	return true


## The enemy unit a missile is locked on: a card unit, squad or vehicle its
## side still sees; null once that is dead or out of sight.
static func _locked(sim: Simulation, e: SupportEffect) -> GroupUnit:
	if e.unit_id == 0:
		return null
	var t: SimUnit = sim.unit(e.unit_id)
	if t != null:
		return t if t.is_alive() and sim.vision.sees(e.side, t) else null
	var w: GroupUnit = sim.soldier_world.group_unit(e.unit_id) if sim.soldier_world != null else null
	if w == null or not sim.vision.sees_id(e.side, w.id, w.side) or (w is CombatVehicle and (w as CombatVehicle).dead):
		return null
	return null if w is Squad and (w as Squad).riding != null else w


## Keeps the missile's aim on its target while that is seen.
static func _follow(sim: Simulation, e: SupportEffect) -> void:
	var t: GroupUnit = _locked(sim, e)
	if t is SimUnit:
		e.cell = (t as SimUnit).cell()
	elif t != null:
		e.cell = Vector2i(sim.world_cells(t).floor())


## 精準飛彈 comes down: on its target, or where that was last seen, or on the
## bridge or building it was aimed at.
static func _missile(sim: Simulation, e: SupportEffect) -> void:
	var t: GroupUnit = _locked(sim, e)
	if t is SimUnit:
		var u: SimUnit = t as SimUnit
		sim.support_strike(e.side, u, MISSILE_DAMAGE, MISSILE_PEN, MISSILE_SUP, true, Simulation.cell_center(e.cell))
		sim.add_blast(e.side, u.pos, 0.5)
	elif t != null:
		_world_missile(sim, e.side, t)
	elif e.unit_id != 0:
		sim.add_blast(e.side, Simulation.cell_center(e.cell), 0.5, true)
		if sim.soldier_world != null:
			sim.cross_fire.missile(e.side, _centre(e.cell) * sim.map.config.meters_per_cell, null,
				MISSILE_DAMAGE, MISSILE_PEN, MISSILE_SUP, MISSILE_SPLASH_M)
	else:
		var b: int = _standing_bridge(sim, e.cell)
		if b >= 0:
			sim.damage_bridge(b, MISSILE_DAMAGE * Simulation.DAMAGE_SCALE)
		elif _standing_building(sim, e.cell):
			sim.scenery.damage_cell(e.cell, MISSILE_DAMAGE * Simulation.DAMAGE_SCALE * MISSILE_VS_BUILDING)
		sim.add_blast(e.side, Simulation.cell_center(e.cell), 0.5)


## Shells arriving: 砲擊 a circle, 彈幕射擊 a line. Both hit friend and foe
## and wear down bridges. Card units, bridges, works and scenery take the
## card's damage at once; soldiers and vehicles meet the single shells of the
## salvo that begins now (CrossFire).
static func _land(sim: Simulation, e: SupportEffect) -> void:
	var at: Vector2 = _centre(e.cell)
	var power: float = artillery_mult(sim, e.side, at if e.card == &"artillery" else e.at)
	if e.card == &"artillery":
		var r: float = sim.std_cells(ARTILLERY_RADIUS)
		for u: SimUnit in sim.ground_units():
			if sim.cells_to(u, at) <= r:
				sim.support_strike(e.side, u, ARTILLERY_DAMAGE * power, ARTILLERY_PEN, ARTILLERY_SUP * power, false, Simulation.cell_center(e.cell))
		sim.cross_fire.shell_circle(e.side, at, r, ARTILLERY_DAMAGE * power, ARTILLERY_PEN, ARTILLERY_SUP * power)
		sim.damage_bridges_near(at, r, ARTILLERY_DAMAGE * Simulation.DAMAGE_SCALE)
		sim.damage_works_near(at, r, ARTILLERY_DAMAGE * Simulation.DAMAGE_SCALE)
		sim.damage_scenery_near(at, r, ARTILLERY_DAMAGE * power * Simulation.DAMAGE_SCALE)
		sim.add_blast(e.side, Simulation.cell_center(e.cell), r, true)
		return
	at = e.at
	var half: float = e.half
	var w: float = sim.std_cells(LINE_HALF_WIDTH)
	# 攔阻砲擊 is a longer, heavier 彈幕射擊.
	var dmg: float = (SkillPlay.LINE_DAMAGE if e.card == &"line_barrage" else BARRAGE_DAMAGE) * power
	for u: SimUnit in sim.ground_units():
		var near: float = _line_distance(Vector2(u.pos) / Simulation.SUBCELL, at, e.dir, half)
		for c: Vector2i in sim.hq_cells(u):
			near = minf(near, _line_distance(Vector2(c) + Vector2(0.5, 0.5), at, e.dir, half))
		if near <= w:
			sim.support_strike(e.side, u, dmg, BARRAGE_PEN, BARRAGE_SUP * power, false, Simulation.cell_center(e.cell))
	var line_at: Vector2 = at
	var dir: Vector2 = e.dir
	sim.cross_fire.shell_line(e.side, at, dir, half, w, dmg, BARRAGE_PEN, BARRAGE_SUP * power)
	var hit: Dictionary[int, bool] = {}
	for k: int in range(-ceili(half), ceili(half) + 1):
		var p: Vector2 = at + e.dir * clampf(k, -half, half)
		for b: int in sim.bridges_near(p, w):
			hit[b] = true
		if k % 2 == 0:
			sim.add_blast(e.side, Vector2i((p * Simulation.SUBCELL).round()), w, true)
	for b: int in hit:
		sim.damage_bridge(b, dmg * Simulation.DAMAGE_SCALE)
	var reach: float = half + w + 1.0
	var works: Array[Vector2i] = []
	for y: int in range(floori(at.y - reach), ceili(at.y + reach) + 1):
		for x: int in range(floori(at.x - reach), ceili(at.x + reach) + 1):
			if _line_distance(Vector2(x, y) + Vector2(0.5, 0.5), at, e.dir, half) <= w:
				works.append(Vector2i(x, y))
	sim.damage_works_cells(works, dmg * Simulation.DAMAGE_SCALE)
	var mpc: float = sim.map.config.meters_per_cell
	sim.scenery.strike(Rect2((at - Vector2.ONE * reach) * mpc, Vector2.ONE * reach * 2.0 * mpc),
		func(p: Vector2) -> float: return (_line_distance(p / mpc, line_at, dir, half) - w) * mpc, dmg * Simulation.DAMAGE_SCALE)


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
			elif sim.soldier_world != null:
				for v: CombatVehicle in sim.soldier_world.section(e.target_id):
					v.shield = 0.0


## Damage and suppression multiplier of shells landing at `at` (cells):
## a general who raises artillery cards (塞巴斯蒂安・洛克伍德, +15%) adds his
## bonus while one of the side's recon units sees that spot.
static func artillery_mult(sim: Simulation, side: int, at: Vector2) -> float:
	var a: Army = sim.armies[side]
	if a == null:
		return 1.0
	var bonus: float = 0.0
	for gen: General in a.generals:
		bonus += gen.side_bonus(UnitMods.Stat.ARTILLERY_CARD)
	if bonus == 0.0:
		return 1.0
	for u: SimUnit in sim.units:
		if a.eligible(u) and FormationBonus.role_of(u.type) == FormationBonus.Role.RECON and u.on_map() \
				and (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) <= sim.vision.sight_cells(u):
			return 1.0 + bonus
	if sim.soldier_world != null:
		var mpc: float = sim.map.config.meters_per_cell
		for eye: Vision.Eye in sim.recon_eyes(side):
			if eye.pos.distance_to(at) <= eye.sight:
				return 1.0 + bonus
	return 1.0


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
		var d: float = sim.cells_to(u, at) - reach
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


# --- Squads and vehicles ------------------------------------------------------

## The side's own squads (not riding) and vehicles within `radius` standard
## cells of `cell`; only vehicles of armour cards with `armor_only`.
static func world_within(sim: Simulation, side: int, cell: Vector2i, radius: float, armor_only: bool) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	if sim.soldier_world == null:
		return out
	var r: float = sim.std_cells(radius)
	var at: Vector2 = _centre(cell)
	if not armor_only:
		for sq: Squad in sim.squads_of(side):
			if sq.riding == null and sim.world_cells(sq).distance_to(at) <= r:
				out.append(sq)
	for v: CombatVehicle in sim.vehicles_of(side):
		if (not armor_only or v.type.kind == UnitType.Kind.ARMOR) and sim.world_cells(v).distance_to(at) <= r:
			out.append(v)
	return out


## The enemy squad or vehicle `side` sees nearest `cell` within PICK_CELLS.
static func world_missile_target(sim: Simulation, side: int, cell: Vector2i) -> GroupUnit:
	if sim.soldier_world == null:
		return null
	var at: Vector2 = _centre(cell)
	var best: GroupUnit = null
	var best_d: float = sim.std_cells(PICK_CELLS)
	var foes: Array[GroupUnit] = []
	foes.append_array(sim.squads_of(1 - side))
	foes.append_array(sim.vehicles_of(1 - side))
	for e: GroupUnit in foes:
		if e is Squad and (e as Squad).riding != null:
			continue
		var d: float = sim.world_cells(e).distance_to(at)
		if d <= best_d and sim.vision.sees_id(side, e.id, e.side):
			best_d = d
			best = e
	return best


## The missile on a vehicle (its armour against the missile's penetration,
## halved by 主動防護) or into a squad (a small blast where it stood). It
## takes RoundFlight.FALL_SEC to come down.
static func _world_missile(sim: Simulation, side: int, t: GroupUnit) -> void:
	var at: Vector2 = sim.world_cells(t)
	sim.add_blast(side, Vector2i((at * Simulation.SUBCELL).round()), 0.5, true)
	if t is CombatVehicle:
		var v: CombatVehicle = t
		sim.cross_fire.missile(side, v.ground_pos(), v, MISSILE_DAMAGE, MISSILE_PEN, MISSILE_SUP, MISSILE_SPLASH_M)
		return
	sim.cross_fire.missile(side, (t as Squad).center, null, MISSILE_DAMAGE, MISSILE_PEN, MISSILE_SUP, MISSILE_SPLASH_M)


## The section (first vehicle) of the side's own armour nearest `cell`
## within PICK_CELLS, or null.
static func own_section_near(sim: Simulation, side: int, cell: Vector2i) -> CombatVehicle:
	var at: Vector2 = _centre(cell)
	var best: CombatVehicle = null
	var best_d: float = sim.std_cells(PICK_CELLS)
	for v: CombatVehicle in sim.vehicles_of(side) if sim.soldier_world != null else []:
		var d: float = sim.world_cells(v).distance_to(at)
		if v.type.kind == UnitType.Kind.ARMOR and d <= best_d:
			best_d = d
			best = v
	return best


## The vehicles of section `id` still going; none for 0.
static func _section_of(sim: Simulation, id: int) -> Array[CombatVehicle]:
	var out: Array[CombatVehicle] = []
	if id == 0 or sim.soldier_world == null:
		return out
	for o: CombatVehicle in sim.soldier_world.section(id):
		if not o.dead:
			out.append(o)
	return out


## A card-unit amount of health (repair, add-on armour) for one of the
## card's vehicles.
static func _per_vehicle(v: CombatVehicle, card_amount: float) -> float:
	return card_amount * SoldierRules.CARD_DAMAGE_SCALE / maxi(1, v.type.figures)


## 戰地整補 and 空投補給 on a squad: up to `share` of its men (at least one)
## who are down come back, the wounded before the dead (Peanut, 2026-12-27),
## and the rest heal `share` of their health.
static func mend_squad(w: SoldierWorld, sq: Squad, share: float = MEND_SHARE) -> void:
	var up: int = maxi(1, roundi(sq.soldiers.size() * share))
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			s.hp = minf(s.max_hp(), s.hp + s.max_hp() * share)
	for state: Soldier.State in [Soldier.State.WOUNDED, Soldier.State.DEAD]:
		for s: Soldier in sq.soldiers:
			if s.state == state and up > 0:
				if state == Soldier.State.DEAD:
					w.replace(s)
				else:
					w.revive(s, s.max_hp() * share)
				up -= 1
	sq.mended_tick = w.tick


## The same on a vehicle: `share` of its full health back.
static func mend_vehicle(v: CombatVehicle, tick: int, share: float = MEND_SHARE) -> void:
	v.hp = minf(v.max_hp, v.hp + v.max_hp * share)
	v.mended_tick = tick


static func _standing_bridge(sim: Simulation, cell: Vector2i) -> int:
	var b: int = sim.bridges.at(cell)
	return b if b >= 0 and not sim.bridges.broken[b] else -1


static func _standing_building(sim: Simulation, cell: Vector2i) -> bool:
	return sim.map.terrain_at(cell) == Terrain.Type.BUILDING


static func _centre(cell: Vector2i) -> Vector2:
	return Vector2(cell) + Vector2(0.5, 0.5)


static func _ticks(sec: float) -> int:
	return roundi(sec * Simulation.TICK_RATE)
