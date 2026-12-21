class_name CombatVehicle
extends GroupUnit
## One vehicle: a single entity with armour and a machine gun that can carry
## one squad. Position in world metres (x east, y south, z height). As a
## GroupUnit, its `type` is the vehicle card it came from (a card is a
## platoon of `figures` vehicles; one vehicle carries its share of the
## weight).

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


func is_alive() -> bool:
	return not dead


func strength() -> float:
	return clampf(hp / SoldierRules.VEHICLE_HP, 0.0, 1.0) if not dead else 0.0


## Its share of the card's weight, rounded up, at least 1.
func base_weight() -> int:
	return maxi(1, ceili(float(type.weight) / maxi(1, type.figures)))


func ground_pos() -> Vector2:
	return Vector2(pos.x, pos.y)
