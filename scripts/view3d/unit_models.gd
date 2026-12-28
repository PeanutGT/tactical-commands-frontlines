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
## model for the camera far away (`far`).

const MODELS: PackedScene = preload("res://art/models/units.glb")

enum Man { RIFLE, LEADER, MG, MEDIC, LAUNCHER, SNIPER, VILLAGER }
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


static var _cars: Dictionary[StringName, Car] = {}
static var _men: Dictionary[int, ArrayMesh] = {}
## Models of units.glb by name, and where turrets stand on their hulls.
static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _places: Dictionary[String, Vector3] = {}


## Which figure soldier `s` is drawn as.
static func man_of(s: Soldier) -> Man:
	if s.role == Soldier.Role.MEDIC:
		return Man.MEDIC
	if s.role == Soldier.Role.MG:
		return Man.MG
	var card: StringName = s.squad.type.id
	if card == UnitType.VILLAGERS:
		return Man.VILLAGER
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


## Model `part` of units.glb, null when there is none.
static func _part(part: String, far: bool) -> ArrayMesh:
	if _meshes.is_empty():
		var scene: Node = MODELS.instantiate()
		for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(n.name)] = (n as MeshInstance3D).mesh
			_places[str(n.name)] = (n as MeshInstance3D).position
		scene.free()
	return _meshes.get(part + "_far" if far else part)
