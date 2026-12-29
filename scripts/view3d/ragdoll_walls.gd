class_name RagdollWalls
extends RefCounted
## What one falling man (Ragdoll) can bump into, in his model's space
## (metres, y up): boxes for houses, walls and vehicles, and round bodies for
## other men. Only for the eye.

## How far a man is thrown at most, model metres: what is further off is left out.
const REACH: float = 7.0
## Cover objects lower than this he falls over as if they were not there.
const LOW: float = 0.3
## What gives way, or what one stands in, does not stop him.
const SOFT: Array[int] = [CoverObject.Kind.TRENCH, CoverObject.Kind.RUIN, CoverObject.Kind.HEDGE]
## Most a point already inside something is moved a step, and most by a man:
## he slides out of it, he is not shot out.
const OUT: float = 0.03
const ASIDE: float = 0.02
## Another man: half his width.
const MAN: float = 0.2


class Box:
	extends RefCounted
	var mid: Vector2
	var along: Vector2
	var half: Vector2
	## Height of its top; INF: nobody comes to lie on it.
	var top: float


## Houses and cover objects, which stay where they are, and vehicles, which
## are set anew now and then.
var still_boxes: Array[Box] = []
var cars: Array[Box] = []
## Middles of other men and how high they reach.
var men: PackedVector2Array = PackedVector2Array()
var men_high: PackedFloat32Array = PackedFloat32Array()
## Whether the point last asked about lies on top of something.
var rests: bool = false
## Whether it has just run into a man.
var hit: bool = false

var _into: Transform3D
var _scale: float = 1.0


## `place`: from his space to the world (cells).
func _init(place: Transform3D) -> void:
	_into = place.affine_inverse()
	_scale = _into.basis.x.length()


## Reach in cells.
func reach() -> float:
	return REACH / _scale


func is_empty() -> bool:
	return still_boxes.is_empty() and cars.is_empty()


## A box round `mid` (cells), its length along `along`, `half` its half size in
## cells and `top` the height of its top in the world.
func box(mid: Vector2, along: Vector2, half: Vector2, top: float = INF) -> Box:
	var b: Box = Box.new()
	var m: Vector3 = _into * Vector3(mid.x, 0.0, mid.y)
	var a: Vector3 = _into.basis * Vector3(along.x, 0.0, along.y)
	b.mid = Vector2(m.x, m.z)
	b.along = Vector2(a.x, a.z).normalized()
	b.half = half * _scale
	b.top = top if top == INF else (_into * Vector3(mid.x, top, mid.y)).y
	return b


func add_man(at: Vector2, high: float) -> void:
	var m: Vector3 = _into * Vector3(at.x, 0.0, at.y)
	men.append(Vector2(m.x, m.z))
	men_high.append(high)


## The houses and cover objects near him.
func look_round(world: SoldierWorld, field: HeightField, at: Vector2) -> void:
	var map: GameMap = world.map
	var far: float = reach()
	var seen: Dictionary[int, bool] = {}
	for y: int in range(floori(at.y - far), floori(at.y + far) + 1):
		for x: int in range(floori(at.x - far), floori(at.x + far) + 1):
			var c: Vector2i = Vector2i(x, y)
			if not field.has(c) or not field.is_building(c):
				continue
			var r: Rect2 = Rect2(c, Vector2.ONE)
			var house: int = world.scenery.building_at[map.index_of(c)] if world.scenery != null else -1
			if house >= 0:
				if seen.has(house):
					continue
				seen[house] = true
				r = Rect2(world.scenery.buildings[house].rect)
			still_boxes.append(box(r.get_center(), Vector2.RIGHT, r.size * 0.5))
	if map.cover_objects.is_empty():
		return
	var mpc: float = map.config.meters_per_cell
	seen.clear()
	for k: int in map.cover_index().about(at * mpc, far * mpc):
		var o: CoverObject = map.cover_objects[k]
		var high: float = (RoundFlight.HEIGHT_BROKEN if o.broken else RoundFlight.HEIGHT)[o.kind] * o.tall
		if seen.has(k) or o.kind in SOFT or high < LOW:
			continue
		seen[k] = true
		var c: Vector2 = o.pos / mpc
		still_boxes.append(box(c, Vector2.from_angle(deg_to_rad(o.rot_deg)), Vector2(o.length_m, o.depth_m) * 0.5 / mpc,
			field.stand_at(c) + high / _scale))


## How to move a point at `p`, a step ago at `was`, `thick` round, so that it
## is in no box. It leaves by the side it came from.
func out_of(p: Vector3, was: Vector3, thick: float) -> Vector3:
	var by: Vector3 = Vector3.ZERO
	rests = false
	for list: Array[Box] in [still_boxes, cars] as Array[Array]:
		for b: Box in list:
			var d: Vector2 = Vector2(p.x + by.x, p.z + by.z) - b.mid
			var across: Vector2 = Vector2(-b.along.y, b.along.x)
			var u: float = d.dot(b.along)
			var v: float = d.dot(across)
			var in_u: float = b.half.x + thick - absf(u)
			var in_v: float = b.half.y + thick - absf(v)
			var in_y: float = b.top + thick - p.y
			if in_u <= 0.0 or in_v <= 0.0 or in_y <= 0.0:
				continue
			var e: Vector2 = Vector2(was.x, was.z) - b.mid
			var was_u: float = absf(e.dot(b.along)) - b.half.x - thick
			var was_v: float = absf(e.dot(across)) - b.half.y - thick
			var was_y: float = was.y - b.top - thick
			if was_y > -0.02 and was_u < 0.0 and was_v < 0.0:
				by.y += in_y
				rests = true
				continue
			var most: float = INF
			var by_u: bool = was_u > was_v
			if maxf(was_u, was_v) < -0.005:
				# In it already: out by the nearest side, slowly.
				by_u = in_u < in_v
				most = OUT
			if by_u:
				d = b.along * (signf(e.dot(b.along)) if most == INF else signf(u)) * minf(in_u, most)
			else:
				d = across * (signf(e.dot(across)) if most == INF else signf(v)) * minf(in_v, most)
			by += Vector3(d.x, 0.0, d.y)
	return by


## The same for other men. One he runs into stops him (`hit`); from on top of one he slides off a little at a time.
func aside(p: Vector3, was: Vector3, thick: float) -> Vector3:
	var by: Vector2 = Vector2.ZERO
	hit = false
	for i: int in men.size():
		if p.y - thick > men_high[i]:
			continue
		var d: Vector2 = Vector2(p.x, p.z) - men[i]
		var wide: float = MAN + thick
		var deep: float = wide - d.length()
		if deep <= 0.0:
			continue
		var e: Vector2 = Vector2(was.x, was.z) - men[i]
		if was.y - thick <= men_high[i] and e.length_squared() >= (wide - 0.005) * (wide - 0.005):
			by += men[i] + e.normalized() * wide - Vector2(p.x, p.z)
			hit = true
		else:
			by += (d.normalized() if d.length_squared() > 0.0001 else Vector2.RIGHT) * minf(deep, ASIDE)
	if not hit:
		by = by.limit_length(ASIDE)
	return Vector3(by.x, 0.0, by.y)
