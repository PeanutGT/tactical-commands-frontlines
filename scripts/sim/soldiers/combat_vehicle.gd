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
## The same for its machine gun, and until which tick both stay on their
## target once out of contact.
var mg_way: Vector2 = Vector2.RIGHT
var mg_aim: Vector2 = Vector2.ZERO
var aim_until: int = 0
## Where the targets of both stand, metres; for the view only.
var aim_at: Vector2 = Vector2.ZERO
var mg_aim_at: Vector2 = Vector2.ZERO
## Where the last anti-armour shot came from, faced until tick `face_until`.
var threat: Vector2 = Vector2.ZERO
var face_until: int = 0
## Driving backwards, its front to the threat; hidden from its general until
## `hide_until`, not backing off again before `back_off_next` (Tactics).
var reversing: bool = false
var hide_until: int = 0
var back_off_next: int = 0
## Since when it has had something to shoot at on its way.
var stand_since: int = 0
var hp: float = SoldierRules.VEHICLE_HP
## When its main gun fired last (updates); for the view only.
var gun_tick: int = -100000
## 附加裝甲 left: soaks damage before the hull.
var shield: float = 0.0
var max_hp: float = SoldierRules.VEHICLE_HP
## When it was last hit (updates), and until which tick it is at work on
## another vehicle (Recovery).
var hurt_tick: int = -100000
var repairing_until: int = 0
## Card armour; -1 for the prototype's flat VEHICLE_ARMOR.
var armor: int = -1
var speed_mps: float = SoldierRules.VEHICLE_MPS
var dead: bool = false
## A wreck crushed or fallen to pieces: scrap on the ground that stops nobody
## and hides nothing.
var flat: bool = false
## When it was lost, how long vehicles have been pressing on the wreck
## (updates), and what shells have done to it (Wrecks).
var dead_tick: int = 0
var pressed: int = 0
var worn: float = 0.0
## Standing aside for another: the place it goes back to (INF: none), whether
## that is a spot of its own, and when. Not asked again before `aside_next`;
## asked how often since its last order.
var back_to: Vector2 = Vector2.INF
var back_spot: bool = false
var back_at: int = 0
var aside_next: int = 0
var aside_times: int = 0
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
## Half its length and width, metres (Traffic.half_size).
var half: Vector2 = Traffic.half_size(&"apc")
## Its way for the next ticks when it goes round someone (unit vector; zero:
## straight to the next waypoint), its share of full speed, and which side it
## last chose (Traffic).
var steer: Vector2 = Vector2.ZERO
var pace: float = 1.0
var lean: float = 0.0
## How it drives (Driving): turning circle and rear axles of wheeled ones
## (zero: tracks), its speed along the hull (m/s, below 0 backwards), how far
## the front wheels are turned (-1 left .. 1 right), and whether it backs into
## its spot.
var wheels: Vector2 = Vector2.ZERO
var speed: float = 0.0
var lock: float = 0.0
var backs_in: bool = false
## Turning round in tight space: 1 forward, -1 back, metres left of this leg,
## since when; how long it has been up against something (seconds), and until
## which tick it slides clear of it.
var gear: float = 1.0
var leg_left: float = 0.0
var round_since: int = -100000
var blocked: float = 0.0
var assist_until: int = 0
## When it last turned while standing (Driving.face).
var faced_tick: int = -100000
## Off the straight lines of its path, and the cell and waypoint for which the
## way on was last checked.
var strayed: bool = false
var line_cell: Vector2i = Vector2i(-1, -1)
var line_index: int = -1
## The nearest it has come to which waypoint, and when; until `slip_until` it
## slips through other vehicles.
var gain_index: int = -1
var gain_left: float = 0.0
var gain_tick: int = 0
var slip_until: int = 0
var tries: int = 0
var passengers: Squad
var in_contact: bool = false
var near_enemy: bool = false
var contact_squads: Array[Squad] = []
var contact_vehicles: Array[CombatVehicle] = []


## Driving right now, not standing to shoot.
func under_way() -> bool:
	return moving and not overwatch


func is_alive() -> bool:
	return not dead


func top_mps() -> float:
	return speed_mps * mods.mult(UnitMods.Stat.SPEED)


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


## Vehicles have no morale or organization, only health.
func set_mods(m: UnitMods) -> void:
	var scale: float = m.mult(UnitMods.Stat.MAX_HP) / mods.mult(UnitMods.Stat.MAX_HP)
	mods = m
	if scale != 1.0:
		max_hp *= scale
		hp *= scale


func carries_extra_weight() -> bool:
	return section == 0 or slot == 0


func section_key() -> int:
	return section if section != 0 else id


func is_armed() -> bool:
	return weapon != null or mg != null


## Longest reach of its guns.
func reach_m() -> float:
	var r: float = weapon.range_m if weapon != null else 0.0
	return maxf(r, mg.range_m) if mg != null else r


func ground_pos() -> Vector2:
	return Vector2(pos.x, pos.y)


func set_ground(at: Vector2, height: float) -> void:
	pos = Vector3(at.x, at.y, height)
