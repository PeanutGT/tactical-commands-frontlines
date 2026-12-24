class_name Round
extends RefCounted
## One shell, rocket or missile in the air (RoundFlight). Positions in world
## metres (x east, y south, z height above level 0), speeds in metres a second.

var id: int = 0
var weapon: SoldierWeapon
var side: int = GameMap.Side.PLAYER
## Squad, vehicle or card unit that fired it; 0 for support and accidents.
var by: int = 0
## Bonuses of whoever fired it, and strength and supply on top.
var mods: UnitMods
var scale: float = 1.0
var pos: Vector3 = Vector3.ZERO
## Where it was a tick ago (for drawing it in between).
var last: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
## Muzzle and point of aim.
var from: Vector3 = Vector3.ZERO
var aim: Vector3 = Vector3.ZERO
## Goes off on contact; solid shot does not. `fuse_m` metres from the muzzle
## it goes off by itself (0: never).
var explosive: bool = false
var fuse_m: float = 0.0
## Metres flown over the ground.
var flown: float = 0.0
## A missile steers for `target`, `offset` off its middle, `climb` metres up
## half way.
var target: CombatVehicle
var offset: Vector2 = Vector2.ZERO
var climb: float = 0.0
var guided: bool = false
var bounced: bool = false
## Still over the building it was fired from (the headquarters' gun).
var leaving: bool = false
## Falls on friend and foe alike (support cards, things blowing up).
var everyone: bool = false
## What it does to a card unit where it was aimed: the arguments of
## Simulation.world_strike after the side, with the unit's id for the unit.
## Empty for none.
var strike: Array = []
## Cover objects it has already gone through.
var through: PackedInt32Array = PackedInt32Array()
