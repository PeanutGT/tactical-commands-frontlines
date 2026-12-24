class_name CombatVehicle
extends GroupUnit
## One vehicle: a single entity with armour and a machine gun that can carry
## one squad. Position in world metres (x east, y south, z height). As a
## GroupUnit, its `type` is the vehicle card it came from (a card is a
## platoon of `figures` vehicles; one vehicle carries its share of the
## weight).

var pos: Vector3 = Vector3.ZERO
var facing: Vector2 = Vector2.RIGHT
## Where the turret points, and where the gunner wants it (zero: ahead).
var turret: Vector2 = Vector2.RIGHT
var aim: Vector2 = Vector2.ZERO
## Where the last anti-armour shot came from, faced until tick `face_until`.
var threat: Vector2 = Vector2.ZERO
var face_until: int = 0
var hp: float = SoldierRules.VEHICLE_HP
## 附加裝甲 left: soaks damage before the hull.
var shield: float = 0.0
var max_hp: float = SoldierRules.VEHICLE_HP
## Card armour; -1 for the prototype's flat VEHICLE_ARMOR.
var armor: int = -1
var speed_mps: float = SoldierRules.VEHICLE_MPS
var dead: bool = false
## Main gun; null for unarmed vehicles.
var weapon: SoldierWeapon
var cooldown: float = 0.0
## Coaxial machine gun of a card vehicle whose main gun is heavy; null for none.
var mg: SoldierWeapon
var mg_cooldown: float = 0.0
## The card's vehicles come in together as one section (班): its id is the
## first vehicle's, `slot` its place in it (0 carries the weight's remainder).
var section: int = 0
var slot: int = 0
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
	return clampf(hp / max_hp, 0.0, 1.0) if not dead else 0.0


## Its share of the card's weight; the section's first vehicle also carries
## what does not divide evenly, so a whole section weighs the card's weight.
## A prototype vehicle (no section) rounds up, at least 1.
func base_weight() -> int:
	var n: int = maxi(1, type.figures)
	if section == 0:
		return maxi(1, ceili(float(type.weight) / n))
	return type.weight / n + (type.weight % n if slot == 0 else 0)


func section_key() -> int:
	return section if section != 0 else id


## Longest reach of its guns.
func reach_m() -> float:
	var r: float = weapon.range_m if weapon != null else 0.0
	return maxf(r, mg.range_m) if mg != null else r


func ground_pos() -> Vector2:
	return Vector2(pos.x, pos.y)
