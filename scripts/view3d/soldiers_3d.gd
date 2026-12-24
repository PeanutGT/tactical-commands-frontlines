class_name Soldiers3D
extends Node3D
## Soldiers and vehicles of the soldier prototype in the 3D view: one
## MultiMesh of boxes for all soldiers and one for all vehicles, so the whole
## battle is two draw calls (plus shadows). Read-only on the SoldierWorld;
## positions are world metres turned into cells (1 3D unit = 1 cell).
##
## A soldier is a box standing, shorter crouched and lying flat prone, turned
## to its squad's facing; wounded are darker and lie down, the dead are not
## drawn. Real sizes are a few hundredths of a cell, so FIGURE_SCALE blows
## them up to be seen from the battle camera.

## Real body size (metres): width, height standing, depth.
const BODY_M: Vector3 = Vector3(0.6, 1.8, 0.4)
const CROUCH_HEIGHT: float = 0.65
const PRONE_HEIGHT: float = 0.25
const PRONE_LENGTH_M: float = 1.8
const VEHICLE_M: Vector3 = Vector3(3.0, 2.0, 6.5)
## Turret and gun as one bar on the hull, reaching out over the front.
const TURRET_M: Vector3 = Vector3(1.4, 0.9, 5.0)
const TURRET_FORWARD_M: float = 1.6
## How much bigger than life figures are drawn.
const FIGURE_SCALE: float = 4.0
const SIDE_COLORS: Array[Color] = [Color(0.35, 0.55, 0.95), Color(0.9, 0.3, 0.25)]
const WOUNDED_DARKEN: float = 0.55
const MOUNTED_HIDDEN: bool = true

## Room added when the buffers grow, so they do not resize every squad.
const GROW_SPARE: int = 64
const SELECTED_LIGHTEN: float = 0.5

var _world: SoldierWorld
## In a match: Callable(id, side) -> bool, whether the viewer knows squad or
## vehicle `id` (fog); unset draws everything (the prototype).
var shown: Callable
## In a match: ids of the selected squads and vehicles (drawn lighter), and
## Callable() -> int, the one soldier picked (drawn white).
var selected: Dictionary[int, bool] = {}
var focus: Callable
var _field: HeightField
var _mpc: float = 20.0
var _men: MultiMeshInstance3D
var _cars: MultiMeshInstance3D
var _turrets: MultiMeshInstance3D


func setup(world: SoldierWorld, field: HeightField) -> void:
	_world = world
	_field = field
	_mpc = world.map.config.meters_per_cell
	if _men == null:
		_men = _make_batch("Soldiers")
		_cars = _make_batch("Vehicles")
		_turrets = _make_batch("Turrets")
	_men.multimesh.instance_count = world.soldiers.size()
	_cars.multimesh.instance_count = world.vehicles.size()
	_turrets.multimesh.instance_count = world.vehicles.size()
	refresh()


## Rebuilds both instance buffers from the world (call once per frame).
func refresh() -> void:
	if _world == null:
		return
	# Squads come in during a match: grow the buffers (a resize clears them,
	# and everything is written again below anyway).
	if _men.multimesh.instance_count < _world.soldiers.size():
		_men.multimesh.instance_count = _world.soldiers.size() + GROW_SPARE
	if _cars.multimesh.instance_count < _world.vehicles.size():
		_cars.multimesh.instance_count = _world.vehicles.size() + GROW_SPARE
		_turrets.multimesh.instance_count = _world.vehicles.size() + GROW_SPARE
	var mm: MultiMesh = _men.multimesh
	var n: int = 0
	for s: Soldier in _world.soldiers:
		if s.state == Soldier.State.DEAD or (s.mounted and MOUNTED_HIDDEN):
			continue
		if shown.is_valid() and not shown.call(s.squad.id, s.side):
			continue
		var size: Vector3 = BODY_M
		var lying: bool = s.state == Soldier.State.WOUNDED or s.stance == Soldier.Stance.PRONE
		if lying:
			size = Vector3(BODY_M.x, BODY_M.y * PRONE_HEIGHT, PRONE_LENGTH_M)
		elif s.stance == Soldier.Stance.CROUCH:
			size.y *= CROUCH_HEIGHT
		var color: Color = SIDE_COLORS[s.side]
		if selected.has(s.squad.id):
			color = Color.WHITE if focus.is_valid() and focus.call() == s.id else color.lightened(SELECTED_LIGHTEN)
		if s.state == Soldier.State.WOUNDED:
			color = color.darkened(WOUNDED_DARKEN)
		mm.set_instance_transform(n, _xform(Vector2(s.pos.x, s.pos.y), s.squad.facing, size))
		mm.set_instance_color(n, color)
		n += 1
	mm.visible_instance_count = n
	var vm: MultiMesh = _cars.multimesh
	var tm: MultiMesh = _turrets.multimesh
	n = 0
	for v: CombatVehicle in _world.vehicles:
		if shown.is_valid() and not shown.call(v.id, v.side):
			continue
		var color: Color = SIDE_COLORS[v.side].lightened(0.2)
		if selected.has(v.id):
			color = color.lightened(SELECTED_LIGHTEN)
		if v.dead:
			color = Color(0.2, 0.2, 0.2)
		vm.set_instance_transform(n, _xform(v.ground_pos(), v.facing, VEHICLE_M))
		vm.set_instance_color(n, color)
		var top: Transform3D = _xform(v.ground_pos() + v.turret * TURRET_FORWARD_M * FIGURE_SCALE, v.turret, TURRET_M)
		top.origin.y = _field.stand_at(v.ground_pos() / _mpc) + (VEHICLE_M.y + TURRET_M.y * 0.5) * FIGURE_SCALE / _mpc
		tm.set_instance_transform(n, top)
		tm.set_instance_color(n, color.darkened(0.25))
		n += 1
	vm.visible_instance_count = n
	tm.visible_instance_count = n


## Figures drawn this frame (for the prototype's readout).
func drawn() -> int:
	return _men.multimesh.visible_instance_count + _cars.multimesh.visible_instance_count


## A box of `size_m` metres standing on the ground at `at_m`, its depth along
## `facing` (no trigonometry: the facing vector is the basis).
func _xform(at_m: Vector2, facing: Vector2, size_m: Vector3) -> Transform3D:
	var k: float = FIGURE_SCALE / _mpc
	var c: Vector2 = at_m / _mpc
	var f: Vector2 = facing if facing.length_squared() > 0.0001 else Vector2.RIGHT
	var fwd: Vector3 = Vector3(f.x, 0.0, f.y)
	var right: Vector3 = Vector3(-f.y, 0.0, f.x)
	var b: Basis = Basis(right * size_m.x * k, Vector3.UP * size_m.y * k, fwd * size_m.z * k)
	var y: float = _field.stand_at(c) + size_m.y * k * 0.5
	return Transform3D(b, Vector3(c.x, y, c.y))


func _make_batch(node_name: String) -> MultiMeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mesh.material = mat
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	add_child(inst)
	return inst
