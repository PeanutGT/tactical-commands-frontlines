class_name Works3D
extends MultiMeshInstance3D
## Barbed wire of the 3D view: a coil of wire between three pickets on every
## wire cell (field works), turned along the run of wire it belongs to. One
## MultiMesh for all of it. Trenches are dug into the ground mesh instead
## (TerrainMesher). Reads GameMap.works only; refresh() with the cells that
## changed keeps it in step.

## Coil size in cells: radius, height of its axis, turns per cell, and the
## line segments drawn per turn.
const COIL_RADIUS: float = 0.13
const COIL_Y: float = 0.15
const COIL_TURNS: int = 5
const SEGMENTS_PER_TURN: int = 10
const PICKET_H: float = 0.32
const WIRE_COLOR: Color = Color(0.16, 0.16, 0.15)

var _map: GameMap
var _field: HeightField
## Cell index -> Vector2i of every wire cell.
var _wire: Dictionary[int, Vector2i] = {}


func setup(map: GameMap, field: HeightField) -> void:
	_map = map
	_field = field
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = make_mesh()
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wire.clear()
	for i: int in map.works.size():
		if map.works[i] == Works.Type.WIRE:
			_wire[i] = Vector2i(i % map.width, i / map.width)
	_rebuild()


## Picks up wire laid or cleared on `cells` (and turns its neighbours to match).
func refresh(cells: Array[Vector2i]) -> void:
	if _map == null or cells.is_empty():
		return
	var touched: bool = false
	for c: Vector2i in cells:
		var i: int = _map.index_of(c)
		var on: bool = _map.works[i] == Works.Type.WIRE
		if on != _wire.has(i):
			touched = true
			if on:
				_wire[i] = c
			else:
				_wire.erase(i)
	if touched:
		_rebuild()


func wire_count() -> int:
	return _wire.size()


func _rebuild() -> void:
	var mm: MultiMesh = multimesh
	mm.instance_count = _wire.size()
	var k: int = 0
	for i: int in _wire:
		var c: Vector2i = _wire[i]
		var y: float = 0.0
		for corner: int in 4:
			y += _field.corner(c, corner) * 0.25
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, -wire_angle(_map, c)), Vector3(c.x + 0.5, y, c.y + 0.5))
		mm.set_instance_transform(k, xf)
		k += 1


## Angle (radians, on the map plane from +x towards +y) of the wire run
## through `c`: along its wire neighbours, across x when it has none.
static func wire_angle(map: GameMap, c: Vector2i) -> float:
	var sum: Vector2 = Vector2.ZERO
	for d: Vector2i in Pathfinder.DIRS:
		var n: Vector2i = c + d
		if map.in_bounds(n) and map.works_at(n) == Works.Type.WIRE:
			# Opposite neighbours point the same way: fold onto one half-plane.
			var v: Vector2 = Vector2(d).normalized()
			if v.x < 0.0 or (v.x == 0.0 and v.y < 0.0):
				v = -v
			sum += v
	return 0.0 if sum == Vector2.ZERO else sum.angle()


## One cell of wire along local x: a coil and three pickets, as lines.
static func make_mesh() -> ArrayMesh:
	var v: PackedVector3Array = PackedVector3Array()
	var n: int = COIL_TURNS * SEGMENTS_PER_TURN
	var prev: Vector3 = Vector3.ZERO
	for s: int in n + 1:
		var t: float = float(s) / n
		var a: float = t * COIL_TURNS * TAU
		var p: Vector3 = Vector3(t - 0.5, COIL_Y + sin(a) * COIL_RADIUS, cos(a) * COIL_RADIUS)
		if s > 0:
			v.append(prev)
			v.append(p)
		prev = p
	for x: float in [-0.45, 0.0, 0.45]:
		v.append(Vector3(x, 0.0, 0.0))
		v.append(Vector3(x, PICKET_H, 0.0))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = WIRE_COLOR
	mesh.surface_set_material(0, mat)
	return mesh
