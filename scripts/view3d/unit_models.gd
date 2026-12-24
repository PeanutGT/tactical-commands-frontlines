class_name UnitModels
extends RefCounted
## The low-poly models of soldiers and vehicles, built in code from ModelKit
## parts the first time each is asked for. Metres, x across, y up, z forward;
## a turret's mesh turns around its own origin, which sits at `mount` on the
## hull. Types are told apart from above by outline: hull size, turret shape
## and gun length for vehicles, headgear, pack and weapon for soldiers. They
## are painted in their army's camouflage; the side's own colour is on roofs,
## the back ends of the track guards, helmets and arms.

enum Man { RIFLE, LEADER, MG, MEDIC, LAUNCHER, SNIPER, ENGINEER }
enum Pose { STAND, CROUCH, PRONE }

const STEEL: Color = Color(0.3, 0.31, 0.32)
const RUBBER: Color = Color(0.2, 0.2, 0.19)
const GLASS: Color = Color(0.16, 0.24, 0.3)
const CANVAS: Color = Color(0.45, 0.42, 0.3)
const TROUSERS: Color = Color(0.3, 0.32, 0.26)
const SKIN: Color = Color(0.8, 0.62, 0.48)
const WHITE: Color = Color(0.92, 0.92, 0.9)
const RED: Color = Color(0.8, 0.12, 0.1)
const YELLOW: Color = Color(0.9, 0.7, 0.15)
## Masks for ModelKit.paint: camouflage, and the side's colour.
const CAMO: float = -1.0
const SIDE: float = 1.0
## Brightness of parts in camouflage or the side's colour.
const HULL: Color = Color(0.86, 0.86, 0.86)
const DECK: Color = Color(1.0, 1.0, 1.0)
const PLATE: Color = Color(0.66, 0.66, 0.66)

## Infantry card -> what its men who carry the card's weapon look like.
const TEAM_MEN: Dictionary[StringName, Man] = {
	&"sniper": Man.SNIPER, &"javelin": Man.LAUNCHER, &"bazooka": Man.LAUNCHER,
	&"thermobaric": Man.LAUNCHER, &"loitering": Man.LAUNCHER,
}


class Car:
	extends RefCounted
	var hull: ArrayMesh
	## Null when nothing on it turns.
	var turret: ArrayMesh
	var mount: Vector3 = Vector3.ZERO


static var _cars: Dictionary[StringName, Car] = {}
static var _men: Dictionary[int, ArrayMesh] = {}


## Which figure soldier `s` is drawn as.
static func man_of(s: Soldier) -> Man:
	if s.role == Soldier.Role.MEDIC:
		return Man.MEDIC
	if s.role == Soldier.Role.MG:
		return Man.MG
	var card: StringName = s.squad.type.id
	if s.weapon != null and s.weapon.name == &"main" and TEAM_MEN.has(card):
		return TEAM_MEN[card]
	if card == &"engineer":
		return Man.ENGINEER
	return Man.LEADER if s.squad.leader == s else Man.RIFLE


static func man(kind: Man, pose: Pose) -> ArrayMesh:
	var key: int = kind * Pose.size() + pose
	if not _men.has(key):
		_men[key] = _build_man(kind, pose)
	return _men[key]


## Whether vehicle type `id` has a model of its own.
static func has_car(id: StringName) -> bool:
	return CARS.has(id)


## The model of vehicle type `id` (an APC for types without one).
static func car(id: StringName) -> Car:
	var key: StringName = id if CARS.has(id) else &"apc"
	if not _cars.has(key):
		_cars[key] = _build_car(key)
	return _cars[key]


# --- Soldiers -----------------------------------------------------------------

static func _build_man(kind: Man, pose: Pose) -> ArrayMesh:
	var k: ModelKit = ModelKit.new()
	if pose == Pose.PRONE:
		_prone_body(k, kind)
	else:
		_upright_body(k, kind, 0.0 if pose == Pose.STAND else -0.42)
	return k.build()


## Standing, or crouched with everything above the legs `drop` lower.
static func _upright_body(k: ModelKit, kind: Man, drop: float) -> void:
	var y: float = drop
	k.paint(TROUSERS)
	if drop == 0.0:
		for s: float in [-1.0, 1.0]:
			k.swing(s).box(Vector3(0.16 * s, 0.45, 0.0), Vector3(0.24, 0.9, 0.3))
	else:
		k.box(Vector3(-0.2, 0.3, 0.15), Vector3(0.26, 0.55, 0.55))
		k.box(Vector3(0.2, 0.18, -0.2), Vector3(0.26, 0.34, 0.7))
	k.swing(0.0)
	# Body, shoulders and pack.
	k.paint(HULL, CAMO).taper(Vector3(0, 0.85 + y, 0), Vector2(0.52, 0.36), Vector2(0.78, 0.42), 0.62)
	k.paint(CANVAS).box(Vector3(0, 1.18 + y, 0.23), Vector3(0.42, 0.36, 0.12))
	_pack(k, kind, Vector3(0, 1.2 + y, -0.36), false)
	_head(k, kind, Vector3(0, 1.66 + y, 0.04))
	# Arms reach to the weapon.
	k.paint(HULL, SIDE)
	k.bar(Vector3(0.36, 1.36 + y, 0.0), Vector3(0.2, 1.14 + y, 0.46), 0.1, 4)
	k.bar(Vector3(-0.36, 1.36 + y, 0.0), Vector3(0.06, 1.14 + y, 0.62), 0.1, 4)
	if kind == Man.LAUNCHER:
		_weapon(k, kind, Vector3(-0.36, 1.58 + y, 0.1))
	else:
		_weapon(k, kind, Vector3(0.14, 1.2 + y, 0.3))


static func _prone_body(k: ModelKit, kind: Man) -> void:
	k.paint(TROUSERS)
	k.bar(Vector3(0.12, 0.15, -0.3), Vector3(0.32, 0.12, -1.15), 0.14, 4)
	k.bar(Vector3(-0.12, 0.15, -0.3), Vector3(-0.32, 0.12, -1.15), 0.14, 4)
	k.paint(HULL, CAMO).box(Vector3(0, 0.2, 0.05), Vector3(0.68, 0.32, 0.85))
	_pack(k, kind, Vector3(0, 0.44, -0.1), true)
	_head(k, kind, Vector3(0, 0.36, 0.66))
	k.paint(HULL, SIDE)
	k.bar(Vector3(0.36, 0.22, 0.4), Vector3(0.2, 0.22, 0.95), 0.1, 4)
	k.bar(Vector3(-0.36, 0.22, 0.4), Vector3(0.05, 0.22, 1.0), 0.1, 4)
	_weapon(k, kind, Vector3(-0.3 if kind == Man.LAUNCHER else 0.12, 0.3, 0.85))


static func _pack(k: ModelKit, kind: Man, at: Vector3, lying: bool) -> void:
	var size: Vector3 = Vector3(0.44, 0.2, 0.5) if lying else Vector3(0.44, 0.5, 0.24)
	match kind:
		Man.MEDIC:
			k.paint(WHITE).box(at, size * 1.15)
			var top: Vector3 = at + Vector3(0, size.y * 0.6, 0)
			k.paint(RED).box(top, Vector3(0.4, 0.06, 0.12))
			k.box(top, Vector3(0.12, 0.07, 0.3))
		Man.LEADER:
			k.paint(Color(0.24, 0.27, 0.2)).box(at, size)
			k.paint(STEEL).bar(at + Vector3(-0.18, 0.1, 0), at + Vector3(-0.18, 1.15, -0.25), 0.03, 4)
		Man.ENGINEER:
			k.paint(YELLOW).box(at, size * 1.1)
			k.paint(STEEL).bar(at + Vector3(0.3, -0.3, 0), at + Vector3(0.3, 0.5, 0), 0.05, 4)
		Man.MG:
			k.paint(CANVAS).box(at, size * 1.2)
		_:
			k.paint(CANVAS).box(at, size)


static func _head(k: ModelKit, kind: Man, at: Vector3) -> void:
	k.paint(SKIN).box(at + Vector3(0, -0.08, 0.05), Vector3(0.24, 0.22, 0.26))
	match kind:
		Man.MEDIC:
			k.paint(WHITE)
		Man.ENGINEER:
			k.paint(YELLOW)
		Man.SNIPER:
			k.paint(Color(0.34, 0.38, 0.22))
		_:
			k.paint(DECK, SIDE)
	k.taper(at + Vector3(0, 0.02, 0), Vector2(0.46, 0.5), Vector2(0.28, 0.32), 0.22)


static func _weapon(k: ModelKit, kind: Man, at: Vector3) -> void:
	k.paint(STEEL)
	match kind:
		Man.MG:
			k.box(at + Vector3(0, 0, 0.1), Vector3(0.16, 0.2, 0.7))
			k.bar(at + Vector3(0, 0.02, 0.4), at + Vector3(0, 0.02, 1.15), 0.06, 5)
			k.paint(YELLOW).box(at + Vector3(0.2, -0.04, 0.12), Vector3(0.22, 0.2, 0.26))
		Man.SNIPER:
			k.box(at, Vector3(0.1, 0.16, 0.7))
			k.bar(at + Vector3(0, 0.02, 0.3), at + Vector3(0, 0.02, 1.5), 0.045, 5)
			k.bar(at + Vector3(0, 0.16, -0.05), at + Vector3(0, 0.16, 0.35), 0.06, 5)
		Man.LAUNCHER:
			k.paint(Color(0.33, 0.37, 0.24)).bar(at + Vector3(0, 0, -0.75), at + Vector3(0, 0, 0.85), 0.16, 6)
			k.paint(STEEL).bar(at + Vector3(0, 0, 0.85), at + Vector3(0, 0, 1.1), 0.21, 6)
			k.box(at + Vector3(0.16, 0.02, 0.2), Vector3(0.16, 0.24, 0.3))
		_:
			k.box(at, Vector3(0.11, 0.17, 0.62))
			k.bar(at + Vector3(0, 0.02, 0.25), at + Vector3(0, 0.02, 0.78), 0.045, 4)


# --- Vehicles -----------------------------------------------------------------

## Vehicle type -> the function that builds it.
static var CARS: Dictionary[StringName, Callable] = {
	&"light_tank": _light_tank, &"tank": _tank, &"heavy_tank": _heavy_tank,
	&"breakthrough_tank": _breakthrough_tank, &"tank_destroyer": _tank_destroyer,
	&"apc": _apc, &"ifv": _ifv, &"scout_car": _scout_car, &"spg": _spg,
	&"mortar": _mortar, &"mrl": _mrl, &"aa_vehicle": _aa_vehicle,
	&"bridge_layer": _bridge_layer, &"recovery_vehicle": _recovery_vehicle, &"supply_truck": _supply_truck,
}


## Each builder adds the hull to `h` and the turret to `t` (around its own
## origin) and returns where the turret sits.
static func _build_car(id: StringName) -> Car:
	var h: ModelKit = ModelKit.new()
	var t: ModelKit = ModelKit.new()
	var c: Car = Car.new()
	c.mount = CARS[id].call(h, t)
	c.hull = h.build()
	if t.triangles() > 0:
		c.turret = t.build()
	return c


## Tracks `length` long on both sides of a hull `width` wide over all, with
## the hull between them up to `deck` and a sloped nose.
static func _tracked(k: ModelKit, length: float, width: float, deck: float, track_w: float = 0.62) -> void:
	var l: float = length * 0.5
	var side: PackedVector2Array = PackedVector2Array([Vector2(-l, 0.55), Vector2(-l + 0.5, 0.0), Vector2(l - 0.6, 0.0),
		Vector2(l, 0.6), Vector2(l - 0.3, 1.0), Vector2(-l + 0.3, 1.0)])
	for s: float in [-1.0, 1.0]:
		var outer: float = s * width * 0.5
		var inner: float = outer - s * track_w
		k.paint(RUBBER).profile(side, minf(outer, inner), maxf(outer, inner))
		k.paint(PLATE, CAMO).box(Vector3(outer - s * track_w * 0.5, 1.06, -0.15), Vector3(track_w + 0.06, 0.14, length - 0.9))
		_mark(k, Vector3(outer - s * track_w * 0.5, 1.15, -length * 0.27), track_w + 0.08, length * 0.32)
	var half: float = width * 0.5 - track_w + 0.02
	k.paint(HULL, CAMO).profile(PackedVector2Array([Vector2(-l + 0.1, 0.45), Vector2(l - 0.5, 0.35), Vector2(l - 0.05, 0.75),
		Vector2(l - 1.5, deck), Vector2(-l + 0.15, deck)]), -half, half)
	# Engine grilles on the back deck.
	k.paint(STEEL)
	for i: int in 3:
		k.box(Vector3(0, deck + 0.02, -l + 0.5 + i * 0.36), Vector3(half * 1.5, 0.06, 0.17))


## Recognition panel in the side's colour: a flat slab on top of a part.
static func _mark(k: ModelKit, at: Vector3, width: float, length: float) -> void:
	k.paint(DECK, SIDE).box(at, Vector3(width, 0.08, length))


## `count` wheels a side.
static func _wheels(k: ModelKit, count: int, length: float, width: float, radius: float) -> void:
	k.paint(RUBBER)
	for i: int in count:
		var z: float = lerpf(-length * 0.5 + radius * 1.3, length * 0.5 - radius * 1.4, float(i) / (count - 1))
		for s: float in [-1.0, 1.0]:
			k.bar(Vector3(s * (width * 0.5 - 0.36), radius, z), Vector3(s * width * 0.5, radius, z), radius, 8)


static func _gun(k: ModelKit, from: Vector3, length: float, radius: float, rise: float = 0.0, brake: bool = false) -> void:
	var tip: Vector3 = from + Vector3(0, rise, length)
	k.paint(PLATE, CAMO).bar(from, from.lerp(tip, 0.3), radius * 1.6, 6)
	k.paint(STEEL).bar(from, tip, radius, 6)
	if brake:
		k.bar(from.lerp(tip, 0.92), tip + (tip - from).normalized() * 0.15, radius * 1.9, 6)


static func _light_tank(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 5.4, 2.8, 1.3, 0.5)
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.1), Vector2(1.7, 2.0), Vector2(1.1, 1.3), 0.62)
	_mark(t, Vector3(0, 0.63, -0.1), 1.1, 1.3)
	t.paint(STEEL).bar(Vector3(0.3, 0.6, -0.3), Vector3(0.3, 0.72, -0.3), 0.26, 8)
	_gun(t, Vector3(0, 0.32, 0.8), 2.5, 0.11)
	return Vector3(0, 1.3, 0.1)


static func _tank(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 6.8, 3.6, 1.4)
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.2), Vector2(2.5, 2.7), Vector2(1.8, 1.9), 0.75, -0.2)
	_mark(t, Vector3(0, 0.76, -0.4), 1.8, 1.9)
	t.paint(HULL, CAMO).taper(Vector3(0, 0.08, 1.35), Vector2(1.9, 0.9), Vector2(1.2, 0.3), 0.5, -0.2)
	t.paint(CANVAS).box(Vector3(0, 0.36, -1.75), Vector3(2.2, 0.5, 0.6))
	t.paint(STEEL).bar(Vector3(0.45, 0.72, -0.35), Vector3(0.45, 0.88, -0.35), 0.32, 8)
	_gun(t, Vector3(0, 0.38, 1.4), 3.6, 0.14)
	return Vector3(0, 1.4, -0.1)


static func _heavy_tank(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 7.6, 4.1, 1.55, 0.76)
	# Armour bricks on the nose.
	h.paint(PLATE, CAMO)
	for i: int in 4:
		h.box(Vector3(-0.96 + i * 0.64, 1.42, 2.55), Vector3(0.54, 0.24, 0.6))
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.3), Vector2(3.1, 3.4), Vector2(2.3, 2.4), 0.95, -0.2)
	_mark(t, Vector3(0, 0.96, -0.5), 2.3, 2.4)
	t.paint(PLATE, CAMO)
	for s: float in [-1.0, 1.0]:
		t.box(Vector3(s * 1.05, 0.45, 1.35), Vector3(0.9, 0.6, 0.7))
	t.paint(STEEL).bar(Vector3(0.6, 0.9, -0.5), Vector3(0.6, 1.1, -0.5), 0.36, 8)
	t.bar(Vector3(-0.6, 0.9, -0.5), Vector3(-0.6, 1.02, -0.5), 0.32, 8)
	_gun(t, Vector3(0, 0.45, 1.4), 4.0, 0.19, 0.0, true)
	return Vector3(0, 1.55, -0.2)


static func _breakthrough_tank(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 8.6, 4.7, 1.7, 0.95)
	h.paint(PLATE, CAMO).box(Vector3(0, 1.0, 4.1), Vector3(3.6, 0.9, 0.35))
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.4), Vector2(3.6, 4.0), Vector2(2.7, 2.8), 1.1, -0.2)
	_mark(t, Vector3(0, 1.11, -0.6), 2.7, 2.8)
	t.paint(PLATE, CAMO).box(Vector3(0, 0.55, 1.7), Vector3(2.6, 0.7, 0.5))
	t.paint(STEEL).bar(Vector3(0.8, 1.05, -0.8), Vector3(0.8, 1.3, -0.8), 0.4, 8)
	t.bar(Vector3(-0.8, 1.05, -0.8), Vector3(-0.8, 1.3, -0.8), 0.4, 8)
	# Two guns side by side.
	for s: float in [-0.55, 0.55]:
		_gun(t, Vector3(s, 0.55, 1.8), 3.7, 0.18, 0.0, true)
	return Vector3(0, 1.7, -0.3)


## Low hull, a flat open mount far back and a gun longer than the vehicle.
static func _tank_destroyer(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 6.6, 3.3, 1.15, 0.55)
	t.paint(DECK, CAMO).profile(PackedVector2Array([Vector2(-1.3, 0.0), Vector2(1.9, 0.0), Vector2(0.6, 0.6), Vector2(-1.3, 0.75)]), -1.15, 1.15)
	_mark(t, Vector3(0, 0.68, 0.05), 2.0, 0.95)
	t.paint(STEEL).box(Vector3(0, 0.74, -0.85), Vector3(1.5, 0.1, 0.7))
	_gun(t, Vector3(0, 0.36, 1.2), 5.2, 0.15, 0.0, true)
	return Vector3(0, 1.15, -0.8)


## Eight wheels, a long flat roof with hatches and only a small gun ring.
static func _apc(h: ModelKit, t: ModelKit) -> Vector3:
	_wheels(h, 4, 6.8, 3.0, 0.55)
	h.paint(HULL, CAMO).profile(PackedVector2Array([Vector2(-3.4, 0.6), Vector2(2.9, 0.6), Vector2(3.5, 1.05), Vector2(1.9, 2.0), Vector2(-3.4, 2.0)]), -1.2, 1.2)
	h.paint(PLATE, CAMO).box(Vector3(0, 1.1, -0.1), Vector3(2.9, 0.16, 6.2))
	h.paint(DECK, SIDE).box(Vector3(0, 2.04, -1.9), Vector3(1.7, 0.12, 2.2))
	h.paint(STEEL).box(Vector3(0, 2.12, -1.9), Vector3(0.08, 0.06, 2.2))
	h.paint(GLASS).box(Vector3(0.5, 1.78, 2.25), Vector3(0.7, 0.3, 0.3))
	h.box(Vector3(-0.5, 1.78, 2.25), Vector3(0.7, 0.3, 0.3))
	t.paint(PLATE, CAMO).bar(Vector3.ZERO, Vector3(0, 0.3, 0), 0.5, 8)
	_gun(t, Vector3(0, 0.35, 0.2), 1.3, 0.08)
	return Vector3(0, 2.0, 0.6)


## Tracked box with a real turret: autocannon and a missile box beside it.
static func _ifv(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 6.4, 3.2, 1.75, 0.5)
	h.paint(DECK, CAMO).box(Vector3(0, 1.8, -2.1), Vector3(1.5, 0.12, 1.4))
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.1), Vector2(1.9, 2.0), Vector2(1.4, 1.4), 0.65)
	_mark(t, Vector3(0, 0.66, -0.1), 1.4, 1.4)
	t.paint(CANVAS).box(Vector3(-1.2, 0.5, 0.1), Vector3(0.5, 0.5, 1.5))
	_gun(t, Vector3(0.15, 0.35, 0.8), 2.5, 0.08)
	return Vector3(0, 1.75, 0.2)


static func _scout_car(h: ModelKit, t: ModelKit) -> Vector3:
	_wheels(h, 2, 4.8, 2.4, 0.55)
	h.paint(HULL, CAMO).taper(Vector3(0, 0.55, 1.5), Vector2(1.7, 1.6), Vector2(1.5, 1.4), 0.7)
	_mark(h, Vector3(0, 1.26, 1.5), 1.5, 1.3)
	h.paint(HULL, CAMO)
	h.taper(Vector3(0, 0.55, -0.7), Vector2(2.0, 3.0), Vector2(1.5, 2.2), 1.35, -0.1)
	h.paint(GLASS).taper(Vector3(0, 1.25, 0.65), Vector2(1.6, 0.5), Vector2(1.4, 0.1), 0.55, -0.15)
	h.paint(RUBBER).bar(Vector3(0, 1.2, -2.2), Vector3(0, 1.2, -2.45), 0.42, 8)
	t.paint(STEEL).bar(Vector3.ZERO, Vector3(0, 0.2, 0), 0.42, 8)
	t.paint(PLATE, CAMO).box(Vector3(0, 0.4, 0.35), Vector3(0.9, 0.5, 0.1))
	_gun(t, Vector3(0, 0.4, 0.3), 1.4, 0.08)
	return Vector3(0, 1.9, -0.8)


## Big square turret at the back, very long raised barrel.
static func _spg(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 6.8, 3.4, 1.35, 0.55)
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.3), Vector2(2.9, 3.2), Vector2(2.5, 2.7), 1.35)
	_mark(t, Vector3(0, 1.36, 0.35), 2.5, 1.3)
	t.paint(STEEL).box(Vector3(0.7, 1.38, -0.6), Vector3(0.7, 0.1, 0.7))
	t.paint(PLATE, CAMO).box(Vector3(-0.6, 1.4, -0.5), Vector3(0.9, 0.14, 1.3))
	_gun(t, Vector3(0, 0.75, 1.2), 5.4, 0.18, 1.3, true)
	return Vector3(0, 1.35, -1.3)


## Open-topped carrier with a short fat tube pointing up.
static func _mortar(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 5.4, 3.0, 1.2, 0.5)
	h.paint(HULL, CAMO)
	for s: float in [-1.0, 1.0]:
		h.box(Vector3(s * 1.05, 1.5, -0.7), Vector3(0.16, 0.65, 3.2))
		_mark(h, Vector3(s * 1.05, 1.85, -0.7), 0.3, 3.2)
		h.paint(HULL, CAMO)
	h.box(Vector3(0, 1.5, 0.95), Vector3(2.2, 0.65, 0.16))
	h.paint(Color(0.17, 0.17, 0.16)).box(Vector3(0, 1.24, -0.7), Vector3(1.95, 0.08, 3.1))
	t.paint(PLATE, CAMO).bar(Vector3.ZERO, Vector3(0, 0.16, 0), 0.75, 8)
	t.paint(STEEL).bar(Vector3(0, 0.15, -0.5), Vector3(0, 1.75, 0.95), 0.27, 8)
	return Vector3(0, 1.25, -0.8)


## Truck with a slanted box of rocket tubes.
static func _mrl(h: ModelKit, t: ModelKit) -> Vector3:
	_wheels(h, 4, 7.4, 2.9, 0.52)
	h.paint(PLATE, CAMO).box(Vector3(0, 0.95, -0.7), Vector3(2.1, 0.35, 5.8))
	h.paint(HULL, CAMO).taper(Vector3(0, 0.7, 2.75), Vector2(2.6, 1.8), Vector2(2.3, 1.2), 1.45, -0.1)
	_mark(h, Vector3(0, 2.16, 2.65), 2.3, 1.2)
	h.paint(GLASS).taper(Vector3(0, 1.5, 3.2), Vector2(2.2, 0.7), Vector2(2.1, 0.2), 0.5, -0.15)
	# The box points forward and up; its tubes show as dark rings in front.
	var up: Vector3 = Vector3(0, 0.45, 1.0).normalized()
	var lift: Vector3 = up.cross(Vector3.RIGHT).normalized()
	var back: Vector3 = Vector3(0, 0.7, -1.7)
	t.paint(STEEL).bar(Vector3.ZERO, Vector3(0, 0.5, 0), 0.7, 8)
	for x: int in 4:
		for y: int in 2:
			var from: Vector3 = back + Vector3((x - 1.5) * 0.62, 0, 0) + lift * (y * 0.56)
			t.paint(DECK if (x + y) % 2 == 0 else HULL, CAMO).bar(from, from + up * 3.4, 0.3, 6)
			t.paint(Color(0.1, 0.1, 0.1)).bar(from + up * 3.38, from + up * 3.46, 0.22, 6)
	return Vector3(0, 1.1, -1.2)


## Two pairs of barrels raised on either side of a radar dish.
static func _aa_vehicle(h: ModelKit, t: ModelKit) -> Vector3:
	_tracked(h, 6.2, 3.2, 1.35, 0.55)
	t.paint(DECK, CAMO).taper(Vector3(0, 0, -0.2), Vector2(1.7, 2.3), Vector2(1.3, 1.7), 0.9)
	_mark(t, Vector3(0, 0.91, -0.2), 1.3, 1.7)
	t.paint(PLATE, CAMO)
	for s: float in [-1.0, 1.0]:
		t.box(Vector3(s * 1.15, 0.6, 0.0), Vector3(0.55, 0.7, 1.4))
	t.paint(STEEL)
	for x: float in [-1.28, -1.02, 1.02, 1.28]:
		t.bar(Vector3(x, 0.75, 0.6), Vector3(x, 1.95, 2.7), 0.08, 5)
	t.paint(WHITE).taper(Vector3(0, 1.1, -0.95), Vector2(1.5, 0.12), Vector2(1.1, 0.12), 0.85, -0.2)
	return Vector3(0, 1.35, -0.2)


## Folded bridge spans stacked over the whole length.
static func _bridge_layer(h: ModelKit, _t: ModelKit) -> Vector3:
	_tracked(h, 6.8, 3.5, 1.3)
	h.paint(CANVAS)
	for s: float in [-0.85, 0.85]:
		h.taper(Vector3(s, 1.5, 0.3), Vector2(0.95, 6.9), Vector2(0.95, 6.0), 0.4)
	h.paint(STEEL)
	for i: int in 5:
		h.box(Vector3(0, 1.92, -2.4 + i * 1.25), Vector3(2.6, 0.1, 0.22))
	return Vector3.ZERO


## No turret: a cab to the front and a crane arm lying over the deck.
static func _recovery_vehicle(h: ModelKit, _t: ModelKit) -> Vector3:
	_tracked(h, 6.8, 3.5, 1.35)
	h.paint(DECK, CAMO).taper(Vector3(-0.5, 1.35, 1.0), Vector2(1.5, 2.2), Vector2(1.2, 1.6), 0.8)
	_mark(h, Vector3(-0.5, 2.16, 1.0), 1.2, 1.6)
	h.paint(YELLOW).bar(Vector3(0.8, 1.5, 1.8), Vector3(0.8, 2.3, -3.2), 0.2, 4)
	h.box(Vector3(0.8, 1.6, 1.8), Vector3(0.7, 0.6, 0.7))
	h.paint(STEEL).box(Vector3(0, 0.7, 3.45), Vector3(3.3, 0.8, 0.2))
	return Vector3.ZERO


static func _supply_truck(h: ModelKit, _t: ModelKit) -> Vector3:
	_wheels(h, 3, 6.4, 2.6, 0.5)
	h.paint(HULL, CAMO).taper(Vector3(0, 0.6, 2.2), Vector2(2.4, 1.7), Vector2(2.1, 1.1), 1.5, -0.1)
	h.paint(GLASS).taper(Vector3(0, 1.4, 2.65), Vector2(2.0, 0.6), Vector2(1.9, 0.15), 0.5, -0.15)
	h.paint(PLATE, CAMO).box(Vector3(0, 0.95, -0.9), Vector3(2.4, 0.4, 4.2))
	h.paint(CANVAS).taper(Vector3(0, 1.15, -0.9), Vector2(2.4, 4.2), Vector2(1.7, 4.0), 1.2)
	h.paint(DECK, SIDE).box(Vector3(0, 2.36, -0.9), Vector3(1.0, 0.06, 1.0))
	return Vector3.ZERO
