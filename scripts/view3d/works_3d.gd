class_name Works3D
extends Node3D
## Field works of the 3D view that stand above the ground: barbed wire
## (turned along its run), machine-gun nests and observation posts, one
## MultiMesh per kind with the models of Scenery3D. Trenches are dug into the
## ground mesh instead (TerrainMesher). Reads GameMap.works; refresh() with
## the cells that changed keeps it in step. The MG and observation posts
## infantry builds (FieldObject) use the same two models: show_objects().

const MODEL_OF: Dictionary[int, String] = {
	Works.Type.WIRE: "wire",
	Works.Type.MG_NEST: "mg_nest",
	Works.Type.OBS_POST: "obs_post",
}

## FieldObject id -> the Works.Type whose model it shares.
const OBJECT_KIND: Dictionary[StringName, int] = {
	&"obj_mg": Works.Type.MG_NEST, &"obj_obs_post": Works.Type.OBS_POST,
}

var _map: GameMap
var _field: HeightField
## Works.Type -> MultiMeshInstance3D.
var _layers: Dictionary[int, MultiMeshInstance3D] = {}
## Works.Type -> (cell index -> cell) of every cell of that kind.
var _cells: Dictionary[int, Dictionary] = {}
## Works.Type -> built objects shown with its model: (cell x, cell y, turn).
var _objects: Dictionary[int, PackedVector3Array] = {}


## `material` is the scenery material (fog, playable area).
func setup(map: GameMap, field: HeightField, material: Material) -> void:
	_map = map
	_field = field
	for kind: int in MODEL_OF:
		if not _layers.has(kind):
			var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mi.name = str(Works.Type.keys()[kind]).to_pascal_case()
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = Scenery3D.mesh_of(MODEL_OF[kind])
			mi.multimesh = mm
			add_child(mi)
			_layers[kind] = mi
		_layers[kind].material_override = material
		_cells[kind] = {}
		_objects[kind] = PackedVector3Array()
	for i: int in map.works.size():
		var k: int = map.works[i]
		if _cells.has(k):
			_cells[k][i] = Vector2i(i % map.width, i / map.width)
	for kind: int in MODEL_OF:
		_rebuild(kind)


## Picks up works built or cleared on `cells` (wire next to them turns to match).
func refresh(cells: Array[Vector2i]) -> void:
	if _map == null or cells.is_empty():
		return
	var touched: Dictionary[int, bool] = {}
	for c: Vector2i in cells:
		var i: int = _map.index_of(c)
		var now: int = _map.works[i]
		for kind: int in MODEL_OF:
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


## Shows the built MG and observation posts of `sim` that `shows` (Callable
## (SimUnit) -> bool) lets the player see, their firing side to the enemy.
func show_objects(sim: Simulation, shows: Callable) -> void:
	var now: Dictionary[int, PackedVector3Array] = {}
	for u: SimUnit in sim.units:
		var kind: int = OBJECT_KIND.get(u.type.object_id, Works.Type.NONE)
		if kind == Works.Type.NONE or u.is_blueprint() or not u.is_alive() or not shows.call(u):
			continue
		var to: Vector2 = sim.home_centre(1 - u.side) - Vector2(u.cell())
		var spots: PackedVector3Array = now.get(kind, PackedVector3Array())
		spots.append(Vector3(u.cell().x, u.cell().y, atan2(-to.x, -to.y)))
		now[kind] = spots
	for id: StringName in OBJECT_KIND:
		var kind: int = OBJECT_KIND[id]
		var spots: PackedVector3Array = now.get(kind, PackedVector3Array())
		if spots != _objects[kind]:
			_objects[kind] = spots
			_rebuild(kind)


func wire_count() -> int:
	return _cells[Works.Type.WIRE].size()


func count_of(kind: int) -> int:
	return _cells[kind].size() if _cells.has(kind) else 0


func _rebuild(kind: int) -> void:
	var mm: MultiMesh = _layers[kind].multimesh
	var d: Dictionary = _cells[kind]
	mm.instance_count = d.size() + _objects[kind].size()
	var k: int = 0
	for i: int in d:
		var c: Vector2i = d[i]
		var turn: float = -wire_angle(_map, c) if kind == Works.Type.WIRE else 0.0
		_set_instance(mm, k, c, turn)
		k += 1
	for o: Vector3 in _objects[kind]:
		_set_instance(mm, k, Vector2i(roundi(o.x), roundi(o.y)), o.z)
		k += 1


func _set_instance(mm: MultiMesh, k: int, c: Vector2i, turn: float) -> void:
	var y: float = 0.0
	for corner: int in 4:
		y += _field.corner(c, corner) * 0.25
	# Models for cells of 20 m, as large as the units beside them; a stretch of
	# wire still reaches from cell to cell.
	var size: Vector3 = Vector3.ONE * _map.std_cells(1.0)
	if mm == _layers[Works.Type.WIRE].multimesh:
		size.x = 1.0
	mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(size), Vector3(c.x + 0.5, y, c.y + 0.5)))
	mm.set_instance_color(k, Color.WHITE)
	mm.set_instance_custom_data(k, Color(-1.0, 0.0, 0.5, 0.0))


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

