class_name Works3D
extends Node3D
## Field works of the 3D view that stand above the ground: barbed wire (a
## coil between three pickets, turned along its run), machine-gun nests (a
## ring of sandbags) and observation posts (a small tower). One line-drawn
## MultiMesh per kind. Trenches are dug into the ground mesh instead
## (TerrainMesher). Reads GameMap.works only; refresh() with the cells that
## changed keeps it in step.

## Wire coil size in cells: radius, height of its axis, turns per cell, and
## the line segments drawn per turn.
const COIL_RADIUS: float = 0.13
const COIL_Y: float = 0.15
const COIL_TURNS: int = 5
const SEGMENTS_PER_TURN: int = 10
const PICKET_H: float = 0.32
## Sandbag ring of a nest: radius, height, and the rings stacked.
const NEST_RADIUS: float = 0.36
const NEST_H: float = 0.16
const NEST_SIDES: int = 10
## Observation post: half the footprint, platform and roof heights.
const POST_HALF: float = 0.22
const POST_DECK: float = 0.7
const POST_ROOF: float = 0.95
const COLORS: Dictionary[int, Color] = {
	Works.Type.WIRE: Color(0.16, 0.16, 0.15),
	Works.Type.MG_NEST: Color(0.55, 0.47, 0.32),
	Works.Type.OBS_POST: Color(0.33, 0.24, 0.15),
}

var _map: GameMap
var _field: HeightField
## Works.Type -> MultiMeshInstance3D.
var _layers: Dictionary[int, MultiMeshInstance3D] = {}
## Works.Type -> (cell index -> cell) of every cell of that kind.
var _cells: Dictionary[int, Dictionary] = {}


func setup(map: GameMap, field: HeightField) -> void:
	_map = map
	_field = field
	for kind: int in COLORS:
		if not _layers.has(kind):
			var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mi.name = str(Works.Type.keys()[kind]).to_pascal_case()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = make_mesh(kind)
			mi.multimesh = mm
			add_child(mi)
			_layers[kind] = mi
		_cells[kind] = {}
	for i: int in map.works.size():
		var k: int = map.works[i]
		if _cells.has(k):
			_cells[k][i] = Vector2i(i % map.width, i / map.width)
	for kind: int in COLORS:
		_rebuild(kind)


## Picks up works built or cleared on `cells` (wire next to them turns to match).
func refresh(cells: Array[Vector2i]) -> void:
	if _map == null or cells.is_empty():
		return
	var touched: Dictionary[int, bool] = {}
	for c: Vector2i in cells:
		var i: int = _map.index_of(c)
		var now: int = _map.works[i]
		for kind: int in COLORS:
			var on: bool = now == kind
			var d: Dictionary = _cells[kind]
			if on != d.has(i):
				touched[kind] = true
				if on:
					d[i] = c
				else:
					d.erase(i)
	for kind: int in touched:
		_rebuild(kind)


func wire_count() -> int:
	return _cells[Works.Type.WIRE].size()


func count_of(kind: int) -> int:
	return _cells[kind].size() if _cells.has(kind) else 0


func _rebuild(kind: int) -> void:
	var mm: MultiMesh = _layers[kind].multimesh
	var d: Dictionary = _cells[kind]
	mm.instance_count = d.size()
	var k: int = 0
	for i: int in d:
		var c: Vector2i = d[i]
		var y: float = 0.0
		for corner: int in 4:
			y += _field.corner(c, corner) * 0.25
		var turn: float = -wire_angle(_map, c) if kind == Works.Type.WIRE else 0.0
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, turn), Vector3(c.x + 0.5, y, c.y + 0.5)))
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


## One cell's picture of `kind`, as lines around the cell centre.
static func make_mesh(kind: int) -> ArrayMesh:
	var v: PackedVector3Array = PackedVector3Array()
	match kind:
		Works.Type.WIRE:
			_wire_lines(v)
		Works.Type.MG_NEST:
			_nest_lines(v)
		Works.Type.OBS_POST:
			_post_lines(v)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLORS[kind]
	mesh.surface_set_material(0, mat)
	return mesh


## A coil along local x and three pickets.
static func _wire_lines(v: PackedVector3Array) -> void:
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


## Rings of sandbags with an opening towards -z (drawn as stacked polygons).
static func _nest_lines(v: PackedVector3Array) -> void:
	for ring: int in 3:
		var y: float = NEST_H * float(ring) / 2.0
		var r: float = NEST_RADIUS - 0.03 * ring
		for s: int in NEST_SIDES:
			if s == NEST_SIDES * 3 / 4:
				continue
			var a0: float = TAU * s / NEST_SIDES
			var a1: float = TAU * (s + 1) / NEST_SIDES
			v.append(Vector3(cos(a0) * r, y, sin(a0) * r))
			v.append(Vector3(cos(a1) * r, y, sin(a1) * r))


## Four legs, a platform with cross braces, and a roof.
static func _post_lines(v: PackedVector3Array) -> void:
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for k: int in 4:
		var a: Vector2 = corners[k] * POST_HALF
		var b: Vector2 = corners[(k + 1) % 4] * POST_HALF
		v.append(Vector3(a.x, 0.0, a.y))
		v.append(Vector3(a.x, POST_ROOF, a.y))
		for y: float in [POST_DECK, POST_ROOF]:
			v.append(Vector3(a.x, y, a.y))
			v.append(Vector3(b.x, y, b.y))
		v.append(Vector3(a.x, 0.0, a.y))
		v.append(Vector3(b.x, POST_DECK, b.y))
