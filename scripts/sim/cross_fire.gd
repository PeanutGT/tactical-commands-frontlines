class_name CrossFire
extends RefCounted
## Where the soldiers' world meets the match's card units (core_redesign.md
## section 10): squads and vehicles shoot the HQs, buildings and card units
## left (bridge layer, recovery vehicle, aircraft) when nothing of their own
## world is in reach, card units shoot back at soldiers and vehicles, support
## shells land on both, and supply refills ammunition (Peanut 2026-12-21, 3B).
##
## Card units fight at the card scale and soldiers at their own: a shot from
## the soldiers' world loses SoldierRules.CARD_DAMAGE_SCALE on the way to a
## card unit and a card gun gains it on the way back (SoldierWeapon.from_card).

## How often squads and vehicles look for card units to shoot (0.5 s).
const SCAN_TICKS: int = 10
## A support card's shells: blast radius, the share of the card's damage and
## suppression each does (several reach the same spot), how many metres apart
## they fall along a line, how many fall in a circle for each of its square
## metres, and how long the salvo takes.
const SHELL_SPLASH_M: float = 30.0
const SHELL_SHARE: float = 0.5
const SHELL_SUPPRESS: float = 0.4
const SHELL_GAP_M: float = 12.0
const SHELLS_PER_M2: float = 0.0016
const SALVO_TICKS: int = 30
## Misses on a card unit fall this far short of it, metres.
const MISS_SHORT_M: Vector2 = Vector2(22.0, 45.0)
## Anti-armour shots (by penetration) are halved by 主動防護系統 as a card
## unit's are.
const ANTI_ARMOR_PIERCE: int = 8

var _sim: Simulation
## Squad or vehicle id -> the card unit it fires at while nothing of its own
## world is in reach.
var targets: Dictionary[int, int] = {}
## Squad or vehicle id -> the spot (metres) it aims at on that card unit.
var _aims: Dictionary[int, Vector2] = {}
## Card unit guns on the soldiers' scale, by card id (never run out).
var _guns: Dictionary[Weapon, SoldierWeapon] = {}


func _init(sim: Simulation) -> void:
	_sim = sim


## Once a tick, after the soldiers' world has stepped.
func update() -> void:
	var w: SoldierWorld = _sim.soldier_world
	if w == null:
		return
	if not w.rounds.on_card.is_valid():
		w.rounds.on_card = _card_hit
	if _sim.tick % SCAN_TICKS == 0:
		_scan(w)
	for sq: Squad in w.squads:
		_squad_fire(w, sq)
	for v: CombatVehicle in w.vehicles:
		_vehicle_fire(v)
	if _sim.tick % Simulation.TICK_RATE == 0:
		_resupply(w)


# --- Soldiers' world shooting card units ---------------------------------------

func _scan(w: SoldierWorld) -> void:
	targets.clear()
	_aims.clear()
	var enemies: Array[SimUnit] = _sim.ground_units()
	if enemies.is_empty():
		return
	for sq: Squad in w.squads:
		if sq.riding == null and not sq.is_wiped_out() and not sq.in_contact:
			_pick(w, sq.id, sq.side, sq.center, _squad_reach(sq), enemies)
	for v: CombatVehicle in w.vehicles:
		if not v.dead and not v.in_contact and v.reach_m() > 0.0:
			_pick(w, v.id, v.side, v.ground_pos(), v.reach_m() * v.mods.mult(UnitMods.Stat.RANGE), enemies)


func _squad_reach(sq: Squad) -> float:
	var r: float = 0.0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			r = maxf(r, s.weapon.range_m)
	return r * sq.mods.mult(UnitMods.Stat.RANGE)


## Nearest enemy card unit within `reach` of `at` in a clear line.
func _pick(w: SoldierWorld, id: int, side: int, at: Vector2, reach: float, enemies: Array[SimUnit]) -> void:
	var best: SimUnit = null
	var best_at: Vector2 = Vector2.ZERO
	var best_d2: float = reach * reach
	for u: SimUnit in enemies:
		if u.side == side or not _sim.vision.sees(side, u):
			continue
		var p: Vector2 = _aim_at(w, u, at, best_d2)
		if p != Vector2.INF:
			best = u
			best_at = p
			best_d2 = at.distance_squared_to(p)
	if best != null:
		targets[id] = best.id
		_aims[id] = best_at


## Where someone at `at` can hit card unit `u` within the square root of
## `reach2`, or INF. Of an HQ any part of the site will do: the nearest one in
## a clear line, for one part may stand in front of another.
func _aim_at(w: SoldierWorld, u: SimUnit, at: Vector2, reach2: float) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_d2: float = reach2
	for p: Vector2 in _parts_m(u):
		var d2: float = at.distance_squared_to(p)
		if d2 <= best_d2 and w.line_of_sight(at, p):
			best = p
			best_d2 = d2
	return best


func _parts_m(u: SimUnit) -> PackedVector2Array:
	var parts: PackedVector2Array = PackedVector2Array()
	var mpc: float = _sim.map.config.meters_per_cell
	for c: Vector2i in _sim.hq_cells(u):
		parts.append((Vector2(c) + Vector2(0.5, 0.5)) * mpc)
	if parts.is_empty():
		parts.append(_metres(u))
	return parts


func _squad_fire(w: SoldierWorld, sq: Squad) -> void:
	if sq.in_contact or sq.riding != null or not targets.has(sq.id):
		return
	var t: SimUnit = _sim.unit(targets[sq.id])
	if t == null or not t.is_alive():
		return
	var at: Vector2 = _aims[sq.id]
	w.rounds.shooter = sq.id
	for s: Soldier in sq.soldiers:
		if not s.is_ok() or s.shaken or s.mounted or s.role == Soldier.Role.MEDIC or not s.weapon.can_fire():
			continue
		if not w.aims(s, at) or s.cooldown > 0.0:
			continue
		if _shoot_card_unit(s.weapon, sq.mods, s.ground_pos(), SoldierWorld._muzzle(s), s.suppression, sq.side, t, at, sq.fire_scale * GeneralSkills.ambush_mult(sq, _sim.tick)):
			GeneralSkills.fired(sq, _sim.tick)
			s.cooldown = s.weapon.cooldown_sec * (0.75 + 0.5 * _sim.rng.next_float())


func _vehicle_fire(v: CombatVehicle) -> void:
	if v.dead or v.in_contact or not targets.has(v.id):
		return
	var t: SimUnit = _sim.unit(targets[v.id])
	if t == null or not t.is_alive():
		return
	var at: Vector2 = _aims[v.id]
	var w: SoldierWorld = _sim.soldier_world
	w.rounds.shooter = v.id
	if v.weapon != null and v.weapon.can_fire() and w.laid(v, v.weapon, at) and v.cooldown <= 0.0 and _shoot_card_unit(v.weapon, v.mods, v.ground_pos(), Gunnery.CAR_MUZZLE, 0.0, v.side, t, at, v.fire_scale * GeneralSkills.ambush_mult(v, _sim.tick)):
		GeneralSkills.fired(v, _sim.tick)
		v.gun_tick = _sim.tick
		v.cooldown = v.weapon.cooldown_sec * (0.75 + 0.5 * _sim.rng.next_float())
	if v.mg != null and v.mg.can_fire() and w.laid(v, v.mg, at) and v.mg_cooldown <= 0.0 and _shoot_card_unit(v.mg, v.mods, v.ground_pos(), Gunnery.CAR_MUZZLE, 0.0, v.side, t, at, v.fire_scale * GeneralSkills.ambush_mult(v, _sim.tick)):
		GeneralSkills.fired(v, _sim.tick)
		v.mg_cooldown = v.mg.cooldown_sec * (0.75 + 0.5 * _sim.rng.next_float())


## One shot of `w` at card unit `t`; false when it cannot fire at it. Whether
## it is well aimed is settled now, what it does when the round gets there.
func _shoot_card_unit(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, suppression: float, side: int, t: SimUnit, at: Vector2,
		scale: float) -> bool:
	if not w.can_fire():
		return false
	if (t.type.kind == UnitType.Kind.INFANTRY and not w.vs_soldiers) or (t.type.kind != UnitType.Kind.INFANTRY and not w.vs_vehicles):
		return false
	var d: float = from.distance_to(at)
	var p: float = SoldierCombat.hit_chance(w, d, suppression, Soldier.Stance.STAND, 0.0, t.pos != t.prev_pos,
		mods.mult(UnitMods.Stat.RANGE), mods.mult(UnitMods.Stat.ACCURACY))
	if p <= 0.0:
		return false
	w.spend()
	var strike: Array = []
	if _sim.rng.next_float() < p:
		strike = [t.id, w.damage / SoldierRules.CARD_DAMAGE_SCALE * mods.mult(UnitMods.Stat.FIREPOWER) * scale, w.pierce,
			w.suppress / SoldierRules.CARD_DAMAGE_SCALE, w.pierce >= ANTI_ARMOR_PIERCE, from, _sim.soldier_world.rounds.shooter]
	_sim.add_world_shot(side, from, at, not strike.is_empty())
	_sim.soldier_world.rounds.fire_at_card(w, mods, from, muzzle, side, at, strike, lerpf(MISS_SHORT_M.x, MISS_SHORT_M.y, _sim.rng.next_float()), scale)
	return true


func _card_hit(side: int, strike: Array) -> void:
	var t: SimUnit = _sim.unit(strike[0])
	if t != null:
		t.hurt_by = strike[6]
		_sim.world_strike(side, t, strike[1], strike[2], strike[3], strike[4], strike[5])


# --- Card units shooting the soldiers' world -----------------------------------

## While all card units fire (Simulation._fire) nobody moves and nobody comes
## into or out of sight: who each side sees is listed once.
var _open: bool = false
var _seen_squads: Array[Array] = [[], []]
var _seen_vehicles: Array[Array] = [[], []]


func open_fire() -> void:
	if _sim.soldier_world != null:
		_list_seen(_sim.soldier_world)
		_open = true


func cease_fire() -> void:
	_open = false


func _list_seen(w: SoldierWorld) -> void:
	_seen_squads = [[], []]
	_seen_vehicles = [[], []]
	for sq: Squad in w.squads:
		if sq.riding == null and _sim.vision.sees_id(1 - sq.side, sq.id, sq.side):
			_seen_squads[1 - sq.side].append(sq)
	for v: CombatVehicle in w.vehicles:
		if not v.dead and _sim.vision.sees_id(1 - v.side, v.id, v.side):
			_seen_vehicles[1 - v.side].append(v)


## Whether one of `parts` has a clear line to `at`.
static func _clear_to_any(w: SoldierWorld, at: Vector2, parts: PackedVector2Array) -> bool:
	for p: Vector2 in parts:
		if w.line_of_sight(at, p):
			return true
	return false


## Card unit `u` fires its gun at the nearest soldier or vehicle in reach
## and in a clear line; false when there is none.
func card_unit_fire(u: SimUnit) -> bool:
	var w: SoldierWorld = _sim.soldier_world
	if w == null or u.type.weapon == null or u.type.weapon.targets == Weapon.Targets.AIR_ONLY:
		return false
	var gun: SoldierWeapon = _gun(u.type)
	w.rounds.shooter = u.id
	var here: Vector2 = _metres(u)
	var reach: float = gun.range_m * u.mods.mult(UnitMods.Stat.RANGE)
	var r2: float = reach * reach
	var man: Soldier = null
	var best_d2: float = r2
	if not _open:
		_list_seen(w)
	var parts: PackedVector2Array = _parts_m(u)
	if gun.vs_soldiers:
		for sq: Squad in _seen_squads[u.side]:
			if here.distance_to(sq.center) > reach + SoldierRules.COHESION_M:
				continue
			for s: Soldier in sq.soldiers:
				if s.state != Soldier.State.OK or s.mounted:
					continue
				var d2: float = here.distance_squared_to(s.ground_pos())
				if d2 <= best_d2 and _clear_to_any(w, s.ground_pos(), parts):
					man = s
					best_d2 = d2
	var car: CombatVehicle = null
	if gun.vs_vehicles:
		for v: CombatVehicle in _seen_vehicles[u.side]:
			if v.dead:
				continue
			var d2: float = here.distance_squared_to(v.ground_pos())
			if d2 <= best_d2 and _clear_to_any(w, v.ground_pos(), parts):
				car = v
				best_d2 = d2
	if car != null:
		w.shoot_vehicle(gun, u.mods, here, 0.0, car, _card_scale(u))
		_sim.add_world_shot(u.side, here, car.ground_pos(), true)
		return true
	if man != null:
		w.shoot_soldier(gun, u.mods, here, 0.0, u.side, man, _card_scale(u))
		_sim.add_world_shot(u.side, here, man.ground_pos(), true)
		return true
	return false


## A card unit's strength and supply on its shot (its group's firepower
## bonus comes in through its mods).
func _card_scale(u: SimUnit) -> float:
	return u.strength() * (1.0 if _sim.unit_supplied(u) else Simulation.UNSUPPLIED_FIREPOWER)


func _gun(t: UnitType) -> SoldierWeapon:
	if not _guns.has(t.weapon):
		_guns[t.weapon] = SoldierWeapon.from_card(t.weapon)
	return _guns[t.weapon]


# --- Support shells ------------------------------------------------------------

## Shells of `side`'s support card coming down over a circle (cells): on
## soldiers and vehicles, friend and foe. Damage, penetration and
## suppression are the card's.
func shell_circle(side: int, at: Vector2, radius: float, card_damage: float, penetration: int, suppression: float) -> void:
	if _sim.soldier_world == null:
		return
	var r: float = radius * _sim.map.config.meters_per_cell
	var spots: PackedVector2Array = PackedVector2Array()
	for i: int in maxi(1, roundi(PI * r * r * SHELLS_PER_M2)):
		var off: Vector2 = Vector2.ONE
		while off.length_squared() > 1.0:
			off = Vector2(_sim.rng.next_float(), _sim.rng.next_float()) * 2.0 - Vector2.ONE
		spots.append(at * _sim.map.config.meters_per_cell + off * r)
	_shells(side, spots, card_damage, penetration, suppression)


## The same along a line `half` cells to either side of `at`, `width` cells
## to either side of it.
func shell_line(side: int, at: Vector2, dir: Vector2, half: float, width: float, card_damage: float, penetration: int, suppression: float) -> void:
	if _sim.soldier_world == null:
		return
	var mpc: float = _sim.map.config.meters_per_cell
	var n: int = maxi(1, ceili(half * 2.0 * mpc / SHELL_GAP_M))
	var spots: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		var along: float = ((i + _sim.rng.next_float()) / n * 2.0 - 1.0) * half
		var beside: float = (_sim.rng.next_float() * 2.0 - 1.0) * width
		spots.append((at + dir * along + Vector2(-dir.y, dir.x) * beside) * mpc)
	_shells(side, spots, card_damage, penetration, suppression)


## One shell on each spot (metres), one after the other.
func _shells(side: int, spots: PackedVector2Array, card_damage: float, penetration: int, suppression: float) -> void:
	var w: SoldierWeapon = shell(card_damage * SHELL_SHARE, penetration, suppression * SHELL_SUPPRESS, SHELL_SPLASH_M)
	for i: int in spots.size():
		_sim.soldier_world.rounds.fall(w, side, spots[i], _shell_way(side, spots[i]), _shell_after(i, spots.size()))


func _shell_after(i: int, n: int) -> int:
	return roundi(RoundFlight.FALL_SEC * Simulation.TICK_RATE) + SALVO_TICKS * i / n


## Support flies in from its side's home.
func _shell_way(side: int, to_m: Vector2) -> Vector2:
	var way: Vector2 = to_m - _sim.home_centre(side) * _sim.map.config.meters_per_cell
	return way.normalized() if way.length() > 1.0 else Vector2.RIGHT


## A missile card at `to_m`, following `v` when it is aimed at a vehicle.
func missile(side: int, to_m: Vector2, v: CombatVehicle, card_damage: float, penetration: int, suppression: float, splash_m: float) -> void:
	var w: SoldierWeapon = shell(card_damage, penetration, suppression, splash_m)
	if v != null:
		w.flight = SoldierWeapon.Flight.GUIDED
	_sim.soldier_world.rounds.fall(w, side, to_m, _shell_way(side, to_m), 0, v)


## Something at `at_m` blows up on its own, with card damage.
func explode(at_m: Vector2, radius_m: float, card_damage: float, penetration: int, suppression: float) -> void:
	if _sim.soldier_world != null:
		_sim.soldier_world.rounds.explode(shell(card_damage, penetration, suppression, radius_m), at_m)


## A shell with a card's numbers on the soldiers' scale.
static func shell(card_damage: float, penetration: int, suppression: float, splash_m: float) -> SoldierWeapon:
	var w: SoldierWeapon = SoldierWeapon.make(&"support", 1.0, card_damage * Simulation.DAMAGE_SCALE * SoldierRules.CARD_DAMAGE_SCALE,
		1.0, 1.0, 1.0, suppression)
	w.flight = SoldierWeapon.Flight.LOB
	w.pierce = penetration
	w.splash_m = splash_m
	return w


## Suppresses everyone on foot within `radius_m` of `at_m` by `amount`.
func shock(at_m: Vector2, radius_m: float, amount: float) -> void:
	if _sim.soldier_world == null:
		return
	for s: Soldier in _sim.soldier_world.soldiers:
		if s.is_ok() and not s.mounted and s.ground_pos().distance_squared_to(at_m) <= radius_m * radius_m:
			_sim.soldier_world.suppress(s, amount)


# --- Ammunition ----------------------------------------------------------------

## Once a second: squads and vehicles in their side's supply take
## AMMO_REFILL_PER_SEC of a full load; cut off, their shots lose as a card
## unit's do (Simulation.UNSUPPLIED_FIREPOWER). A side that cannot pay its
## upkeep (Simulation.is_broke) hands out no ammunition.
func _resupply(w: SoldierWorld) -> void:
	var broke: Array[bool] = [_sim.is_broke(0), _sim.is_broke(1)]
	for sq: Squad in w.squads:
		if sq.is_wiped_out():
			continue
		var fed: bool = _sim.world_supplied(sq)
		sq.fire_scale = 1.0 if fed else Simulation.UNSUPPLIED_FIREPOWER
		if not fed or broke[sq.side]:
			continue
		for s: Soldier in sq.soldiers:
			if s.is_ok():
				_refill(s.weapon)
	for v: CombatVehicle in w.vehicles:
		if v.dead:
			continue
		var fed: bool = _sim.world_supplied(v)
		v.fire_scale = 1.0 if fed else Simulation.UNSUPPLIED_FIREPOWER
		if fed and not broke[v.side]:
			_refill(v.weapon)
			_refill(v.mg)


static func _refill(w: SoldierWeapon) -> void:
	if w != null and w.max_ammo > 0:
		w.refill(ceili(w.max_ammo * SoldierRules.AMMO_REFILL_PER_SEC))


func _metres(u: SimUnit) -> Vector2:
	return Vector2(u.pos) / Simulation.SUBCELL * _sim.map.config.meters_per_cell
