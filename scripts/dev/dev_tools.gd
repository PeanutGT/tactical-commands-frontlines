class_name DevTools
extends RefCounted
## What developer mode does to a running match behind the rules' back: puts
## units, field objects and works anywhere for either side, moves, changes and
## removes them. It changes the simulation directly between two ticks, not
## through SimCommands, so a match it touched cannot be replayed from its
## commands. Costs, weight, supply range and control zones do not count here.

enum Stat { FIREPOWER, RANGE, SPEED }

const WORKS: Array[Works.Type] = [Works.Type.TRENCH, Works.Type.WIRE, Works.Type.MG_NEST, Works.Type.OBS_POST]
const WORKS_NAMES: Array[String] = ["清除工事", "壕溝", "鐵絲網", "機槍掩體", "觀測哨"]
const MIN_MULT: float = 0.1
const MAX_MULT: float = 10.0

var _sim: Simulation
## Unit id -> its multipliers so far, one per Stat.
var _tuned: Dictionary[int, PackedFloat32Array] = {}


func _init(sim: Simulation) -> void:
	_sim = sim


# --- Putting things down ----------------------------------------------------

## Whether something can stand on `cell`: a vehicle, or with `vehicle` false
## a squad or an object.
func can_stand(cell: Vector2i, vehicle: bool) -> bool:
	return _sim.map.in_bounds(cell) and _sim.map.is_playable(cell) and Movement.passable(_sim.map, cell, vehicle)


## Whether a field object fits on `cell`.
func can_hold_object(cell: Vector2i) -> bool:
	if not can_stand(cell, false):
		return false
	var t: int = _sim.map.terrain_at(cell)
	if t == Terrain.Type.BRIDGE or t == Terrain.Type.FORD or t == Terrain.Type.MARSH:
		return false
	return not _sim.units.any(func(u: SimUnit) -> bool: return u.type.structure and u.is_alive() and u.cell() == cell)


## A new unit in no group, looking at the enemy's HQ; null where it cannot stand.
func place_unit(id: StringName, side: int, cell: Vector2i) -> GroupUnit:
	if not can_stand(cell, UnitType.of(id).vehicle):
		return null
	var e: GroupUnit = _sim.field_card(id, side, cell)
	_stand(e, cell, SetupMoves.front(_sim, side))
	return e


## A field object, finished at once unless `blueprint`; null where it does not fit.
func place_object(id: StringName, side: int, cell: Vector2i, blueprint: bool = false) -> SimUnit:
	if not can_hold_object(cell):
		return null
	var u: SimUnit = ObjectWorks.place(_sim, side, id, cell)
	if not blueprint:
		ObjectWorks.finish(_sim, u)
	return u


## Works of `kind` on `cell`, or none (Works.Type.NONE); false where they
## cannot be or nothing would change.
func place_works(kind: Works.Type, cell: Vector2i) -> bool:
	if not _sim.map.in_bounds(cell) or _sim.map.works_at(cell) == kind:
		return false
	var cells: Array[Vector2i] = [cell]
	if kind != Works.Type.NONE and _sim.map.works_at(cell) == Works.Type.NONE and not FieldWorks.can_build(_sim.map, cell):
		return false
	_sim.change_cells(cells, Simulation.KEEP, kind)
	return true


# --- Changing what is there ---------------------------------------------------

## Everyone on the same card as `e` still in the fight.
func members(e: GroupUnit) -> Array[GroupUnit]:
	return SetupMoves.members(_sim, e.id).filter(func(m: GroupUnit) -> bool: return m.is_alive())


## HQs stay where they are, and so does whoever rides in a vehicle.
func can_move(e: GroupUnit) -> bool:
	return e.type.id != &"hq" and not (e is Squad and (e as Squad).riding != null) and not (e is SimUnit and not e.type.is_object())


## Puts `e` (its whole section) on `cell`, its orders dropped. Returns it, for
## an object the new one in its place; null when it cannot go there.
func move(e: GroupUnit, cell: Vector2i) -> GroupUnit:
	if not can_move(e):
		return null
	if e is SimUnit:
		return _move_object(e as SimUnit, cell)
	if not can_stand(cell, e.type.vehicle):
		return null
	_stand(e, cell, SetupMoves.spot_of(_sim, e.id).facing)
	return e


## Turns `e` by `by` radians where it stands.
func turn(e: GroupUnit, by: float) -> void:
	if e is SimUnit or not can_move(e):
		return
	var s: SetupMoves.Spot = SetupMoves.spot_of(_sim, e.id)
	_stand(e, _sim.map.cell_of_m(SquadLeader.pos_of(e)) if e is Squad else s.cell, s.facing.rotated(by))


## `share` (0..1) of full strength: so many of a squad's men fit and the rest
## dead, or the health of each vehicle, object or HQ. Never kills it.
func set_strength(e: GroupUnit, share: float) -> void:
	for m: GroupUnit in members(e):
		if m is Squad:
			_set_men(m as Squad, share)
		elif m is CombatVehicle:
			var v: CombatVehicle = m
			v.hp = clampf(v.max_hp * share, 1.0, v.max_hp)
		else:
			var u: SimUnit = m
			u.hp = clampf(u.max_hp() * share, 1.0, u.max_hp())


## Average strength of the card, 0..1.
func strength(e: GroupUnit) -> float:
	var all: Array[GroupUnit] = members(e)
	var sum: float = 0.0
	for m: GroupUnit in all:
		sum += (m as SimUnit).hp / (m as SimUnit).max_hp() if m is SimUnit else m.strength()
	return sum / all.size() if not all.is_empty() else 0.0


## Multiplier of `stat` on `e` so far (1 as it came).
func tuned(e: GroupUnit, stat: Stat) -> float:
	return _tuned[e.id][stat] if _tuned.has(e.id) else 1.0


## Makes `stat` of the card `mult` times what it came with.
func tune(e: GroupUnit, stat: Stat, mult: float) -> void:
	mult = clampf(mult, MIN_MULT, MAX_MULT)
	for m: GroupUnit in members(e):
		var by: float = mult / tuned(m, stat)
		if not _tuned.has(m.id):
			_tuned[m.id] = PackedFloat32Array([1.0, 1.0, 1.0])
		_tuned[m.id][stat] = mult
		if stat == Stat.SPEED:
			m.type.speed_scale = mult
			if m is CombatVehicle:
				(m as CombatVehicle).speed_mps = m.type.field_mps()
			continue
		if m is SimUnit:
			_tune_card_gun(m.type, stat, by)
		for w: SoldierWeapon in _guns(m):
			if stat == Stat.FIREPOWER:
				w.damage *= by
			else:
				w.range_m *= by


func has_armour(e: GroupUnit) -> bool:
	return e is not Squad


func armour(e: GroupUnit) -> int:
	return maxi(0, (e as CombatVehicle).armor) if e is CombatVehicle else e.type.armor


func set_armour(e: GroupUnit, value: int) -> void:
	for m: GroupUnit in members(e):
		if m is CombatVehicle:
			(m as CombatVehicle).armor = value
		elif m is SimUnit:
			m.type.armor = value


## Kills `e`, as if shot: it counts as lost. An HQ or object falls on the next tick.
func destroy(e: GroupUnit) -> void:
	for m: GroupUnit in members(e):
		if m is Squad:
			for s: Soldier in (m as Squad).soldiers:
				if s.state != Soldier.State.DEAD:
					_sim.soldier_world.kill(s)
		elif m is CombatVehicle:
			var v: CombatVehicle = m
			_sim.soldier_world.damage_vehicle(v, v.hp + v.shield)
		else:
			(m as SimUnit).hp = 0.0


## Takes `e` (its whole section, wrecks too) off the field without a trace;
## false for an HQ or a supply truck.
func remove(e: GroupUnit) -> bool:
	var u: SimUnit = e as SimUnit
	if u != null and not u.type.is_object():
		return false
	var a: Army = _sim.armies[e.side]
	for m: GroupUnit in SetupMoves.members(_sim, e.id):
		_drop_orders(m)
		if a != null:
			a.assign(m, Army.IDLE, _sim.tick)
		_tuned.erase(m.id)
		if m is Squad:
			var sq: Squad = m
			if sq.riding != null:
				sq.riding.passengers = null
			_sim.soldier_world.remove_squad(sq)
		elif m is CombatVehicle:
			_sim.soldier_world.remove_vehicle(m as CombatVehicle)
	if u != null:
		_sim.units.erase(u)
		_sim._by_id.erase(u.id)
		_sim.supply.mark_dirty()
	_sim.mark_vision_dirty()
	return true


## Supply for `side`, up to the map's cap.
func give_supply(side: int, amount: float) -> void:
	_sim.sides[side].gain(amount, _sim.map.config.supply_cap)


# --- Helpers ----------------------------------------------------------------

func _set_men(sq: Squad, share: float) -> void:
	var fit: int = clampi(roundi(sq.soldiers.size() * share), 1, sq.soldiers.size())
	# Those on their feet stay so first.
	var men: Array[Soldier] = sq.soldiers.filter(func(s: Soldier) -> bool: return s.is_ok())
	men.append_array(sq.soldiers.filter(func(s: Soldier) -> bool: return not s.is_ok()))
	for i: int in men.size():
		if i >= fit and men[i].state != Soldier.State.DEAD:
			_sim.soldier_world.kill(men[i])
	for i: int in fit:
		if not men[i].is_ok():
			_sim.soldier_world.replace(men[i])
		men[i].hp = men[i].max_hp()
		men[i].morale = men[i].max_morale()


func _guns(m: GroupUnit) -> Array[SoldierWeapon]:
	var out: Array[SoldierWeapon] = []
	if m is Squad:
		for s: Soldier in (m as Squad).soldiers:
			out.append(s.weapon)
	elif m is CombatVehicle:
		for w: SoldierWeapon in [(m as CombatVehicle).weapon, (m as CombatVehicle).mg]:
			if w != null:
				out.append(w)
	return out


## A gun of its own for this object: CrossFire keeps one for each Weapon.
func _tune_card_gun(t: UnitType, stat: Stat, by: float) -> void:
	var old: Weapon = t.weapon
	if old == null:
		return
	var w: Weapon = Weapon.new(old.damage, old.range_m, old.cooldown_sec, old.penetration, old.suppression)
	w.targets = old.targets
	w.splash_m = old.splash_m
	w.indirect = old.indirect
	w.burst = old.burst
	w.burst_interval_sec = old.burst_interval_sec
	if stat == Stat.FIREPOWER:
		w.damage *= by
	else:
		w.range_m *= by
	t.weapon = w


func _drop_orders(m: GroupUnit) -> void:
	if m is SimUnit:
		return
	_sim.squad_works.cancel(m.id)
	_sim.build_queue.cancel(m.id)
	_sim.world_orders.cancel(m)
	if m is Squad:
		Garrison.leave(_sim.soldier_world, m as Squad)
	_sim.soldier_world.order_halt(m)


func _stand(e: GroupUnit, cell: Vector2i, facing: Vector2) -> void:
	for m: GroupUnit in members(e):
		_drop_orders(m)
		if m is Squad:
			(m as Squad).trail.clear()
		elif m is CombatVehicle:
			(m as CombatVehicle).speed = 0.0
	var s: SetupMoves.Spot = SetupMoves.Spot.new()
	s.id = e.id
	s.unit_type = e.type.id
	s.cell = cell
	s.facing = facing
	SetupMoves._stand(_sim, s)
	_sim.mark_vision_dirty()


## The 3D view draws an object where it first stood, so a new one takes its place.
func _move_object(u: SimUnit, cell: Vector2i) -> SimUnit:
	if not can_hold_object(cell):
		return null
	var there: SimUnit = _sim.spawn(u.type, u.side, cell)
	there.hp = u.hp
	there.build_left = u.build_left
	var tuning: PackedFloat32Array = _tuned.get(u.id, PackedFloat32Array([1.0, 1.0, 1.0]))
	remove(u)
	_tuned[there.id] = tuning
	return there
