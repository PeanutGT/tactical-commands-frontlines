class_name Tactics
extends RefCounted
## What squads and vehicles do on their own in a fight, on top of moving,
## shooting and seeking cover (SoldierWorld). Measured on the research
## grounds (CombatLab, docs/combat_ai.md):
##
## - halted squads man the cover facing the enemy before the first shot;
## - a squad with nothing that hurts the tank facing it gets out of its sight;
## - under a general, squads go forward by turns, one half of them shooting
##   from cover while the other moves, and vehicles stop to shoot and follow
##   their infantry instead of driving into the enemy;
## - vehicles that are losing, or cannot see who hits them, back out of sight,
##   front to the threat;
## - men pinned in the open crawl on to cover instead of lying there.
##
## Whatever the player moves himself goes where he says: only units under a
## general stop on the way. SoldierWorld.tactics turns this off per side, to
## compare. Static and deterministic: everything comes from the world's state.

## A shot worth less than this share of a vehicle's health is a waste.
const HURTS_SHARE: float = 0.01
## How far ahead of itself a halted squad expects the enemy.
const EXPECT_M: float = 150.0
## After a fight it keeps looking where the enemy was for this long.
const CALM_SEC: float = 30.0
## How far a squad goes to man cover before, and how often it looks again
## (in squad thinks).
const MAN_COVER_M: float = 30.0
const CALM_RETHINK: int = 40
## How far a defending squad's place moves to stand behind cover, and how far
## from a line the player drew.
const POST_COVER_M: float = 60.0
const LINE_COVER_M: float = 20.0
## How far it goes to get out of a tank's sight.
const HIDE_M: float = 70.0
## It stays out of sight this long once nobody sees the tank any more.
const LIE_LOW_SEC: float = 20.0
## A man on ground with less cover than this lies in the open.
const OPEN: float = 0.2
## One behind this much, against the threat, is safest where he is.
const GOOD_COVER: float = 0.35
## Fire from an enemy it cannot see or reach counts this long.
const UNDER_FIRE_SEC: float = 3.0

## Squads of one general take turns: each half goes this far, or this long.
const TURN_M: float = 40.0
const TURN_SEC: float = 14.0

## A vehicle goes on once its infantry is this much nearer the enemy.
const LEAD_M: float = 25.0
## One without infantry shoots this long, then pushes on this long.
const STAND_SEC: float = 15.0
const PUSH_SEC: float = 5.0

## Fire from this near an enemy in contact comes from that enemy.
const SAME_ENEMY_M: float = 60.0
## Section mates this near react to a shot at one of them.
const WARN_M: float = 120.0
## Below this health, or shot at by anti-armour weapons it cannot see, a
## vehicle backs off, this far at most, stays hidden
## this long, and does not do it again for this long.
const BACK_OFF_HP: float = 0.5
const BACK_OFF_M: float = 100.0
const BACK_OFF_SPEED: float = 0.6
const HIDE_SEC: float = 20.0
const BACK_OFF_EVERY_SEC: float = 40.0


# --- Weapons ---

## Whether a hit of `w` does `v` any harm worth the round, from the side it
## is at.
static func hurts(w: SoldierWeapon, from: Vector2, v: CombatVehicle) -> bool:
	if not w.vs_vehicles:
		return false
	return vehicle_harm(w, from, v) >= HURTS_SHARE * v.max_hp


## Damage of one hit of `w` from `from` on `v` as it stands.
static func vehicle_harm(w: SoldierWeapon, from: Vector2, v: CombatVehicle) -> float:
	var side: Vector2 = (from - v.ground_pos()).normalized()
	var harm: float = SoldierCombat.damage(w, true, SoldierCombat.armor_towards(v.armor, v.facing, side))
	return harm * SoldierCombat.side_damage(v.facing, side) if v.armor >= 0 else harm


static func _led(world: SoldierWorld, e: GroupUnit) -> bool:
	return world.armies[e.side] != null and world.armies[e.side].under_general(e.id)


# --- Squads ---

## Once per squad think, after contacts are known.
static func think_squad(world: SoldierWorld, sq: Squad) -> void:
	sq.overwatch = sq.overwatch and _led(world, sq)
	sq.outgunned = _outgunned(world, sq)
	var calm: bool = sq.alert_until == 0 or world.tick > sq.alert_until + CALM_SEC * SoldierRules.TICK_RATE
	if calm and not sq.moving and not sq.in_contact:
		var far: Vector2 = Vector2(world.map.width, world.map.height) * world.map.config.meters_per_cell - Vector2.ONE
		sq.threat = (sq.anchor + sq.facing * EXPECT_M).clamp(Vector2.ONE, far)


## Facing only vehicles it cannot harm, or under fire from someone it can
## neither see nor reach. Once hidden it stays so for LIE_LOW_SEC.
static func _outgunned(world: SoldierWorld, sq: Squad) -> bool:
	if not sq.in_contact:
		return world.tick < maxi(sq.under_fire_until, sq.lie_low_until)
	if not sq.contact_squads.is_empty():
		return false
	for s: Soldier in sq.soldiers:
		if not s.is_ok() or not s.weapon.can_fire():
			continue
		for v: CombatVehicle in sq.contact_vehicles:
			if hurts(s.weapon, sq.center, v):
				return false
	sq.lie_low_until = world.tick + roundi(LIE_LOW_SEC * SoldierRules.TICK_RATE)
	return true


## Whether `s` lies behind something that stops fire from the threat: a man
## who breaks is safer there than running from it across the open.
static func sheltered(world: SoldierWorld, s: Soldier) -> bool:
	return world.cover_against(s.ground_pos(), s.squad.threat, s.side) >= GOOD_COVER


## Whether most of `sq` is sheltered from an enemy it fights or is shot by.
## Falling back from there would take it into the open under fire.
static func holds_on(world: SoldierWorld, sq: Squad) -> bool:
	if not world.is_alert(sq) or sq.moving or sq.needs_path:
		return false
	var ok: int = 0
	var safe: int = 0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			ok += 1
			safe += 1 if sheltered(world, s) else 0
	return safe * 2 > ok


# --- A general's group in defence ---

## Moves each squad's place in `spots` behind cover close by that faces the
## enemy, once per place (kept in `order`), no two behind the same.
static func dig_in_spots(world: SoldierWorld, order: GroupOrder, elems: Array[GroupUnit], spots: Dictionary[int, Vector2],
		faces: Dictionary[int, Vector2]) -> void:
	var reach: float = LINE_COVER_M if order.is_drawn_line() else POST_COVER_M
	for e: GroupUnit in elems:
		if not (e is Squad):
			continue
		var spot: Vector2 = spots[e.id]
		var had: PackedVector2Array = order.dug_in.get(e.id, PackedVector2Array())
		if had.is_empty() or had[0].distance_to(spot) >= 1.0:
			var taken: PackedVector2Array = PackedVector2Array()
			for id: int in order.dug_in:
				if id != e.id:
					for k: int in range(-2, 3):
						taken.append(order.dug_in[id][1] + Vector2(0.0, k * SoldierRules.SPACING_M))
			var forward: Vector2 = faces.get(e.id, order.forward)
			had = PackedVector2Array([spot, world.cover.best_against(spot, reach, spot + forward * EXPECT_M, taken)])
			order.dug_in[e.id] = had
		spots[e.id] = had[1]


# --- A general's group on the attack ---

## Once a second for a group attacking: squads in contact take turns going
## forward. Without contact, or with a single squad, nobody waits.
static func lead_attack(world: SoldierWorld, order: GroupOrder, elems: Array[GroupUnit]) -> void:
	var fighting: Array[Squad] = []
	for e: GroupUnit in elems:
		if e is Squad:
			var sq: Squad = e
			sq.overwatch = false
			if sq.moving and world.is_alert(sq):
				fighting.append(sq)
	if fighting.size() < 2:
		return
	var went: float = 0.0
	var half: int = order.turn_half
	for i: int in fighting.size():
		if i % 2 == half:
			went = maxf(went, fighting[i].anchor.distance_to(fighting[i].turn_from))
	if went >= TURN_M or world.tick - order.turn_tick >= TURN_SEC * SoldierRules.TICK_RATE:
		half = 1 - half
		order.turn_half = half
		order.turn_tick = world.tick
		for sq: Squad in fighting:
			sq.turn_from = sq.anchor
	for i: int in fighting.size():
		fighting[i].overwatch = i % 2 != half


## Nobody waits for anybody (any order but an attack).
static func release(elems: Array[GroupUnit]) -> void:
	for e: GroupUnit in elems:
		e.overwatch = false


# --- Vehicles ---

## Once a second: `v` of a group attacking stops while it has something to
## shoot and its infantry (`squads`) is not ahead of it.
static func lead_vehicle(world: SoldierWorld, v: CombatVehicle, squads: Array[Squad]) -> void:
	var enemy: Vector2 = _nearest_to_shoot(v)
	if not v.moving or enemy == Vector2.INF:
		v.overwatch = false
		v.stand_since = world.tick
		return
	var mine: float = v.ground_pos().distance_to(enemy)
	var with_infantry: bool = false
	var ahead: bool = false
	for sq: Squad in squads:
		if sq.riding == null and not sq.is_wiped_out():
			with_infantry = true
			ahead = ahead or sq.center.distance_to(enemy) + LEAD_M < mine
	if with_infantry:
		v.overwatch = not ahead
		return
	var t: float = float(world.tick - v.stand_since) / SoldierRules.TICK_RATE
	v.overwatch = fmod(t, STAND_SEC + PUSH_SEC) < STAND_SEC


## The nearest enemy in contact one of `v`'s guns can harm, or INF.
static func _nearest_to_shoot(v: CombatVehicle) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_d2: float = INF
	var here: Vector2 = v.ground_pos()
	for g: SoldierWeapon in [v.weapon, v.mg]:
		if g == null or not g.can_fire():
			continue
		if g.vs_soldiers:
			for o: Squad in v.contact_squads:
				var d2: float = here.distance_squared_to(o.center)
				if d2 < best_d2 and not o.is_wiped_out():
					best_d2 = d2
					best = o.center
		for o: CombatVehicle in v.contact_vehicles:
			var d2: float = here.distance_squared_to(o.ground_pos())
			if d2 < best_d2 and not o.dead and hurts(g, here, o):
				best_d2 = d2
				best = o.ground_pos()
	return best


## Once per vehicle think: one that was hit by anti-armour fire and is
## losing, or does not see the shooter, backs out of the shooter's sight. Under the player's own move
## order it drives on.
static func think_vehicle(world: SoldierWorld, v: CombatVehicle) -> void:
	v.overwatch = v.overwatch and _led(world, v)
	if v.reversing and not v.moving and not v.needs_path:
		v.reversing = false
	if world.tick >= v.face_until or world.tick < v.back_off_next or v.reversing:
		return
	if v.strength() >= BACK_OFF_HP and _sees_threat(v):
		return
	if (v.moving or v.needs_path) and not _led(world, v):
		return
	var to: Vector2 = hidden_spot(world, v)
	if to == Vector2.INF:
		return
	v.back_off_next = world.tick + roundi(BACK_OFF_EVERY_SEC * SoldierRules.TICK_RATE)
	v.hide_until = world.tick + roundi(HIDE_SEC * SoldierRules.TICK_RATE)
	world.order_vehicle_move(v, to)
	v.reversing = true


## Whether `v` is in contact with whoever fired at it last.
static func _sees_threat(v: CombatVehicle) -> bool:
	for o: Squad in v.contact_squads:
		if o.center.distance_to(v.threat) <= SAME_ENEMY_M:
			return true
	for o: CombatVehicle in v.contact_vehicles:
		if o.ground_pos().distance_to(v.threat) <= SAME_ENEMY_M:
			return true
	return false


## `v` was shot at from `from` with something made for armour: its whole
## section turns to face that way and may back off.
static func warn_section(world: SoldierWorld, v: CombatVehicle, from: Vector2, until: int) -> void:
	for o: CombatVehicle in world.vehicles:
		if o != v and not o.dead and o.section_key() == v.section_key() and world.tick >= o.face_until \
				and o.ground_pos().distance_to(v.ground_pos()) <= WARN_M:
			o.threat = from
			o.face_until = until


## The nearest place `v` can back straight to that `v.threat` cannot see, or
## INF: never towards the threat.
static func hidden_spot(world: SoldierWorld, v: CombatVehicle) -> Vector2:
	var map: GameMap = world.map
	var mpc: float = map.config.meters_per_cell
	var at: Vector2 = v.ground_pos()
	var away: Vector2 = (at - v.threat).normalized()
	var here: Vector2i = map.cell_of_m(at)
	for off: Vector2i in Simulation.slot_offsets(ceili(BACK_OFF_M * BACK_OFF_M * PI / (mpc * mpc))):
		var c: Vector2i = here + off
		if off == Vector2i.ZERO or not map.in_bounds(c) or Vector2(off).normalized().dot(away) < 0.0:
			continue
		var p: Vector2 = (Vector2(c) + Vector2(0.5, 0.5)) * mpc
		if Movement.passable(map, c, true) and not world.line_of_sight(v.threat, p) and Traffic.line_ok(map, at, p, true):
			return p
	return Vector2.INF
