class_name Craters3D
extends MultiMeshInstance3D
## Holes and scorched earth that shells leave on the ground, for the rest of
## the match (the oldest go first). Only for the eye: they change no rules.
## One flat quad each (shaders/craters_3d.gdshader).

const MOST: int = 400
## Above the ground by this many cells, against flickering.
const LIFT: float = 0.03
## Closer than this share of their size, a new hole takes the old one's place.
const MERGE: float = 0.35

var _map: GameMap
var _field: HeightField
var _at: PackedVector3Array = PackedVector3Array()   ## x, z in cells; size
var _next: int = 0


func setup(map: GameMap, field: HeightField) -> void:
	_map = map
	_field = field
	_at.clear()
	_next = 0
	if multimesh == null:
		var quad: PlaneMesh = PlaneMesh.new()
		quad.size = Vector2.ONE
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = preload("res://shaders/craters_3d.gdshader")
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = quad
		multimesh.instance_count = MOST
		material_override = mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3(-10000, -100, -10000), Vector3(20000, 200, 20000))
	multimesh.visible_instance_count = 0


func count() -> int:
	return _at.size()


## A hole `size` cells across, scorched ground included, at `p` (cells).
func add(p: Vector2, size: float) -> void:
	var cell: Vector2i = Vector2i(p.floor())
	if not _map.in_bounds(cell) or _field.is_building(cell) or _field.is_bridge(cell):
		return
	var kind: int = _map.terrain_at(cell)
	if kind == Terrain.Type.WATER or kind == Terrain.Type.FORD:
		return
	var slot: int = _slot(p, size)
	if slot < 0:
		return
	_at[slot] = Vector3(p.x, p.y, size)
	var step: float = 0.25
	var up: Vector3 = Vector3(_field.ground_at(p - Vector2(step, 0.0)) - _field.ground_at(p + Vector2(step, 0.0)), step * 2.0,
		_field.ground_at(p - Vector2(0.0, step)) - _field.ground_at(p + Vector2(0.0, step))).normalized()
	var turn: float = fposmod(p.x * 12.9898 + p.y * 78.233, 1.0)
	var right: Vector3 = up.cross(Vector3.BACK.rotated(Vector3.UP, turn * TAU)).normalized()
	var xf: Transform3D = Transform3D(Basis(right, up, right.cross(up)).scaled_local(Vector3(size, 1.0, size)),
		Vector3(p.x, _field.ground_at(p) + LIFT, p.y))
	multimesh.set_instance_transform(slot, xf)
	multimesh.set_instance_custom_data(slot, Color(turn, 0.0, 0.0, 0.0))
	multimesh.visible_instance_count = _at.size()


## Which quad to use, or -1 when a bigger hole is there already.
func _slot(p: Vector2, size: float) -> int:
	for i: int in _at.size():
		if Vector2(_at[i].x, _at[i].y).distance_to(p) < _at[i].z * MERGE:
			return i if size > _at[i].z else -1
	if _at.size() < MOST:
		_at.append(Vector3.ZERO)
		return _at.size() - 1
	_next = (_next + 1) % MOST
	return _next
