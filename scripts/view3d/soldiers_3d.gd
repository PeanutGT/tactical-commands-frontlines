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
## In a match: Units3D, whose `modelled` card vehicles are drawn here too.
var cards: Units3D
var _field: HeightField
var _mpc: float = 20.0
var _zoom: float = 1.0
var _far_men: bool = false
var _far_cars: bool = false
var _material: ShaderMaterial
var _batches: Dictionary[ArrayMesh, Batch] = {}
var _rings: Batch
## Frames round the buildings squads are in.
var _frames: Batch
## Soldier or vehicle id -> where it was drawn last, metres.
var _drawn_at: Dictionary[int, Vector2] = {}
## The same -> which way he, or its hull, and its turret were drawn last.
var _drawn_way: Dictionary[int, Vector2] = {}
var _drawn_turret: Dictionary[int, Vector2] = {}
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
	_drawn_way.clear()
	_drawn_turret.clear()
	_scrap.clear()
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/unit_model.gdshader")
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
	_add_men(follow)
	_add_cars(follow, delta)
	if cards != null:
		_add_card_vehicles()
	for b: Batch in _batches.values():
		b.mm.visible_instance_count = b.used
	_rings.mm.visible_instance_count = _rings.used
	_frames.mm.visible_instance_count = _frames.used


func _add_men(follow: float) -> void:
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
		for s: Soldier in sq.soldiers:
			if s.state == Soldier.State.DEAD or s.mounted:
				continue
			var want: Vector2 = s.ground_pos()
			if in_m.has_area() and not in_m.has_point(want):
				continue
			var at: Vector2 = _glide(s.id, want, follow)
			# Behind the walls; the frame says who is in there.
			if _field.is_building(_world.map.cell_of_m(at)):
				continue
			var running: bool = false
			var pose: UnitModels.Pose = UnitModels.Pose.STAND
			if s.state == Soldier.State.WOUNDED or s.stance == Soldier.Stance.PRONE:
				pose = UnitModels.Pose.PRONE
			else:
				running = s.moving
				if s.stance == Soldier.Stance.CROUCH and not running:
					pose = UnitModels.Pose.CROUCH
			var xf: Transform3D = _xform(at, _swing(_drawn_way, s.id, s.facing, follow), k)
			side.a = 0.05 + fposmod(s.id * 0.37, 0.9) if running else 0.0
			var shade: Color = WOUNDED_SHADE if s.state == Soldier.State.WOUNDED else Color.WHITE
			_batch(UnitModels.man(UnitModels.man_of(s), pose, _far_men)).add(xf, shade, side)
			_drawn += 1
			men_at.append(at / _mpc)
			if picked:
				_add_ring(xf.origin, MAN_RING_M * k / _mpc, RING_FOCUS if s.id == focused else RING)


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
		var side: Color = WRECK_SIDE if v.dead else SIDE_COLORS[v.side]
		side.a = 0.0
		var xf: Transform3D = _xform(at, _swing(_drawn_way, v.id, v.facing, follow), k)
		var high: float = 1.0
		if v.flat:
			high = lerpf(_scrap.get(v.id, 1.0), SCRAP_HIGH, 1.0 - exp(-SCRAP_RATE * delta)) if delta > 0.0 else SCRAP_HIGH
			_scrap[v.id] = high
			shade = SCRAP_SHADE.lerp(WRECK_SHADE, inverse_lerp(SCRAP_HIGH, 1.0, high))
			xf.basis.y *= high
		_batch(model.hull).add(xf, shade, side)
		if model.turret != null:
			var top: Transform3D = _xform(at, _swing(_drawn_turret, v.id, v.turret, follow), k)
			top.basis.y *= high
			top.origin = xf * model.mount
			_batch(model.turret).add(top, shade, side)
		_drawn += 1
		cars_at.append(at / _mpc)
		if selected.has(v.id) and not v.dead:
			_add_ring(xf.origin, CAR_RING_M * k / _mpc, RING)


## Vehicles that are still card units (bridge layers, recovery vehicles,
## supply trucks), placed by Units3D.
func _add_card_vehicles() -> void:
	for m: Array in cards.modelled:
		var side: Color = SIDE_COLORS[m[2]]
		side.a = 0.0
		var xf: Transform2D = m[1]
		cars_at.append(xf.origin)
		_batch(UnitModels.car(m[0], _far_cars).hull).add(_xform(xf.origin * _mpc, -xf.y, CARD_CAR_SCALE * _zoom), Color.WHITE, side)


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
## `scale` times life size (no trigonometry: the facing vector is the basis).
func _xform(at_m: Vector2, facing: Vector2, scale: float) -> Transform3D:
	var k: float = scale / _mpc
	var c: Vector2 = at_m / _mpc
	var f: Vector2 = facing.normalized() if facing.length_squared() > 0.0001 else Vector2.RIGHT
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


## A flat ring of outer radius 1 on the ground.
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
