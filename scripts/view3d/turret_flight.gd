class_name TurretFlight
extends RefCounted
## What becomes of the turret of one lost vehicle: the blast under it throws
## it off, or only lifts it, and from then on it is a heavy body that falls,
## tumbles, strikes the ground or the hull, bounces a little and comes to
## rest. Only the picture. Everything in the hull's model space (metres, y up,
## the ground at 0); the same vehicle always goes the same way.

const STEP_SEC: float = 1.0 / 180.0
## At most this many steps in one call, so a late start costs no hitch.
const MOST_STEPS: int = 90
const GRAVITY: float = 11.0
## Speed the blast gives it, metres a second: upwards when thrown off, upwards
## when only lifted, and to the side when thrown off.
const THROWN_UP: Vector2 = Vector2(4.8, 8.2)
const LIFTED_UP: Vector2 = Vector2(1.2, 2.4)
const THROWN_OUT: Vector2 = Vector2(1.4, 3.2)
## Tumbling it gives, radians a second.
const THROWN_SPIN: Vector2 = Vector2(1.6, 4.2)
const LIFTED_SPIN: float = 0.35
## A turret of this many cubic metres gets just that; lighter ones more.
const USUAL_VOLUME: float = 7.0
## Share of the speed kept at a bounce (none below SOFT), and friction.
const BOUNCE: float = 0.22
const SOFT: float = 0.8
const FRICTION: float = 0.65
## Turning lost each second while it touches something.
const GRIND: float = 2.2
## Slower than this for REST_SEC it lies still.
const REST_SPEED: float = 0.12
const REST_SEC: float = 0.35
const LONGEST_SEC: float = 9.0
## Blows harder than this raise dust.
const THUD: float = 2.0

## Where the turret's own origin is, and how it is turned.
var pose: Transform3D = Transform3D.IDENTITY
var resting: bool = false
## Hardest blow since last asked (metres a second), and where.
var thud: float = 0.0
var thud_at: Vector3 = Vector3.ZERO

var _points: PackedVector3Array
var _hull: AABB
var _middle: Vector3
var _inv: Vector3              ## one over its inertia for each kilogram
var _at: Vector3               ## of its middle
var _turned: Quaternion
var _before: Transform3D
var _speed: Vector3
var _spin: Vector3
var _sec: float = 0.0
var _still: float = 0.0

## Turret mesh -> [its outermost points, middle, size].
static var _shapes: Dictionary[ArrayMesh, Array] = {}


func _init(id: int, thrown: bool, model: UnitModels.Car, start: Transform3D) -> void:
	var shape: Array = shape_of(model.turret)
	_points = shape[0]
	_middle = shape[1]
	var size: Vector3 = shape[2]
	_inv = Vector3(12.0 / (size.y * size.y + size.z * size.z), 12.0 / (size.x * size.x + size.z * size.z), 12.0 / (size.x * size.x + size.y * size.y))
	var box: AABB = model.hull.get_aabb()
	_hull = AABB(Vector3(box.position.x, 0.0, box.position.z), Vector3(box.size.x, model.mount.y, box.size.z))
	_turned = start.basis.orthonormalized().get_rotation_quaternion()
	_at = start.origin + _turned * _middle
	pose = Transform3D(Basis(_turned), start.origin)
	_before = pose
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(id)
	var light: float = clampf(pow(USUAL_VOLUME / (size.x * size.y * size.z), 0.17), 0.85, 1.25)
	# The charge goes off below one edge: that side goes up first, and the
	# turret leaves over the other.
	var way: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(-0.9, 0.9) + (PI if rng.randf() < 0.5 else 0.0))
	var over: Vector3 = Vector3.UP.cross(way)
	if thrown:
		_speed = way * rng.randf_range(THROWN_OUT.x, THROWN_OUT.y) + Vector3.UP * rng.randf_range(THROWN_UP.x, THROWN_UP.y) * light
		_spin = over * rng.randf_range(THROWN_SPIN.x, THROWN_SPIN.y) * light + Vector3.UP * rng.randf_range(-1.2, 1.2)
	else:
		_speed = way * 0.25 + Vector3.UP * rng.randf_range(LIFTED_UP.x, LIFTED_UP.y)
		_spin = over * LIFTED_SPIN + Vector3.UP * rng.randf_range(-0.3, 0.3)


## Brings it to `sec` after the vehicle was lost.
func run_to(sec: float) -> void:
	var steps: int = 0
	while not resting and _sec < sec and steps < MOST_STEPS:
		_before = _now()
		_step()
		steps += 1
	var f: float = 1.0 if resting or steps == MOST_STEPS else clampf(1.0 - (_sec - sec) / STEP_SEC, 0.0, 1.0)
	pose = _before.interpolate_with(_now(), f)


func _now() -> Transform3D:
	return Transform3D(Basis(_turned), _at - _turned * _middle)


func _step() -> void:
	_sec += STEP_SEC
	_speed.y -= GRAVITY * STEP_SEC
	_at += _speed * STEP_SEC
	var turn: float = _spin.length() * STEP_SEC
	if turn > 0.000001:
		_turned = (Quaternion(_spin.normalized(), turn) * _turned).normalized()
	var basis: Basis = Basis(_turned)
	var deep: float = 0.0
	var out: Vector3 = Vector3.ZERO
	var touches: bool = false
	for p: Vector3 in _points:
		var arm: Vector3 = basis * (p - _middle)
		var at: Vector3 = _at + arm
		var normal: Vector3 = Vector3.UP
		var depth: float = -at.y
		if depth <= 0.0:
			if not _hull.has_point(at):
				continue
			# Out of the hull by the shortest way.
			depth = _hull.end.y - at.y
			var side: float = _hull.end.x - absf(at.x)
			var far: float = minf(at.z - _hull.position.z, _hull.end.z - at.z)
			if side < depth and side < far:
				depth = side
				normal = Vector3(signf(at.x), 0.0, 0.0)
			elif far < depth:
				depth = far
				normal = Vector3(0.0, 0.0, signf(at.z - _hull.get_center().z))
		touches = true
		if depth > deep:
			deep = depth
			out = normal * depth
		_strike(basis, arm, at, normal)
	if not touches:
		_still = 0.0
		return
	# Up out of what it has sunk into, gently, and grinding to a halt.
	_at += out * 0.2
	_spin *= 1.0 - GRIND * STEP_SEC
	_still = _still + STEP_SEC if _speed.length() + _spin.length() * 0.5 < REST_SPEED else 0.0
	resting = _still > REST_SEC or _sec > LONGEST_SEC


## The blow of the point `arm` from its middle on something facing `normal`.
func _strike(basis: Basis, arm: Vector3, at: Vector3, normal: Vector3) -> void:
	var v: Vector3 = _speed + _spin.cross(arm)
	var into: float = -v.dot(normal)
	if into <= 0.0:
		return
	if into > thud:
		thud = into
		thud_at = at
	var push: float = into * (1.0 + (BOUNCE if into > SOFT else 0.0)) / _yield(basis, arm, normal)
	_shove(basis, arm, normal * push)
	v = _speed + _spin.cross(arm)
	var along: Vector3 = v - normal * v.dot(normal)
	var slide: float = along.length()
	if slide > 0.0001:
		var way: Vector3 = along / slide
		_shove(basis, arm, -way * minf(FRICTION * push, slide / _yield(basis, arm, way)))


## How much speed along `way` a push of 1 there gives the point `arm`.
func _yield(basis: Basis, arm: Vector3, way: Vector3) -> float:
	return 1.0 + _turning(basis, arm.cross(way)).cross(arm).dot(way)


func _shove(basis: Basis, arm: Vector3, push: Vector3) -> void:
	_speed += push
	_spin += _turning(basis, arm.cross(push))


func _turning(basis: Basis, torque: Vector3) -> Vector3:
	return basis * ((torque * basis) * _inv)


## The points of `mesh` that can touch something, its middle and its size.
## Aerials bend and do not count.
static func shape_of(mesh: ArrayMesh) -> Array:
	if _shapes.has(mesh):
		return _shapes[mesh]
	var all: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var xs: PackedFloat32Array = PackedFloat32Array()
	var ys: PackedFloat32Array = PackedFloat32Array()
	var zs: PackedFloat32Array = PackedFloat32Array()
	for v: Vector3 in all:
		xs.append(v.x)
		ys.append(v.y)
		zs.append(v.z)
	xs.sort()
	ys.sort()
	zs.sort()
	var n: int = all.size() - 1
	var low: Vector3 = Vector3(xs[int(n * 0.02)], ys[0], zs[int(n * 0.03)])
	var high: Vector3 = Vector3(xs[int(n * 0.98)], ys[int(n * 0.95)], zs[int(n * 0.93)])
	var points: PackedVector3Array = PackedVector3Array()
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for z: int in range(-1, 2):
				var way: Vector3 = Vector3(x, y, z)
				if way == Vector3.ZERO:
					continue
				var best: Vector3 = Vector3.ZERO
				var most: float = -INF
				for v: Vector3 in all:
					if v.y <= high.y and v.dot(way) > most:
						most = v.dot(way)
						best = v
				if not points.has(best):
					points.append(best)
	# Its underside, for lying across the edge of the hull.
	for x: int in range(-1, 2):
		for z: int in range(-1, 2):
			points.append(Vector3((low.x + high.x) * 0.5 + x * (high.x - low.x) * 0.35, 0.0, (low.z + high.z) * 0.5 + z * (high.z - low.z) * 0.35))
	_shapes[mesh] = [points, (low + high) * 0.5, high - low]
	return _shapes[mesh]
