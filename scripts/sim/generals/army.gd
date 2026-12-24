class_name Army
extends RefCounted
## One side's generals and groups (docs/core_redesign.md sections 5, 6 and
## 10). Groups hold GroupUnits: squads and single vehicles in the soldier
## world (SoldierWorld), card units in the older unit simulation
## (Simulation). Each general leads one group with its own weight cap; the caps add up to
## no more than the map's weight cap. A unit not in any group sits in the
## idle slot: no group, no bonuses, no cap of its own beyond the map's.
## Units move between groups and the idle slot freely; one that just joined
## a group gets no formation bonus (and does not count towards one) for
## GeneralRules.SETTLE_SEC. New units start idle.
##
## Each group also has its general's order (GroupOrder, carried out by
## GroupLeader) and battle plan (BattlePlan). A group member given an order
## of its own is taken over by the player (manual) until handed back; the
## general leaves it alone meanwhile. Reports (GroupReport) pile up here.
## Each general's command skill (CommandSkill) can be used once its cooldown
## is over; what it does is in GeneralSkills.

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
## Group i's order.
var orders: Array[GroupOrder] = []
## Group i's chosen BattlePlan.Plan and the tick it was chosen.
var plans: PackedInt32Array = PackedInt32Array()
var plan_ticks: PackedInt32Array = PackedInt32Array()
## Group members under the player's own orders (taken over).
var manual: Dictionary[int, bool] = {}
## Group members their general is pulling back to recover.
var falling_back: Dictionary[int, bool] = {}
## Newest last, at most GeneralRules.REPORTS_KEPT.
var reports: Array[GroupReport] = []
## Per group, its record over the match (results screen).
var records: Array[GroupRecord] = []
## Per group and GroupReport.Kind (group * KIND_COUNT + kind): tick of the
## last such report, and whether the condition held at the last check.
var report_ticks: PackedInt32Array = PackedInt32Array()
var report_state: PackedByteArray = PackedByteArray()
## Group i's command skill: tick it can be used again, and tick its lasting
## effects (CommandSkill.effects) end.
var skill_ready_tick: PackedInt32Array = PackedInt32Array()
var skill_until_tick: PackedInt32Array = PackedInt32Array()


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
	for i: int in ids.size():
		a.orders.append(GroupOrder.make(GroupOrder.Kind.STANDBY, GroupOrder.NO_CELL, 0))
		a.plans.append(BattlePlan.Plan.NONE)
		a.plan_ticks.append(-GeneralRules.PLAN_TRANSITION_TICKS)
		a.records.append(GroupRecord.new())
	a.report_ticks.resize(ids.size() * GroupReport.KIND_COUNT)
	a.report_ticks.fill(-GeneralRules.REPORT_COOLDOWN_TICKS)
	a.report_state.resize(ids.size() * GroupReport.KIND_COUNT)
	a.skill_ready_tick.resize(ids.size())
	a.skill_until_tick.resize(ids.size())
	return a


## A line-up for a side with no 編成 screen yet: the catalog's first general
## of each specialty (so every plan has a matching general), then the next
## ones in catalog order up to GENERALS_PER_SIDE; the last is swapped for the
## first one carrying engineers when none of them does.
static func default_lineup(catalog: GeneralCatalog) -> Array[StringName]:
	var all: Array[StringName] = catalog.ids()
	var out: Array[StringName] = []
	var seen: Dictionary[int, bool] = {}
	for id: StringName in all:
		var spec: int = catalog.find(id).specialty
		if not seen.has(spec) and out.size() < GeneralRules.GENERALS_PER_SIDE:
			seen[spec] = true
			out.append(id)
	for id: StringName in all:
		if out.size() >= GeneralRules.GENERALS_PER_SIDE:
			break
		if not out.has(id):
			out.append(id)
	for id: StringName in out:
		if catalog.find(id).has_engineers():
			return out
	for id: StringName in all:
		if catalog.find(id).has_engineers() and not out.has(id):
			out[out.size() - 1] = id
			break
	return out


## `total` split as evenly as possible over `count` groups, the extra to the
## first ones.
static func even_caps(total: int, count: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in count:
		out.append(total / count + (1 if i < total % count else 0))
	return out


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
func weight_in(u: GroupUnit, g: int) -> int:
	var w: int = u.base_weight()
	if g != IDLE:
		w += roundi(generals[g].bonus(UnitMods.Stat.WEIGHT, u.type))
	return w


func unit_weight(u: GroupUnit) -> int:
	return weight_in(u, group(u.id))


## Live units of this side that can be put in groups.
func eligible(u: GroupUnit) -> bool:
	return u != null and u.side == side and u.can_join_group()


func members(g: int, units: Array[GroupUnit]) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for u: GroupUnit in units:
		if eligible(u) and group(u.id) == g:
			out.append(u)
	return out


## Cards of group `g` on the field (a section's vehicles count once).
func card_count(g: int, units: Array[GroupUnit]) -> int:
	var keys: Dictionary[int, bool] = {}
	for u: GroupUnit in members(g, units):
		keys[u.section_key()] = true
	return keys.size()


## Group `g` already has GeneralRules.MAX_UNITS cards on the field (the
## vehicles of one card count once); never for `joining` when a vehicle of
## its section is already in.
func is_full(g: int, units: Array[GroupUnit], joining: GroupUnit = null) -> bool:
	var keys: Dictionary[int, bool] = {}
	for u: GroupUnit in members(g, units):
		keys[u.section_key()] = true
	if joining != null and keys.has(joining.section_key()):
		return false
	return keys.size() >= GeneralRules.MAX_UNITS


func group_weight(g: int, units: Array[GroupUnit]) -> int:
	var w: int = 0
	for u: GroupUnit in members(g, units):
		w += weight_in(u, g)
	return w


## Weight of this side's units on the field, group extras included.
func field_weight(units: Array[GroupUnit]) -> int:
	var w: int = 0
	for u: GroupUnit in units:
		if u.side == side and u.is_alive():
			w += unit_weight(u)
	return w


## Whether `u` may move to group `g` (or IDLE): the group must have room
## under its cap and fewer than GeneralRules.MAX_UNITS units, and the side
## must stay under the map's cap.
func can_assign(u: GroupUnit, g: int, units: Array[GroupUnit]) -> bool:
	if not eligible(u) or g < IDLE or g >= group_count():
		return false
	var from: int = group(u.id)
	if g == from or g == IDLE:
		return true
	var w: int = weight_in(u, g)
	if group_weight(g, units) + w > caps[g] or is_full(g, units, u):
		return false
	var grows: int = w - weight_in(u, from)
	return grows <= 0 or field_weight(units) + grows <= total_cap


## Moves `u` to group `g` (or IDLE) on `tick`; false when not allowed.
## Moving to the group it is already in changes nothing.
func assign(u: GroupUnit, g: int, tick: int, units: Array[GroupUnit]) -> bool:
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
	# A unit moved to another group starts under that group's general.
	manual.erase(u.id)
	falling_back.erase(u.id)
	return true


func valid_group(g: int) -> bool:
	return g >= 0 and g < group_count()


## Gives group `g` a new order; false for a bad group or a missing target.
func set_order(g: int, kind: GroupOrder.Kind, target: Vector2i, tick: int, path: Array[Vector2i] = []) -> bool:
	if not valid_group(g) or (GroupOrder.needs_target(kind) and target == GroupOrder.NO_CELL):
		return false
	orders[g] = GroupOrder.make(kind, target, tick, path)
	return true


## Switches group `g` to `plan`, starting the transition; choosing the plan
## it already has (or is switching to) changes nothing.
func set_plan(g: int, plan: int, tick: int) -> bool:
	if not valid_group(g) or plan < 0 or plan >= BattlePlan.PLAN_COUNT:
		return false
	if plans[g] != plan:
		plans[g] = plan
		plan_ticks[g] = tick
	return true


## Plan in effect: none while switching.
func active_plan(g: int, tick: int) -> BattlePlan.Plan:
	if tick - plan_ticks[g] < GeneralRules.PLAN_TRANSITION_TICKS:
		return BattlePlan.Plan.NONE
	return plans[g] as BattlePlan.Plan


## Seconds left of the switch to group `g`'s plan, 0 when it is in effect.
func plan_transition_left(g: int, tick: int) -> float:
	return maxf(0.0, float(GeneralRules.PLAN_TRANSITION_TICKS - (tick - plan_ticks[g])) / Simulation.TICK_RATE)


## Seconds until group `g`'s command skill can be used again (0: ready).
func skill_cooldown_left(g: int, tick: int) -> float:
	return maxf(0.0, float(skill_ready_tick[g] - tick) / Simulation.TICK_RATE)


## Group `g`'s command skill is running (only skills that last).
func skill_active(g: int, tick: int) -> bool:
	return tick < skill_until_tick[g]


## Starts group `g`'s command skill and its cooldown; false (nothing changed)
## while it cools down.
func start_skill(g: int, tick: int) -> bool:
	if not valid_group(g) or tick < skill_ready_tick[g]:
		return false
	var gen: General = generals[g]
	skill_ready_tick[g] = tick + roundi(gen.skill_cooldown_sec() * Simulation.TICK_RATE)
	skill_until_tick[g] = tick + roundi(gen.skill.duration_sec * Simulation.TICK_RATE)
	return true


## Unit `id` got an order of its own: if it is in a group, the player has it.
func take_over(id: int) -> void:
	if group_of.has(id):
		manual[id] = true
		falling_back.erase(id)


## Hands unit `id` back to its general (H).
func release(id: int) -> void:
	manual.erase(id)


func is_manual(id: int) -> bool:
	return manual.has(id)


## In a group and following its general.
func under_general(id: int) -> bool:
	return group_of.has(id) and not manual.has(id)


## Group `g`'s conditions at this check (`held`, one per GroupReport.Kind):
## a report goes out for each that just started, unless the group reported
## that kind within GeneralRules.REPORT_COOLDOWN_TICKS. `at` is the group's
## centre in cells.
func note_reports(g: int, held: Array[bool], tick: int, at: Vector2) -> void:
	for k: int in GroupReport.KIND_COUNT:
		var i: int = g * GroupReport.KIND_COUNT + k
		var was: bool = report_state[i] != 0
		report_state[i] = 1 if held[k] else 0
		if held[k] and not was and tick - report_ticks[i] >= GeneralRules.REPORT_COOLDOWN_TICKS:
			report_ticks[i] = tick
			add_report(GroupReport.make(k as GroupReport.Kind, g, tick, at))


func add_report(r: GroupReport) -> void:
	if r.kind == GroupReport.Kind.SUPPLY_CUT and r.group >= 0 and r.group < records.size():
		records[r.group].supply_cuts += 1
	reports.append(r)
	if reports.size() > GeneralRules.REPORTS_KEPT:
		reports = reports.slice(reports.size() - GeneralRules.REPORTS_KEPT)


## A group's cap may change in the match, but not below what it holds now,
## and the caps together stay within the map's cap.
func can_set_cap(g: int, cap: int, units: Array[GroupUnit]) -> bool:
	if g < 0 or g >= group_count() or cap < 0 or cap < group_weight(g, units):
		return false
	var sum: int = cap
	for i: int in caps.size():
		if i != g:
			sum += caps[i]
	return sum <= total_cap


func set_cap(g: int, cap: int, units: Array[GroupUnit]) -> bool:
	if not can_set_cap(g, cap, units):
		return false
	caps[g] = cap
	return true


## Settled units of group `g` per FormationBonus.Role.
func role_counts(g: int, units: Array[GroupUnit], tick: int) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(FormationBonus.ROLE_COUNT)
	for u: GroupUnit in members(g, units):
		if is_settled(u.id, tick):
			counts[FormationBonus.role_of(u.type)] += 1
	return counts


func formations(g: int, units: Array[GroupUnit], tick: int) -> Array[FormationBonus.Kind]:
	return FormationBonus.active(role_counts(g, units, tick))


## Bonuses on `u`: its general's passive and traits from the moment it joins,
## and its group's formation bonuses once it has settled.
func mods_for(u: GroupUnit, units: Array[GroupUnit], tick: int) -> UnitMods:
	var active: Array[FormationBonus.Kind] = []
	if group(u.id) != IDLE:
		active = formations(group(u.id), units, tick)
	return _mods(u, active, tick)


func _mods(u: GroupUnit, active: Array[FormationBonus.Kind], tick: int) -> UnitMods:
	var m: UnitMods = UnitMods.new()
	var g: int = group(u.id)
	if g == IDLE:
		return m
	generals[g].apply(m, u.type)
	for e: GeneralEffect in BattlePlan.effects(active_plan(g, tick), generals[g].specialty):
		e.apply(m, u.type)
	if skill_active(g, tick):
		var gen: General = generals[g]
		for e: GeneralEffect in gen.skill.effects:
			e.apply(m, u.type)
		if gen.skill.id == GeneralSkills.DECRYPT:
			m.add(UnitMods.Stat.VISION, gen.bonus(UnitMods.Stat.DECRYPT_SELF_VISION, u.type))
	if is_settled(u.id, tick):
		for k: FormationBonus.Kind in active:
			for e: GeneralEffect in FormationBonus.effects(k):
				e.apply(m, u.type)
	return m


## Sets `mods` on every unit of this side and forgets units that are gone.
## One pass counts the settled roles of each group; members of a group then
## share one UnitMods per (armour or not, settled or not), since that is all
## the bonuses depend on. Idle units share an empty one. Nobody writes to
## a unit's `mods`, so sharing is safe.
func refresh(units: Array[GroupUnit], tick: int) -> void:
	var alive: Dictionary[int, bool] = {}
	for u: GroupUnit in units:
		if u.side == side and u.is_alive():
			alive[u.id] = true
	for id: int in group_of.keys():
		if not alive.has(id):
			group_of.erase(id)
			joined_tick.erase(id)
	for d: Dictionary in [manual, falling_back]:
		for id: int in d.keys():
			if not group_of.has(id):
				d.erase(id)
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(group_count() * FormationBonus.ROLE_COUNT)
	for u: GroupUnit in units:
		if eligible(u) and group_of.has(u.id) and is_settled(u.id, tick):
			counts[group_of[u.id] * FormationBonus.ROLE_COUNT + FormationBonus.role_of(u.type)] += 1
	var active: Array = []
	for g: int in group_count():
		var list: Array[FormationBonus.Kind] = FormationBonus.active(
			counts.slice(g * FormationBonus.ROLE_COUNT, (g + 1) * FormationBonus.ROLE_COUNT))
		active.append(list)
	var shared: Dictionary[int, UnitMods] = {}
	var empty: UnitMods = UnitMods.new()
	for u: GroupUnit in units:
		if u.side != side:
			continue
		var g: int = group(u.id)
		if g == IDLE:
			u.set_mods(empty)
			continue
		var armor: bool = u.type.kind == UnitType.Kind.ARMOR
		var settled: bool = is_settled(u.id, tick)
		var key: int = g * 4 + (2 if armor else 0) + (1 if settled else 0)
		if not shared.has(key):
			var list: Array[FormationBonus.Kind] = []
			list.assign(active[g])
			shared[key] = _mods(u, list, tick)
		u.set_mods(shared[key])


func hash_parts() -> Array:
	var parts: Array = [caps, group_of, joined_tick, plans, plan_ticks, manual, falling_back, report_ticks, report_state, reports.size(),
		skill_ready_tick, skill_until_tick]
	for o: GroupOrder in orders:
		parts.append_array(o.hash_parts())
	return parts
