class_name EnemySighting
extends RefCounted
## What the player's side can see of one enemy card right now: a squad, the
## vehicles of a section it has eyes on, or a card unit. Only what the map
## shows already goes in; ammunition, morale, orders and passengers stay out.
## A section's vehicles nobody sees are UNSEEN, whatever became of them.

## How one man or vehicle looks from outside.
enum Body { FIT, WOUNDED, LOST, UNSEEN }

var type: UnitType
var side: int = GameMap.Side.ENEMY
var bodies: Array[Body] = []
## 0..1 for each of `bodies`: a vehicle's health; men only stand or lie.
var health: PackedFloat32Array = PackedFloat32Array()
## 0..1 over the bodies that are in sight or known lost.
var strength: float = 0.0
var doing: MemberStatus.Doing = MemberStatus.Doing.IDLE
var effects: Array[SkillMarks.Kind] = []
## Tick it was seen.
var tick: int = 0


## The enemy card that `id` belongs to as `viewer` sees it now; null while
## none of it is in sight or left alive.
static func take(sim: Simulation, viewer: int, id: int) -> EnemySighting:
	var e: GroupUnit = sim.any_unit(id)
	var s: EnemySighting = null
	if e is Squad:
		s = _of_squad(sim, viewer, e as Squad)
	elif e is CombatVehicle:
		s = _of_section(sim, viewer, e as CombatVehicle)
	elif e is SimUnit:
		s = _of_card(sim, viewer, e as SimUnit)
	if s != null:
		s.type = e.type
		s.side = e.side
		s.tick = sim.tick
	return s


## Whether anything of the card is still alive, seen or not. Only for telling
## "died in front of us" from "out of sight"; never show it by itself.
static func any_left(sim: Simulation, id: int) -> bool:
	var e: GroupUnit = sim.any_unit(id)
	if e is CombatVehicle:
		for v: CombatVehicle in sim.soldier_world.vehicles:
			if v.section_key() == e.section_key() and not v.dead:
				return true
		return false
	return e != null and e.is_alive()


func count(body: Body) -> int:
	return bodies.count(body)


static func _of_squad(sim: Simulation, viewer: int, sq: Squad) -> EnemySighting:
	if not sq.is_alive() or sq.riding != null or not Viewer.sees_id(sim.vision, viewer, sq.id, sq.side):
		return null
	var s: EnemySighting = EnemySighting.new()
	for man: Soldier in sq.soldiers:
		var body: Body = Body.LOST if man.state == Soldier.State.DEAD else (Body.WOUNDED if man.state == Soldier.State.WOUNDED else Body.FIT)
		s.bodies.append(body)
		s.health.append(1.0 if body == Body.FIT else 0.0)
	s.strength = sq.strength()
	s.doing = MemberStatus.of_squad(sq, sim.map.config.meters_per_cell).doing
	s.effects = SkillMarks.active(sim, sq, false)
	return s


static func _of_section(sim: Simulation, viewer: int, of: CombatVehicle) -> EnemySighting:
	var s: EnemySighting = EnemySighting.new()
	var seen: Array[CombatVehicle] = []
	var known: int = 0
	for v: CombatVehicle in sim.soldier_world.vehicles:
		if v.section_key() != of.section_key():
			continue
		var body: Body = Body.UNSEEN
		if v.dead:
			var cell: Vector2i = sim.map.cell_of_m(v.ground_pos())
			if sim.map.in_bounds(cell) and Viewer.cell_visible(sim.vision, viewer, cell):
				body = Body.LOST
		elif Viewer.sees_id(sim.vision, viewer, v.id, v.side):
			body = Body.FIT
			seen.append(v)
		s.bodies.append(body)
		s.health.append(v.strength() if body == Body.FIT else 0.0)
		if body != Body.UNSEEN:
			known += 1
			s.strength += s.health[-1]
	if seen.is_empty():
		return null
	s.strength /= known
	s.doing = MemberStatus.of_section(seen, sim.map.config.meters_per_cell, sim.soldier_world.tick).doing
	for v: CombatVehicle in seen:
		for k: SkillMarks.Kind in SkillMarks.active(sim, v, false):
			if not s.effects.has(k):
				s.effects.append(k)
	return s


static func _of_card(sim: Simulation, viewer: int, u: SimUnit) -> EnemySighting:
	if not u.on_map() or not u.is_alive() or not Viewer.sees(sim.vision, viewer, u):
		return null
	var s: EnemySighting = EnemySighting.new()
	s.strength = u.strength()
	s.doing = MemberStatus.of_card(u).doing
	return s
