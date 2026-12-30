class_name UnitModels
extends RefCounted
## The models of soldiers and vehicles, looked up in art/models/units.glb
## (made by tools/blender/make_units.py, which also says what their vertices
## carry for shaders/unit_model.gdshader). Metres, x across, y up, z forward; a
## turret's mesh turns around its own origin, which sits at `mount` on the
## hull. Types are told apart from above by outline: hull size, turret shape
## and gun length for vehicles, headgear, pack and weapon for soldiers. They
## are painted in their army's camouflage; the side's own colour is on roofs,
## the back ends of the track guards, helmets and arms. Each has a simpler
## model for the camera far away (`far`). Most vehicles have a detailed one for
## the camera close up in art/models/cars.glb (tools/blender/make_cars.py),
## of the same size and with its turret in the same place.

const MODELS: PackedScene = preload("res://art/models/units.glb")

const CLOSE_MODELS: PackedScene = preload("res://art/models/cars.glb")

enum Man { RIFLE, LEADER, MG, MEDIC, LAUNCHER, SNIPER }
enum Pose { STAND, CROUCH, PRONE }

const CARS: Array[StringName] = [
	&"light_tank", &"tank", &"heavy_tank", &"breakthrough_tank", &"tank_destroyer", &"apc", &"ifv", &"scout_car",
	&"spg", &"mortar", &"mrl", &"aa_vehicle", &"bridge_layer", &"recovery_vehicle", &"supply_truck",
]
## Infantry card -> what its men who carry the card's weapon look like.
const TEAM_MEN: Dictionary[StringName, Man] = {
	&"sniper": Man.SNIPER, &"javelin": Man.LAUNCHER, &"bazooka": Man.LAUNCHER,
	&"thermobaric": Man.LAUNCHER, &"loitering": Man.LAUNCHER,
}


class Car:
	extends RefCounted
	var hull: ArrayMesh
	## Null when nothing on it turns.
	var turret: ArrayMesh
	var mount: Vector3 = Vector3.ZERO
	## Of detailed models, in the turret's space: the main gun's muzzle, the
	## roof gun's pivot and its muzzle; ZERO for what it has not.
	var gun: Vector3 = Vector3.ZERO
	## A second muzzle that fires in turn with it.
	var gun2: Vector3 = Vector3.ZERO
	var mg: Vector3 = Vector3.ZERO
	var mg_end: Vector3 = Vector3.ZERO


static var _cars: Dictionary[StringName, Car] = {}
static var _men: Dictionary[int, ArrayMesh] = {}
## Models of units.glb by name, and where turrets stand on their hulls.
static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _places: Dictionary[String, Vector3] = {}
## The same of cars.glb.
static var _close_meshes: Dictionary[String, ArrayMesh] = {}
static var _close_places: Dictionary[String, Vector3] = {}


## Which figure soldier `s` is drawn as.
static func man_of(s: Soldier) -> Man:
	if s.role == Soldier.Role.MEDIC:
		return Man.MEDIC
	if s.role == Soldier.Role.MG:
		return Man.MG
	var card: StringName = s.squad.type.id
	if s.weapon != null and s.weapon.name == &"main" and TEAM_MEN.has(card):
		return TEAM_MEN[card]
	return Man.LEADER if s.squad.leader == s else Man.RIFLE


static func man(kind: Man, pose: Pose, far: bool = false) -> ArrayMesh:
	var key: int = (kind * Pose.size() + pose) * 2 + int(far)
	if not _men.has(key):
		_men[key] = _part("man_%s_%s" % [Man.find_key(kind).to_lower(), Pose.find_key(pose).to_lower()], far)
	return _men[key]


## Whether vehicle type `id` has a model of its own.
static func has_car(id: StringName) -> bool:
	return CARS.has(id)


## The model of vehicle type `id` (an APC for types without one).
static func car(id: StringName, far: bool = false) -> Car:
	var type: StringName = id if CARS.has(id) else &"apc"
	var key: StringName = StringName(type + "_far") if far else type
	if not _cars.has(key):
		var c: Car = Car.new()
		c.hull = _part(type + "_hull", far)
		c.turret = _part(type + "_turret", far)
		c.mount = _places.get(type + "_turret", Vector3.ZERO)
		_cars[key] = c
	return _cars[key]


## Whether vehicle type `id` has a detailed model.
static func has_close(id: StringName) -> bool:
	if _close_meshes.is_empty():
		_read(CLOSE_MODELS, _close_meshes, _close_places)
	return _close_meshes.has(id + "_hull")


## The detailed model of vehicle type `id`; the ordinary one for types without.
static func close_car(id: StringName) -> Car:
	if not has_close(id):
		return car(id)
	var key: StringName = StringName(id + "_close")
	if not _cars.has(key):
		var c: Car = Car.new()
		c.hull = _close_meshes[id + "_hull"]
		c.turret = _close_meshes.get(id + "_turret")
		c.mount = _close_places.get(id + "_turret", Vector3.ZERO)
		c.gun = _close_places.get(id + "_gun", Vector3.ZERO)
		c.gun2 = _close_places.get(id + "_gun2", Vector3.ZERO)
		c.mg = _close_places.get(id + "_mg", Vector3.ZERO)
		c.mg_end = _close_places.get(id + "_mg_end", Vector3.ZERO)
		_cars[key] = c
	return _cars[key]


static func _read(models: PackedScene, meshes: Dictionary[String, ArrayMesh], places: Dictionary[String, Vector3]) -> void:
	var scene: Node = models.instantiate()
	for n: Node in scene.find_children("*", "Node3D", true, false):
		if n is MeshInstance3D:
			meshes[str(n.name)] = (n as MeshInstance3D).mesh
		places[str(n.name)] = (n as Node3D).position
	scene.free()


## Model `part` of units.glb, null when there is none.
static func _part(part: String, far: bool) -> ArrayMesh:
	if _meshes.is_empty():
		_read(MODELS, _meshes, _places)
	return _meshes.get(part + "_far" if far else part)
