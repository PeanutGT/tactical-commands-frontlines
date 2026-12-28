class_name Soldiers3D
extends Node3D
## Soldiers and vehicles of the soldier world in the 3D view: one MultiMesh
## per model (UnitModels), so a whole battle is a few dozen draw calls.
## Read-only on the SoldierWorld; positions are world metres turned into
## cells (1 3D unit = 1 cell).
##
## A soldier's model follows his weapon and stance; he glides between ticks,
## swings his legs when he moves, and turns as the simulation turns him. Wounded are dark and lie down, the dead are not drawn. The
## selected ones stand in a ring. Real sizes are a few hundredths of a cell,
## so figures are drawn MAN_SCALE / CAR_SCALE times bigger than life, and a
## little bigger still when zoomed out (set_zoom).

const MAN_SCALE: float = 6.0
const CAR_SCALE: float = 4.4
## About how high men and vehicles are drawn close up, and how far from their
## middle a click still means them (standard cells).
const FIGURE_HIGH: float = 0.5
const MAN_REACH: float = 0.16
const CAR_REACH: float = 0.4
## Vehicles of a card unit stand closer together than those of a section.
const CARD_CAR_SCALE: float = 3.4
## Below this many screen pixels per standard cell (20 m) figures grow, at most by ZOOM_MAX.
const ZOOM_REF_PPC: float = 26.0
const ZOOM_MAX: float = 1.7
## Below this many the simpler models of soldiers and vehicles do.
const NEAR_MEN_PPC: float = 32.0
const NEAR_CARS_PPC: float = 20.0
const SIDE_COLORS: Array[Color] = [Color(0.42, 0.62, 0.92), Color(0.92, 0.4, 0.34)]
const WOUNDED_SHADE: Color = Color(0.45, 0.45, 0.45)
const WRECK_SHADE: Color = Color(0.42, 0.39, 0.36)
const SCRAP_SHADE: Color = Color(0.55, 0.5, 0.45)
## A crushed wreck keeps this share of its height, and sinks to it this fast.
const SCRAP_HIGH: float = 0.24
const SCRAP_RATE: float = 2.5
const WRECK_SIDE: Color = Color(0.6, 0.55, 0.5)
const RING: Color = Color(1.0, 1.0, 1.0)
## Round the enemy being looked at.
const RING_ENEMY: Color = Color(1.0, 0.35, 0.3)
const RING_FOCUS: Color = Color(1.0, 0.85, 0.2)
## Ring radius in metres before the figure's scale, and its lift off the
## ground in cells.
const MAN_RING_M: float = 0.62
const CAR_RING_M: float = 4.0
const RING_LIFT: float = 0.04
## How quickly drawn figures catch up with the simulation's 20 ticks a
## second (per second), and the jump beyond which they do not glide (metres).
const GLIDE: float = 14.0
const GLIDE_MAX_M: float = 30.0
## Men of a squad that builds or digs who go and do it (the others keep
## watch), how far from the middle of it they stand (metres), how fast they
## get there and back (metres a second), and how near counts as there. Only
## the picture: the simulation has them in the squad's formation all along.
const WORKERS: int = 4
const WORK_RING_M: float = 17.0
const WORK_WALK_MPS: float = 14.0
const WORK_THERE_M: float = 0.5
## Card vehicles in the picture: the back axle follows this far behind the
## middle (metres), and they turn at most so fast (radians a second).
const TOW_M: float = 7.0
const TOW_TURN: float = 1.6
## Room a batch starts with; it doubles when full.
const BATCH_START: int = 32

## One MultiMesh and how many of its instances this frame uses.
class Batch:
	extends RefCounted
	var mm: MultiMesh
	var used: int = 0
	var node: MultiMeshInstance3D

	func add(xf: Transform3D, shade: Color, custom: Color) -> void:
		if used >= mm.instance_count:
			_grow()
		mm.set_instance_transform(used, xf)
		mm.set_instance_color(used, shade)
		mm.set_instance_custom_data(used, custom)
		used += 1

	## Resizing clears a MultiMesh, so what is there is copied over.
	func _grow() -> void:
		var old: PackedFloat32Array = mm.buffer if mm.instance_count > 0 else PackedFloat32Array()
		var next: int = maxi(BATCH_START, mm.instance_count * 2)
		mm.instance_count = next
		if not old.is_empty():
			old.resize(old.size() * 2)
			mm.buffer = old


var _world: SoldierWorld
## In a match: Callable(id, side) -> bool, whether the viewer knows squad or
## vehicle `id` (fog); unset draws everything (the prototype).
var shown: Callable
## In a match: ids of the selected squads and vehicles (ringed), and
## Callable() -> int, the one soldier picked (his ring is yellow).
var selected: Dictionary[int, bool] = {}
var focus: Callable
## In a match: ids of the enemy card being looked at.
var inspected: Dictionary[int, bool] = {}
## In a match: Callable(Squad) -> Vector2, what it is building or digging
## (cells), Vector2.INF for nothing; and the game's speed.
var workplace: Callable
var match_speed: float = 1.0
## Soldier id -> where he is drawn while he works or walks back, metres.
var _off_at: Dictionary[int, Vector2] = {}
## In a match: Units3D, whose `modelled` card vehicles are drawn here too.
var cards: Units3D
var _field: HeightField
var _mpc: float = 20.0
var _zoom: float = 1.0
var _far_men: bool = false
var _far_cars: bool = false
var _material: ShaderMaterial
var _car_material: ShaderMaterial
var _batches: Dictionary[ArrayMesh, Batch] = {}
var _rings: Batch
## Frames round the buildings squads are in.
var _frames: Batch
## Soldier or vehicle id -> where it was drawn last, metres.
var _drawn_at: Dictionary[int, Vector2] = {}
## The same -> which way he, or its hull, and its turret were drawn last.
var _drawn_way: Dictionary[int, Vector2] = {}
var _drawn_turret: Dictionary[int, Vector2] = {}
## Vehicle id (card vehicles: below zero) -> how it sits and rolls, and where
## the back axle of each card vehicle was drawn (metres).
var _rides: Dictionary[int, VehicleRide] = {}
var _towed: Dictionary[int, Vector2] = {}
## Height of each crushed wreck as drawn, share of the whole one.
var _scrap: Dictionary[int, float] = {}
var _drawn: int = 0
## Only what stands in here (cells) is drawn; empty: everything.
var seen: Rect2 = Rect2()
## Where soldiers and vehicles were drawn this frame (cells).
var men_at: PackedVector2Array = PackedVector2Array()
var cars_at: PackedVector2Array = PackedVector2Array()


func setup(world: SoldierWorld, field: HeightField) -> void:
	_world = world
	_field = field
	_mpc = world.map.config.meters_per_cell
	_drawn_at.clear()
	_off_at.clear()
	_drawn_way.clear()
	_drawn_turret.clear()
	_scrap.clear()
	_rides.clear()
	_towed.clear()
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/unit_model.gdshader")
		_car_material = vehicle_material()
		var flat: StandardMaterial3D = StandardMaterial3D.new()
		flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flat.vertex_color_use_as_albedo = true
		flat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_rings = _make_batch(_ring_mesh(), flat, false)
		_frames = _make_batch(_frame_mesh(), flat, false)
	refresh()


## Figures grow when the camera shows few pixels per standard cell.
func set_zoom(px_per_cell: float) -> void:
	_zoom = clampf(ZOOM_REF_PPC / maxf(px_per_cell, 0.001), 1.0, ZOOM_MAX)
	_far_men = px_per_cell < NEAR_MEN_PPC
	_far_cars = px_per_cell < NEAR_CARS_PPC


## Writes every batch again from the world (call once per frame). `delta` 0
## puts everything exactly where the simulation has it.
func refresh(delta: float = 0.0) -> void:
	if _world == null:
		return
	for b: Batch in _batches.values():
		b.used = 0
	_rings.used = 0
	_frames.used = 0
	_drawn = 0
	men_at.clear()
	cars_at.clear()
	var follow: float = 1.0 - exp(-GLIDE * delta) if delta > 0.0 else 1.0
	_add_men(follow, delta)
	_add_cars(follow, delta)
	if cards != null:
		_add_card_vehicles(delta)
	for b: Batch in _batches.values():
		b.mm.visible_instance_count = b.used
	_rings.mm.visible_instance_count = _rings.used
	_frames.mm.visible_instance_count = _frames.used


func _add_men(follow: float, delta: float) -> void:
	var focused: int = focus.call() if focus.is_valid() else -1
	var k: float = MAN_SCALE * _zoom
	var in_m: Rect2 = Rect2(seen.position * _mpc, seen.size * _mpc)
	for sq: Squad in _world.squads:
		if shown.is_valid() and not shown.call(sq.id, sq.side):
			continue
		var side: Color = SIDE_COLORS[sq.side]
		var picked: bool = selected.has(sq.id)
		if sq.housed != null:
			_add_frame(sq.housed.rect, RING if picked else SIDE_COLORS[sq.side])
		var work: Vector2 = workplace.call(sq) * _mpc if workplace.is_valid() else Vector2.INF
		var crew: Dictionary[int, Vector2] = {}
		if work.is_finite():
			crew = _crew(sq, work)
		for s: Soldier in sq.soldiers:
			if s.state == Soldier.State.DEAD or s.mounted:
				continue
			var want: Vector2 = s.ground_pos()
			if in_m.has_area() and not in_m.has_point(want):
				continue
			var facing: Vector2 = s.facing
			var walks: bool = false
			var works: bool = false
			if crew.has(s.id) or _off_at.has(s.id):
				var spot: Vector2 = crew.get(s.id, want)
				var from: Vector2 = _off_at.get(s.id, _drawn_at.get(s.id, want))
				want = from.move_toward(spot, WORK_WALK_MPS * match_speed * delta) if delta > 0.0 else spot
				walks = want.distance_to(spot) > WORK_THERE_M and s.is_ok()
				works = crew.has(s.id) and not walks
				if walks:
					facing = (spot - from).normalized()
				elif works:
					facing = (work - want).normalized()
				if crew.has(s.id) or walks:
					_off_at[s.id] = want
				else:
					_off_at.erase(s.id)
			var at: Vector2 = _glide(s.id, want, follow)
			# Behind the walls; the frame says who is in there.
			if _field.is_building(_world.map.cell_of_m(at)):
				continue
			var running: bool = false
			var pose: UnitModels.Pose = UnitModels.Pose.STAND
			if walks or works:
				running = walks
			elif s.state == Soldier.State.WOUNDED or s.stance == Soldier.Stance.PRONE:
				pose = UnitModels.Pose.PRONE
			else:
				running = s.moving
				if s.stance == Soldier.Stance.CROUCH and not running:
					pose = UnitModels.Pose.CROUCH
			var xf: Transform3D = _xform(at, _swing(_drawn_way, s.id, facing, follow), k)
			var beat: float = 0.05 + fposmod(s.id * 0.37, 0.9)
			side.a = beat if running else (-beat if works else 0.0)
			var shade: Color = WOUNDED_SHADE if s.state == Soldier.State.WOUNDED else Color.WHITE
			_batch(UnitModels.man(UnitModels.man_of(s), pose, _far_men)).add(xf, shade, side)
			if works:
				_batch(_shovel_mesh()).add(xf, Color.WHITE, side)
			_drawn += 1
			men_at.append(at / _mpc)
			if picked:
				_add_ring(xf.origin, MAN_RING_M * k / _mpc, RING_FOCUS if s.id == focused else RING)
			elif inspected.has(sq.id):
				_add_ring(xf.origin, MAN_RING_M * k / _mpc, RING_ENEMY)


## Who of `sq` works at `work` (metres), and where each stands round it: the
## nearest ones on their feet, spread so that their ways do not cross.
func _crew(sq: Squad, work: Vector2) -> Dictionary[int, Vector2]:
	var men: Array[Soldier] = []
	for s: Soldier in sq.soldiers:
		if s.is_ok() and not s.mounted and s.role != Soldier.Role.MEDIC:
			men.append(s)
	men.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		var da: float = a.ground_pos().distance_squared_to(work)
		var db: float = b.ground_pos().distance_squared_to(work)
		return da < db or (da == db and a.id < b.id))
	men.resize(mini(men.size(), WORKERS))
	var from: Vector2 = (sq.anchor - work).normalized() if sq.anchor.distance_to(work) > 1.0 else Vector2.DOWN
	men.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		var da: float = (a.ground_pos() - work).dot(from.orthogonal())
		var db: float = (b.ground_pos() - work).dot(from.orthogonal())
		return da > db or (da == db and a.id < b.id))
	var out: Dictionary[int, Vector2] = {}
	for i: int in men.size():
		out[men[i].id] = work + from.rotated((i - (men.size() - 1) * 0.5) * 0.75) * WORK_RING_M
	return out


func _add_cars(follow: float, delta: float) -> void:
	var k: float = CAR_SCALE * _zoom
	var in_m: Rect2 = Rect2(seen.position * _mpc, seen.size * _mpc)
	for v: CombatVehicle in _world.vehicles:
		if in_m.has_area() and not in_m.has_point(v.ground_pos()):
			continue
		if shown.is_valid() and not shown.call(v.id, v.side):
			continue
		var at: Vector2 = _glide(v.id, v.ground_pos(), follow)
		var model: UnitModels.Car = UnitModels.car(v.type.id, _far_cars)
		var shade: Color = WRECK_SHADE if v.dead else Color.WHITE
		var way: Vector2 = _swing(_drawn_way, v.id, v.facing, follow)
		var ride: VehicleRide = _ride(v.id)
		ride.update(at, way, v.half, v.wheels.x > 0.0, v.lock, CAR_SCALE, _field, _mpc, delta if match_speed > 0.0 else 0.0)
		var side: Color = ride.custom(2 if v.dead else v.side)
		var up: Vector3 = ride.up()
		var xf: Transform3D = _xform(at, way, k, up)
		xf.origin.y += ride.lift
		var high: float = 1.0
		if v.flat:
			high = lerpf(_scrap.get(v.id, 1.0), SCRAP_HIGH, 1.0 - exp(-SCRAP_RATE * delta)) if delta > 0.0 else SCRAP_HIGH
			_scrap[v.id] = high
			shade = SCRAP_SHADE.lerp(WRECK_SHADE, inverse_lerp(SCRAP_HIGH, 1.0, high))
			xf.basis.y *= high
		_car_batch(model.hull).add(xf, shade, side)
		if model.turret != null:
			var top: Transform3D = _xform(at, _swing(_drawn_turret, v.id, v.turret, follow), k, up)
			top.basis.y *= high
			top.origin = xf * model.mount
			_car_batch(model.turret).add(top, shade, side)
		_drawn += 1
		cars_at.append(at / _mpc)
		if selected.has(v.id) and not v.dead:
			_add_ring(xf.origin, CAR_RING_M * k / _mpc, RING)
		elif inspected.has(v.id) and not v.dead:
			_add_ring(xf.origin, CAR_RING_M * k / _mpc, RING_ENEMY)


## Vehicles that are still card units (supply trucks), placed by Units3D.
func _add_card_vehicles(delta: float) -> void:
	for m: Array in cards.modelled:
		var xf: Transform2D = m[1]
		var at: Vector2 = xf.origin * _mpc
		var key: int = -1 - int(m[3])
		var way: Vector2 = -xf.y.normalized()
		var lock: float = 0.0
		if delta > 0.0 and _towed.has(key) and _towed[key].distance_squared_to(at) < GLIDE_MAX_M * GLIDE_MAX_M:
			# The front goes where the simulation has it, the back axle follows.
			var last: Vector2 = _drawn_way.get(key, way)
			var most: float = TOW_TURN * match_speed * delta
			var turn: float = clampf(last.angle_to(at - _towed[key]), -most, most)
			lock = clampf(last.angle_to(way) * 2.0, -1.0, 1.0)
			way = last.rotated(turn)
		_towed[key] = at - way * TOW_M
		_drawn_way[key] = way
		var ride: VehicleRide = _ride(key)
		ride.update(at, way, Traffic.half_size(m[0]) * CARD_CAR_SCALE / CAR_SCALE, true, lock, CARD_CAR_SCALE, _field, _mpc, delta if match_speed > 0.0 else 0.0)
		cars_at.append(xf.origin)
		var stands: Transform3D = _xform(at, way, CARD_CAR_SCALE * _zoom, ride.up())
		stands.origin.y += ride.lift
		_car_batch(UnitModels.car(m[0], _far_cars).hull).add(stands, Color.WHITE, ride.custom(m[2]))


func _ride(id: int) -> VehicleRide:
	var r: VehicleRide = _rides.get(id)
	if r == null:
		r = VehicleRide.new()
		_rides[id] = r
	return r


## The paint of vehicle models (vehicle_model.gdshader).
static func vehicle_material() -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = preload("res://shaders/vehicle_model.gdshader")
	m.set_shader_parameter(&"own_side", Vector3(SIDE_COLORS[0].r, SIDE_COLORS[0].g, SIDE_COLORS[0].b))
	m.set_shader_parameter(&"foe_side", Vector3(SIDE_COLORS[1].r, SIDE_COLORS[1].g, SIDE_COLORS[1].b))
	m.set_shader_parameter(&"wreck_side", Vector3(WRECK_SIDE.r, WRECK_SIDE.g, WRECK_SIDE.b))
	return m


## Where the man or vehicle drawn under the pointer stands (cells), by the ray
## `from`, `dir` through it; Vector2.INF when there is none.
func figure_under(from: Vector3, dir: Vector3, lean: Vector2) -> Vector2:
	var std: float = 20.0 / _mpc
	var best: Vector2 = Vector2.INF
	var best_d: float = INF
	for cars: bool in [false, true]:
		var reach: float = (CAR_REACH if cars else MAN_REACH) * std
		for foot: Vector2 in (cars_at if cars else men_at):
			var hit: Vector3 = ViewMath3D.ray_plane(from, dir, _field.stand_at(foot))
			var ground: Vector2 = Vector2(hit.x, hit.z)
			var d: float = ground.distance_squared_to(foot + lean * FIGURE_HIGH * std * 0.5)
			if d < best_d and ViewMath3D.on_figure(ground, foot, FIGURE_HIGH * std, reach, lean):
				best = foot
				best_d = d
	return best


## Figures drawn this frame (for the prototype's readout).
func drawn() -> int:
	return _drawn


## Where to draw `id` now that the simulation has it at `want`.
func _glide(id: int, want: Vector2, follow: float) -> Vector2:
	var at: Vector2 = want
	if follow < 1.0:
		var last: Vector2 = _drawn_at.get(id, want)
		if last.distance_squared_to(want) < GLIDE_MAX_M * GLIDE_MAX_M:
			at = last.lerp(want, follow)
	_drawn_at[id] = at
	return at


## Which way to draw `id` now that the simulation has it look along `want`:
## the short way round from where `last` has it.
static func _swing(last: Dictionary[int, Vector2], id: int, want: Vector2, follow: float) -> Vector2:
	var way: Vector2 = want
	if follow < 1.0:
		var from: Vector2 = last.get(id, want)
		way = from.rotated(from.angle_to(want) * follow)
	last[id] = way
	return way


## A model standing on the ground at `at_m` metres, its front along `facing`,
## `scale` times life size (no trigonometry: the facing vector is the basis);
## `up` tilts it.
func _xform(at_m: Vector2, facing: Vector2, scale: float, up: Vector3 = Vector3.UP) -> Transform3D:
	var k: float = scale / _mpc
	var c: Vector2 = at_m / _mpc
	var f: Vector2 = facing.normalized() if facing.length_squared() > 0.0001 else Vector2.RIGHT
	if up != Vector3.UP:
		var x: Vector3 = up.cross(Vector3(f.x, 0.0, f.y)).normalized()
		return Transform3D(Basis(x * k, up * k, x.cross(up) * k), Vector3(c.x, _field.stand_at(c), c.y))
	return Transform3D(Basis(Vector3(f.y, 0.0, -f.x) * k, Vector3.UP * k, Vector3(f.x, 0.0, f.y) * k),
		Vector3(c.x, _field.stand_at(c), c.y))


func _add_ring(at: Vector3, radius: float, color: Color) -> void:
	_rings.add(Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), at + Vector3(0.0, RING_LIFT, 0.0)), color, Color.BLACK)


func _add_frame(house: Rect2i, color: Color) -> void:
	var c: Vector2 = Vector2(house.position) + Vector2(house.size) * 0.5
	color.a = 0.9
	_frames.add(Transform3D(Basis.from_scale(Vector3(house.size.x, 1.0, house.size.y)),
		Vector3(c.x, _field.stand_at(Vector2(house.position) + Vector2(0.5, 0.5)) + RING_LIFT, c.y)), color, Color.BLACK)


func _batch(mesh: ArrayMesh) -> Batch:
	var b: Batch = _batches.get(mesh)
	if b == null:
		b = _make_batch(mesh, _material, true)
		_batches[mesh] = b
	return b


func _car_batch(mesh: ArrayMesh) -> Batch:
	var b: Batch = _batches.get(mesh)
	if b == null:
		b = _make_batch(mesh, _car_material, true)
		_batches[mesh] = b
	return b


func _make_batch(mesh: ArrayMesh, material: Material, shadows: bool) -> Batch:
	var b: Batch = Batch.new()
	b.mm = MultiMesh.new()
	b.mm.transform_format = MultiMesh.TRANSFORM_3D
	b.mm.use_colors = true
	b.mm.use_custom_data = true
	b.mm.mesh = mesh
	b.node = MultiMeshInstance3D.new()
	b.node.multimesh = b.mm
	b.node.material_override = material
	b.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Figures move all over the map: never cull the batch by a stale box.
	b.node.custom_aabb = AABB(Vector3(-10000, -100, -10000), Vector3(20000, 200, 20000))
	add_child(b.node)
	return b


static var _shovel: ArrayMesh


## A shovel in the hands of a man standing up (metres, as UnitModels).
static func _shovel_mesh() -> ArrayMesh:
	if _shovel == null:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k: int in 8:
			BuildSites3D.box(st, Vector3(0.05, 1.3 - k * 0.11, 0.35 + k * 0.1), Vector3(0.07, 0.14, 0.13), Color(0.72, 0.52, 0.32), 0.0, 2.0)
		BuildSites3D.box(st, Vector3(0.05, 0.38, 1.22), Vector3(0.3, 0.06, 0.36), Color(0.8, 0.82, 0.85), 0.0, 2.0)
		st.generate_normals()
		_shovel = st.commit()
	return _shovel


## A flat square frame of side 1 round the middle.
static func _frame_mesh() -> ArrayMesh:
	const OUT: float = 0.5
	const IN: float = 0.45
	var verts: PackedVector3Array = PackedVector3Array()
	for r: Rect2 in [Rect2(-OUT, -OUT, 1.0, OUT - IN), Rect2(-OUT, IN, 1.0, OUT - IN), Rect2(-OUT, -IN, OUT - IN, IN * 2.0), Rect2(IN, -IN, OUT - IN, IN * 2.0)] as Array[Rect2]:
		var far: Vector2 = r.end
		for p: Vector2 in [r.position, Vector2(far.x, r.position.y), far, r.position, far, Vector2(r.position.x, far.y)] as Array[Vector2]:
			verts.append(Vector3(p.x, 0.0, p.y))
	return _flat_mesh(verts)


## A flat ring of outer radius 1 on the ground.
static func _ring_mesh() -> ArrayMesh:
	const STEPS: int = 20
	const INNER: float = 0.86
	var verts: PackedVector3Array = PackedVector3Array()
	for i: int in STEPS:
		var a: Vector2 = Vector2.from_angle(TAU * i / STEPS)
		var b: Vector2 = Vector2.from_angle(TAU * (i + 1) / STEPS)
		var quad: Array[Vector2] = [a * INNER, a, b, a * INNER, b, b * INNER]
		for p: Vector2 in quad:
			verts.append(Vector3(p.x, 0.0, p.y))
	return _flat_mesh(verts)


static func _flat_mesh(verts: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
