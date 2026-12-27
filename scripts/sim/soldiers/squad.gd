class_name Squad
extends GroupUnit
## A squad: its soldiers, formation and shared order. The leader position
## (anchor) walks the squad's path; each soldier follows its own formation
## slot around it (squad-level pathfinding, soldiers_supply.md). As a
## GroupUnit, its `type` is the card it came from (infantry, sniper...),
## which decides its role in formation bonuses and its weight.

enum Shape { LINE, WEDGE, COLUMN }
## Stance order: AUTO lets soldiers choose (stand, crouch in contact).
enum Posture { AUTO, STAND, CROUCH, PRONE }

var soldiers: Array[Soldier] = []
var formation: Shape = Shape.WEDGE
var posture: Posture = Posture.AUTO
## Formation offsets per slot, in the squad's frame (x right, y back).
var offsets: PackedVector2Array = PackedVector2Array()

## Leader position and heading (unit vector), metres.
var anchor: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2.RIGHT
## Waypoints in metres; path[path_index] is the next one.
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var target: Vector2 = Vector2.ZERO
var moving: bool = false
## Ordered somewhere but the path is still queued.
var needs_path: bool = false
## Cells the leader position came over, latest last (TRAIL_CELLS at most).
var trail: Array[Vector2i] = []

## Going forward by halves: even and odd slots are the two teams,
## `bound_team` is the one moving, since tick `bound_since`, with
## `bound_left` metres of the bound still to go.
var bounding: bool = false
var bound_team: int = 0
var bound_since: int = 0
var bound_left: float = 0.0

## Who leads; null from when the leader falls until the next man takes over
## at tick `leader_due`.
var leader: Soldier
var leader_due: int = 0

## Contact (refreshed every THINK_SEC): enemy squads and vehicles in range
## and sight.
var in_contact: bool = false
var near_enemy: bool = false
var contact_squads: Array[Squad] = []
var contact_vehicles: Array[CombatVehicle] = []
## Where fire comes from (its nearest contact, or whoever shot at it last)
## and the tick until which it stays alert to it after losing contact.
var threat: Vector2 = Vector2.ZERO
var alert_until: int = 0
## Shot at by someone not in contact until this tick, and whether it faces
## only what it cannot hurt (Tactics).
var under_fire_until: int = 0
## The tick one of its men was last hurt, -1 for never.
var last_hurt_tick: int = -1
var outgunned: bool = false
## Out of a tank's sight, it stays there until this tick.
var lie_low_until: int = 0
## Where it stood when its half's turn to go began (Tactics.lead_attack).
var turn_from: Vector2 = Vector2.ZERO
## Lee of vehicles near it, as (x, y, cover), for soldiers seeking cover.
var vehicle_cover: PackedVector3Array = PackedVector3Array()
## Standing vehicles near it (Traffic.note_parked), which soldiers keep out of.
var parked: PackedVector2Array = PackedVector2Array()
## Serial of the last think, so soldiers redo their cover search after it.
var think_serial: int = 0
## Average position of its soldiers on the ground (updated each tick).
var center: Vector2 = Vector2.ZERO

## Vehicle it rides in, or is walking to board.
var riding: CombatVehicle
var board_target: CombatVehicle
## Building it is in, or on its way to (Garrison), the last one it was in, and
## the cell beside it that it went in from.
var housed: Scenery.Building
var house_target: Scenery.Building
var last_house: Scenery.Building
var door: Vector2i = Vector2i.ZERO
## Its general's order it is digging a trench for (DigIn), null for none.
var digging_for: GroupOrder


## Slot offsets for `count` soldiers: slot 0 is the leader at the anchor.
## LINE spreads left and right, COLUMN files behind, WEDGE steps back to
## both sides.
static func formation_offsets(f: Shape, count: int) -> PackedVector2Array:
	var s: float = SoldierRules.SPACING_M
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in count:
		if i == 0:
			out.append(Vector2.ZERO)
			continue
		var rank: int = (i + 1) / 2
		var dir: float = -1.0 if i % 2 == 1 else 1.0
		match f:
			Shape.LINE:
				out.append(Vector2(dir * rank * s, 0.0))
			Shape.COLUMN:
				out.append(Vector2(0.0, i * s))
			_:
				out.append(Vector2(dir * rank * s, rank * s))
	return out


func set_formation(f: Shape) -> void:
	formation = f
	offsets = formation_offsets(f, soldiers.size())


## Where slot `i` stands right now, metres.
func slot_world(i: int) -> Vector2:
	var right: Vector2 = Vector2(-facing.y, facing.x)
	var o: Vector2 = offsets[i]
	return anchor + right * o.x - facing * o.y


## Walking its path right now, not standing to cover others.
func under_way() -> bool:
	return moving and not overwatch


## Whether `s` stays put and shoots while the other half moves.
func holds(s: Soldier) -> bool:
	return bounding and s.slot % 2 != bound_team


## Next in line to lead: the first fit rifleman, else anyone fit.
func next_leader() -> Soldier:
	var any: Soldier = null
	for s: Soldier in soldiers:
		if s.is_ok():
			if s.role == Soldier.Role.RIFLE:
				return s
			any = s if any == null else any
	return any


func alive_count() -> int:
	var n: int = 0
	for s: Soldier in soldiers:
		if s.state != Soldier.State.DEAD:
			n += 1
	return n


## Share of soldiers still fit to fight.
## What 組織度 is for card units is the soldiers' morale here.
func set_mods(m: UnitMods) -> void:
	var hp_scale: float = m.mult(UnitMods.Stat.MAX_HP) / mods.mult(UnitMods.Stat.MAX_HP)
	var morale_scale: float = m.mult(UnitMods.Stat.MAX_ORG) / mods.mult(UnitMods.Stat.MAX_ORG)
	mods = m
	if hp_scale == 1.0 and morale_scale == 1.0:
		return
	for s: Soldier in soldiers:
		s.hp *= hp_scale
		s.morale *= morale_scale


func strength() -> float:
	if soldiers.is_empty():
		return 0.0
	var n: int = 0
	for s: Soldier in soldiers:
		if s.is_ok():
			n += 1
	return float(n) / soldiers.size()


func top_mps() -> float:
	return (type.field_mps() if type != null else SoldierRules.WALK_MPS) * mods.mult(UnitMods.Stat.SPEED)


func is_alive() -> bool:
	return not is_wiped_out()


func is_wiped_out() -> bool:
	for s: Soldier in soldiers:
		if s.is_ok():
			return false
	return true
