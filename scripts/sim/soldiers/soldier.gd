class_name Soldier
extends RefCounted
## One soldier (docs/soldiers_supply.md). Position in world metres:
## x east, y south (map rows), z height. Pure state; SoldierWorld moves it.

enum Role { RIFLE, MG, MEDIC }
enum Stance { STAND, CROUCH, PRONE }
enum State { OK, WOUNDED, DEAD }

var id: int = 0
var side: int = GameMap.Side.PLAYER
var squad: Squad
var role: Role = Role.RIFLE
var weapon: SoldierWeapon
## Place in the squad's formation (Squad.formation_offsets index).
var slot: int = 0
var pos: Vector3 = Vector3.ZERO
## Where he looks (unit vector): he turns at SoldierRules.MAN_TURN and fires
## only once he looks at his target.
var facing: Vector2 = Vector2.RIGHT
## Where his target is from him (unit vector; zero: he has none), kept out of
## contact until tick `aim_until`.
var aim: Vector2 = Vector2.ZERO
var aim_until: int = 0
## Where that target stands, metres, while `aim` is not zero; for the view only.
var aim_at: Vector2 = Vector2.ZERO
var hp: float = SoldierRules.SOLDIER_HP
var morale: float = SoldierRules.MORALE_START
var stance: Stance = Stance.STAND
var state: State = State.OK
## 0..SUPPRESS_MAX; high values make the soldier go prone, then freeze.
var suppression: float = 0.0
## Most cover the ground it stands on can give, 0..1 (what it gives against
## a shot depends on where that comes from: SoldierWorld.cover_against).
var cover: float = 0.0
## Seconds until it can fire again.
var cooldown: float = 0.0
## Tick of his last shot (-1: none yet); the view shows it.
var fired_tick: int = -1
## What hurt him last: the way it went (x, y) and, in z, how near a blast was
## (0: a bullet .. 1: right beside him); the view throws him down by it.
var struck: Vector3 = Vector3.ZERO
## Seconds spent wounded (dies at BLEED_OUT_SEC).
var bleed: float = 0.0
## Medic: seconds spent treating the current patient.
var treating: float = 0.0
## Broke below MORALE_BREAK and not yet back up to MORALE_RALLY.
var shaken: bool = false
## Fallen squadmate whose weapon it is going to pick up, and seconds at it.
var fetch: Soldier
var fetching: float = 0.0
## Riding in a vehicle: off the ground, cannot fire or be hit.
var mounted: bool = false
## Moved during its last update (harder to hit).
var moving: bool = false
## Pushed off his place (Crowd): stays where he is until this tick, if no
## further from it than `wait_m`.
var wait_until: int = 0
var wait_m: float = Crowd.HOLD_M
## Stands until this tick, letting a vehicle by.
var halt_until: int = 0
## Goes over vehicles in his way: he has no other way, or a man to help.
var climbs: bool = false
## Distance from where it should be, metres (the squad waits for laggards).
var lag: float = 0.0
## Way to its slot (SoldierWorld._way_to_slot): the cell it heads for,
## worked out for the cell it stood on and its slot's cell.
var way_from: Vector2i = Vector2i(-1, -1)
var way_to: Vector2i = Vector2i(-1, -1)
var way_via: Vector2i = Vector2i(-1, -1)
## Where it stood when its team began to hold for the other (Squad.bounding).
var hold_pos: Vector2 = Vector2.ZERO
## Where it heads when its squad is halted under fire (best cover near its
## slot), and the squad think it was worked out on.
var cover_goal: Vector2 = Vector2.ZERO
var cover_think: int = -1
## The slot and threat cover_goal was picked for (cover_think -1: none held).
var cover_slot: Vector2 = Vector2.ZERO
var cover_threat: Vector2 = Vector2.ZERO
## It was picked to be out of the threat's sight.
var cover_hides: bool = false


## Full health and morale with his side's generals' traits.
func max_hp() -> float:
	return SoldierRules.SOLDIER_HP * squad.mods.mult(UnitMods.Stat.MAX_HP)


func max_morale() -> float:
	return SoldierRules.MORALE_START * squad.mods.mult(UnitMods.Stat.MAX_ORG)


func is_ok() -> bool:
	return state == State.OK


func ground_pos() -> Vector2:
	return Vector2(pos.x, pos.y)
