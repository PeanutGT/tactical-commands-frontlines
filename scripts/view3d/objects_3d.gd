class_name Objects3D
extends Node3D
## Built field objects (FieldObject) with a model of their own in the 3D view:
## field camp, anti-tank gun, field hospital and signal station
## (art/models/objects.glb, made by tools/blender/make_objects.py). Panels are
## in the side's colour, cloth and vehicles in its camouflage, as at the HQ.
## The machine gun nest and observation post share Works3D's models instead.
##
## Nodes made here: one MeshInstance3D per object shown.

const MODELS: PackedScene = preload("res://art/models/objects.glb")
const MODEL_OF: Dictionary[StringName, String] = {
	&"obj_camp": "camp", &"obj_at_gun": "at_gun", &"obj_hospital": "hospital", &"obj_comm": "comm",
}

## The models are made for cells of 20 m, as the vehicles beside them are
## (Simulation.std_cells). A model stands on the highest ground within REACH
## such cells of its middle, but at most LIFT_MAX above the middle: its earth
## bank hides the rest.
const REACH: float = 0.65
const LIFT_MAX: float = 0.42

static var _meshes: Dictionary[String, Mesh] = {}

var _field: HeightField
## One material for each side.
var _materials: Array[ShaderMaterial] = []
## Unit id -> its model.
var _shown: Dictionary[int, MeshInstance3D] = {}


## `paint`: the scenery's material for models that stand still.
func setup(field: HeightField, style: StylePack, paint: ShaderMaterial) -> void:
	_field = field
	clear()
	_materials.clear()
	for side: int in 2:
		_materials.append(Hq3D.painted(paint, side, style.hq_colors[side]))


func clear() -> void:
	for id: int in _shown:
		_shown[id].queue_free()
	_shown.clear()


## Fog of war, as the scenery has it.
func set_fog(tex: Texture2D, style: StylePack) -> void:
	for m: ShaderMaterial in _materials:
		FogLayer.set_uniforms(m, tex, style)


## Which way things lean over what is behind them (CameraRig3D.lean).
func set_lean(lean: Vector2) -> void:
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("lean", lean)


## Shows the built objects of `sim` that `shows` (Callable (SimUnit) -> bool)
## lets the player see, their front to the enemy's HQ.
func refresh(sim: Simulation, shows: Callable) -> void:
	var now: Dictionary[int, bool] = {}
	for u: SimUnit in sim.units:
		if not MODEL_OF.has(u.type.object_id) or u.is_blueprint() or not u.is_alive() or not shows.call(u):
			continue
		now[u.id] = true
		if not _shown.has(u.id):
			_shown[u.id] = _place(sim, u)
	for id: int in _shown.keys():
		if not now.has(id):
			_shown[id].queue_free()
			_shown.erase(id)


func count() -> int:
	return _shown.size()


static func mesh_of(id: StringName) -> Mesh:
	if _meshes.is_empty():
		var scene: Node = MODELS.instantiate()
		for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(n.name)] = (n as MeshInstance3D).mesh
		scene.free()
	return _meshes.get(MODEL_OF[id])


func _place(sim: Simulation, u: SimUnit) -> MeshInstance3D:
	var at: Vector2 = Vector2(u.cell()) + Vector2(0.5, 0.5)
	var k: float = sim.std_cells(1.0)
	var to: Vector2 = sim.home_centre(1 - u.side) - at
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "%s%d" % [MODEL_OF[u.type.object_id].to_pascal_case(), u.id]
	mi.mesh = mesh_of(u.type.object_id)
	mi.material_override = _materials[u.side]
	mi.position = Vector3(at.x, stand_height(_field, at, k), at.y)
	mi.rotation.y = atan2(-to.x, -to.y)
	mi.scale = Vector3.ONE * k
	add_child(mi)
	return mi


## Where a model in the middle of cell `at` stands, `k` its scale.
static func stand_height(field: HeightField, at: Vector2, k: float) -> float:
	var middle: float = field.ground_at(at)
	var top: float = middle
	for y: int in range(-2, 3):
		for x: int in range(-2, 3):
			top = maxf(top, field.ground_at(at + Vector2(x, y) * REACH * 0.5 * k))
	return minf(top, middle + LIFT_MAX * k)
