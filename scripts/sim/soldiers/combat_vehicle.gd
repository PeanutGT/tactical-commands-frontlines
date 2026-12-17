class_name CombatVehicle
extends RefCounted
## One vehicle: a single entity with armour and a machine gun that can carry
## one squad. Position in world metres (x east, y south, z height).

var id: int = 0
var side: int = GameMap.Side.PLAYER
var pos: Vector3 = Vector3.ZERO
var facing: Vector2 = Vector2.RIGHT
var hp: float = SoldierRules.VEHICLE_HP
var dead: bool = false
var weapon: SoldierWeapon
var cooldown: float = 0.0
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var target: Vector2 = Vector2.ZERO
var moving: bool = false
var needs_path: bool = false
var passengers: Squad
var in_contact: bool = false
var near_enemy: bool = false
var contact_squads: Array[Squad] = []
var contact_vehicles: Array[CombatVehicle] = []


func ground_pos() -> Vector2:
	return Vector2(pos.x, pos.y)
