class_name Army
extends RefCounted
## One side's generals and groups (docs/core_redesign.md sections 5 and 6).
## Each general leads one group with its own weight cap; the caps add up to
## no more than the map's weight cap. A unit not in any group sits in the
## idle slot: no group, no bonuses, no cap of its own beyond the map's.
## Units move between groups and the idle slot freely; one that just joined
## a group gets no formation bonus (and does not count towards one) for
## GeneralRules.SETTLE_SEC. New units start idle.

enum Setup {
	OK,
	## Not exactly GeneralRules.GENERALS_PER_SIDE generals.
	WRONG_COUNT,
	UNKNOWN_GENERAL,
	DUPLICATE_GENERAL,
	## No general carries engineers: the match cannot start.
	NO_ENGINEERS,
	## Not one cap per general.
	WRONG_CAP_COUNT,
	NEGATIVE_CAP,
	## The group caps add up to more than the map's weight cap.
	CAPS_OVER_TOTAL,
}

const IDLE: int = -1

var side: int = GameMap.Side.PLAYER
## Group i is led by generals[i].
var generals: Array[General] = []
var caps: PackedInt32Array = PackedInt32Array()
## The map's weight cap.
var total_cap: int = 0
## Unit id -> group; units not in it are idle.
var group_of: Dictionary[int, int] = {}
## Unit id -> tick it joined its group.
var joined_tick: Dictionary[int, int] = {}


## Whether a side may start with these generals and group caps.
static func check(ids: Array[StringName], p_caps: PackedInt32Array, p_total_cap: int,
		catalog: GeneralCatalog) -> Setup:
	if ids.size() != GeneralRules.GENERALS_PER_SIDE:
		return Setup.WRONG_COUNT
	var engineers: bool = false
	for i: int in ids.size():
		var g: General = catalog.find(ids[i])
		if g == null:
			return Setup.UNKNOWN_GENERAL
		if ids.find(ids[i]) != i:
			return Setup.DUPLICATE_GENERAL
		engineers = engineers or g.has_engineers()
	if not engineers:
		return Setup.NO_ENGINEERS
	if p_caps.size() != ids.size():
		return Setup.WRONG_CAP_COUNT
	var sum: int = 0
	for c: int in p_caps:
		if c < 0:
			return Setup.NEGATIVE_CAP
		sum += c
	if sum > p_total_cap:
		return Setup.CAPS_OVER_TOTAL
	return Setup.OK


## Null when check() refuses the line-up.
static func create(p_side: int, ids: Array[StringName], p_caps: PackedInt32Array, p_total_cap: int,
		catalog: GeneralCatalog) -> Army:
	if check(ids, p_caps, p_total_cap, catalog) != Setup.OK:
		return null
	var a: Army = Army.new()
	a.side = p_side
	for id: StringName in ids:
		a.generals.append(catalog.find(id))
	a.caps = p_caps.duplicate()
	a.total_cap = p_total_cap
	return a


func group_count() -> int:
	return generals.size()


## Group of unit `id`, IDLE when it is in none.
func group(id: int) -> int:
	return group_of.get(id, IDLE)


## Joined its group at least SETTLE_TICKS ago (false while idle).
func is_settled(id: int, tick: int) -> bool:
	return group_of.has(id) and tick - joined_tick[id] >= GeneralRules.SETTLE_TICKS


## Weight `u` would count for in group `g` (its card's weight, plus any the
## general adds).
func weight_in(u: SimUnit, g: int) -> int:
	var w: int = u.type.weight
	if g != IDLE:
		w += roundi(generals[g].bonus(UnitMods.Stat.WEIGHT, u.type))
	return w


func unit_weight(u: SimUnit) -> int:
	return weight_in(u, group(u.id))


## Live units of this side that can be put in groups.
func eligible(u: SimUnit) -> bool:
	return u != null and u.side == side and u.is_alive() and not u.type.structure and not u.is_convoy()


func members(g: int, units: Array[SimUnit]) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in units:
		if eligible(u) and group(u.id) == g:
			out.append(u)
	return out


func group_weight(g: int, units: Array[SimUnit]) -> int:
	var w: int = 0
	for u: SimUnit in members(g, units):
		w += weight_in(u, g)
	return w


## Weight of this side's units on the field, group extras included.
func field_weight(units: Array[SimUnit]) -> int:
	var w: int = 0
	for u: SimUnit in units:
		if u.side == side and u.is_alive():
			w += unit_weight(u)
	return w


## Whether `u` may move to group `g` (or IDLE): the group must have room
## under its cap, and the side must stay under the map's cap.
func can_assign(u: SimUnit, g: int, units: Array[SimUnit]) -> bool:
	if not eligible(u) or g < IDLE or g >= group_count():
		return false
	var from: int = group(u.id)
	if g == from or g == IDLE:
		return true
	var w: int = weight_in(u, g)
	if group_weight(g, units) + w > caps[g]:
		return false
	var grows: int = w - weight_in(u, from)
	return grows <= 0 or field_weight(units) + grows <= total_cap


## Moves `u` to group `g` (or IDLE) on `tick`; false when not allowed.
## Moving to the group it is already in changes nothing.
func assign(u: SimUnit, g: int, tick: int, units: Array[SimUnit]) -> bool:
	if not can_assign(u, g, units):
		return false
	if g == group(u.id):
		return true
	if g == IDLE:
		group_of.erase(u.id)
		joined_tick.erase(u.id)
	else:
		group_of[u.id] = g
		joined_tick[u.id] = tick
	return true


## A group's cap may change in the match, but not below what it holds now,
## and the caps together stay within the map's cap.
func can_set_cap(g: int, cap: int, units: Array[SimUnit]) -> bool:
	if g < 0 or g >= group_count() or cap < 0 or cap < group_weight(g, units):
		return false
	var sum: int = cap
	for i: int in caps.size():
		if i != g:
			sum += caps[i]
	return sum <= total_cap


func set_cap(g: int, cap: int, units: Array[SimUnit]) -> bool:
	if not can_set_cap(g, cap, units):
		return false
	caps[g] = cap
	return true


## Settled units of group `g` per FormationBonus.Role.
func role_counts(g: int, units: Array[SimUnit], tick: int) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(FormationBonus.ROLE_COUNT)
	for u: SimUnit in members(g, units):
		if is_settled(u.id, tick):
			counts[FormationBonus.role_of(u.type)] += 1
	return counts


func formations(g: int, units: Array[SimUnit], tick: int) -> Array[FormationBonus.Kind]:
	return FormationBonus.active(role_counts(g, units, tick))


## Bonuses on `u`: its general's passive and traits from the moment it joins,
## and its group's formation bonuses once it has settled.
func mods_for(u: SimUnit, units: Array[SimUnit], tick: int) -> UnitMods:
	var active: Array[FormationBonus.Kind] = []
	if group(u.id) != IDLE:
		active = formations(group(u.id), units, tick)
	return _mods(u, active, tick)


func _mods(u: SimUnit, active: Array[FormationBonus.Kind], tick: int) -> UnitMods:
	var m: UnitMods = UnitMods.new()
	var g: int = group(u.id)
	if g == IDLE:
		return m
	generals[g].apply(m, u.type)
	if is_settled(u.id, tick):
		for k: FormationBonus.Kind in active:
			for e: GeneralEffect in FormationBonus.effects(k):
				e.apply(m, u.type)
	return m


## Sets `mods` on every unit of this side and forgets units that are gone.
func refresh(units: Array[SimUnit], tick: int) -> void:
	var alive: Dictionary[int, bool] = {}
	for u: SimUnit in units:
		if u.side == side and u.is_alive():
			alive[u.id] = true
	for id: int in group_of.keys():
		if not alive.has(id):
			group_of.erase(id)
			joined_tick.erase(id)
	var active: Array = []
	for g: int in group_count():
		active.append(formations(g, units, tick))
	for u: SimUnit in units:
		if u.side != side:
			continue
		var g: int = group(u.id)
		var list: Array[FormationBonus.Kind] = []
		if g != IDLE:
			list.assign(active[g])
		u.mods = _mods(u, list, tick)


func hash_parts() -> Array:
	return [caps, group_of, joined_tick]
