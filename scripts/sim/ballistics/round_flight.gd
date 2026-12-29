class_name RoundFlight
extends RefCounted
## Everything SoldierWorld's guns send through the air. Own code rather than
## Godot's physics: that lives in the scene, does not repeat from a seed and
## has no notion of cover, armour or the map's grid.
##
## Two models, because there are many more bullets than shells:
##
## - a bullet's path is worked out once, when it is fired: the lane to the
##   target (what stands in it and how much of the target that hides), where
##   the round passes him, and who or what is behind if it misses. What it
##   does happens when it gets there.
## - shells, rockets and missiles fly tick by tick (Round) and hit whatever
##   is in their way at that moment: ground, houses, trees, cover objects,
##   vehicles. Shells and rockets burst: fragments thin out with distance,
##   and men lying down or behind cover catch fewer.
##
## Everybody keeps out of his own side's lines of fire, so rounds pass
## friends by (nothing in the game lets a player clear a lane).
##
## SHORTCUT: elevation is one flat height per map cell, so ground no higher
## than either end of an aimed shot is taken to follow the line of sight, as
## SoldierWorld.line_of_sight does; give the map real slopes to drop that.

const GRAVITY: float = 9.81
const BULLET_MPS: float = 800.0
## Share of its speed a bullet loses to the air each metre.
const BULLET_DRAG: float = 0.0008
## By SoldierWeapon.Flight, for the rounds that fly tick by tick. Rockets
## and missiles are slower than life for the short ranges of the map.
const SPEED: Dictionary[SoldierWeapon.Flight, float] = {SoldierWeapon.Flight.SHELL: 900.0, SoldierWeapon.Flight.ROCKET: 200.0,
	SoldierWeapon.Flight.GUIDED: 130.0}
## A lobbed shell is in the air this long, plus a second for so many metres.
const LOB_SEC: float = 2.2
const LOB_MPS: float = 300.0
## A missile climbs this share of the distance, at most this high.
const CLIMB: float = 0.2
const CLIMB_MAX_M: float = 45.0
const LIFE_SEC: float = 20.0

const BUILDING_M: float = 8.0
const TREE_M: float = 12.0
## Height of each CoverObject.Kind, whole and broken, and the share of
## bullets it stops. Those that stop most hide a man as well.
const HEIGHT: Array[float] = [1.1, 2.5, 1.6, 0.0, 1.1, 1.6, 0.7, 1.2, 1.5, 1.2, 2.0, 1.6]
const HEIGHT_BROKEN: Array[float] = [0.4, 1.2, 0.0, 0.0, 0.4, 1.6, 0.0, 0.0, 0.3, 0.0, 0.0, 1.0]
const STOPS: Array[float] = [1.0, 1.0, 0.3, 1.0, 1.0, 1.0, 1.0, 0.1, 0.8, 0.7, 0.8, 0.8]
const HARD: float = 0.6
## Woods, felled trees and rubble stop this share of what comes to a man in
## them; a shell bursts in the trees this often per 10 m.
const WOODS_STOP: float = 0.35
const FELLED_STOP: float = 0.2
const RUBBLE_STOP: float = 0.25
const SHELL_IN_TREES: float = 0.08
## A shooter leans round whatever is this close to him.
const LEAN_M: float = 6.0
## Rounds passing within this of a man suppress him, by half at the edge.
const NEAR_MISS_M: float = 6.0
## Behind cover the near misses alone never pin a man: he ducks, but fights
## on (SoldierRules.PINNED_AT is 70).
const DUCKED_MAX: float = 60.0
## How far behind the target a bullet can still hit someone.
const BEYOND_M: float = 55.0
const BULLET_ENDS_M: float = 160.0

## Blast of a tank's high-explosive shell: metres per point of damage.
const HE_M: float = 0.032
## Fragments that hit a standing man at the edge of a blast on average; the
## share of the damage each does; and how near the blast itself is deadly.
const FRAGMENTS: float = 0.34
const FRAGMENT_DAMAGE: float = 0.3
const CORE: float = 0.15
const FRAGMENT_STANCE: Array[float] = [1.0, 0.75, 0.35]
## Cover (0..1) keeps this many times its value of the fragments off.
const FRAGMENT_COVER: float = 1.5
const BLAST_NEAR: float = 1.5
## Glancing off, a shell keeps this share of its speed.
const BOUNCE_SPEED: float = 0.55

## A support card's shell comes in this long before it lands, from so far
## back and so high.
const FALL_SEC: float = 0.7
const FALL_BACK_M: float = 120.0
const FALL_HIGH_M: float = 300.0
## A burst beside a vehicle does it this share of the damage, falling to
## nothing at the edge of the blast (support shells and things blowing up).
const BESIDE: float = 0.5
## A round aimed at a card unit still hits it this far from its aim, for it
## stops at the near wall.
const CARD_REACH_M: float = 30.0

const EVENTS_KEPT: int = 512
const LANES_MAX: int = 20000

## Shells, rockets and missiles in the air.
var flying: Array[Round] = []
## The latest things to see, oldest first; `event_count` ever happened, so a
## reader knows how many of them are new.
var events: Array[ShotEvent] = []
var event_count: int = 0
## Counters for tests and measurements.
var glanced: int = 0
var pierced: int = 0
var bursts: int = 0
## Callable(side: int, strike: Array), set by CrossFire: a round landing on a
## card unit.
var on_card: Callable
## Whoever fires next (GroupUnit.id): the rounds carry it to who they hit.
var shooter: int = 0

var _world: SoldierWorld
var _map: GameMap
## Tick -> what bullets do then: [soldier or vehicle, damage, suppression,
## behind cover].
var _due: Dictionary[int, Array] = {}
## Tick -> bullets reaching card units then: [side, strike].
var _card_due: Dictionary[int, Array] = {}
## Tick -> support shells that come into sight then.
var _coming: Dictionary[int, Array] = {}
## Cell pair -> cover objects near the line between them.
var _lanes: Dictionary[int, PackedInt32Array] = {}
var _near: PackedInt32Array = PackedInt32Array()
var _next: int = 1
## What _look found out about the last target.
var _shield: float = 0.0
var _stop: float = 0.0
var _soft: PackedInt32Array = PackedInt32Array()


func _init(world: SoldierWorld) -> void:
	_world = world
	_map = world.map
	Gunnery.prepare()


func dispose() -> void:
	_world = null
	_due.clear()
	_card_due.clear()
	_coming.clear()
	flying.clear()
	_cars.clear()


func hash_parts() -> Array:
	var d: PackedFloat64Array = PackedFloat64Array()
	for r: Round in flying:
		d.append_array([r.id, r.pos.x, r.pos.y, r.pos.z, r.vel.x, r.vel.y, r.vel.z])
	for t: int in _due:
		for hit: Array in _due[t]:
			d.append_array([t, hit[0].id, hit[1], hit[2]])
	for t: int in _coming:
		for r: Round in _coming[t]:
			d.append_array([t, r.id, r.aim.x, r.aim.y])
	return [d]


## Height of the ground at `p` (metres above level 0).
func ground(p: Vector2) -> float:
	var c: Vector2i = _map.cell_of_m(p)
	return _map.elevation_at(c) * _map.level_height_m() if _map.in_bounds(c) else 0.0


# --- Firing ---

## One round of `w` at soldier `t`. `chance` is that of hitting a man
## standing still in the open there (SoldierCombat.hit_chance), `muzzle` the
## gun's height above its ground.
func fire_at_man(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, side: int, t: Soldier, chance: float, scale: float) -> void:
	var at: Vector2 = t.ground_pos()
	if w.flight == SoldierWeapon.Flight.BULLET:
		_bullet_at_man(w, mods, from, muzzle, side, t, chance, scale)
		return
	var r: Round = _round(w, mods, from, muzzle, side, scale)
	r.explosive = true
	if w.flight == SoldierWeapon.Flight.LOB:
		_lob(r, at, chance)
		return
	# High explosive with a time fuse: it goes off beside him, not a hundred
	# metres behind.
	var sigma: float = Gunnery.spread(chance, w.pierce >= SoldierWorld.MG_FROM_PIERCE)
	var off: Vector2 = Gunnery.scatter(_world.rng) * sigma
	var way: Vector2 = (at - from).normalized()
	var to: Vector2 = at + way * off.y + Vector2(-way.y, way.x) * off.x
	r.fuse_m = maxf(1.0, from.distance_to(to))
	_send(r, Vector3(to.x, to.y, ground(at) + 1.0))


## The same at vehicle `v`; `chance` is that of hitting one seen from the front.
func fire_at_vehicle(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, side: int, v: CombatVehicle, chance: float, scale: float) -> void:
	var at: Vector2 = v.ground_pos()
	if w.flight == SoldierWeapon.Flight.BULLET:
		_bullet_at_vehicle(w, mods, from, muzzle, side, v, chance, scale)
		return
	var r: Round = _round(w, mods, from, muzzle, side, scale)
	r.explosive = w.splash_m > 0.0
	if w.flight == SoldierWeapon.Flight.LOB:
		_lob(r, at, chance)
		return
	var sigma: float = Gunnery.spread(chance, true)
	var off: Vector2 = Gunnery.scatter(_world.rng) * sigma
	var way: Vector2 = (at - from).normalized()
	var across: Vector2 = Vector2(-way.y, way.x)
	if w.flight == SoldierWeapon.Flight.GUIDED:
		r.guided = true
		r.target = v
		# It dives, so high and low come out as long and short.
		r.offset = across * off.x + way * off.y * v.half.x / Gunnery.CAR_HEIGHT
		r.climb = minf(CLIMB_MAX_M, from.distance_to(at) * CLIMB)
	else:
		# The gunner leads a moving target.
		if v.under_way():
			at += v.facing * (-1.0 if v.reversing else 1.0) * v.speed_mps * from.distance_to(at) / SPEED[w.flight]
	at += across * off.x
	_send(r, Vector3(at.x, at.y, ground(v.ground_pos()) + Gunnery.CAR_HEIGHT * 0.5 + (0.0 if r.guided else off.y)))


## One round at a card unit's spot `at`: its hit was decided when it was
## fired, so `strike` is what it does there, or empty for one that falls
## `short_m` short. What stands in its way still stops it.
func fire_at_card(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, side: int, at: Vector2, strike: Array, short_m: float, scale: float) -> void:
	var d: float = maxf(1.0, from.distance_to(at))
	var to: Vector2 = at if not strike.is_empty() else from.lerp(at, maxf(0.1, 1.0 - short_m / d))
	var run: float = from.distance_to(to)
	if w.flight == SoldierWeapon.Flight.BULLET:
		var z: float = ground(to) + (1.5 if not strike.is_empty() else 0.0)
		_note(ShotEvent.Kind.TRACER, side, Vector3(from.x, from.y, ground(from) + muzzle), Vector3(to.x, to.y, z), _caliber(w), _seconds(run), 1.0)
		if not strike.is_empty():
			var lands: int = _world.tick + _bullet_ticks(run)
			if not _card_due.has(lands):
				_card_due[lands] = []
			_card_due[lands].append([side, strike])
		return
	var r: Round = _round(w, mods, from, muzzle, side, scale)
	r.explosive = true
	r.strike = strike
	if w.flight == SoldierWeapon.Flight.LOB:
		_lob_to(r, to)
		return
	r.guided = w.flight == SoldierWeapon.Flight.GUIDED
	r.climb = minf(CLIMB_MAX_M, d * CLIMB) if r.guided else 0.0
	r.fuse_m = maxf(1.0, run - 0.5)
	_send(r, Vector3(to.x, to.y, ground(to) + (1.5 if not strike.is_empty() else 0.0)))


## A shell of `side`'s support from off the map, flying along `way` (unit
## vector), lands at `to` in `after` ticks; it hits friend and foe. With a
## `target` it is a missile that follows that vehicle.
func fall(w: SoldierWeapon, side: int, to: Vector2, way: Vector2, after: int, target: CombatVehicle = null) -> void:
	if not _map.in_bounds(_map.cell_of_m(to)):
		return
	var r: Round = Round.new()
	r.id = _next
	_next += 1
	r.weapon = w
	r.side = side
	r.mods = UnitMods.new()
	r.explosive = true
	r.everyone = true
	r.aim = Vector3(to.x, to.y, ground(to))
	r.from = r.aim + Vector3(-way.x * FALL_BACK_M, -way.y * FALL_BACK_M, FALL_HIGH_M)
	r.pos = r.from
	r.last = r.from
	if target != null:
		r.guided = true
		r.target = target
	r.vel = (r.aim - r.from) / FALL_SEC + Vector3(0.0, 0.0, GRAVITY * FALL_SEC * 0.5)
	var at: int = _world.tick + maxi(1, after - roundi(FALL_SEC * SoldierRules.TICK_RATE))
	if not _coming.has(at):
		_coming[at] = []
	_coming[at].append(r)


## A blast whose harm is done elsewhere (a missile on a bridge), for the view.
func show_burst(side: int, at: Vector2, radius: float) -> void:
	var p: Vector3 = Vector3(at.x, at.y, ground(at) + 0.5)
	_note(ShotEvent.Kind.BURST, side, p, p, radius)


## Something at `at` blows up by itself (fuel, a car): no side's fault.
func explode(w: SoldierWeapon, at: Vector2) -> void:
	var r: Round = Round.new()
	r.weapon = w
	r.side = -1
	r.mods = UnitMods.new()
	r.explosive = true
	r.everyone = true
	r.pos = Vector3(at.x, at.y, ground(at) + 0.5)
	burst(r)


func _round(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, side: int, scale: float) -> Round:
	var r: Round = Round.new()
	r.id = _next
	_next += 1
	r.weapon = w
	r.side = side
	r.by = shooter
	r.mods = mods
	r.scale = scale
	r.from = Vector3(from.x, from.y, ground(from) + muzzle)
	r.pos = r.from
	r.last = r.from
	r.leaving = Terrain.BLOCKS_SIGHT[_map.terrain_at(_map.cell_of_m(from))]
	return r


## Off to `aim` at its weapon's speed, held over it by the drop on the way.
func _send(r: Round, aim: Vector3) -> void:
	r.aim = aim
	var speed: float = SPEED[r.weapon.flight]
	var way: Vector3 = aim - r.from
	var secs: float = maxf(0.001, way.length() / speed)
	r.vel = way / secs + Vector3(0.0, 0.0, GRAVITY * secs * 0.5)
	_launch(r)


func _lob(r: Round, at: Vector2, chance: float) -> void:
	var off: Vector2 = Gunnery.scatter(_world.rng) * Gunnery.LOB_SPREAD_M / sqrt(maxf(chance, 0.02))
	_lob_to(r, at + off)


func _lob_to(r: Round, to: Vector2) -> void:
	r.aim = Vector3(to.x, to.y, ground(to))
	var way: Vector3 = r.aim - r.from
	var secs: float = LOB_SEC + Vector2(way.x, way.y).length() / LOB_MPS
	r.vel = way / secs + Vector3(0.0, 0.0, GRAVITY * secs * 0.5)
	_launch(r)


func _launch(r: Round) -> void:
	flying.append(r)
	_note(ShotEvent.Kind.MUZZLE, r.side, r.from, r.from + r.vel, _caliber(r.weapon))


## Size of a round for whoever draws it: 1 is a tank's.
static func _caliber(w: SoldierWeapon) -> float:
	return clampf(sqrt(w.damage / 175.0), 0.3, 1.4)


# --- Each tick ---

## The vehicles rounds can meet this tick.
var _cars: Array[CombatVehicle] = []
## Their places, and the most any hull reaches from it.
var _hull_at: PackedVector2Array = PackedVector2Array()
var _hull_most: float = 0.0


func step() -> void:
	if _due.has(_world.tick):
		var now: Array = _due[_world.tick]
		_due.erase(_world.tick)
		for hit: Array in now:
			_arrive(hit)
	if _card_due.has(_world.tick):
		var strikes: Array = _card_due[_world.tick]
		_card_due.erase(_world.tick)
		for s: Array in strikes:
			_strike_card(s[0], s[1])
	if _coming.has(_world.tick):
		flying.append_array(_coming[_world.tick])
		_coming.erase(_world.tick)
	if flying.is_empty():
		return
	# Where the hulls are (none moves while the rounds do), for _fly.
	_cars = _world.standing()
	var n: int = _cars.size()
	_hull_at.resize(n)
	_hull_most = 0.0
	for i: int in n:
		var v: CombatVehicle = _cars[i]
		_hull_at[i] = v.ground_pos()
		_hull_most = maxf(_hull_most, v.half.x + v.half.y)
	var still: Array[Round] = []
	var now_flying: Array[Round] = flying
	for r: Round in now_flying:
		if _fly(r):
			still.append(r)
	flying = still


func _strike_card(side: int, strike: Array) -> void:
	if on_card.is_valid():
		on_card.call(side, strike)


func _arrive(hit: Array) -> void:
	var s: Soldier = hit[0] as Soldier
	if s == null:
		(hit[0] as CombatVehicle).hurt_by = hit[-1]
		_world.damage_vehicle(hit[0], hit[1])
		return
	if s.state != Soldier.State.OK or s.mounted:
		return
	if hit[2] > 0.0:
		suppress(s, hit[2], hit[3])
	if hit[1] > 0.0:
		s.squad.hurt_by = hit[-1]
		var way: Vector2 = hit[4]
		s.struck = Vector3(way.x, way.y, 0.0)
		_world.damage(s, hit[1])


## Suppresses `s`; behind cover facing the fire never past DUCKED_MAX.
func suppress(s: Soldier, amount: float, covered: bool) -> void:
	if not covered:
		_world.suppress(s, amount)
	elif s.suppression < DUCKED_MAX:
		_world.suppress(s, minf(amount, DUCKED_MAX - s.suppression))


# --- Bullets ---

func _bullet_at_man(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, side: int, t: Soldier, chance: float, scale: float) -> void:
	var at: Vector2 = t.ground_pos()
	var way: Vector2 = at - from
	var d: float = maxf(0.5, way.length())
	way /= d
	var z0: float = ground(from) + muzzle
	var z1: float = ground(at)
	var show: Rect2 = _look(t, from, muzzle, side)
	var shield: float = _shield
	var off: Vector2 = Gunnery.scatter(_world.rng) * Gunnery.spread(chance, false)
	if t.moving:
		off *= Gunnery.MOVING_SPREAD
	var x: float = show.get_center().x + off.x
	var z: float = show.get_center().y + off.y
	var hit: bool = show.has_point(Vector2(x, z))
	if hit:
		var soft: float = _stop
		for k: int in _soft:
			soft = 1.0 - (1.0 - soft) * (1.0 - STOPS[_map.cover_objects[k].kind])
		hit = soft <= 0.0 or _world.rng.next_float() >= soft
	var sup: float = w.suppress * mods.mult(UnitMods.Stat.FIREPOWER)
	var lands: int = _world.tick + _bullet_ticks(d)
	var victim: Soldier = t if hit else null
	var victim_shield: float = shield
	var end: float = d
	# Everyone beside its way hears it pass; in the open it may find another.
	var line_z: float = z1 + z - z0
	_near.clear()
	_world._hash.query(at, NEAR_MISS_M, _near)
	if not hit and z > 0.0 and shield < Gunnery.SHIELDED:
		_world._hash.query(at + way * (BEYOND_M * 0.5 + NEAR_MISS_M), BEYOND_M * 0.5, _near)
	var across: Vector2 = Vector2(-way.y, way.x)
	var heard: Dictionary[Soldier, float] = {t: minf(NEAR_MISS_M, absf(x))}
	for i: int in _near:
		var o: Soldier = _world.soldiers[i]
		if o == t or o.side == side or not o.is_ok():
			continue
		var rel: Vector2 = o.ground_pos() - from
		var along: float = rel.dot(way)
		var beside: float = absf(rel.dot(across) - x * along / d)
		if beside > NEAR_MISS_M or along < LEAN_M:
			continue
		heard[o] = beside
		if beside <= Gunnery.MAN.x * 0.5 and (victim == null or along < end):
			var over: float = z0 + line_z * along / d - o.pos.z
			var covered: bool = o.cover >= Gunnery.SHIELDED
			var top: float = Gunnery.STANCE_HEIGHT[o.stance]
			if over <= top and over >= (top - Gunnery.shown(o.stance, true) if covered else 0.0):
				victim = o
				end = along
				victim_shield = o.cover if covered else 0.0
	for o: Soldier in heard:
		var closeness: float = 1.0 - 0.5 * clampf((heard[o] - 1.0) / (NEAR_MISS_M - 1.0), 0.0, 1.0)
		var guard: float = shield if o == t else minf(o.cover, shield)
		var amount: float = sup * closeness * (1.0 - SoldierRules.COVER_STEADIES * guard)
		var harm: float = 0.0
		if o == victim:
			harm = SoldierCombat.shot_damage(w, mods, o.squad.mods, victim_shield, false) * scale
		_later(lands, [o, harm, amount, guard >= Gunnery.SHIELDED, way])
	if victim != null:
		_world.hits += 1
	else:
		end = _bullet_end(from, way, d, z0, line_z / d, z, shield >= Gunnery.SHIELDED)
	var stop: Vector2 = from + (way + across * x / d) * end
	_note(ShotEvent.Kind.TRACER, side, Vector3(from.x, from.y, z0), Vector3(stop.x, stop.y, z0 + line_z / d * end), _caliber(w),
		_seconds(end), 0.0 if victim != null else 1.0)


## How far a bullet gets that hit nobody: into the target's cover, into the
## ground short of him or behind, or into a house or wood.
func _bullet_end(from: Vector2, way: Vector2, d: float, z0: float, slope: float, z: float, shielded: bool) -> float:
	if z <= 0.0:
		return clampf(d * (z0 - ground(from + way * d)) / maxf(0.1, z0 - ground(from + way * d) - z), 1.0, d)
	if shielded:
		return maxf(1.0, d - 1.5)
	var mpc: float = _map.config.meters_per_cell
	var most: float = d + BULLET_ENDS_M
	var s: float = d + mpc * 0.5
	while s < most:
		var p: Vector2 = from + way * s
		var c: Vector2i = _map.cell_of_m(p)
		if not _map.in_bounds(c):
			return s
		var over: float = z0 + slope * s - _map.top_level(_map.index_of(c)) * _map.level_height_m()
		var kind: int = _map.terrain_at(c)
		if over <= 0.0 or (over < BUILDING_M * _map.config.size_scale and Terrain.BLOCKS_SIGHT[kind]):
			return s
		s += mpc * 0.5
	return most


## What a gun at `from` sees of `t`, across his middle (x) and above his
## ground (y). Leaves in _shield how much his cover is worth, in _stop the
## share of bullets it stops of those aimed at what shows, and in _soft the
## hedges and fences on the way.
func _look(t: Soldier, from: Vector2, muzzle: float, side: int) -> Rect2:
	var at: Vector2 = t.ground_pos()
	var d: float = maxf(0.5, from.distance_to(at))
	var low: float = 0.0
	var top: float = Gunnery.STANCE_HEIGHT[t.stance]
	var ducked: bool = t.stance == Soldier.Stance.PRONE
	var wall: float = 0.0
	_shield = 0.0
	_stop = 0.0
	_soft.clear()
	var c: Vector2i = _map.cell_of_m(at)
	if _map.in_bounds(c):
		match _map.works_at(c):
			Works.Type.TRENCH, Works.Type.MG_NEST:
				_shield = SoldierRules.COVER_TRENCH
				top = Gunnery.shown(t.stance, true)
			Works.Type.OBS_POST:
				_shield = SoldierRules.COVER_OBS_POST
				_stop = SoldierRules.COVER_OBS_POST
		match _map.terrain_at(c):
			Terrain.Type.FOREST:
				_shield = maxf(_shield, SoldierRules.COVER_FOREST)
				_stop = WOODS_STOP
			Terrain.Type.FELLED:
				_stop = FELLED_STOP
			Terrain.Type.RUBBLE:
				_shield = maxf(_shield, SoldierRules.COVER_RUBBLE)
				_stop = RUBBLE_STOP
				top = minf(top, Gunnery.shown(t.stance, true) * 1.6)
			Terrain.Type.BUILDING:
				# At a window: more of him shows than over a parapet.
				_shield = maxf(_shield, SoldierRules.COVER_BUILDING)
				top = minf(top, Gunnery.shown(t.stance, true) * 1.6)
		if _world.cover._building_towards(c, from - at) and _world.cover.cover_at_cell(c) >= SoldierRules.COVER_BESIDE_BUILDING:
			_shield = maxf(_shield, SoldierRules.COVER_BESIDE_BUILDING)
			wall = BUILDING_M * _map.config.size_scale
	# What stands between hides everything below the line over its top.
	for k: int in _lane(from, at):
		var o: CoverObject = _map.cover_objects[k]
		if not o.is_directional():
			if o.cover() > _shield and o.shields(at, from):
				_shield = o.cover()
				top = minf(top, Gunnery.shown(t.stance, true))
			continue
		var high: float = (HEIGHT_BROKEN[o.kind] if o.broken else HEIGHT[o.kind]) * o.tall
		if high <= 0.0:
			continue
		if o.cover() > 0.0 and o.shields(at, from):
			_shield = maxf(_shield, o.cover())
			if STOPS[o.kind] < HARD:
				_soft.append(k)
			else:
				wall = maxf(wall, high)
			continue
		var f: float = _crosses(o, from, at)
		if f < 0.0 or f * d < LEAN_M:
			continue
		if STOPS[o.kind] < HARD:
			_soft.append(k)
		else:
			low = maxf(low, muzzle + (high - muzzle) / maxf(f, 0.05))
	for v: CombatVehicle in _world.standing():
		if v.flat or (not v.dead and v.side == side):
			continue
		var rel: Vector2 = v.ground_pos() - from
		var along: float = rel.dot(at - from) / d
		if along < LEAN_M or along > d + v.half.x or absf(rel.cross(at - from)) > v.half.x * d:
			continue
		var f: float = box_crossed(from, at, v.ground_pos(), v.facing, v.half)
		if f >= 0.0 and f * d >= LEAN_M and box_crossed(at, at, v.ground_pos(), v.facing, v.half) < 0.0:
			_shield = maxf(_shield, SoldierRules.COVER_VEHICLE)
			low = maxf(low, muzzle + ((Gunnery.WRECK_HEIGHT if v.dead else Gunnery.CAR_HEIGHT) - muzzle) / f)
	if wall > Gunnery.BREAST:
		# Too tall to shoot over: he leans out beside it.
		var width: float = Gunnery.LEAN_PEEK if ducked else Gunnery.LEAN
		return Rect2(Gunnery.MAN.x * 0.5 - width, 0.0, width, top)
	if wall > 0.0:
		# He kneels or stands so that he just looks over it.
		low = maxf(low, wall)
		top = wall + Gunnery.shown(t.stance, true)
	# However much is hidden, something shows of a man who can see you.
	return Rect2(-Gunnery.MAN.x * 0.5, low, Gunnery.MAN.x, maxf(top - low, Gunnery.PEEK))


## Cover objects within reach of the line between the cells of two points.
func _lane(a: Vector2, b: Vector2) -> PackedInt32Array:
	if _map.cover_objects.is_empty():
		return CoverIndex.NONE
	var n: int = _map.width * _map.height
	var ca: Vector2i = _map.cell_of_m(a)
	var cb: Vector2i = _map.cell_of_m(b)
	var key: int = _map.index_of(ca) * n + _map.index_of(cb)
	if _lanes.has(key):
		return _lanes[key]
	if _lanes.size() >= LANES_MAX:
		_lanes.clear()
	var mpc: float = _map.config.meters_per_cell
	var from: Vector2 = (Vector2(ca) + Vector2(0.5, 0.5)) * mpc
	var to: Vector2 = (Vector2(cb) + Vector2(0.5, 0.5)) * mpc
	var found: Dictionary[int, bool] = {}
	var out: PackedInt32Array = PackedInt32Array()
	var steps: int = ceili(from.distance_to(to) / mpc)
	for i: int in steps + 1:
		for k: int in _map.cover_index().about(from.lerp(to, float(i) / maxi(1, steps)), mpc):
			if found.has(k):
				continue
			found[k] = true
			var o: CoverObject = _map.cover_objects[k]
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(o.pos, from, to)
			if near.distance_to(o.pos) <= mpc * 0.75 + CoverObject.LEE_M + Vector2(o.length_m, o.depth_m).length() * 0.5:
				out.append(k)
	_lanes[key] = out
	return out


static func _crosses(o: CoverObject, a: Vector2, b: Vector2) -> float:
	o._local(a)
	return box_crossed(a, b, o.pos, o._along, Vector2(o.length_m, o.depth_m) * 0.5)


## Where along `a`-`b` (0..1) the line enters the box around `mid` lying
## along `along`, or -1 when it misses it.
static func box_crossed(a: Vector2, b: Vector2, mid: Vector2, along: Vector2, half: Vector2) -> float:
	var across: Vector2 = Vector2(-along.y, along.x)
	var p: Vector2 = Vector2((a - mid).dot(along), (a - mid).dot(across))
	var q: Vector2 = Vector2((b - mid).dot(along), (b - mid).dot(across)) - p
	var enter: float = 0.0
	var leave: float = 1.0
	for i: int in 2:
		if absf(q[i]) < 0.00001:
			if absf(p[i]) > half[i]:
				return -1.0
			continue
		var t0: float = (-half[i] - p[i]) / q[i]
		var t1: float = (half[i] - p[i]) / q[i]
		enter = maxf(enter, minf(t0, t1))
		leave = minf(leave, maxf(t0, t1))
	return enter if enter <= leave else -1.0


func _bullet_at_vehicle(w: SoldierWeapon, mods: UnitMods, from: Vector2, muzzle: float, side: int, v: CombatVehicle, chance: float, scale: float) -> void:
	var at: Vector2 = v.ground_pos()
	var way: Vector2 = at - from
	var d: float = maxf(0.5, way.length())
	way /= d
	var across: Vector2 = Vector2(-way.y, way.x)
	var off: Vector2 = Gunnery.scatter(_world.rng) * Gunnery.spread(chance, true)
	if v.under_way():
		off *= Gunnery.MOVING_SPREAD
	var z0: float = ground(from) + muzzle
	var z: float = ground(at) + Gunnery.CAR_HEIGHT * 0.5 + off.y
	var aim: Vector2 = from + (way + across * off.x / d) * (d + v.half.x)
	var f: float = box_crossed(from, aim, at, v.facing, v.half)
	var hit: bool = f >= 0.0 and absf(off.y) <= Gunnery.CAR_HEIGHT * 0.5
	var stop: Vector3 = Vector3(aim.x, aim.y, z)
	if hit:
		var p: Vector2 = from.lerp(aim, f)
		stop = Vector3(p.x, p.y, z)
		_world.hits += 1
		var met: Vector2 = Gunnery.face_met(v, way)
		var harm: float = _vehicle_damage(w, mods, v, int(met.x) as Gunnery.Face, met.y, d, scale)
		_later(_world.tick + _bullet_ticks(d), [v, harm, 0.0, false])
		if v.armor > w.pierce and met.y < Gunnery.GLANCE * 2.0:
			var n: Vector2 = _normal(v, int(met.x) as Gunnery.Face, way)
			var away: Vector2 = way.bounce(n)
			_note(ShotEvent.Kind.GLANCE, side, stop, stop + Vector3(away.x, away.y, 0.25) * 12.0, _caliber(w), 0.08, _seconds(d))
	_note(ShotEvent.Kind.TRACER, side, Vector3(from.x, from.y, z0), stop, _caliber(w), _seconds(d), 2.0 if hit else 1.0)


static func _seconds(d: float) -> float:
	return (exp(BULLET_DRAG * d) - 1.0) / (BULLET_DRAG * BULLET_MPS)


static func _bullet_ticks(d: float) -> int:
	return maxi(1, roundi(_seconds(d) * SoldierRules.TICK_RATE))


func _later(tick: int, hit: Array) -> void:
	if not _due.has(tick):
		_due[tick] = []
	hit.append(shooter)
	_due[tick].append(hit)


# --- Shells, rockets, missiles ---

## Moves `r` on one tick; false once it is done.
func _fly(r: Round) -> bool:
	var dt: float = SoldierRules.TICK_SEC
	r.last = r.pos
	var next: Vector3
	if r.guided:
		next = _steer(r, dt)
	else:
		next = r.pos + r.vel * dt - Vector3(0.0, 0.0, GRAVITY * dt * dt * 0.5)
		r.vel.z -= GRAVITY * dt
	var a: Vector2 = Vector2(r.pos.x, r.pos.y)
	var b: Vector2 = Vector2(next.x, next.y)
	var run: float = a.distance_to(b)
	var end: float = 1.0
	var fused: bool = r.fuse_m > 0.0 and not r.bounced and r.flown + run >= r.fuse_m
	if fused:
		end = clampf((r.fuse_m - r.flown) / maxf(0.001, run), 0.0, 1.0)
	# The first thing in its way.
	var car: CombatVehicle = null
	var room2: float = (run + _hull_most) * (run + _hull_most) + 0.01
	for i: int in _hull_at.size():
		if a.distance_squared_to(_hull_at[i]) > room2:
			continue
		var v: CombatVehicle = _cars[i]
		if v.flat or (not v.dead and v.side == r.side and not r.everyone):
			continue
		var f: float = _meets_car(r, next, v, run)
		if f >= 0.0 and f < end:
			end = f
			car = v
			fused = false
	var object: int = -1
	if minf(r.pos.z, next.z) < maxf(ground(a), ground(b)) + 3.0 and not _map.cover_objects.is_empty():
		for k: int in _map.cover_index().within(Rect2(a, Vector2.ZERO).expand(b)):
			var o: CoverObject = _map.cover_objects[k]
			var high: float = (HEIGHT_BROKEN[o.kind] if o.broken else HEIGHT[o.kind]) * o.tall
			if high <= 0.0 or r.through.has(k):
				continue
			var f: float = _crosses(o, a, b)
			if f < 0.0 or f >= end or r.flown + f * run < LEAN_M or lerpf(r.pos.z, next.z, f) > _floor(r, o.pos) + high:
				continue
			if STOPS[o.kind] < HARD or not r.explosive:
				# Straight through, taking some of it along.
				r.through.append(k)
				_wear_object(r, k)
				continue
			end = f
			object = k
			car = null
			fused = false
	var struck: float = _terrain_struck(r, next, run, end)
	if struck >= 0.0:
		end = struck
		car = null
		object = -1
		fused = false
	r.pos = r.pos.lerp(next, end)
	r.flown += run * end
	if car != null:
		return _hit_car(r, car)
	if object >= 0:
		_wear_object(r, object)
	if struck >= 0.0 or object >= 0 or fused:
		_land(r, fused)
		return false
	return r.flown < LIFE_SEC * 900.0 and (r.everyone or _map.in_bounds(_map.cell_of_m(b)))


## A missile's next position: towards its target at an even speed, on an arc
## that ends in a dive.
func _steer(r: Round, dt: float) -> Vector3:
	if r.target != null and not r.target.dead:
		var at: Vector2 = r.target.ground_pos() + r.offset
		r.aim = Vector3(at.x, at.y, ground(r.target.ground_pos()) + Gunnery.CAR_HEIGHT * 0.5)
	var here: Vector2 = Vector2(r.pos.x, r.pos.y)
	var to: Vector2 = Vector2(r.aim.x, r.aim.y) - here
	var left: float = to.length()
	var move: float = minf((FALL_BACK_M / FALL_SEC if r.everyone else SPEED[SoldierWeapon.Flight.GUIDED]) * dt, left)
	var f: float = clampf((r.flown + move) / maxf(0.001, r.flown + left), 0.0, 1.0)
	var on: Vector2 = here + (to / left * move if left > 0.0 else Vector2.ZERO)
	var z: float = lerpf(r.from.z, r.aim.z, f) + r.climb * 4.0 * f * (1.0 - f)
	if left <= move:
		z = _floor(r, on) - 0.1 if absf(r.offset.x) + absf(r.offset.y) > 0.0 else r.aim.z
	var next: Vector3 = Vector3(on.x, on.y, z)
	r.vel = (next - r.pos) / dt
	return next


## Where on its way (0..1) `r` meets `v`, or -1.
func _meets_car(r: Round, next: Vector3, v: CombatVehicle, run: float) -> float:
	var a: Vector2 = Vector2(r.pos.x, r.pos.y)
	var b: Vector2 = Vector2(next.x, next.y)
	var at: Vector2 = v.ground_pos()
	var room: float = run + v.half.x + v.half.y
	if a.distance_squared_to(at) > room * room:
		return -1.0
	var enter: float = box_crossed(a, b, at, v.facing, v.half)
	if enter < 0.0:
		return -1.0
	var base: float = ground(at)
	var top: float = base + (Gunnery.WRECK_HEIGHT if v.dead else Gunnery.CAR_HEIGHT)
	var z: float = lerpf(r.pos.z, next.z, enter)
	if z < base - 0.5:
		return -1.0
	if z <= top:
		return enter
	# Over its edge: it may still come down on the roof before the far side.
	var leave: float = 1.0 - maxf(0.0, box_crossed(b, a, at, v.facing, v.half))
	if next.z >= r.pos.z or lerpf(r.pos.z, next.z, leave) > top:
		return -1.0
	return (r.pos.z - top) / (r.pos.z - next.z)


## Ground under `r` at `p`; an aimed shot's follows its line until it is past
## the target (see SHORTCUT above).
func _floor(r: Round, p: Vector2) -> float:
	var g: float = ground(p)
	if r.weapon.flight == SoldierWeapon.Flight.LOB or r.bounced:
		return g
	var from: Vector2 = Vector2(r.from.x, r.from.y)
	var to: Vector2 = Vector2(r.aim.x, r.aim.y)
	var d: float = from.distance_to(to)
	var f: float = from.distance_to(p) / maxf(0.001, d)
	return minf(g, lerpf(ground(from), ground(to), f)) if f < 1.0 else g


## Where on its way (0..1, up to `end`) `r` strikes ground, a house or a
## tree, or -1.
func _terrain_struck(r: Round, next: Vector3, run: float, end: float) -> float:
	var mpc: float = _map.config.meters_per_cell
	var steps: int = maxi(1, ceili(run * end / (mpc * 0.5)))
	var home: Vector2i = _map.cell_of_m(Vector2(r.from.x, r.from.y))
	for i: int in range(1, steps + 1):
		var f: float = end * i / steps
		var p: Vector3 = r.pos.lerp(next, f)
		var at: Vector2 = Vector2(p.x, p.y)
		var c: Vector2i = _map.cell_of_m(at)
		if not _map.in_bounds(c):
			return -1.0
		var base: float = _floor(r, at)
		if p.z <= base:
			# Back to where it went in.
			var before: float = end * (i - 1) / steps
			var over: float = lerpf(r.pos.z, next.z, before) - base
			return lerpf(before, f, clampf(over / maxf(0.001, over + base - p.z), 0.0, 1.0))
		var kind: int = _map.terrain_at(c)
		if not Terrain.BLOCKS_SIGHT[kind] or kind == Terrain.Type.FOREST:
			r.leaving = false
		if not Terrain.BLOCKS_SIGHT[kind] or c == home or r.leaving:
			continue
		if kind == Terrain.Type.FOREST:
			if p.z < base + TREE_M * _map.config.size_scale and r.weapon.flight != SoldierWeapon.Flight.LOB and _world.rng.next_float() < SHELL_IN_TREES * run * end / steps / 10.0:
				return f
		elif p.z < base + BUILDING_M * _map.config.size_scale:
			return f
	return -1.0


## `r` struck `v`: through the plate, stopped by it, or off it at an angle
## (then it flies on, and true comes back).
func _hit_car(r: Round, v: CombatVehicle) -> bool:
	var way: Vector2 = Vector2(r.vel.x, r.vel.y).normalized()
	var speed: float = r.vel.length()
	var roof: bool = r.pos.z >= ground(v.ground_pos()) + (Gunnery.WRECK_HEIGHT if v.dead else Gunnery.CAR_HEIGHT) - 0.05
	var face: Gunnery.Face = Gunnery.Face.ROOF
	var cosine: float = 1.0
	var n: Vector2 = Vector2.ZERO
	if roof:
		# Missiles and shells arm to fire straight down through it.
		cosine = 1.0 if r.explosive or r.guided else maxf(0.05, -r.vel.z / speed)
	else:
		face = _face_at(v, Vector2(r.pos.x, r.pos.y), way)
		n = _normal(v, face, way)
		cosine = clampf(-way.dot(n), 0.05, 1.0)
	if v.dead:
		_note(ShotEvent.Kind.SPARK, r.side, r.pos, r.pos, _caliber(r.weapon))
		if r.explosive:
			Wrecks.wear(v, r.weapon.damage * r.scale)
			burst(r)
		return false
	var short: float = Gunnery.short_by(r.weapon, v, face, cosine, r.flown) if v.armor >= 0 else 0.0
	if short > 0.0 and cosine < Gunnery.GLANCE and not r.explosive and not r.guided and not r.bounced and not roof:
		glanced += 1
		_note(ShotEvent.Kind.SPARK, r.side, r.pos, r.pos, _caliber(r.weapon))
		var off: Vector2 = way.bounce(n)
		r.bounced = true
		r.vel = Vector3(off.x, off.y, 0.03 + 0.09 * _world.rng.next_float()) * speed * BOUNCE_SPEED
		r.pos += Vector3(n.x, n.y, 0.0) * 0.3
		return true
	_world.hits += 1
	pierced += 1 if short <= 0.0 else 0
	_note(ShotEvent.Kind.PIERCE if short <= 0.0 else ShotEvent.Kind.SPARK, r.side, r.pos, r.pos, _caliber(r.weapon))
	v.hurt_by = r.by
	_world.damage_vehicle(v, _vehicle_damage(r.weapon, r.mods, v, face, cosine, r.flown, r.scale))
	if r.explosive:
		burst(r, v)
	return false


func _vehicle_damage(w: SoldierWeapon, mods: UnitMods, v: CombatVehicle, face: Gunnery.Face, cosine: float, d: float, scale: float) -> float:
	var out: float = Gunnery.armour_damage(w, v, face, cosine, d) * mods.mult(UnitMods.Stat.FIREPOWER) * scale
	out *= v.mods.mult(UnitMods.Stat.DAMAGE_TAKEN) * v.mods.mult(UnitMods.Stat.DAMAGE_TAKEN_OPEN)
	if w.pierce >= SoldierWorld.MG_FROM_PIERCE and _world.tick < v.aps_until:
		out *= Support.APS_TAKEN
	return out


## The side of `v` that a round at its edge `p` came in by.
static func _face_at(v: CombatVehicle, p: Vector2, way: Vector2) -> Gunnery.Face:
	var rel: Vector2 = p - v.ground_pos()
	var ahead: float = absf(rel.dot(v.facing)) - v.half.x
	var across: float = absf(rel.cross(v.facing)) - v.half.y
	if ahead < across:
		return Gunnery.Face.SIDE
	return Gunnery.Face.FRONT if way.dot(v.facing) < 0.0 else Gunnery.Face.REAR


## Outward normal of `face`, on the side that `way` comes from.
static func _normal(v: CombatVehicle, face: Gunnery.Face, way: Vector2) -> Vector2:
	var n: Vector2 = Vector2(-v.facing.y, v.facing.x) if face == Gunnery.Face.SIDE else v.facing
	return -n if n.dot(way) > 0.0 else n


## `r` is down, or its fuse went.
func _land(r: Round, in_air: bool) -> void:
	if not r.strike.is_empty() and Vector2(r.pos.x, r.pos.y).distance_to(Vector2(r.aim.x, r.aim.y)) <= CARD_REACH_M:
		_strike_card(r.side, r.strike)
	if r.explosive:
		burst(r)
		return
	_note(ShotEvent.Kind.DUST, r.side, r.pos, r.pos, _caliber(r.weapon))
	if not in_air:
		_wear_ground(r)


## Solid shot in a house or a wood.
func _wear_ground(r: Round) -> void:
	if _world.scenery == null:
		return
	var c: Vector2i = _map.cell_of_m(Vector2(r.pos.x, r.pos.y))
	if _map.in_bounds(c):
		_world.scenery.damage_cell(c, _chew(r))


func _wear_object(r: Round, k: int) -> void:
	_note(ShotEvent.Kind.DUST, r.side, r.pos, r.pos, _caliber(r.weapon) * 0.7)
	if _world.scenery != null:
		_world.scenery.damage_object(k, _chew(r))


func _chew(r: Round) -> float:
	return SoldierWorld._on_scenery(r.weapon.damage * r.scale * SoldierWorld.CHEW_SHARE)


## `r` goes off where it is: the blast kills beside it, fragments thin out
## with the square of the distance; lying down or having cover between
## keeps most of them off. `struck` is the vehicle it hit, if any.
func burst(r: Round, struck: CombatVehicle = null) -> void:
	var w: SoldierWeapon = r.weapon
	bursts += 1
	var radius: float = w.splash_m if w.splash_m > 0.0 else w.damage * HE_M
	var full: float = w.damage * r.mods.mult(UnitMods.Stat.FIREPOWER) * r.mods.mult(UnitMods.Stat.DAMAGE_VS_INFANTRY) * r.scale
	var at: Vector2 = Vector2(r.pos.x, r.pos.y)
	_note(ShotEvent.Kind.BURST, r.side, r.pos, r.pos, radius)
	# Support cards wear down everything in their area by themselves.
	if _world.scenery != null and not r.everyone:
		if w.splash_m > 0.0:
			_world.scenery.blast(at, radius, SoldierWorld._on_scenery(full))
		else:
			_wear_ground(r)
	var shock: float = w.suppress * r.mods.mult(UnitMods.Stat.FIREPOWER)
	var reach: float = maxf(NEAR_MISS_M, radius * BLAST_NEAR)
	_near.clear()
	_world._hash.query(at, reach, _near)
	var hurt: bool = false
	for i: int in _near.duplicate():
		var s: Soldier = _world.soldiers[i]
		if (s.side == r.side and not r.everyone) or not s.is_ok() or s.mounted:
			continue
		var d: float = maxf(0.5, at.distance_to(s.ground_pos()))
		var shield: float = _world.cover_against(s.ground_pos(), at, s.side)
		suppress(s, shock * (1.0 - 0.5 * d / reach) * (1.0 - SoldierRules.COVER_STEADIES * shield), false)
		if d >= radius:
			continue
		var harm: float = 0.0
		if d < radius * CORE:
			harm = full * (1.0 - shield)
		else:
			var many: float = FRAGMENTS * radius * radius / (d * d) * FRAGMENT_STANCE[s.stance] * maxf(0.0, 1.0 - FRAGMENT_COVER * shield)
			harm = minf(full, _count(many) * full * FRAGMENT_DAMAGE)
		if harm > 0.0:
			hurt = true
			harm *= s.squad.mods.mult(UnitMods.Stat.DAMAGE_TAKEN)
			if shield <= 0.0:
				harm *= s.squad.mods.mult(UnitMods.Stat.DAMAGE_TAKEN_OPEN)
			s.squad.hurt_by = r.by
			var off: Vector2 = (s.ground_pos() - at).normalized()
			s.struck = Vector3(off.x, off.y, clampf(1.0 - d / radius, 0.15, 1.0))
			_world.damage(s, harm)
	if r.everyone:
		for v: CombatVehicle in _world.standing():
			if v.dead or v == struck:
				continue
			var rel: Vector2 = at - v.ground_pos()
			var gap: float = Vector2(maxf(0.0, absf(rel.dot(v.facing)) - v.half.x), maxf(0.0, absf(rel.cross(v.facing)) - v.half.y)).length()
			if gap < radius:
				# Fragments go through half of what the shell itself does.
				var short: float = maxf(0.0, v.armor - w.pierce * 0.5)
				v.hurt_by = r.by
				_world.damage_vehicle(v, full * BESIDE * (1.0 - gap / radius) / (1.0 + short * SoldierRules.ARMOR_K) * v.mods.mult(UnitMods.Stat.DAMAGE_TAKEN))
	if hurt:
		_world.hits += 1


## How many fragments hit when `mean` do on average (Poisson).
func _count(mean: float) -> int:
	if mean <= 0.0:
		return 0
	var u: float = _world.rng.next_float()
	var p: float = exp(-mean)
	var n: int = 0
	while u > p and n < 12:
		u -= p
		n += 1
		p *= mean / n
	return n


# --- For the view ---

## `extra`: for a TRACER 0 when it ends in a man, 1 in the ground, 2 on
## armour; for a GLANCE the seconds until it starts.
func _note(kind: ShotEvent.Kind, side: int, at: Vector3, to: Vector3, size: float, seconds: float = 0.0, extra: float = 0.0) -> void:
	var e: ShotEvent = ShotEvent.new()
	e.kind = kind
	e.tick = _world.tick
	e.side = side
	e.by = shooter
	e.at = at
	e.to = to
	e.size = size
	e.seconds = seconds
	e.extra = extra
	events.append(e)
	event_count += 1
	if events.size() >= EVENTS_KEPT * 2:
		events = events.slice(EVENTS_KEPT)
