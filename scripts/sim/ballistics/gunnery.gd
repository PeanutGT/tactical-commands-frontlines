class_name Gunnery
extends RefCounted
## How rounds spread, what they show the shooter to aim at and how they meet
## armour: pure functions, shared by the flying rounds (RoundFlight) and by
## whoever has to judge a shot without firing it (Tactics).
##
## A weapon's hit_near and hit_far are its chance to hit a man standing in
## the open at point blank and at full range (for a vehicle: one seen from
## the front). Everything that spoils the shooter's aim multiplies that
## chance; `spread` turns the result into the standard deviation in metres
## the rounds have around the point of aim. What they then hit depends on what
## stands there, so stance and cover need no factors of their own.
##
## Sizes across the map are the map's (vehicles as large as they are drawn);
## heights are life size, and the view stretches them like its figures.

## Width and height of a standing man, and the front of a typical vehicle.
const MAN: Vector2 = Vector2(0.5, 1.8)
const CAR: Vector2 = Vector2(14.0, 2.4)
const CAR_HEIGHT: float = 2.4
const WRECK_HEIGHT: float = 1.8
## Height of a man per Soldier.Stance, and of his gun.
const STANCE_HEIGHT: Array[float] = [1.8, 1.15, 0.45]
const MUZZLE: Array[float] = [1.5, 1.0, 0.3]
const CAR_MUZZLE: float = 2.0
## What a man fighting from cover shows over it, or beside something taller
## than BREAST; and what is left once he ducks (suppressed to PRONE_AT).
const HEAD: float = 0.45
const PEEK: float = 0.1
const LEAN: float = 0.22
const LEAN_PEEK: float = 0.05
const BREAST: float = 1.35
## Behind this much cover (CoverObject.cover and the like) men duck.
const SHIELDED: float = 0.3
## A target on the move, and spread of lobbed shells: this many metres at a
## perfect aim, more as the square root of the chance falls.
const MOVING_SPREAD: float = 1.2
const LOB_SPREAD_M: float = 5.5

## Armour by the face a round meets, as shares of the front's.
enum Face { FRONT, SIDE, REAR, ROOF }
const ROOF_ARMOR: float = 0.3
const ROOF_DAMAGE: float = 1.3
## Armour looks thicker at an angle, at most this much.
const SLOPE_MAX: float = 3.0
## Shallower than this (cosine) a round that would not go through glances off.
const GLANCE: float = 0.42
## Solid shot loses this share of its penetration by full range.
const PEN_LOSS: float = 0.2

const STEPS: int = 256
const NORMALS: int = 4096
const SQRT2: float = 1.41421356
static var _man: PackedFloat32Array = PackedFloat32Array()
static var _car: PackedFloat32Array = PackedFloat32Array()
static var _normal: PackedFloat32Array = PackedFloat32Array()


## Works out the tables now rather than on the first shot.
static func prepare() -> void:
	if not _normal.is_empty():
		return
	_man = _spreads(MAN)
	_car = _spreads(CAR)
	_normal.resize(NORMALS)
	for i: int in NORMALS:
		var want: float = (i + 0.5) / NORMALS * 2.0 - 1.0
		var lo: float = -5.0
		var hi: float = 5.0
		for k: int in 30:
			var mid: float = (lo + hi) * 0.5
			if _erf(mid / SQRT2) < want:
				lo = mid
			else:
				hi = mid
		_normal[i] = (lo + hi) * 0.5


## Two independent draws from the normal distribution.
static func scatter(rng: SimRng) -> Vector2:
	var u: int = rng.next_u32()
	return Vector2(_normal[(u >> 4) & (NORMALS - 1)], _normal[(u >> 18) & (NORMALS - 1)])


## Spread (metres) with which `chance` of the rounds hit a standing man, or a
## vehicle's front.
static func spread(chance: float, car: bool) -> float:
	prepare()
	if chance >= 1.0:
		return 0.0
	var at: float = clampf(chance, 0.004, 0.996) * STEPS
	var i: int = mini(int(at), STEPS - 1)
	var t: PackedFloat32Array = _car if car else _man
	return lerpf(t[i], t[i + 1], at - i)


## Chance that a round with this spread, aimed at the middle of a target of
## `size`, hits it.
static func on_target(sigma: float, size: Vector2) -> float:
	if sigma <= 0.0:
		return 1.0
	return _erf(size.x * 0.5 / (sigma * SQRT2)) * _erf(size.y * 0.5 / (sigma * SQRT2))


## Height a man in the open shows, or behind cover he fights over.
static func shown(stance: int, behind_cover: bool) -> float:
	if behind_cover:
		return PEEK if stance == Soldier.Stance.PRONE else HEAD
	return STANCE_HEIGHT[stance]


# --- For the AI: judging a shot without firing it ---

## Chance that one round of `w` hits a man `dist_m` away; prone behind cover
## means ducked. The shooter stands calm and still.
static func hit_chance(w: SoldierWeapon, dist_m: float, stance: int, behind_cover: bool) -> float:
	if dist_m > w.range_m:
		return 0.0
	var sigma: float = spread(lerpf(w.hit_near, w.hit_far, dist_m / w.range_m), false)
	return on_target(sigma, Vector2(MAN.x, shown(stance, behind_cover)))


## The same on a vehicle's front.
static func vehicle_hit_chance(w: SoldierWeapon, dist_m: float) -> float:
	return 0.0 if dist_m > w.range_m else lerpf(w.hit_near, w.hit_far, dist_m / w.range_m)


## Damage of one hit of `w`, fired from `from`, on `v` as it stands: the side
## it meets, the angle and the range counted.
static func vehicle_harm(w: SoldierWeapon, from: Vector2, v: CombatVehicle) -> float:
	var way: Vector2 = v.ground_pos() - from
	var d: float = way.length()
	if d <= 0.0:
		return w.damage
	if w.flight == SoldierWeapon.Flight.GUIDED or w.flight == SoldierWeapon.Flight.LOB:
		return armour_damage(w, v, Face.ROOF, 1.0, d)
	var met: Vector2 = face_met(v, way / d)
	return armour_damage(w, v, int(met.x) as Face, met.y, d)


# --- Armour ---

## The face of `v` that a level round flying along `way` (unit vector) at its
## middle meets, and the cosine of the angle to it: (Face, cosine).
static func face_met(v: CombatVehicle, way: Vector2) -> Vector2:
	var ahead: float = way.dot(v.facing)
	var across: float = absf(way.cross(v.facing))
	# Whichever pair of faces the line through the middle leaves by.
	if absf(ahead) * v.half.y >= across * v.half.x:
		return Vector2(Face.FRONT if ahead < 0.0 else Face.REAR, absf(ahead))
	return Vector2(Face.SIDE, across)


static func face_armor(armor: int, face: Face) -> float:
	match face:
		Face.SIDE:
			return armor * SoldierRules.SIDE_ARMOR
		Face.REAR:
			return armor * SoldierRules.REAR_ARMOR
		Face.ROOF:
			return armor * ROOF_ARMOR
	return armor


## Points of armour by which `w` falls short on `face` of `v` after `dist_m`
## of flight, meeting it at an angle of cosine `cosine`; 0 or less: through.
static func short_by(w: SoldierWeapon, v: CombatVehicle, face: Face, cosine: float, dist_m: float) -> float:
	var pen: float = w.pierce
	if w.flight == SoldierWeapon.Flight.SHELL or w.flight == SoldierWeapon.Flight.BULLET:
		pen *= 1.0 - PEN_LOSS * clampf(dist_m / maxf(1.0, w.range_m), 0.0, 1.0)
	return face_armor(v.armor, face) * minf(SLOPE_MAX, 1.0 / maxf(0.01, cosine)) - pen


## Damage of a hit there, before anyone's bonuses. What does not go through
## still knocks about sights, tracks and crew, less the thicker the plate.
static func armour_damage(w: SoldierWeapon, v: CombatVehicle, face: Face, cosine: float, dist_m: float) -> float:
	if v.armor < 0:
		return SoldierCombat.damage(w, true)
	var out: float = w.damage / (1.0 + maxf(0.0, short_by(w, v, face, cosine, dist_m)) * SoldierRules.ARMOR_K)
	match face:
		Face.SIDE:
			out *= SoldierRules.SIDE_DAMAGE
		Face.REAR:
			out *= SoldierRules.REAR_DAMAGE
		Face.ROOF:
			out *= ROOF_DAMAGE
	return out


# --- Tables ---

static func _spreads(size: Vector2) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(STEPS + 1)
	for i: int in STEPS + 1:
		var want: float = clampf(float(i) / STEPS, 0.002, 0.998)
		var lo: float = 0.01
		var hi: float = 200.0
		for k: int in 40:
			var mid: float = (lo + hi) * 0.5
			if on_target(mid, size) > want:
				lo = mid
			else:
				hi = mid
		out[i] = (lo + hi) * 0.5
	return out


## Abramowitz and Stegun 7.1.26, good to 1.5e-7.
static func _erf(x: float) -> float:
	var t: float = 1.0 / (1.0 + 0.3275911 * absf(x))
	var y: float = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-x * x)
	return y if x >= 0.0 else -y
