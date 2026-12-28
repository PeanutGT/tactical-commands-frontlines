class_name SoldierWorld
extends RefCounted
## Individual-soldier prototype (core_redesign.md section 10, task 0): squads
## of soldiers and single vehicles on a GameMap, stepped at TICK_RATE. Lives
## beside the old unit Simulation and does not touch it.
##
## Per tick: queued path searches (a few per tick), squad leaders walk their
## paths, squads look for enemies (staggered, every THINK_SEC), the spatial
## hash is rebuilt, then each soldier runs its state machine: wounded bleed
## out or wait for the medic; the rest pick a stance from suppression and
## orders, walk to their formation slot (or to cover near it when the squad is
## halted under fire) and shoot at enemies their squad is in contact with.
## What they fire is moved and lands at the end of the tick (RoundFlight).
## Soldiers of squads with no enemy near update every FAR_UPDATE_TICKS ticks.
##
## Generals' groups (setup_army) hold squads and single vehicles: weight
## caps, the idle slot, free moves with the settling wait, and the general's
## and formation bonuses on each member's `mods` (refreshed every
## GROUP_REFRESH_TICKS). Used
## here: speed, firepower, damage against infantry, damage taken (also in
## the open), range and hit chance.
##
## Positions are world metres (x east, y south, z height). Everything random
## comes from `rng`, and no trigonometry is used, so the same seed and orders
## give the same battle.

var map: GameMap
var rng: SimRng
var cover: CoverField
var tick: int = 0
var soldiers: Array[Soldier] = []
var squads: Array[Squad] = []
var vehicles: Array[CombatVehicle] = []
## Each side's generals and groups; null until setup_army.
var armies: Array[Army] = [null, null]
## Counters for tests and measurements.
var shots_fired: int = 0
var hits: int = 0
## When set, step() adds the microseconds of each phase to phase_us
## (paths, squads and vehicles moving, contact, hash, soldiers, vehicle fire).
var profile: bool = false
var phase_us: PackedInt64Array = PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
var phase_worst_us: PackedInt64Array = PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])
const PHASES: Array[String] = ["paths", "move", "contact", "hash", "soldiers", "vehicle fire", "generals", "rounds"]

var _pathfinder: Pathfinder
## Squads and vehicles waiting for a path, oldest first.
var _path_queue: Array[RefCounted] = []
## The path search under way (spread over ticks), whom it is for, from which
## cell and to where.
var _search: Pathfinder.Search
var _search_for: RefCounted
var _search_from: Vector2i
var _search_to_m: Vector2
var _hash: SpatialHash
var _hash_pos: PackedVector2Array = PackedVector2Array()
var _hash_skip: PackedByteArray = PackedByteArray()
var _near: PackedInt32Array = PackedInt32Array()
## Cell-pair line-of-sight answers, dropped when the ground changes.
var _los: Dictionary[int, bool] = {}
var _think_ticks: int = 1
var _next_id: int = 1
## Squads taken off the field, kept until dispose breaks their cycles.
var _gone: Array[Squad] = []
var _seed: int = 0
## Searches for a place in cover left this tick; the rest wait for the next.
var _cover_budget: int = 0
## Run inside a match (Simulation.soldier_world): the match owns the armies,
## refreshes the group bonuses and leads the groups, so step() skips both.
var hosted: bool = false
## The match's sight: squads and vehicles only engage enemies their side
## sees, and smoke blocks their fire. Null in the prototype (no fog).
var vision: Vision
## The match's buildings, woods and cover objects, which shells break and
## vehicles drive over; null in the prototype (nothing breaks).
var scenery: Scenery
## Everything fired, from the muzzle to where it ends.
var rounds: RoundFlight
## Whether each side's units fight by Tactics; off only to compare.
var tactics: Array[bool] = [true, true]
## How much of scenery.broken_log the cover table has caught up with.
var _broken_seen: int = 0
## A direct round's share of its damage on what the target hides behind.
const CHEW_SHARE: float = 0.5
## A card vehicle whose main gun has at least this penetration is armour
## built to fight armour, and carries a machine gun for infantry as well.
const MG_FROM_PIERCE: int = 8


## `paths` is a finder already prepared for this map, if there is one.
func _init(p_map: GameMap, seed_value: int, paths: Pathfinder = null) -> void:
	map = p_map
	_seed = seed_value
	rng = SimRng.new(seed_value)
	cover = CoverField.new(map)
	rounds = RoundFlight.new(self)
	_pathfinder = Pathfinder.new(map)
	if paths != null:
		_pathfinder.share_tables(paths)
	_pathfinder.prepare()
	Traffic.prepare()
	var mpc: float = map.config.meters_per_cell
	_hash = SpatialHash.new(Vector2(map.width, map.height) * mpc, SoldierRules.HASH_CELL_M)
	_think_ticks = maxi(1, roundi(SoldierRules.THINK_SEC * SoldierRules.TICK_RATE))


## Ids handed out from `first` on, so they never clash with the host's.
func set_first_id(first: int) -> void:
	_next_id = maxi(_next_id, first)


# --- Setup ---

## A squad of `size` soldiers around `at_m`: slot 0 leads; with `mg` slot 1
## carries the machine gun, with `medic` the last slot is the medic.
## `card` is the unit card it came from (infantry, sniper...).
func add_squad(side: int, at_m: Vector2, size: int = SoldierRules.SQUAD_SIZE, medic: bool = true, mg: bool = true,
		card: StringName = &"infantry") -> Squad:
	var sq: Squad = Squad.new()
	sq.id = _take_id()
	sq.side = side
	sq.type = UnitType.of(card)
	sq.anchor = at_m
	sq.target = at_m
	sq.center = at_m
	sq.facing = Vector2.RIGHT if side == GameMap.Side.PLAYER else Vector2.LEFT
	for i: int in size:
		var s: Soldier = Soldier.new()
		s.id = _take_id()
		s.side = side
		s.squad = sq
		s.slot = i
		if mg and i == 1 and size > 1:
			s.role = Soldier.Role.MG
			s.weapon = SoldierWeapon.machine_gun()
		elif medic and i == size - 1 and size > 1:
			s.role = Soldier.Role.MEDIC
			s.weapon = SoldierWeapon.rifle()
		else:
			s.weapon = SoldierWeapon.rifle()
		sq.soldiers.append(s)
		soldiers.append(s)
	sq.set_formation(sq.formation)
	sq.leader = sq.soldiers[0] if size > 0 else null
	for s: Soldier in sq.soldiers:
		var p: Vector2 = sq.slot_world(s.slot)
		if not Movement.passable(map, map.cell_of_m(p), false):
			p = at_m
		s.facing = sq.facing
		_place(s, p)
	squads.append(sq)
	return sq


## `card` is the vehicle card it came from.
func add_vehicle(side: int, at_m: Vector2, card: StringName = &"apc") -> CombatVehicle:
	var v: CombatVehicle = CombatVehicle.new()
	v.id = _take_id()
	v.side = side
	v.type = UnitType.of(card)
	v.half = Traffic.half_size(card)
	v.weapon = SoldierWeapon.vehicle_mg()
	v.facing = Vector2.RIGHT if side == GameMap.Side.PLAYER else Vector2.LEFT
	v.turret = v.facing
	v.mg_way = v.facing
	v.target = at_m
	v.pos = Vector3(at_m.x, at_m.y, _height(map.cell_of_m(at_m)))
	vehicles.append(v)
	return v


## Breaks the soldier and squad reference cycles so the world can be freed
## (RefCounted does not collect cycles). The world is empty afterwards.
## The vehicles of unit card `card` (one per figure) around `at_m`, as one
## section, with the card's stats on the soldiers' scale (SoldierRules
## CARD_*): health is the card's share per vehicle, the main gun is the
## card's weapon, and armour that has a heavy gun also gets a machine gun.
func add_section(side: int, at_m: Vector2, card: StringName) -> Array[CombatVehicle]:
	var t: UnitType = UnitType.of(card)
	var out: Array[CombatVehicle] = []
	var n: int = maxi(1, t.figures)
	var facing: Vector2 = Vector2.RIGHT if side == GameMap.Side.PLAYER else Vector2.LEFT
	var side_step: Vector2 = Vector2(-facing.y, facing.x) * SoldierRules.SECTION_SPACING_M
	for i: int in n:
		var p: Vector2 = at_m + side_step * (i - (n - 1) * 0.5)
		if not Movement.passable(map, map.cell_of_m(p), true):
			p = at_m
		var v: CombatVehicle = add_vehicle(side, p, card)
		v.max_hp = t.max_hp / n * SoldierRules.CARD_DAMAGE_SCALE
		v.hp = v.max_hp
		v.armor = t.armor
		v.speed_mps = t.field_mps()
		v.weapon = SoldierWeapon.from_card(t.weapon) if t.weapon != null else null
		v.mg = SoldierWeapon.vehicle_mg() if v.weapon != null and not t.weapon.indirect and v.weapon.pierce >= MG_FROM_PIERCE else null
		if v.weapon != null:
			v.weapon.arm(SoldierRules.CARD_AMMO.get(card, SoldierRules.CARD_AMMO_DEFAULT))
		if v.mg != null:
			v.mg.arm(SoldierRules.AMMO[&"vehicle_mg"])
		v.section = out[0].id if not out.is_empty() else v.id
		v.slot = i
		out.append(v)
	return out


## Vehicles of section `id`, alive or not.
func section(id: int) -> Array[CombatVehicle]:
	var out: Array[CombatVehicle] = []
	for v: CombatVehicle in vehicles:
		if v.section == id:
			out.append(v)
	return out


## Takes `v` off the field without a trace (pre-battle setup).
func remove_vehicle(v: CombatVehicle) -> void:
	_unload(v, false)
	vehicles.erase(v)
	_path_queue.erase(v)
	_forget_search(v)


## Takes `sq` and its soldiers off the field without a trace (pre-battle
## setup taking a placement back, a retreat that got home).
func remove_squad(sq: Squad) -> void:
	for s: Soldier in sq.soldiers:
		soldiers.erase(s)
	squads.erase(sq)
	_gone.append(sq)
	_path_queue.erase(sq)
	_forget_search(sq)


func dispose() -> void:
	for s: Soldier in soldiers:
		s.squad = null
		s.fetch = null
	for sq: Squad in _gone:
		for s: Soldier in sq.soldiers:
			s.squad = null
			s.fetch = null
	for sq: Squad in squads + _gone:
		sq.leader = null
		sq.soldiers.clear()
		sq.contact_squads.clear()
		sq.contact_vehicles.clear()
		sq.riding = null
		sq.board_target = null
	for v: CombatVehicle in vehicles:
		v.passengers = null
		v.contact_squads.clear()
		v.contact_vehicles.clear()
	soldiers.clear()
	squads.clear()
	_gone.clear()
	vehicles.clear()
	_manned.clear()
	_standing.clear()
	_path_queue.clear()
	rounds.dispose()


# --- Who still counts ---
# A long match leaves hundreds of dead and wrecks behind. They stay in
# `squads` and `vehicles` (losses, drawing), and loops over everyone near a
# place go through these instead.

var _manned: Array[Squad] = []
var _standing: Array[CombatVehicle] = []
## Tick, squads and vehicles the two lists were made at.
var _counted: Vector3i = Vector3i(-1, 0, 0)


## Squads with anyone left alive.
func manned() -> Array[Squad]:
	_count()
	return _manned


## Vehicles that are not scrap yet: the living and the wrecks in the way.
func standing() -> Array[CombatVehicle]:
	_count()
	return _standing


func _count() -> void:
	var now: Vector3i = Vector3i(tick, squads.size(), vehicles.size())
	if now == _counted:
		return
	_counted = now
	_manned = []
	for sq: Squad in squads:
		for s: Soldier in sq.soldiers:
			if s.state != Soldier.State.DEAD:
				_manned.append(sq)
				break
	_standing = []
	for v: CombatVehicle in vehicles:
		if not v.flat:
			_standing.append(v)


# --- Generals and groups ---

## Sets `side` up with these generals (GeneralCatalog ids). Refused (nothing
## set) unless Army.check passes.
func setup_army(side: int, general_ids: Array[StringName],
		catalog: GeneralCatalog = GeneralCatalog.shared()) -> Army.Setup:
	var err: Army.Setup = Army.check(general_ids, catalog)
	if err == Army.Setup.OK:
		armies[side] = Army.create(side, general_ids, map.config.weight_cap, catalog)
		armies[side].refresh(group_units(), tick)
	return err


## Every squad and vehicle as something a group can hold.
func group_units() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	out.append_array(squads)
	out.append_array(vehicles)
	return out


## Squad or vehicle `id`, or null.
func group_unit(id: int) -> GroupUnit:
	for sq: Squad in squads:
		if sq.id == id:
			return sq
	for v: CombatVehicle in vehicles:
		if v.id == id:
			return v
	return null


## Moves squad or vehicle `id` of `side` to group `g` (Army.IDLE for the
## idle slot), free; false when it does not fit or is not that side's.
func assign(side: int, id: int, g: int) -> bool:
	var a: Army = armies[side]
	if a == null:
		return false
	var list: Array[GroupUnit] = group_units()
	if not a.assign(group_unit(id), g, tick):
		return false
	a.refresh(list, tick)
	return true


## Weight of everything `side` has on the field, group additions included.
func field_weight(side: int) -> int:
	if armies[side] != null:
		return armies[side].field_weight(group_units())
	var w: int = 0
	for e: GroupUnit in group_units():
		if e.side == side and e.is_alive():
			w += e.base_weight()
	return w


func _update_armies() -> void:
	if armies[0] == null and armies[1] == null:
		return
	var list: Array[GroupUnit] = group_units()
	for a: Army in armies:
		if a != null:
			a.refresh(list, tick)


# --- Orders ---

## Point-to-point move for the whole squad (it keeps its formation).
## `exact`: to that very place, even if another squad is there.
func order_move(sq: Squad, target_m: Vector2, exact: bool = false) -> void:
	if sq.riding != null:
		return
	Garrison.leave(self, sq)
	sq.board_target = null
	sq.overwatch = false
	_request_path(sq, target_m, exact)


func order_stance(sq: Squad, posture: Squad.Posture) -> void:
	sq.posture = posture


func order_formation(sq: Squad, f: Squad.Shape) -> void:
	sq.set_formation(f)


func order_vehicle_move(v: CombatVehicle, target_m: Vector2) -> void:
	if not v.dead:
		v.reversing = false
		v.overwatch = false
		_request_path(v, target_m)


## The squad walks to `v` and gets in once its leader is close.
func order_board(sq: Squad, v: CombatVehicle) -> void:
	if v.dead or v.side != sq.side or v.passengers != null or sq.riding != null:
		return
	Garrison.leave(self, sq)
	_request_path(sq, v.ground_pos(), true)
	sq.board_target = v


func order_unload(v: CombatVehicle) -> void:
	_unload(v, false)


## Stops a squad or vehicle where it stands.
func order_halt(e: GroupUnit) -> void:
	e.overwatch = false
	_path_queue.erase(e)
	_forget_search(e)
	e.set(&"needs_path", false)
	e.set(&"moving", false)
	if e is Squad:
		var sq: Squad = e
		sq.board_target = null
		sq.house_target = null
		sq.target = sq.anchor
	else:
		var v: CombatVehicle = e
		v.target = v.ground_pos()
		v.back_to = Vector2.INF


# --- Generals' orders and the player's (core_redesign.md sections 6 and 12) ---

## Gives group `g` of `side` its general's order (GroupOrder.Kind); the
## general carries it out at once. Every order but 待命 needs a target cell
## on the map.
func group_order(side: int, g: int, kind: GroupOrder.Kind, target_cell: Vector2i = GroupOrder.NO_CELL,
		path: Array[Vector2i] = []) -> bool:
	var a: Army = armies[side]
	if a == null or (target_cell != GroupOrder.NO_CELL and not map.in_bounds(target_cell)):
		return false
	if not a.set_order(g, kind, target_cell, tick, path):
		return false
	SquadLeader.dispatch(self, a, g)
	return true


## Switches group `g`'s battle plan; it takes effect after the transition.
func set_plan(side: int, g: int, plan: int) -> bool:
	var a: Army = armies[side]
	if a == null or not a.set_plan(g, plan, tick):
		return false
	a.refresh(group_units(), tick)
	return true


## The player orders squad or vehicle `id` to move; a group member is taken
## over until handed back. False for the other side's or a dead one.
func command_move(side: int, id: int, target_m: Vector2) -> bool:
	var e: GroupUnit = _own(side, id)
	if e == null:
		return false
	if e is Squad:
		if (e as Squad).riding != null:
			return false
		order_move(e as Squad, target_m)
	else:
		order_vehicle_move(e as CombatVehicle, target_m)
	_take_over(side, id)
	return true


## The player sets a squad's posture; takes it over.
func command_posture(side: int, id: int, posture: Squad.Posture) -> bool:
	var e: GroupUnit = _own(side, id)
	if not (e is Squad):
		return false
	order_stance(e as Squad, posture)
	_take_over(side, id)
	return true


## The player sets a squad's formation; takes it over.
func command_formation(side: int, id: int, shape: Squad.Shape) -> bool:
	var e: GroupUnit = _own(side, id)
	if not (e is Squad):
		return false
	order_formation(e as Squad, shape)
	_take_over(side, id)
	return true


## The player sends a squad into building `b`; takes it over.
func command_garrison(side: int, id: int, b: Scenery.Building) -> bool:
	var e: GroupUnit = _own(side, id)
	if not (e is Squad) or not Garrison.go(self, e as Squad, b):
		return false
	_take_over(side, id)
	return true


## The player tells a squad to board a vehicle of its side; takes both over.
func command_board(side: int, id: int, vehicle_id: int) -> bool:
	var e: GroupUnit = _own(side, id)
	var v: GroupUnit = _own(side, vehicle_id)
	if not (e is Squad) or not (v is CombatVehicle):
		return false
	order_board(e as Squad, v as CombatVehicle)
	_take_over(side, id)
	_take_over(side, vehicle_id)
	return true


## H: hands the taken-over ones among `ids` back to their generals, who send
## them back to their places. Returns how many went back.
func hand_back(side: int, ids: PackedInt32Array) -> int:
	var a: Army = armies[side]
	if a == null:
		return 0
	var n: int = 0
	for id: int in ids:
		if a.is_manual(id):
			a.release(id)
			n += 1
	return n


## Where `side` falls back to: its spawn, else its first HQ, else the middle
## of its map edge (player west, enemy east). Metres.
func home_m(side: int) -> Vector2:
	var mpc: float = map.config.meters_per_cell
	var spawn: CellGroup = map.player_spawn if side == GameMap.Side.PLAYER else map.enemy_spawn
	if spawn != null:
		return (spawn.center + Vector2(0.5, 0.5)) * mpc
	for hq: CellGroup in map.hqs:
		if hq.owner == side:
			return (hq.center + Vector2(0.5, 0.5)) * mpc
	var x: float = 0.0 if side == GameMap.Side.PLAYER else map.width * mpc
	return Vector2(x, map.height * mpc * 0.5)


func _own(side: int, id: int) -> GroupUnit:
	var e: GroupUnit = group_unit(id)
	if e == null or e.side != side or not e.is_alive():
		return null
	return e


func _take_over(side: int, id: int) -> void:
	if armies[side] != null:
		armies[side].take_over(id)


## Bridge cells `cells` turned to water: vehicles there are lost, soldiers take
## `share` of full health and the living are washed to the nearest bank.
## Whoever was on the way across looks for another.
func drop_into_water(cells: Array[Vector2i], share: float) -> void:
	var wet: Dictionary[Vector2i, bool] = {}
	for c: Vector2i in cells:
		wet[c] = true
	for v: CombatVehicle in vehicles:
		if not v.dead and wet.has(map.cell_of_m(v.ground_pos())):
			damage_vehicle(v, v.shield + v.hp)
	for sq: Squad in squads:
		if sq.riding != null:
			continue
		if wet.has(map.cell_of_m(sq.anchor)):
			sq.anchor = _bank(sq.anchor)
			order_halt(sq)
		for s: Soldier in sq.soldiers:
			if s.state == Soldier.State.DEAD or s.mounted or not wet.has(map.cell_of_m(s.ground_pos())):
				continue
			damage(s, s.max_hp() * share)
			if s.state != Soldier.State.DEAD:
				_place(s, _bank(s.ground_pos()))
	for e: GroupUnit in group_units():
		if e.is_alive() and e.get(&"moving") and _crosses(e, wet):
			e.set(&"needs_path", true)
			e.set(&"moving", false)
			if not _path_queue.has(e):
				_path_queue.append(e)


## Middle of the nearest cell to `p` that soldiers can stand on.
func _bank(p: Vector2) -> Vector2:
	var c: Vector2i = map.cell_of_m(p)
	for off: Vector2i in Simulation.slot_offsets(200):
		if map.in_bounds(c + off) and Movement.passable(map, c + off, false):
			return (Vector2(c + off) + Vector2(0.5, 0.5)) * map.config.meters_per_cell
	return p


## Whether what is left of `e`'s path goes over one of `cells`.
func _crosses(e: GroupUnit, cells: Dictionary[Vector2i, bool]) -> bool:
	var path: PackedVector2Array = e.get(&"path")
	var at: Vector2 = SquadLeader.pos_of(e)
	for i: int in range(e.get(&"path_index"), path.size()):
		var n: int = maxi(1, ceili(at.distance_to(path[i]) / (map.config.meters_per_cell * 0.5)))
		for k: int in n + 1:
			if cells.has(map.cell_of_m(at.lerp(path[i], float(k) / n))):
				return true
		at = path[i]
	return false


# --- Damage (also used by tests and later by cards) ---

func damage(s: Soldier, amount: float) -> void:
	if not s.is_ok():
		return
	s.squad.last_hurt_tick = tick
	s.hp -= amount
	if s.hp <= 0.0:
		if rng.next_float() < SoldierRules.WOUND_CHANCE:
			wound(s)
		else:
			kill(s)


## Down and bleeding: a medic has BLEED_OUT_SEC to reach it.
func wound(s: Soldier) -> void:
	s.state = Soldier.State.WOUNDED
	s.hp = 0.0
	s.bleed = 0.0
	s.stance = Soldier.Stance.PRONE
	s.moving = false
	_shake_squad(s, SoldierRules.MORALE_LOSS_WOUNDED)


func kill(s: Soldier) -> void:
	var loss: float = SoldierRules.MORALE_LOSS_SQUADMATE
	if s.state == Soldier.State.WOUNDED:
		loss -= SoldierRules.MORALE_LOSS_WOUNDED
	s.state = Soldier.State.DEAD
	s.hp = 0.0
	s.moving = false
	_shake_squad(s, loss)


## `s` went down: his squad loses `loss` morale, more when he led it.
func _shake_squad(s: Soldier, loss: float) -> void:
	var sq: Squad = s.squad
	s.fetch = null
	if sq.leader == s:
		sq.leader = null
		sq.leader_due = tick + roundi(SoldierRules.LEADER_GAP_SEC * SoldierRules.TICK_RATE)
		loss += SoldierRules.MORALE_LOSS_LEADER
	for o: Soldier in sq.soldiers:
		if o.is_ok():
			o.morale = maxf(0.0, o.morale - loss)


func suppress(s: Soldier, amount: float) -> void:
	s.suppression = minf(SoldierRules.SUPPRESS_MAX, s.suppression + amount)


func damage_vehicle(v: CombatVehicle, amount: float) -> void:
	if v.dead:
		return
	v.hurt_tick = tick
	var soaked: float = minf(v.shield, amount)
	v.shield -= soaked
	amount -= soaked
	v.hp -= amount
	if v.hp <= 0.0:
		v.hp = 0.0
		v.dead = true
		v.dead_tick = tick
		v.moving = false
		_unload(v, true)


# --- Tick ---

func step() -> void:
	var dt: float = SoldierRules.TICK_SEC
	var t: int = Time.get_ticks_usec() if profile else 0
	if not hosted and tick % SoldierRules.GROUP_REFRESH_TICKS == 0:
		_update_armies()
	if tick % SoldierRules.LEADER_TICKS == SoldierRules.LEADER_PHASE:
		for a: Army in armies:
			if a != null:
				SquadLeader.think(self, a)
	t = _lap(6, t)
	_run_path_queue()
	t = _lap(0, t)
	for sq: Squad in squads:
		_advance_squad(sq, dt)
	for v: CombatVehicle in vehicles:
		_advance_vehicle(v, dt)
	if tick % SoldierRules.VEHICLE_PUSH_TICKS == 0:
		Traffic.update(self)
		Wrecks.update(self)
	_update_scenery()
	t = _lap(1, t)
	var back: bool = _last_first()
	for k: int in squads.size():
		var sq: Squad = squads[squads.size() - 1 - k if back else k]
		if (tick + sq.id) % _think_ticks == 0:
			_think_squad(sq)
	for k: int in vehicles.size():
		var v: CombatVehicle = vehicles[vehicles.size() - 1 - k if back else k]
		if (tick + v.id) % _think_ticks == 0:
			_think_vehicle(v)
	t = _lap(2, t)
	_build_hash()
	t = _lap(3, t)
	_cover_budget = SoldierRules.COVER_SEARCHES_PER_TICK
	for k: int in soldiers.size():
		var s: Soldier = soldiers[soldiers.size() - 1 - k if back else k]
		if s.state == Soldier.State.DEAD or s.mounted:
			continue
		var interval: int = 1
		if not s.squad.near_enemy and s.suppression <= 0.0 and s.state == Soldier.State.OK and s.role != Soldier.Role.MEDIC:
			interval = SoldierRules.FAR_UPDATE_TICKS
		if (tick + s.id) % interval == 0:
			_update_soldier(s, dt * interval)
	if tick % Crowd.TICKS == 0:
		Crowd.update(self)
	t = _lap(4, t)
	for k: int in vehicles.size():
		_vehicle_fire(vehicles[vehicles.size() - 1 - k if back else k], dt)
	t = _lap(5, t)
	rounds.step()
	_lap(7, t)
	tick += 1


## Whether this tick goes through everyone from the last made to the first:
## by the seed and the tick, so that no side always shoots, and looks for
## cover, before the other.
func _last_first() -> bool:
	return hash(Vector2i(_seed, tick)) & 1 == 1


## Vehicles on the move flatten what they drive over (each every
## VEHICLE_PUSH_TICKS ticks), and cover that broke stops counting.
func _update_scenery() -> void:
	if scenery == null:
		return
	for v: CombatVehicle in vehicles:
		if v.moving and not v.dead and (tick + v.id) % SoldierRules.VEHICLE_PUSH_TICKS == 0:
			var step_m: float = v.speed_mps * _ground_speed(map.cell_of_m(v.ground_pos()), true) * SoldierRules.VEHICLE_PUSH_TICKS * SoldierRules.TICK_SEC
			scenery.drive_over(v.ground_pos(), v.armor, step_m)
	while _broken_seen < scenery.broken_log.size():
		cover.refresh_object(scenery.broken_log[_broken_seen])
		_broken_seen += 1


## Damage of a gun of this world on scenery, which is on the card scale.
static func _on_scenery(amount: float) -> float:
	return amount / SoldierRules.CARD_DAMAGE_SCALE * Simulation.DAMAGE_SCALE


func _lap(phase: int, since: int) -> int:
	if not profile:
		return 0
	var now: int = Time.get_ticks_usec()
	phase_us[phase] += now - since
	phase_worst_us[phase] = maxi(phase_worst_us[phase], now - since)
	return now


## Same seed and orders give the same hash.
func state_hash() -> int:
	var d: PackedFloat64Array = PackedFloat64Array()
	d.append(tick)
	d.append(rng.state)
	for s: Soldier in soldiers:
		d.append_array([s.pos.x, s.pos.y, s.pos.z, s.hp, s.suppression, s.state, s.stance, s.morale, s.weapon.ammo, s.facing.x, s.facing.y])
	for v: CombatVehicle in vehicles:
		d.append_array([v.pos.x, v.pos.y, v.facing.x, v.facing.y, v.turret.x, v.turret.y, v.mg_way.x, v.mg_way.y, v.hp, v.weapon.ammo if v.weapon != null else 0, v.mg.ammo if v.mg != null else 0,
			v.shield, v.boost_until, v.rapid_until, v.aps_until, v.ambush_armed, v.ambush_tick])
	for sq: Squad in squads:
		d.append_array([sq.boost_until, sq.rapid_until, sq.tired_until, sq.ambush_armed, sq.ambush_tick])
		for b: Scenery.Building in [sq.housed, sq.house_target]:
			d.append(map.index_of(b.rect.position) if b != null else -1)
	var parts: Array = [d]
	parts.append_array(rounds.hash_parts())
	for a: Army in armies:
		if a != null:
			parts.append_array(a.hash_parts())
	return hash(parts)


# --- Paths ---

func _request_path(e: RefCounted, target_m: Vector2, exact: bool = false) -> void:
	var size_m: Vector2 = Vector2(map.width, map.height) * map.config.meters_per_cell
	var t: Vector2 = target_m.clamp(Vector2.ZERO, size_m - Vector2(0.01, 0.01))
	e.set(&"target", t)
	e.set(&"goal", t)
	e.set(&"has_spot", exact)
	if e is CombatVehicle:
		(e as CombatVehicle).back_to = Vector2.INF
		(e as CombatVehicle).aside_times = 0
	_forget_search(e)
	e.set(&"needs_path", true)
	e.set(&"moving", false)
	if not _path_queue.has(e):
		_path_queue.append(e)


## The nearest cell vehicles can stand on, for one on ground they cannot.
func _way_out(c: Vector2i) -> Vector2i:
	for off: Vector2i in Simulation.slot_offsets(24):
		if map.in_bounds(c + off) and Movement.passable(map, c + off, true):
			return c + off
	return c


## Sends `v` to `spot` out of a friend's way; it goes back to where it was
## bound for after `sec` seconds, and still counts as bound for there.
func stand_aside(v: CombatVehicle, spot: Vector2, sec: float) -> void:
	var goal: Vector2 = v.goal
	var to: Vector2 = v.target if v.moving or v.needs_path else v.ground_pos()
	var had_spot: bool = v.has_spot or not v.needs_path
	if v.back_to != Vector2.INF:
		to = v.back_to
	_request_path(v, spot, true)
	v.goal = goal
	v.back_to = to
	v.back_spot = had_spot
	v.back_at = tick + roundi(sec * SoldierRules.TICK_RATE)


func go_back(v: CombatVehicle) -> void:
	var goal: Vector2 = v.goal
	var times: int = v.aside_times
	_request_path(v, v.back_to, v.back_spot)
	v.goal = goal
	v.aside_times = times


## Finds `v` a new way to the spot it is already bound for.
func repath(v: CombatVehicle) -> void:
	v.needs_path = true
	v.moving = false
	if not _path_queue.has(v):
		_path_queue.append(v)


## `to`, or the cell nearest to it that can be reached from `from`.
func reachable_near(from: Vector2i, to: Vector2i, vehicle: bool) -> Vector2i:
	return _pathfinder.reachable_near(from, to, vehicle)


## A bit per Pathfinder.DIRS entry: whether a vehicle may step that way from `c`.
func vehicle_steps(c: Vector2i) -> int:
	return _pathfinder.steps_from(c, true)


## The ground changed under `cells` (a bridge fell or was rebuilt, works dug):
## paths found from now on see it.
func refresh_ground(cells: Array[Vector2i]) -> void:
	_pathfinder.refresh(cells)
	cover.refresh(cells)
	_los.clear()
	for s: Soldier in soldiers:
		if s.state != Soldier.State.DEAD and not s.mounted and cells.has(map.cell_of_m(s.ground_pos())):
			_place(s, s.ground_pos())


func _run_path_queue() -> void:
	var budget: int = SoldierRules.PATH_CELLS_PER_TICK
	var n: int = 0
	while budget > 0:
		if _search == null:
			if _path_queue.is_empty() or n >= SoldierRules.PATHS_PER_TICK:
				return
			n += 1
			var e: RefCounted = _path_queue.pop_front()
			var from_m: Vector2 = (e as Squad).anchor if e is Squad else (e as CombatVehicle).ground_pos()
			if not e.get(&"has_spot"):
				e.set(&"target", Traffic.spot_for(self, e as GroupUnit, e.get(&"target")))
				e.set(&"has_spot", true)
			var to_m: Vector2 = e.get(&"target")
			var vehicle: bool = e is CombatVehicle
			var a: Vector2i = map.cell_of_m(from_m)
			var b: Vector2i = map.cell_of_m(to_m)
			if vehicle and not Movement.passable(map, a, true):
				a = _way_out(a)
			var s: Pathfinder.Search = null if a == b else _pathfinder.begin(a, b, vehicle, SoldierRules.PATH_WEIGHT)
			if s == null:
				var direct: PackedVector2Array = PackedVector2Array()
				if a == b and from_m != to_m:
					direct.append(to_m)
				_give_path(e, direct)
				continue
			_search = s
			_search_for = e
			_search_from = a
			_search_to_m = to_m
		_search.run(budget)
		budget -= _search.spent
		if not _search.done:
			return
		var vehicle_done: bool = _search_for is CombatVehicle
		var way: Array[Vector2i] = _search.result()
		var cells: Array[Vector2i] = Traffic.smooth(map, _search_from, way) if vehicle_done else Movement.smooth(map, _search_from, way, false)
		_give_path(_search_for, _path_m(cells, _search_to_m))
		_search = null
		_search_for = null


## Drops the search under way for `e` (a new target, a halt, gone).
func _forget_search(e: RefCounted) -> void:
	if _search_for == e:
		_search = null
		_search_for = null


func _give_path(e: RefCounted, path: PackedVector2Array) -> void:
	if e is Squad:
		var sq: Squad = e
		sq.path = path
		sq.path_index = 0
		sq.needs_path = false
		sq.moving = not path.is_empty()
	elif e is CombatVehicle:
		var v: CombatVehicle = e
		v.path = path
		v.path_index = 0
		v.needs_path = false
		v.moving = not path.is_empty() and not v.dead
		v.steer = Vector2.ZERO
		v.pace = 1.0
		v.strayed = false
		v.line_index = -1
		v.gain_index = -1


## Cell centres in metres, the last one `to_m` when it is the goal's cell.
func _path_m(cells: Array[Vector2i], to_m: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var mpc: float = map.config.meters_per_cell
	for c: Vector2i in cells:
		out.append((Vector2(c) + Vector2(0.5, 0.5)) * mpc)
	if not cells.is_empty() and cells[cells.size() - 1] == map.cell_of_m(to_m):
		out[out.size() - 1] = to_m
	return out


## Waypoints in metres from `from_m` to `to_m` (cell centres of the smoothed
## grid path, the last one the exact target when it can be reached). Empty
## when there is nowhere to go. Whole, in one go (tools and tests).
func _find_path(from_m: Vector2, to_m: Vector2, vehicle: bool) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var a: Vector2i = map.cell_of_m(from_m)
	var b: Vector2i = map.cell_of_m(to_m)
	if a == b:
		if from_m != to_m:
			out.append(to_m)
		return out
	var cells: Array[Vector2i] = Movement.smooth(map, a, _pathfinder.find_path(a, b, vehicle), vehicle)
	return _path_m(cells, to_m)


## The way a vehicle drives from `from_m` to `to_m`, as _find_path, but clear of
## house corners (Traffic.smooth).
func drive_way(from_m: Vector2, to_m: Vector2) -> PackedVector2Array:
	var a: Vector2i = map.cell_of_m(from_m)
	var b: Vector2i = map.cell_of_m(to_m)
	if a == b:
		return PackedVector2Array([to_m])
	return _path_m(Traffic.smooth(map, a, _pathfinder.find_path(a, b, true)), to_m)


## Sends `v` along `way`, a path found already; an empty one leaves it standing.
func follow_way(v: CombatVehicle, way: PackedVector2Array) -> void:
	order_halt(v)
	if way.is_empty():
		return
	v.target = way[-1]
	v.goal = v.target
	v.has_spot = true
	v.aside_times = 0
	_give_path(v, way)


# --- Squads and vehicles ---

func _advance_squad(sq: Squad, dt: float) -> void:
	if sq.riding != null:
		sq.anchor = sq.riding.ground_pos()
		sq.center = sq.anchor
		sq.trail.clear()
		return
	var sum: Vector2 = Vector2.ZERO
	var count: int = 0
	var lag: float = 0.0
	for s: Soldier in sq.soldiers:
		if s.state == Soldier.State.OK and not s.mounted:
			sum += Vector2(s.pos.x, s.pos.y)
			count += 1
			if s.lag > lag and s.role != Soldier.Role.MEDIC and not sq.holds(s):
				lag = s.lag
	sq.center = sum / count if count > 0 else sq.anchor
	if sq.board_target != null:
		var v: CombatVehicle = sq.board_target
		if v.dead or v.passengers != null:
			sq.board_target = null
		elif sq.anchor.distance_to(v.ground_pos()) <= SoldierRules.BOARD_RANGE_M:
			_mount(sq, v)
			return
	if sq.house_target != null:
		Garrison.arrive(self, sq)
	if sq.housed != null:
		return
	_update_bounds(sq, count, lag)
	if not sq.under_way() or (sq.bounding and sq.bound_left <= 0.0):
		return
	var speed: float = sq.pace_mps() * _ground_speed(map.cell_of_m(sq.anchor), false)
	speed *= SoldierRules.STANCE_SPEED[_move_stance(sq)] * boost(sq)
	if sq.bounding:
		speed *= SoldierRules.RUN_FACTOR
		sq.bound_left -= speed * dt
	elif lag > SoldierRules.COHESION_M:
		speed *= SoldierRules.COHESION_SLOW
	_mark_trail(sq)
	_walk_squad(sq, speed * dt)
	_mark_trail(sq)


## Movement.terrain_speed, but full speed on ground nobody can enter: whoever
## clipped its edge (an HQ, a building corner) must get out, not stop for good.
func _ground_speed(cell: Vector2i, vehicle: bool) -> float:
	var f: float = Movement.terrain_speed(map, cell, vehicle)
	return f if f > 0.0 else 1.0


## Remembers the cell the squad's leader position is on, for _way_to_slot.
func _mark_trail(sq: Squad) -> void:
	var c: Vector2i = map.cell_of_m(sq.anchor)
	if not sq.trail.is_empty() and sq.trail[sq.trail.size() - 1] == c:
		return
	sq.trail.append(c)
	if sq.trail.size() > SoldierRules.TRAIL_CELLS:
		sq.trail.remove_at(0)


## Where `s` heads to reach his place `goal` in the formation: straight there,
## or, with a cliff, wall or water between, to the latest spot of the squad's
## trail he can walk straight to, or, when none leads on (the leader's position
## cut a house corner), along a way of his own. Worked out again when either
## cell changes.
func _way_to_slot(s: Soldier, goal: Vector2) -> Vector2:
	var a: Vector2i = map.cell_of_m(s.ground_pos())
	var b: Vector2i = map.cell_of_m(goal)
	if a == b:
		return goal
	if a != s.way_from or b != s.way_to:
		s.way_from = a
		s.way_to = b
		s.way_via = b
		if not Movement.straight_leg_ok(map, a, b, false, 0.0):
			var trail: Array[Vector2i] = s.squad.trail
			var last: int = trail.size() - 1
			var on: int = last
			while on >= 0 and trail[on] != a and not Movement.straight_leg_ok(map, a, trail[on], false, 0.0):
				on -= 1
			if on >= 0 and (on == last or (trail[on] != a and Movement.can_step(map, trail[on], trail[on + 1], false))):
				s.way_via = trail[on]
			elif last >= 0:
				s.way_via = _own_way(a, trail[last])
	return goal if s.way_via == b else (Vector2(s.way_via) + Vector2(0.5, 0.5)) * map.config.meters_per_cell


## The furthest cell a man on `a` can walk straight to on his way to `b`.
func _own_way(a: Vector2i, b: Vector2i) -> Vector2i:
	var via: Vector2i = a
	for c: Vector2i in _pathfinder.find_path(a, b, false):
		if via != a and not Movement.straight_leg_ok(map, a, c, false, 0.0):
			break
		via = c
	return via


## Under contact an advancing squad free to choose (AUTO posture) moves by
## halves; the leader's position goes ahead with the moving team. `fit` men
## stand, the moving one furthest behind by `lag`.
func _update_bounds(sq: Squad, fit: int, lag: float) -> void:
	var can: bool = sq.under_way() and sq.posture == Squad.Posture.AUTO and sq.board_target == null and sq.leader != null and is_alert(sq) \
		and fit >= SoldierRules.BOUND_MIN_MEN and sq.path_index < sq.path.size() \
		and (sq.path[sq.path_index] - sq.anchor).dot(sq.threat - sq.anchor) > 0.0
	if not can:
		sq.bounding = false
	elif not sq.bounding:
		sq.bounding = true
		_begin_bound(sq, 0)
	elif (sq.bound_left <= 0.0 and lag <= SoldierRules.CATCH_UP_M) \
			or tick - sq.bound_since > SoldierRules.BOUND_MAX_SEC * SoldierRules.TICK_RATE:
		_begin_bound(sq, 1 - sq.bound_team)


func _begin_bound(sq: Squad, team: int) -> void:
	sq.bound_team = team
	sq.bound_since = tick
	sq.bound_left = SoldierRules.BOUND_M
	for s: Soldier in sq.soldiers:
		s.cover_think = -1
		s.hold_pos = s.ground_pos()


## Moves a squad's anchor `step` metres along its path.
func _walk_squad(sq: Squad, step: float) -> void:
	var path: PackedVector2Array = sq.path
	var i: int = sq.path_index
	var at: Vector2 = sq.anchor
	var facing: Vector2 = sq.facing
	while step > 0.0 and i < path.size():
		var to: Vector2 = path[i] - at
		var d: float = to.length()
		if d > 0.001:
			var dir: Vector2 = to / d
			var turned: Vector2 = facing + (dir - facing) * minf(1.0, SoldierRules.TURN_RATE * SoldierRules.TICK_SEC)
			facing = turned.normalized() if turned.length_squared() > 0.0001 else dir
		if step >= d:
			at = path[i]
			step -= d
			i += 1
		else:
			at += to / d * step
			step = 0.0
	sq.path_index = i
	sq.facing = facing
	sq.moving = i < path.size()
	sq.anchor = at


## Moves a vehicle `step` metres along its path.
func _walk(v: CombatVehicle, step: float) -> void:
	var path: PackedVector2Array = v.path
	var i: int = v.path_index
	var at: Vector2 = v.ground_pos()
	while step > 0.0 and i < path.size():
		var to: Vector2 = path[i] - at
		var d: float = to.length()
		if step >= d:
			at = path[i]
			step -= d
			i += 1
		else:
			at += to / d * step
			step = 0.0
	v.path_index = i
	v.moving = i < path.size()
	v.pos = Vector3(at.x, at.y, _height(map.cell_of_m(at)))


func _move_stance(sq: Squad) -> int:
	match sq.posture:
		Squad.Posture.STAND:
			return Soldier.Stance.STAND
		Squad.Posture.CROUCH:
			return Soldier.Stance.CROUCH
		Squad.Posture.PRONE:
			return Soldier.Stance.PRONE
	return Soldier.Stance.CROUCH if sq.in_contact else Soldier.Stance.STAND


func _advance_vehicle(v: CombatVehicle, dt: float) -> void:
	if v.dead:
		return
	if v.under_way() and v.path_index < v.path.size():
		var way: Vector2 = v.steer if v.steer != Vector2.ZERO else v.path[v.path_index] - v.ground_pos()
		if v.reversing:
			way = -way
		if way.length_squared() > 0.0001:
			v.facing = SoldierCombat.turn(v.facing, way.normalized(), SoldierRules.HULL_TURN)
			if not v.strayed and v.facing.dot(way.normalized()) < SoldierRules.DRIVE_DOT:
				return
		var step_m: float = v.pace_mps() * _ground_speed(map.cell_of_m(v.ground_pos()), true) \
			* boost(v) * v.pace * dt
		if v.reversing:
			step_m *= Tactics.BACK_OFF_SPEED
		if v.strayed:
			step_m *= maxf(Traffic.CRAB, v.facing.dot(way.normalized()))
		if v.steer != Vector2.ZERO:
			_go_round(v, step_m)
		elif v.strayed:
			_walk_back(v, step_m)
		else:
			_walk(v, step_m)
	elif tick < v.face_until and v.threat != v.ground_pos():
		v.facing = SoldierCombat.turn(v.facing, (v.threat - v.ground_pos()).normalized(), SoldierRules.HULL_TURN)
	if v.passengers != null:
		for s: Soldier in v.passengers.soldiers:
			if s.mounted:
				s.pos = v.pos


## Moves a vehicle `by` metres off its line; false when that is ground it
## cannot enter.
func shove(v: CombatVehicle, by: Vector2) -> bool:
	var c0: Vector2i = map.cell_of_m(v.ground_pos())
	var to: Vector2 = v.ground_pos() + by
	var c1: Vector2i = map.cell_of_m(to)
	if c1 != c0 and not (map.in_bounds(c1) and Movement.can_step(map, c0, c1, true)):
		return false
	v.pos = Vector3(to.x, to.y, _height(c1))
	v.strayed = true
	return true


## _walk for a vehicle off its line, where the straight way on may clip ground
## it cannot enter: it stops there and its way is looked at again (Traffic).
func _walk_back(v: CombatVehicle, step: float) -> void:
	var was: Vector3 = v.pos
	var index: int = v.path_index
	_walk(v, step)
	var c0: Vector2i = map.cell_of_m(Vector2(was.x, was.y))
	var c1: Vector2i = map.cell_of_m(v.ground_pos())
	if c1 != c0 and Movement.passable(map, c0, true) and not Movement.can_step(map, c0, c1, true):
		v.pos = was
		v.path_index = index
		v.moving = true
		v.line_cell = Vector2i(-1, -1)


## Drives `v` `step` metres round someone (its `steer`); stops steering when
## that would leave the ground it can drive on.
func _go_round(v: CombatVehicle, step: float) -> void:
	var c0: Vector2i = map.cell_of_m(v.ground_pos())
	var to: Vector2 = v.ground_pos() + v.steer * step
	var c1: Vector2i = map.cell_of_m(to)
	if c1 != c0 and not (map.in_bounds(c1) and Movement.can_step(map, c0, c1, true)):
		v.steer = Vector2.ZERO
		return
	v.pos = Vector3(to.x, to.y, _height(c1))


func _mount(sq: Squad, v: CombatVehicle) -> void:
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			s.mounted = true
			s.pos = v.pos
			s.moving = false
	sq.riding = v
	sq.board_target = null
	sq.moving = false
	sq.in_contact = false
	sq.contact_squads.clear()
	sq.contact_vehicles.clear()
	v.passengers = sq


## Everyone gets off behind the vehicle, in formation; `hurt` when it was
## destroyed under them.
func _unload(v: CombatVehicle, hurt: bool) -> void:
	var sq: Squad = v.passengers
	if sq == null:
		return
	v.passengers = null
	var back: Vector2 = v.ground_pos() - v.facing * SoldierRules.UNLOAD_BACK_M
	if not Movement.passable(map, map.cell_of_m(back), false):
		back = v.ground_pos()
	sq.riding = null
	sq.anchor = back
	sq.target = back
	sq.facing = v.facing
	sq.moving = false
	for s: Soldier in sq.soldiers:
		if not s.mounted:
			continue
		s.mounted = false
		s.facing = sq.facing
		s.aim = Vector2.ZERO
		var p: Vector2 = sq.slot_world(s.slot)
		if not Movement.passable(map, map.cell_of_m(p), false):
			p = back
		_place(s, p)
		if hurt:
			damage(s, SoldierRules.PASSENGER_DAMAGE)


# --- Contact and sight ---

func _think_squad(sq: Squad) -> void:
	sq.think_serial += 1
	if sq.leader == null and tick >= sq.leader_due:
		sq.leader = sq.next_leader()
	_send_for_weapon(sq)
	sq.contact_squads.clear()
	sq.contact_vehicles.clear()
	Traffic.note_parked(self, sq)
	sq.near_enemy = false
	if sq.riding != null or sq.is_wiped_out():
		sq.in_contact = false
		return
	var reach: float = 0.0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			reach = maxf(reach, s.weapon.range_m * sq.mods.mult(UnitMods.Stat.RANGE))
	_scan(sq.side, sq.center, reach, sq.contact_squads, sq.contact_vehicles)
	sq.near_enemy = _last_scan_near
	sq.in_contact = not sq.contact_squads.is_empty() or not sq.contact_vehicles.is_empty()
	if sq.in_contact:
		_alert(sq, _nearest_contact(sq))
	if tactics[sq.side]:
		Tactics.think_squad(self, sq)
	if is_alert(sq):
		_find_vehicle_cover(sq)


## Sends a rifleman (the leader last) for a special weapon with rounds left
## lying with a fallen squadmate, one at a time.
func _send_for_weapon(sq: Squad) -> void:
	var body: Soldier = null
	for s: Soldier in sq.soldiers:
		if s.fetch != null:
			return
		if body == null and not s.is_ok() and s.weapon.name != &"rifle" and s.weapon.can_fire():
			body = s
	if body == null or sq.riding != null:
		return
	var best: Soldier = null
	var best_d: float = INF
	for s: Soldier in sq.soldiers:
		if s.is_ok() and not s.shaken and s.role == Soldier.Role.RIFLE and s.weapon.name == &"rifle":
			var d: float = s.ground_pos().distance_to(body.ground_pos())
			if d <= SoldierRules.FETCH_M and d + (SoldierRules.FETCH_M if s == sq.leader else 0.0) < best_d:
				best_d = d + (SoldierRules.FETCH_M if s == sq.leader else 0.0)
				best = s
	if best != null:
		best.fetch = body
		best.fetching = 0.0


## `s` and the fallen man he went to swap weapons and jobs.
func _take_weapon(s: Soldier) -> void:
	var body: Soldier = s.fetch
	s.fetch = null
	var w: SoldierWeapon = s.weapon
	var role: Soldier.Role = s.role
	s.weapon = body.weapon
	s.role = body.role
	body.weapon = w
	body.role = role


## The squad knows there is an enemy at `from`.
func _alert(sq: Squad, from: Vector2) -> void:
	sq.threat = from
	sq.alert_until = tick + roundi(SoldierRules.ALERT_SEC * SoldierRules.TICK_RATE)


## In contact, or was a moment ago.
func is_alert(sq: Squad) -> bool:
	return sq.in_contact or tick < sq.alert_until


func _nearest_contact(sq: Squad) -> Vector2:
	var best: Vector2 = sq.threat
	var best_d2: float = INF
	for o: Squad in sq.contact_squads:
		var d2: float = sq.center.distance_squared_to(o.center)
		if d2 < best_d2:
			best_d2 = d2
			best = o.center
	for o: CombatVehicle in sq.contact_vehicles:
		var d2: float = sq.center.distance_squared_to(o.ground_pos())
		if d2 < best_d2:
			best_d2 = d2
			best = o.ground_pos()
	return best


## Places behind wrecks and friendly halted vehicles, away from the threat.
func _find_vehicle_cover(sq: Squad) -> void:
	sq.vehicle_cover.clear()
	var reach: float = SoldierRules.COVER_SEARCH_M + SoldierRules.COHESION_M
	for v: CombatVehicle in standing():
		var at: Vector2 = v.ground_pos()
		if not _shelters(v, sq.side) or v.moving or v.needs_path or at.distance_squared_to(sq.center) > reach * reach:
			continue
		var away: Vector2 = (at - sq.threat).normalized()
		var across: Vector2 = Vector2(-away.y, away.x)
		for k: float in [-0.5, 0.5]:
			var p: Vector2 = at + away * (Crowd.edge(v, away) + Crowd.MAN_M * 1.5 + 0.3) + across * k * SoldierRules.COVER_ELBOW_M * 1.1
			sq.vehicle_cover.append(Vector3(p.x, p.y, SoldierRules.COVER_VEHICLE))


func _shelters(v: CombatVehicle, side: int) -> bool:
	return not v.flat and (v.dead or v.side == side)


## Cover `side`'s man at `p` has against a shot from `from`: the ground's, or
## a vehicle's he stands right behind.
func cover_against(p: Vector2, from: Vector2, side: int) -> float:
	var c: float = cover.cover_from(p, from)
	if c >= SoldierRules.COVER_VEHICLE:
		return c
	for v: CombatVehicle in standing():
		var at: Vector2 = v.ground_pos()
		if at.distance_squared_to(p) > 900.0 or not _shelters(v, side):
			continue
		var far: float = from.distance_to(p)
		var f: float = RoundFlight.box_crossed(p, from, at, v.facing, v.half)
		if f >= 0.0 and f * far <= SoldierRules.VEHICLE_LEE_M:
			return SoldierRules.COVER_VEHICLE
	return c


## Picks `s` a place to fight from within `radius_m` of his spot `goal`: kept until it is
## old, or his slot or the threat has moved.
func _seek_cover(s: Soldier, goal: Vector2, radius_m: float) -> Vector2:
	var sq: Squad = s.squad
	var calm: bool = not is_alert(sq)
	if s.cover_think >= 0 and sq.think_serial - s.cover_think < (Tactics.CALM_RETHINK if calm else SoldierRules.COVER_RETHINK) \
			and s.cover_hides == sq.outgunned \
			and s.cover_slot.distance_squared_to(goal) < SoldierRules.COVER_STALE_M * SoldierRules.COVER_STALE_M \
			and s.cover_threat.distance_squared_to(sq.threat) < SoldierRules.THREAT_STALE_M * SoldierRules.THREAT_STALE_M:
		return s.cover_goal
	if _cover_budget <= 0:
		return s.cover_goal if s.cover_think >= 0 else goal
	_cover_budget -= 1
	var taken: PackedVector2Array = PackedVector2Array()
	for o: Soldier in sq.soldiers:
		if o != s and o.is_ok() and o.cover_think >= 0:
			taken.append(o.cover_goal)
	s.cover_goal = goal
	s.cover_hides = sq.outgunned
	var hide: bool = sq.outgunned and map.in_bounds(map.cell_of_m(goal))
	if hide:
		s.cover_goal = cover.best_against(goal, Tactics.HIDE_M, sq.threat, taken, PackedVector3Array(),
			func(p: Vector2) -> bool: return not line_of_sight(p, sq.threat))
	if s.cover_goal == goal and not (hide and not line_of_sight(goal, sq.threat)):
		s.cover_goal = cover.best_against(goal, radius_m, sq.threat, taken, sq.vehicle_cover,
			line_of_sight.bind(sq.threat))
	s.cover_think = sq.think_serial
	s.cover_slot = goal
	s.cover_threat = sq.threat
	return s.cover_goal


func _think_vehicle(v: CombatVehicle) -> void:
	v.contact_squads.clear()
	v.contact_vehicles.clear()
	if v.dead:
		v.in_contact = false
		return
	var reach: float = v.reach_m() * v.mods.mult(UnitMods.Stat.RANGE) if v.is_armed() else SoldierRules.UNARMED_WARY_M
	_scan(v.side, v.ground_pos(), reach, v.contact_squads, v.contact_vehicles,
		v.weapon != null and v.weapon.indirect)
	v.near_enemy = _last_scan_near
	v.in_contact = not v.contact_squads.is_empty() or not v.contact_vehicles.is_empty()
	if tactics[v.side]:
		Tactics.think_vehicle(self, v)


var _last_scan_near: bool = false


## Enemy squads and vehicles within `reach` of `at` (further downhill) that
## it can see, or with `lob` that anyone on its side sees.
func _scan(side: int, at: Vector2, reach: float, out_squads: Array[Squad], out_vehicles: Array[CombatVehicle], lob: bool = false) -> void:
	var near2: float = SoldierRules.NEAR_M * SoldierRules.NEAR_M
	var most: float = reach + SoldierCombat.height_reach(Simulation.HIGH_GROUND_MAX_LEVELS)
	var most2: float = most * most
	_last_scan_near = false
	var far2: float = maxf(most2, near2)
	for o: Squad in manned():
		if o.side == side or o.riding != null:
			continue
		var d2: float = at.distance_squared_to(o.center)
		if d2 > far2 or o.is_wiped_out():
			continue
		if d2 < near2:
			_last_scan_near = true
		if d2 <= most2 and in_reach(at, o.center, reach) and _known(side, o) and (_spotted(side, o) if lob else line_of_sight(at, o.center)):
			out_squads.append(o)
	for o: CombatVehicle in standing():
		if o.side == side or o.dead:
			continue
		var d2: float = at.distance_squared_to(o.ground_pos())
		if d2 < near2:
			_last_scan_near = true
		if d2 <= most2 and in_reach(at, o.ground_pos(), reach) and _known(side, o) and (_spotted(side, o) if lob else line_of_sight(at, o.ground_pos())):
			out_vehicles.append(o)


## Elevation levels `a_m` stands above `b_m`.
func levels_above(a_m: Vector2, b_m: Vector2) -> int:
	return map.elevation_at(map.cell_of_m(a_m)) - map.elevation_at(map.cell_of_m(b_m))


## Whether `to` is within `reach` metres of `from`, high ground included.
func in_reach(from: Vector2, to: Vector2, reach: float) -> bool:
	var d2: float = from.distance_squared_to(to)
	if d2 <= reach * reach:
		return true
	var most: float = reach + SoldierCombat.height_reach(Simulation.HIGH_GROUND_MAX_LEVELS)
	if d2 > most * most:
		return false
	var r: float = reach + SoldierCombat.height_reach(levels_above(from, to))
	return d2 <= r * r


## Whether `side` has eyes on `e` (always, without a match's sight).
func _known(side: int, e: GroupUnit) -> bool:
	return vision == null or vision.sees_id(side, e.id, e.side)


## Whether someone on `side` has eyes on `e`: the match's sight says so;
## without one, a squad of its own in contact with it.
func _spotted(side: int, e: GroupUnit) -> bool:
	if vision != null:
		return vision.sees_id(side, e.id, e.side)
	for sq: Squad in squads:
		if sq.side == side and (sq.contact_squads.has(e) or sq.contact_vehicles.has(e)):
			return true
	return false


## Smoke between (or around) two points hides them from each other unless
## they are as close as sight finds someone in smoke or forest.
func _smoked(a_m: Vector2, b_m: Vector2) -> bool:
	if vision == null or vision.smoke_zones.is_empty() or a_m.distance_to(b_m) <= Vision.FOREST_REVEAL_M:
		return false
	var mpc: float = map.config.meters_per_cell
	for z: Vector3 in vision.smoke_zones:
		var c: Vector2 = Vector2(z.x, z.y) * mpc
		if Geometry2D.get_closest_point_to_segment(c, a_m, b_m).distance_to(c) <= z.z * mpc:
			return true
	return false


## Grid line of sight between two points: forest, buildings and HQs in
## between block it, and so does ground higher than both ends (a ridge), as
## in Vision. The end cells themselves never block, nor does the rest of a
## building one of them is in.
func line_of_sight(a_m: Vector2, b_m: Vector2) -> bool:
	return not _smoked(a_m, b_m) and _clear_ground(a_m, b_m)


func _clear_ground(a_m: Vector2, b_m: Vector2) -> bool:
	var a: Vector2i = map.cell_of_m(a_m)
	var b: Vector2i = map.cell_of_m(b_m)
	if a == b:
		return true
	var ia: int = map.index_of(a)
	var ib: int = map.index_of(b)
	var n: int = map.width * map.height
	var key: int = mini(ia, ib) * n + maxi(ia, ib)
	if _los.has(key):
		return _los[key]
	if _los.size() >= SoldierRules.LOS_CACHE_MAX:
		_los.clear()
	var clear: bool = _trace(a, b)
	_los[key] = clear
	return clear


func _trace(a: Vector2i, b: Vector2i) -> bool:
	var top: int = maxi(map.elevation_at(a), map.elevation_at(b))
	var house_a: int = scenery.building_at[map.index_of(a)] if scenery != null else -1
	var house_b: int = scenery.building_at[map.index_of(b)] if scenery != null else -1
	var dx: int = absi(b.x - a.x)
	var dy: int = -absi(b.y - a.y)
	var sx: int = 1 if b.x > a.x else -1
	var sy: int = 1 if b.y > a.y else -1
	var err: int = dx + dy
	var c: Vector2i = a
	while true:
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			c.x += sx
		if e2 <= dx:
			err += dx
			c.y += sy
		if c == b:
			return true
		var i: int = map.index_of(c)
		if map.top_level(i) > top:
			return false
		if Terrain.BLOCKS_SIGHT[map.terrain[i]]:
			var house: int = scenery.building_at[i] if scenery != null else -1
			if house < 0 or (house != house_a and house != house_b):
				return false
	return true


# --- Soldiers ---

func _build_hash() -> void:
	var n: int = soldiers.size()
	if _hash_pos.size() != n:
		_hash_pos.resize(n)
		_hash_skip.resize(n)
	for i: int in n:
		var s: Soldier = soldiers[i]
		_hash_pos[i] = Vector2(s.pos.x, s.pos.y)
		_hash_skip[i] = 0 if s.state == Soldier.State.OK and not s.mounted else 1
	_hash.build(_hash_pos, _hash_skip)


func _update_soldier(s: Soldier, dt: float) -> void:
	if s.state == Soldier.State.WOUNDED:
		s.bleed += dt
		if s.bleed >= SoldierRules.BLEED_OUT_SEC - 0.0001:
			kill(s)
		return
	var sq: Squad = s.squad
	s.suppression = maxf(0.0, s.suppression - SoldierRules.SUPPRESS_DECAY_PER_SEC * dt)
	var tired: bool = tick >= sq.boost_until and tick < sq.tired_until
	if s.suppression <= 0.0 and not tired:
		var calm: float = SoldierRules.MORALE_RECOVER_PER_SEC * (1.0 if sq.leader != null else SoldierRules.LEADERLESS_RECOVER) * sq.mods.mult(UnitMods.Stat.ORG_REGEN)
		s.morale = minf(s.max_morale(), s.morale + calm * dt)
	elif s.suppression >= SoldierRules.PINNED_AT:
		s.morale = maxf(0.0, s.morale - SoldierRules.MORALE_PINNED_PER_SEC * dt)
	if s.shaken != (s.morale < (SoldierRules.MORALE_RALLY if s.shaken else SoldierRules.MORALE_BREAK)):
		s.shaken = not s.shaken
		s.cover_think = -1
		s.fetch = null
		s.hold_pos = s.ground_pos()
	if s.suppression >= SoldierRules.PRONE_AT or s.shaken:
		s.stance = Soldier.Stance.PRONE
	else:
		s.stance = _move_stance(sq) as Soldier.Stance

	var patient: Soldier = _patient_for(s) if s.role == Soldier.Role.MEDIC and not s.shaken else null
	if s.fetch != null and (s.fetch.is_ok() or s.role != Soldier.Role.RIFLE):
		s.fetch = null
	var goal: Vector2
	var to_cover: bool = false
	var to_slot: bool = false
	if patient != null:
		goal = patient.ground_pos()
	elif sq.housed != null and s.fetch == null:
		s.treating = 0.0
		s.cover_think = -1
		s.hold_pos = s.ground_pos()
		goal = Garrison.place(self, sq, s.slot)
		to_cover = true
	elif s.shaken:
		goal = s.hold_pos
		if is_alert(sq) and not (tactics[s.side] and Tactics.sheltered(self, s)):
			var away: Vector2 = (s.hold_pos - sq.threat).normalized() * SoldierRules.SHAKEN_BACK_M
			goal = _seek_cover(s, s.hold_pos + away, SoldierRules.SHAKEN_BACK_M)
			to_cover = true
		if not Movement.passable(map, map.cell_of_m(goal), false):
			goal = s.ground_pos()
	elif s.fetch != null:
		goal = s.fetch.ground_pos()
		to_cover = true
	else:
		s.treating = 0.0
		goal = sq.slot_world(s.slot)
		if sq.holds(s):
			goal = _seek_cover(s, s.hold_pos, SoldierRules.BOUND_COVER_M)
			to_cover = true
		elif not sq.under_way() and is_alert(sq):
			goal = _seek_cover(s, goal, SoldierRules.COVER_SEARCH_M)
			to_cover = true
		elif not sq.moving and tactics[s.side]:
			goal = _seek_cover(s, goal, Tactics.MAN_COVER_M)
			to_cover = goal != sq.slot_world(s.slot)
			to_slot = true
		else:
			s.cover_think = -1
			to_slot = true
		if not Movement.passable(map, map.cell_of_m(goal), false):
			goal = sq.anchor
		if not sq.parked.is_empty():
			goal = Crowd.beside(map, sq, goal)

	var here: Vector2 = s.ground_pos()
	var to: Vector2 = goal - here
	var d: float = to.length()
	s.lag = d if patient == null and s.fetch == null and not s.shaken else 0.0
	var behind: bool = d > SoldierRules.CATCH_UP_M
	if to_slot:
		to = _way_to_slot(s, goal) - here
		d = to.length()
	s.climbs = patient != null or s.fetch != null or sq.housed != null
	if patient == null and s.fetch == null:
		if sq.housed != null:
			to = Garrison.way_in(self, s, goal) - here
			d = to.length()
		elif Garrison.left_inside(self, s):
			to = Garrison.door_m(self, sq) - here
			d = to.length()
			s.climbs = true
	if not s.climbs and d > 1.0 and not sq.parked.is_empty():
		to = Crowd.way_round(self, s, here, here + to, goal) - here
		d = maxf(to.length(), 0.01)
	s.moving = false
	if patient != null and d <= SoldierRules.REVIVE_REACH_M:
		s.stance = Soldier.Stance.CROUCH
		s.treating += dt
		if s.treating >= SoldierRules.REVIVE_SEC - 0.0001:
			_revive(patient)
			s.treating = 0.0
	elif s.fetch != null and d <= SoldierRules.FETCH_REACH_M:
		s.stance = Soldier.Stance.CROUCH
		s.fetching += dt
		if s.fetching >= SoldierRules.FETCH_SEC - 0.0001:
			_take_weapon(s)
	elif d > 0.05 and tick >= s.halt_until and not (tick < s.wait_until and d < s.wait_m and not sq.under_way() and not (to_cover and s.cover < Tactics.OPEN)) and (s.suppression < SoldierRules.PINNED_AT or (tactics[s.side] and (s.shaken or (to_cover and s.cover < Tactics.OPEN)))):
		# Under fire, soldiers dash for cover crouched and drop prone there.
		if (to_cover or (patient != null and sq.in_contact)) and d > SoldierRules.CATCH_UP_M:
			s.stance = Soldier.Stance.CROUCH
		var speed: float = sq.top_mps() * _ground_speed(map.cell_of_m(here), false)
		speed *= SoldierRules.STANCE_SPEED[s.stance] * boost(sq)
		if patient != null or behind:
			speed *= SoldierRules.RUN_FACTOR
		_move_soldier(s, to / d, minf(speed * dt, d))

	s.cooldown = maxf(0.0, s.cooldown - dt)
	var fights: bool = patient == null and s.fetch == null and not s.shaken
	if not fights or (not sq.in_contact and tick >= s.aim_until):
		s.aim = Vector2.ZERO
	var look: Vector2 = sq.facing
	if s.aim != Vector2.ZERO:
		look = s.aim
	elif s.moving:
		look = to / d
	elif is_alert(sq) and sq.threat != here:
		look = (sq.threat - here).normalized()
	if s.facing != look:
		for i: int in roundi(dt * SoldierRules.TICK_RATE):
			s.facing = SoldierCombat.turn(s.facing, look, SoldierRules.MAN_TURN)
	if fights and sq.in_contact and s.cooldown <= 0.0:
		_soldier_fire(s)


## Nearest wounded squadmate, or null.
func _patient_for(medic: Soldier) -> Soldier:
	var best: Soldier = null
	var best_d2: float = INF
	for o: Soldier in medic.squad.soldiers:
		if o.state == Soldier.State.WOUNDED:
			var d2: float = o.ground_pos().distance_squared_to(medic.ground_pos())
			if d2 < best_d2:
				best_d2 = d2
				best = o
	return best


## A wounded soldier back on his feet, with at least `hp` (a support card's aid).
func revive(s: Soldier, hp: float = 0.0) -> void:
	_revive(s)
	s.hp = maxf(s.hp, hp)


## A fresh man in the place of `s`, who died: with his squad, whole, and with
## the weapon that lay there.
func replace(s: Soldier) -> void:
	var sq: Squad = s.squad
	_revive(s)
	s.hp = s.max_hp()
	s.morale = s.max_morale()
	s.suppression = 0.0
	s.shaken = false
	s.stance = Soldier.Stance.STAND
	s.fetch = null
	s.treating = 0.0
	s.cover_think = -1
	s.mounted = sq.riding != null
	if s.mounted:
		s.pos = sq.riding.pos
	elif sq.housed != null:
		_place(s, Garrison.place(self, sq, s.slot))
	else:
		_place(s, _bank(sq.center))
	s.hold_pos = s.ground_pos()


func _revive(s: Soldier) -> void:
	s.state = Soldier.State.OK
	s.hp = SoldierRules.REVIVED_HP / SoldierRules.SOLDIER_HP * s.max_hp()
	s.bleed = 0.0
	s.stance = Soldier.Stance.PRONE


func _may_step(s: Soldier, from: Vector2i, to: Vector2i) -> bool:
	return Movement.can_step(map, from, to, false) or Garrison.may_step(self, s, from, to)


## Steps a soldier along `dir`, never onto a cell infantry cannot enter or
## over a cliff; blocked, it slides along whichever axis is free.
func _move_soldier(s: Soldier, dir: Vector2, dist: float) -> void:
	var here: Vector2 = s.ground_pos()
	var c0: Vector2i = map.cell_of_m(here)
	var next: Vector2 = here + dir * dist
	var c1: Vector2i = map.cell_of_m(next)
	if c1 != c0 and not _may_step(s, c0, c1):
		var along_x: Vector2 = Vector2(next.x, here.y)
		var along_y: Vector2 = Vector2(here.x, next.y)
		var cx: Vector2i = map.cell_of_m(along_x)
		var cy: Vector2i = map.cell_of_m(along_y)
		if absf(dir.x) >= absf(dir.y) and (cx == c0 or _may_step(s, c0, cx)):
			next = along_x
		elif cy == c0 or _may_step(s, c0, cy):
			next = along_y
		elif cx == c0 or _may_step(s, c0, cx):
			next = along_x
		else:
			return
		c1 = map.cell_of_m(next)
	_place(s, next)
	s.moving = true


## Moves a man pushed by others (Crowd).
func nudge(s: Soldier, by: Vector2) -> void:
	var l: float = by.length()
	if l > 0.001:
		_move_soldier(s, by / l, l)


func can_nudge(s: Soldier, by: Vector2) -> bool:
	var c0: Vector2i = map.cell_of_m(s.ground_pos())
	var c1: Vector2i = map.cell_of_m(s.ground_pos() + by)
	return c1 == c0 or _may_step(s, c0, c1)


func _soldier_fire(s: Soldier) -> void:
	var w: SoldierWeapon = s.weapon
	if not w.can_fire():
		s.cooldown = SoldierRules.THINK_SEC
		return
	var here: Vector2 = s.ground_pos()
	var sq: Squad = s.squad
	rounds.shooter = sq.id
	var reach: float = w.range_m * sq.mods.mult(UnitMods.Stat.RANGE)
	# Anti-armour weapons go for vehicles first.
	var veh: CombatVehicle = null
	if w.vs_vehicles and w.pierce >= MG_FROM_PIERCE:
		veh = _pick_vehicle(w, here, reach, sq.contact_vehicles, tactics[s.side])
	if veh == null and w.vs_soldiers:
		var man: Soldier = pick_target(s, sq.contact_squads)
		if man != null:
			if not aims(s, man.ground_pos()):
				s.cooldown = SoldierRules.HAND_RETRY_SEC
				return
			_shoot_soldier(w, sq.mods, here, s.suppression, s.side, man, sq.fire_scale * GeneralSkills.ambush_mult(sq, tick), s.moving, _muzzle(s))
			GeneralSkills.fired(sq, tick)
			s.cooldown = _reload(w, sq) * _pace(s)
			return
	if veh == null and w.vs_vehicles:
		veh = _pick_vehicle(w, here, reach, sq.contact_vehicles, tactics[s.side])
	if veh == null:
		s.aim = Vector2.ZERO
		s.cooldown = SoldierRules.THINK_SEC
	elif not aims(s, veh.ground_pos()):
		s.cooldown = SoldierRules.HAND_RETRY_SEC
	else:
		_shoot_vehicle(w, sq.mods, here, s.suppression, veh, sq.fire_scale * GeneralSkills.ambush_mult(sq, tick), s.moving, _muzzle(s))
		GeneralSkills.fired(sq, tick)
		s.cooldown = _reload(w, sq) * _pace(s)


## `s` turns to `at`; true once he looks there and can fire.
func aims(s: Soldier, at: Vector2) -> bool:
	if at == s.ground_pos():
		return true
	s.aim = (at - s.ground_pos()).normalized()
	s.aim_at = at
	s.aim_until = tick + SoldierRules.AIM_HOLD_TICKS
	return s.facing.dot(s.aim) >= SoldierRules.HAND_AIM_DOT


## Height of his gun above the ground: over his cover when he has any.
static func _muzzle(s: Soldier) -> float:
	var up: float = Gunnery.MUZZLE[s.stance]
	return maxf(up, Gunnery.MUZZLE[Soldier.Stance.CROUCH]) if s.cover >= Gunnery.SHIELDED else up


## A man ducking behind cover comes up for a shot only now and then.
static func _pace(s: Soldier) -> float:
	return SoldierRules.DUCKED_RELOAD if s.cover >= Gunnery.SHIELDED and s.suppression >= SoldierRules.PRONE_AT else 1.0


## The man of `among` soldier `s` shoots at: near, still fighting, in his
## own line of fire; each shooter leans to a slightly different one.
func pick_target(s: Soldier, among: Array[Squad]) -> Soldier:
	return _pick_man(s.weapon, s.ground_pos(), s.weapon.range_m * s.squad.mods.mult(UnitMods.Stat.RANGE), among, s.id)


## Whether `w` at `here` can hit `at`: in reach, and in a clear line unless it
## lobs (then not too close).
func _can_hit(w: SoldierWeapon, here: Vector2, at: Vector2, reach: float) -> bool:
	if not in_reach(here, at, reach):
		return false
	return here.distance_to(at) >= w.min_range_m if w.indirect else line_of_sight(here, at)


func _pick_man(w: SoldierWeapon, here: Vector2, reach: float, among: Array[Squad], salt: int) -> Soldier:
	var best: Soldier = null
	var best_score: float = INF
	for o: Squad in among:
		# Its men are about COHESION_M around its middle: skip it when even
		# the nearest could not beat the best so far.
		var nearest: float = maxf(0.0, here.distance_to(o.center) - SoldierRules.COHESION_M)
		if nearest * nearest >= best_score:
			continue
		for t: Soldier in o.soldiers:
			if t.state != Soldier.State.OK or t.mounted:
				continue
			var at: Vector2 = t.ground_pos()
			var score: float = here.distance_squared_to(at) * (1.0 + 0.1 * float((salt * 7 + t.id) % 5))
			if t.suppression >= SoldierRules.PINNED_AT:
				score *= SoldierRules.PINNED_TARGET_SCORE
			if score < best_score and _can_hit(w, here, at, reach):
				best_score = score
				best = t
	return best


func _vehicle_fire(v: CombatVehicle, dt: float) -> void:
	if v.dead:
		return
	v.cooldown = maxf(0.0, v.cooldown - dt)
	v.mg_cooldown = maxf(0.0, v.mg_cooldown - dt)
	if not v.in_contact and tick >= v.aim_until:
		v.aim = Vector2.ZERO
		v.mg_aim = Vector2.ZERO
	if v.mg != null:
		v.mg_way = SoldierCombat.turn(v.mg_way, v.mg_aim if v.mg_aim != Vector2.ZERO else v.facing, SoldierRules.MG_TURN)
	v.turret = SoldierCombat.turn(v.turret, v.aim if v.aim != Vector2.ZERO else v.facing, SoldierRules.TURRET_TURN)
	if not v.in_contact:
		return
	if v.weapon != null and v.cooldown <= 0.0:
		v.cooldown = _vehicle_gun(v, v.weapon, v.mg == null or not v.weapon.vs_soldiers)
	if v.mg != null and v.mg_cooldown <= 0.0:
		v.mg_cooldown = _vehicle_gun(v, v.mg, false)


## Seconds to the next shot of `w`, quicker under 火力壓制.
func _reload(w: SoldierWeapon, e: GroupUnit) -> float:
	var wait: float = w.cooldown_sec * (0.75 + 0.5 * rng.next_float())
	return wait / Support.RAPID_FIRE_RATE if tick < e.rapid_until else wait


## Speed factor of `e` under 強行軍 and the like.
func boost(e: GroupUnit) -> float:
	return Support.ASSAULT_SPEED if tick < e.boost_until else 1.0


## One shot of gun `w` from `v`; returns its next cooldown. Soldiers first,
## unless `vehicles_first` (a main gun beside a machine gun goes for armour).
func _vehicle_gun(v: CombatVehicle, w: SoldierWeapon, vehicles_first: bool) -> float:
	if not w.can_fire() or (w.indirect and v.under_way()):
		return SoldierRules.THINK_SEC
	var here: Vector2 = v.ground_pos()
	rounds.shooter = v.id
	var reach: float = w.range_m * v.mods.mult(UnitMods.Stat.RANGE)
	var veh: CombatVehicle = _pick_vehicle(w, here, reach, v.contact_vehicles, tactics[v.side]) if w.vs_vehicles else null
	if w.vs_soldiers and not (vehicles_first and veh != null):
		var man: Soldier = _pick_man(w, here, reach, v.contact_squads, v.id)
		if man != null:
			if not laid(v, w, man.ground_pos()):
				return _lay_wait(v, w)
			_shoot_soldier(w, v.mods, here, 0.0, v.side, man, v.fire_scale * GeneralSkills.ambush_mult(v, tick), v.under_way(), Gunnery.CAR_MUZZLE)
			GeneralSkills.fired(v, tick)
			return _reload(w, v)
	if veh != null:
		if not laid(v, w, veh.ground_pos()):
			return _lay_wait(v, w)
		_shoot_vehicle(w, v.mods, here, 0.0, veh, v.fire_scale * GeneralSkills.ambush_mult(v, tick), v.under_way(), Gunnery.CAR_MUZZLE)
		GeneralSkills.fired(v, tick)
		return _reload(w, v)
	return SoldierRules.THINK_SEC


## A machine gun is laid quicker than a turret.
static func _lay_wait(v: CombatVehicle, w: SoldierWeapon) -> float:
	return SoldierRules.HAND_RETRY_SEC if w == v.mg else SoldierRules.AIM_RETRY_SEC


## Turns the turret (the machine gun on its own mount) to `at`; true once it
## points there and can fire.
func laid(v: CombatVehicle, w: SoldierWeapon, at: Vector2) -> bool:
	if at == v.ground_pos():
		return true
	var way: Vector2 = (at - v.ground_pos()).normalized()
	v.aim_until = tick + SoldierRules.AIM_HOLD_TICKS
	if w == v.mg:
		v.mg_aim = way
		v.mg_aim_at = at
		return v.mg_way.dot(way) >= SoldierRules.HAND_AIM_DOT
	v.aim = way
	v.aim_at = at
	return v.turret.dot(v.aim) >= SoldierRules.AIM_DOT


## The vehicle of `among` to shoot at with `w`: the nearest, or (`best_harm`)
## the one the shot is likely to take the largest share of what it has left
## from, and none that it cannot hurt.
func _pick_vehicle(w: SoldierWeapon, here: Vector2, reach: float, among: Array[CombatVehicle], best_harm: bool) -> CombatVehicle:
	var best: CombatVehicle = null
	var best_d2: float = INF
	for o: CombatVehicle in among:
		if o.dead:
			continue
		var at: Vector2 = o.ground_pos()
		var d2: float = here.distance_squared_to(at)
		if best_harm:
			if not w.vs_vehicles or not in_reach(here, at, reach):
				continue
			var harm: float = Tactics.vehicle_harm(w, here, o)
			if harm < Tactics.HURTS_SHARE * o.max_hp:
				continue
			var share: float = minf(1.0, harm / (o.hp + o.shield))
			d2 = -share * lerpf(w.hit_near, w.hit_far, clampf(sqrt(d2) / reach, 0.0, 1.0))
		if d2 < best_d2 and _can_hit(w, here, at, reach):
			best_d2 = d2
			best = o
	return best


## A shot from outside this world (a card unit in a match).
func shoot_soldier(w: SoldierWeapon, mods: UnitMods, from: Vector2, shooter_suppression: float, shooter_side: int, t: Soldier,
		scale: float = 1.0) -> void:
	_shoot_soldier(w, mods, from, shooter_suppression, shooter_side, t, scale)


func shoot_vehicle(w: SoldierWeapon, mods: UnitMods, from: Vector2, shooter_suppression: float, v: CombatVehicle,
		scale: float = 1.0) -> void:
	_shoot_vehicle(w, mods, from, shooter_suppression, v, scale)


## `mods`: the shooter's group bonuses (range, hit chance, firepower and
## damage against infantry); the target's own add its damage taken.
## `muzzle`: how high above its ground the gun is.
func _shoot_soldier(w: SoldierWeapon, mods: UnitMods, from: Vector2, shooter_suppression: float, shooter_side: int, t: Soldier,
		scale: float = 1.0, on_move: bool = false, muzzle: float = Gunnery.MUZZLE[0]) -> void:
	shots_fired += 1
	w.spend()
	if not t.squad.in_contact:
		_alert(t.squad, from)
		if tactics[t.side]:
			t.squad.under_fire_until = tick + roundi(Tactics.UNDER_FIRE_SEC * SoldierRules.TICK_RATE)
	rounds.fire_at_man(w, mods, from, muzzle, shooter_side, t,
		_aim(w, mods, from, shooter_suppression, t.ground_pos(), on_move) * _marked(w, shooter_side, t.squad.id), scale)


func _shoot_vehicle(w: SoldierWeapon, mods: UnitMods, from: Vector2, shooter_suppression: float, v: CombatVehicle,
		scale: float = 1.0, on_move: bool = false, muzzle: float = Gunnery.MUZZLE[0]) -> void:
	shots_fired += 1
	w.spend()
	if w.pierce >= MG_FROM_PIERCE:
		v.threat = from
		v.face_until = tick + roundi(SoldierRules.FACE_THREAT_SEC * SoldierRules.TICK_RATE)
		if tactics[v.side]:
			Tactics.warn_section(self, v, from, v.face_until)
	rounds.fire_at_vehicle(w, mods, from, muzzle, 1 - v.side, v,
		_aim(w, mods, from, shooter_suppression, v.ground_pos(), on_move) * _marked(w, 1 - v.side, v.id), scale)


## How much better shells of `side` fall on `id` for its recon seeing it.
func _marked(w: SoldierWeapon, side: int, id: int) -> float:
	return SoldierRules.MARKED_LOB if w.indirect and vision != null and vision.marked[side].has(id) else 1.0


## The shooter's chance to hit something standing still in the open at `at`;
## stance, cover and movement of the target are for the round to meet.
func _aim(w: SoldierWeapon, mods: UnitMods, from: Vector2, suppression: float, at: Vector2, on_move: bool) -> float:
	return SoldierCombat.hit_chance(w, from.distance_to(at), suppression, Soldier.Stance.STAND, 0.0, false,
		mods.mult(UnitMods.Stat.RANGE), mods.mult(UnitMods.Stat.ACCURACY), on_move, levels_above(from, at))


# --- Helpers ---

func _place(s: Soldier, p: Vector2) -> void:
	var c: Vector2i = map.cell_of_m(p)
	s.pos = Vector3(p.x, p.y, _height(c))
	s.cover = cover.cover_at(p) if map.in_bounds(c) else 0.0


func _height(c: Vector2i) -> float:
	return map.elevation_at(c) * map.level_height_m() if map.in_bounds(c) else 0.0


func _take_id() -> int:
	_next_id += 1
	return _next_id - 1
