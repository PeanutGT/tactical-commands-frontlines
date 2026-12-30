class_name Soldiers3D
extends Node3D
## Soldiers and vehicles of the soldier world in the 3D view: one MultiMesh
## per model (UnitModels), so a whole battle is a few dozen draw calls.
## Read-only on the SoldierWorld; positions are world metres turned into
## cells (1 3D unit = 1 cell).
##
## A soldier's model follows his weapon and stance; he glides between ticks,
## swings his legs when he moves, and turns as the simulation turns him. Kinds
## that have a skeleton (ManModels) are animated by what they do (ManMotion);
## their dead lie there for a while. Wounded are dark and lie down. The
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
## From this many on vehicles are drawn in detail (UnitModels.close_car).
const CLOSE_CARS_PPC: float = 32.0
const SIDE_COLORS: Array[Color] = [Color(0.42, 0.62, 0.92), Color(0.92, 0.4, 0.34)]
const WOUNDED_SHADE: Color = Color(0.45, 0.45, 0.45)
## The same for kinds with a skeleton, whose pose tells it already.
const DOWN_SHADE: Color = Color(0.72, 0.7, 0.68)
const WRECK_SHADE: Color = Color(0.42, 0.39, 0.36)
## Of detailed models, which have more dark parts.
const WRECK_SHADE_CLOSE: Color = Color(0.56, 0.54, 0.54)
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
## How long the dead lie before they sink into the ground, how long that takes
## and how deep (model metres), and how many there are at most.
const DEAD_LIE_SEC: float = 14.0
const DEAD_SINK_SEC: float = 2.0
const DEAD_SINK_M: float = 0.5
const DEAD_MOST: int = 160
## How many may be falling at once as Ragdolls; more go by an animation.
const FALLING_MOST: int = 14
## What moves (vehicles, other men) is put in their way anew this often,
## seconds; a man standing and one lying reach this high, model metres.
const LOOK_SEC: float = 0.15
const STANDS_HIGH: float = 1.7
const LIES_HIGH: float = 0.35
## Speed of a running man at his death, model metres a second.
const RUN_ON_MPS: float = 1.6
const DEAD_SHADE: Color = Color(0.6, 0.58, 0.55)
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


## A dead man as he lies there.
class Dead:
	extends RefCounted
	var kind: UnitModels.Man
	var side: int
	var at: Vector2
	var facing: Vector2
	var motion: ManMotion
	var age: float = 0.0
	var id: int = -1


var _world: SoldierWorld
## Soldier id -> what he is seen doing.
var _motions: Dictionary[int, ManMotion] = {}
var _dead: Array[Dead] = []
## Those still falling.
var _falling: Array[Ragdoll] = []
var _look_in: float = 0.0
## While somebody falls: whose bodies are where (cells), and how high.
var _bodies: Array[Vector3] = []
var _body_of: PackedInt32Array = PackedInt32Array()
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
var _close_cars: bool = false
## Tools only: no detailed vehicles, to compare.
static var plain_cars: bool = false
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
## Vehicle id -> what its gun and hatches are doing.
var tops: Dictionary[int, VehicleTop] = {}
## Turrets that struck something since they were last taken: [where in cells,
## how hard].
var thuds: Array[Array] = []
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
	_motions.clear()
	_dead.clear()
	_falling.clear()
	_look_in = 0.0
	_drawn_way.clear()
	_drawn_turret.clear()
	_scrap.clear()
	_rides.clear()
	tops.clear()
	thuds.clear()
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
	_close_cars = px_per_cell >= CLOSE_CARS_PPC and not plain_cars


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
	_add_dead(delta * match_speed)
	_let_fall(delta * match_speed)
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
			if s.state == Soldier.State.DEAD:
				if _motions.has(s.id):
					_bury(s)
				continue
			if s.mounted:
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
			var shade: Color = WOUNDED_SHADE if s.state == Soldier.State.WOUNDED else Color.WHITE
			var kind: UnitModels.Man = UnitModels.man_of(s)
			if ManModels.has(kind):
				if s.state == Soldier.State.WOUNDED:
					shade = DOWN_SHADE
				_batch(ManModels.mesh(kind, _far_men), ManModels.material()).add(xf, shade, _motion(s, delta * match_speed, walks, works, at).custom(sq.side))
			else:
				var beat: float = 0.05 + fposmod(s.id * 0.37, 0.9)
				side.a = beat if running else (-beat if works else 0.0)
				_batch(UnitModels.man(kind, pose, _far_men)).add(xf, shade, side)
				if works:
					_batch(_shovel_mesh()).add(xf, Color.WHITE, side)
			_drawn += 1
			men_at.append(at / _mpc)
			if picked:
				_add_ring(xf.origin, MAN_RING_M * k / _mpc, RING_FOCUS if s.id == focused else RING)
			elif inspected.has(sq.id):
				_add_ring(xf.origin, MAN_RING_M * k / _mpc, RING_ENEMY)


## What `s` is seen doing now, `dt` seconds of the match later.
func _motion(s: Soldier, dt: float, walks: bool, works: bool, at: Vector2) -> ManMotion:
	var m: ManMotion = _motions.get(s.id)
	if m == null:
		m = ManMotion.of(s)
		_motions[s.id] = m
	m.step(s, dt, walks, works, at)
	if m.fell:
		m.fell = false
		_throw(m, s, at, _drawn_way.get(s.id, s.facing))
	return m


## `s` has just gone down at `at`: he falls as he was hit, when that can be seen.
func _throw(m: ManMotion, s: Soldier, at: Vector2, facing: Vector2) -> void:
	if _far_men or _falling.size() >= FALLING_MOST or (seen.has_area() and not seen.has_point(at / _mpc)):
		return
	var xf: Transform3D = _xform(at, facing, MAN_SCALE * _zoom)
	var turn: Basis = xf.basis.orthonormalized().transposed()
	var k: float = xf.basis.y.length()
	var slope: Vector2 = Vector2(_rise(xf, Vector3.RIGHT), _rise(xf, Vector3.BACK)) / k
	var speed: Vector3 = Vector3(0.0, 0.0, RUN_ON_MPS) if m.was_moving else Vector3.ZERO
	var struck: Vector3 = turn * Vector3(s.struck.x, 0.0, s.struck.y)
	struck.y = s.struck.z
	m.thrown = Ragdoll.start(m.shown_before(), slope, speed, struck, s.id)
	if m.thrown != null:
		m.thrown.place = xf
		m.thrown.id = s.id
		m.thrown.tube = m.kind == UnitModels.Man.LAUNCHER
		_falling.append(m.thrown)


## How much the ground rises over a model metre along `way` (his space).
func _rise(xf: Transform3D, way: Vector3) -> float:
	var a: Vector3 = xf * way
	var b: Vector3 = xf * -way
	return (_field.stand_at(Vector2(a.x, a.z)) - _field.stand_at(Vector2(b.x, b.z))) * 0.5


func _let_fall(dt: float) -> void:
	_look_in -= dt
	var look: bool = _look_in <= 0.0
	for r: Ragdoll in _falling:
		look = look or r.walls == null
	if look and not _falling.is_empty():
		_look_in = LOOK_SEC
		_find_bodies()
		for r: Ragdoll in _falling:
			_look_round(r)
	for i: int in range(_falling.size() - 1, -1, -1):
		_falling[i].step(dt)
		if _falling[i].still:
			_falling[i].walls = null
			_falling.remove_at(i)
	ManModels.flush()


## Puts what is near `r` in his way.
func _look_round(r: Ragdoll) -> void:
	var at: Vector2 = Vector2(r.place.origin.x, r.place.origin.z)
	if r.walls == null:
		r.walls = RagdollWalls.new(r.place)
		r.walls.look_round(_world, _field, at)
	var w: RagdollWalls = r.walls
	w.cars.clear()
	w.men.clear()
	w.men_high.clear()
	var far: float = w.reach()
	for v: CombatVehicle in _world.vehicles:
		var on: Vector2 = _drawn_at.get(v.id, v.ground_pos()) / _mpc
		if not v.flat and on.distance_squared_to(at) < far * far and not (shown.is_valid() and not shown.call(v.id, v.side)):
			w.cars.append(w.box(on, _drawn_way.get(v.id, v.facing), v.half * _zoom / _mpc))
	for i: int in _bodies.size():
		var b: Vector3 = _bodies[i]
		if _body_of[i] != r.id and at.distance_squared_to(Vector2(b.x, b.y)) < far * far:
			w.add_man(Vector2(b.x, b.y), b.z)


## Where everybody is who is drawn on foot, or lies there.
func _find_bodies() -> void:
	_bodies.clear()
	_body_of.clear()
	var near: Array[Vector2] = []
	for r: Ragdoll in _falling:
		near.append(Vector2(r.place.origin.x, r.place.origin.z))
	var far: float = RagdollWalls.REACH * MAN_SCALE * _zoom / _mpc
	for sq: Squad in _world.squads:
		if sq.housed != null or (shown.is_valid() and not shown.call(sq.id, sq.side)):
			continue
		for s: Soldier in sq.soldiers:
			if s.state != Soldier.State.DEAD and not s.mounted and _motions.has(s.id):
				var at: Vector2 = _drawn_at.get(s.id, s.ground_pos()) / _mpc
				if near.any(func(p: Vector2) -> bool: return p.distance_squared_to(at) < far * far):
					_add_body(s.id, at, _drawn_way.get(s.id, s.facing), _motions[s.id].thrown, s.is_ok() and s.stance != Soldier.Stance.PRONE)
	for d: Dead in _dead:
		_add_body(d.id, d.at / _mpc, d.facing, d.motion.thrown, false)


func _add_body(id: int, at: Vector2, facing: Vector2, thrown: Ragdoll, stands: bool) -> void:
	var on: PackedVector2Array = PackedVector2Array([at])
	if thrown != null:
		on.clear()
		for p: Ragdoll.P in [Ragdoll.P.CHEST, Ragdoll.P.HIPS, Ragdoll.P.KNEE_L, Ragdoll.P.KNEE_R] as Array[Ragdoll.P]:
			var w: Vector3 = thrown.place * thrown.point(p)
			on.append(Vector2(w.x, w.z))
	elif not stands:
		var half: Vector2 = facing.normalized() * 0.45 * MAN_SCALE * _zoom / _mpc
		on.append_array([at + half, at - half])
	for p: Vector2 in on:
		_bodies.append(Vector3(p.x, p.y, STANDS_HIGH if stands else LIES_HIGH))
		_body_of.append(id)


## `s` died since he was drawn last: he falls where he was seen.
func _bury(s: Soldier) -> void:
	var d: Dead = Dead.new()
	d.motion = _motions[s.id]
	_motions.erase(s.id)
	d.at = _drawn_at.get(s.id, s.ground_pos())
	if _field.is_building(_world.map.cell_of_m(d.at)):
		return
	d.kind = UnitModels.man_of(s)
	d.id = s.id
	d.side = s.side
	d.facing = _drawn_way.get(s.id, s.facing)
	d.motion.die(s)
	if d.motion.fell:
		d.motion.fell = false
		_throw(d.motion, s, d.at, d.facing)
	if _dead.size() >= DEAD_MOST:
		_dead.pop_front()
	_dead.append(d)


func _add_dead(dt: float) -> void:
	var i: int = 0
	while i < _dead.size():
		var d: Dead = _dead[i]
		d.age += dt
		if d.age > DEAD_LIE_SEC + DEAD_SINK_SEC:
			_dead.remove_at(i)
			continue
		i += 1
		d.motion.lie(dt)
		if seen.has_area() and not seen.has_point(d.at / _mpc):
			continue
		var xf: Transform3D = _xform(d.at, d.facing, MAN_SCALE * _zoom)
		xf.origin -= xf.basis.y * DEAD_SINK_M * clampf((d.age - DEAD_LIE_SEC) / DEAD_SINK_SEC, 0.0, 1.0)
		_batch(ManModels.mesh(d.kind, _far_men), ManModels.material()).add(xf, DEAD_SHADE, d.motion.custom(d.side))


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
		var model: UnitModels.Car = UnitModels.close_car(v.type.id) if _close_cars else UnitModels.car(v.type.id, _far_cars)
		var burnt: Color = WRECK_SHADE_CLOSE if _close_cars and UnitModels.has_close(v.type.id) else WRECK_SHADE
		var shade: Color = burnt if v.dead else Color.WHITE
		var way: Vector2 = _swing(_drawn_way, v.id, v.facing, follow)
		var ride: VehicleRide = _ride(v.id)
		ride.update(at, way, v.half, v.wheels.x > 0.0, v.lock, CAR_SCALE, _field, _mpc, delta if match_speed > 0.0 else 0.0)
		var side: Color = ride.custom(2 if v.dead else v.side)
		var turret: Vector2 = _swing(_drawn_turret, v.id, v.turret, follow)
		var gun: VehicleTop = tops.get(v.id)
		if gun == null:
			gun = VehicleTop.new()
			tops[v.id] = gun
		if gun.update(v, turret, _world.tick, delta * match_speed):
			ride.kick(turret, VehicleTop.ROCK)
		var up: Vector3 = ride.up()
		var xf: Transform3D = _xform(at, way, k, up)
		xf.origin.y += ride.lift
		var high: float = 1.0
		if v.flat:
			high = lerpf(_scrap.get(v.id, 1.0), SCRAP_HIGH, 1.0 - exp(-SCRAP_RATE * delta)) if delta > 0.0 else SCRAP_HIGH
			_scrap[v.id] = high
			shade = SCRAP_SHADE.lerp(burnt, inverse_lerp(SCRAP_HIGH, 1.0, high))
			xf.basis.y *= high
		_car_batch(model.hull).add(xf, shade, side)
		if model.turret != null:
			var top: Transform3D = _xform(at, turret, k, up)
			top.basis.y *= high
			top.origin = xf * model.mount
			if v.dead and UnitModels.has_close(v.type.id):
				top = _lost_top(v, gun, top, xf, delta * match_speed)
			gun.draw(model, top)
			_car_batch(model.turret).add(top, shade, gun.custom(2 if v.dead else v.side))
		_drawn += 1
		cars_at.append(at / _mpc)
		if selected.has(v.id) and not v.dead:
			_add_ring(xf.origin, CAR_RING_M * k / _mpc, RING)
		elif inspected.has(v.id) and not v.dead:
			_add_ring(xf.origin, CAR_RING_M * k / _mpc, RING_ENEMY)


## Where the turret of the lost `v` is, which stood at `top` on hull `xf`.
func _lost_top(v: CombatVehicle, gun: VehicleTop, top: Transform3D, xf: Transform3D, delta: float) -> Transform3D:
	var sec: float = (_world.tick - v.dead_tick) * SoldierRules.TICK_SEC
	var by: Transform3D = gun.lost(v, UnitModels.close_car(v.type.id), xf.affine_inverse() * top, sec, delta)
	if gun.flight.thud > TurretFlight.THUD:
		thuds.append([xf * gun.flight.thud_at, gun.flight.thud])
	gun.flight.thud = 0.0
	return xf * by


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
		_car_batch((UnitModels.close_car(m[0]) if _close_cars else UnitModels.car(m[0], _far_cars)).hull).add(stands, Color.WHITE, ride.custom(m[2]))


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


func _batch(mesh: ArrayMesh, material: Material = _material) -> Batch:
	var b: Batch = _batches.get(mesh)
	if b == null:
		b = _make_batch(mesh, material, true)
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
