class_name Army
extends RefCounted
## One side's generals and groups. The generals are picked before the match
## and never change in it (Peanut, 2026-12-27: one of each specialty,
## Loadout.army_problem); each one's passive, traits and command skill work on
## the whole army, whatever group a unit is in or none.
## Units are led in groups of the player's own making: GeneralRules.MAX_GROUPS
## numbered groups, all there from the start and empty until units join, with
## any number of units each. Groups hold GroupUnits: squads and single
## vehicles in the soldier world (SoldierWorld), card units in the older unit
## simulation (Simulation). A unit not in any group sits in the idle slot:
## the generals' bonuses, but no plan, no formation bonus and nobody leading it.
## Units move between groups and the idle slot freely; one that just joined
## a group gets no formation bonus (and does not count towards one) for
## GeneralRules.SETTLE_SEC. New units start idle.
##
## Each group also has an order (GroupOrder, carried out by GroupLeader and
## SquadLeader) and battle plan (BattlePlan). A group member given an order
## of its own is taken over by the player (manual) until handed back; the
## group leaves it alone meanwhile. Reports (GroupReport) pile up here.
## Each general's command skill (CommandSkill) can be used once its cooldown
## is over; what it does is in GeneralSkills.

enum Setup {
	OK,
	## No general at all (Loadout asks for GeneralRules.GENERALS).
	NO_GENERALS,
	UNKNOWN_GENERAL,
	DUPLICATE_GENERAL,
}

const IDLE: int = -1

var side: int = GameMap.Side.PLAYER
var generals: Array[General] = []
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
## Of those, the ones told to stop or hold, and since when each of the others
## has had nothing left to do (Rejoin).
var staying: Dictionary[int, bool] = {}
var done_since: Dictionary[int, int] = {}
## Taken-over members go back to their group by themselves (Rejoin).
var auto_rejoin: bool = false
## Group members falling back to recover.
var falling_back: Dictionary[int, bool] = {}
## Newest last, at most GeneralRules.REPORTS_KEPT.
var reports: Array[GroupReport] = []
## Per group, its record over the match (results screen).
var records: Array[GroupRecord] = []
## Per group and GroupReport.Kind (group * KIND_COUNT + kind): tick of the
## last such report, and whether the condition held at the last check.
var report_ticks: PackedInt32Array = PackedInt32Array()
var report_state: PackedByteArray = PackedByteArray()
## General i's command skill: tick it can be used again, and tick its lasting
## effects (CommandSkill.effects) end.
var skill_ready_tick: PackedInt32Array = PackedInt32Array()
var skill_until_tick: PackedInt32Array = PackedInt32Array()
## Bonuses worked out so far (_kept_mods). Nobody writes to them.
var _mods_kept: Dictionary[Array, UnitMods] = {}


## Whether a side may start with these generals.
static func check(ids: Array[StringName], p_catalog: GeneralCatalog) -> Setup:
	if ids.is_empty():
		return Setup.NO_GENERALS
	for i: int in ids.size():
		var g: General = p_catalog.find(ids[i])
		if g == null:
			return Setup.UNKNOWN_GENERAL
		if ids.find(ids[i]) != i:
			return Setup.DUPLICATE_GENERAL
	return Setup.OK


## Null when check() refuses the line-up.
static func create(p_side: int, ids: Array[StringName], p_total_cap: int, p_catalog: GeneralCatalog) -> Army:
	if check(ids, p_catalog) != Setup.OK:
		return null
	var a: Army = Army.new()
	a.side = p_side
	a.total_cap = p_total_cap
	for id: StringName in ids:
		a.generals.append(p_catalog.find(id))
		a.skill_ready_tick.append(0)
		a.skill_until_tick.append(0)
	for g: int in GeneralRules.MAX_GROUPS:
		a.orders.append(GroupOrder.make(GroupOrder.Kind.STANDBY, GroupOrder.NO_CELL, 0))
		a.plans.append(BattlePlan.Plan.NONE)
		a.plan_ticks.append(-GeneralRules.PLAN_TRANSITION_TICKS)
		a.records.append(GroupRecord.new())
		for k: int in GroupReport.KIND_COUNT:
			a.report_ticks.append(-GeneralRules.REPORT_COOLDOWN_TICKS)
			a.report_state.append(0)
	return a


## What the player calls group `g`: "第 3 組".
static func group_name(g: int) -> String:
	return "第 %d 組" % (g + 1)


## A line-up for a side with no 編成 screen yet: the catalog's first general
## of each specialty, then the next ones in catalog order, up to GENERALS.
static func default_lineup(p_catalog: GeneralCatalog) -> Array[StringName]:
	var all: Array[StringName] = p_catalog.ids()
	var out: Array[StringName] = []
	var seen: Dictionary[int, bool] = {}
	for id: StringName in all:
		var spec: int = p_catalog.find(id).specialty
		if not seen.has(spec) and out.size() < GeneralRules.GENERALS:
			seen[spec] = true
			out.append(id)
	for id: StringName in all:
		if out.size() >= GeneralRules.GENERALS:
			break
		if not out.has(id):
			out.append(id)
	return out


func group_count() -> int:
	return GeneralRules.MAX_GROUPS


## Total of `stat` from every general for a unit of `type`.
func bonus(stat: UnitMods.Stat, type: UnitType) -> float:
	var sum: float = 0.0
	for gen: General in generals:
		sum += gen.bonus(stat, type)
	return sum


## Weight a unit of `type` counts for: its card's, plus any the generals add
## (buildings and the like weigh nothing, whoever leads).
func weight_of(type: UnitType) -> int:
	return maxi(0, type.weight + roundi(bonus(UnitMods.Stat.WEIGHT, type))) if type.weight > 0 else type.weight


## Supply the generals add to every deploy order and buff card (手續繁多).
func card_cost_delta() -> int:
	var sum: int = 0
	for gen: General in generals:
		sum += gen.card_cost_delta()
	return sum


## Group of unit `id`, IDLE when it is in none.
func group(id: int) -> int:
	return group_of.get(id, IDLE)


## Joined its group at least SETTLE_TICKS ago (false while idle).
func is_settled(id: int, tick: int) -> bool:
	return group_of.has(id) and tick - joined_tick[id] >= GeneralRules.SETTLE_TICKS


func unit_weight(u: GroupUnit) -> int:
	var w: int = u.base_weight()
	return maxi(0, w + roundi(bonus(UnitMods.Stat.WEIGHT, u.type))) if w > 0 and u.carries_extra_weight() else w


## Live units of this side that can be put in groups.
func eligible(u: GroupUnit) -> bool:
	return u != null and u.side == side and u.can_join_group()


func members(g: int, units: Array[GroupUnit]) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for u: GroupUnit in units:
		if u.side == side and group_of.get(u.id, IDLE) == g and u.can_join_group():
			out.append(u)
	return out


## members() of every group at once, group i's in entry i: for whoever asks
## about all of them (each entry can stand in for `units` in the calls here
## that are about that group).
func by_group(units: Array[GroupUnit]) -> Array[Array]:
	var out: Array[Array] = []
	for g: int in group_count():
		var none: Array[GroupUnit] = []
		out.append(none)
	for u: GroupUnit in units:
		var g: int = group_of.get(u.id, IDLE) if u.side == side else IDLE
		if g != IDLE and u.can_join_group():
			out[g].append(u)
	return out


## Cards of group `g` on the field (a section's vehicles count once).
func card_count(g: int, units: Array[GroupUnit]) -> int:
	var keys: Dictionary[int, bool] = {}
	for u: GroupUnit in members(g, units):
		keys[u.section_key()] = true
	return keys.size()


## Nobody is in group `g`.
func is_empty(g: int, units: Array[GroupUnit]) -> bool:
	for u: GroupUnit in units:
		if u.side == side and group_of.get(u.id, IDLE) == g and u.can_join_group():
			return false
	return true


func group_weight(g: int, units: Array[GroupUnit]) -> int:
	var w: int = 0
	for u: GroupUnit in members(g, units):
		w += unit_weight(u)
	return w


## Weight of this side's units on the field, the generals' extras included.
func field_weight(units: Array[GroupUnit]) -> int:
	var w: int = 0
	for u: GroupUnit in units:
		if u.side == side and u.is_alive():
			w += unit_weight(u)
	return w


## Whether `u` may move to group `g` (or IDLE); groups hold any number.
func can_assign(u: GroupUnit, g: int) -> bool:
	return eligible(u) and (g == IDLE or valid_group(g))


## Moves `u` to group `g` (or IDLE) on `tick`; false when not allowed.
## Moving to the group it is already in changes nothing.
func assign(u: GroupUnit, g: int, tick: int) -> bool:
	if not can_assign(u, g):
		return false
	if g == group(u.id):
		return true
	if g == IDLE:
		group_of.erase(u.id)
		joined_tick.erase(u.id)
	else:
		group_of[u.id] = g
		joined_tick[u.id] = tick
		records[g].used = true
	# A unit moved to another group starts under that group's orders.
	release(u.id)
	falling_back.erase(u.id)
	return true


func valid_group(g: int) -> bool:
	return g >= 0 and g < group_count()


func valid_general(i: int) -> bool:
	return i >= 0 and i < generals.size()


## A new group starts under number `g`: what the last one there was told no
## longer counts.
func clear_group(g: int, tick: int) -> void:
	orders[g] = GroupOrder.make(GroupOrder.Kind.STANDBY, GroupOrder.NO_CELL, tick)
	plans[g] = BattlePlan.Plan.NONE
	plan_ticks[g] = tick - GeneralRules.PLAN_TRANSITION_TICKS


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


## Seconds until general `i`'s command skill can be used again (0: ready).
func skill_cooldown_left(i: int, tick: int) -> float:
	return maxf(0.0, float(skill_ready_tick[i] - tick) / Simulation.TICK_RATE)


## General `i`'s command skill is running (only skills that last).
func skill_active(i: int, tick: int) -> bool:
	return tick < skill_until_tick[i]


## Starts general `i`'s command skill and its cooldown; false (nothing
## changed) while it cools down.
func start_skill(i: int, tick: int) -> bool:
	if not valid_general(i) or tick < skill_ready_tick[i]:
		return false
	var gen: General = generals[i]
	skill_ready_tick[i] = tick + roundi(gen.skill_cooldown_sec() * Simulation.TICK_RATE)
	skill_until_tick[i] = tick + roundi(gen.skill.duration_sec * Simulation.TICK_RATE)
	return true


## Unit `id` got an order of its own: if it is in a group, the player has it.
func take_over(id: int) -> void:
	if group_of.has(id):
		manual[id] = true
		staying.erase(id)
		done_since.erase(id)
		falling_back.erase(id)


## Unit `id`, taken over, was told to stay where it is.
func stay(id: int) -> void:
	if manual.has(id):
		staying[id] = true


## Hands unit `id` back to its group (H, Rejoin).
func release(id: int) -> void:
	manual.erase(id)
	staying.erase(id)
	done_since.erase(id)


func is_manual(id: int) -> bool:
	return manual.has(id)


## In a group and following its orders.
func under_orders(id: int) -> bool:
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


## Bonuses on `u`: every general's passive, traits and running skill, its
## group's plan, and the group's formation bonuses once it has settled.
func mods_for(u: GroupUnit, units: Array[GroupUnit], tick: int) -> UnitMods:
	var active: Array[FormationBonus.Kind] = []
	if group(u.id) != IDLE:
		active = formations(group(u.id), units, tick)
	return _mods(u, active, tick)


func _mods(u: GroupUnit, active: Array[FormationBonus.Kind], tick: int) -> UnitMods:
	var m: UnitMods = UnitMods.new()
	for i: int in generals.size():
		var gen: General = generals[i]
		gen.apply(m, u.type)
		if skill_active(i, tick):
			for e: GeneralEffect in gen.skill.effects:
				e.apply(m, u.type)
			if gen.skill.id == GeneralSkills.DECRYPT:
				m.add(UnitMods.Stat.VISION, gen.bonus(UnitMods.Stat.DECRYPT_SELF_VISION, u.type))
	var g: int = group(u.id)
	if g == IDLE:
		return m
	for e: GeneralEffect in BattlePlan.effects(active_plan(g, tick)):
		e.apply(m, u.type)
	if is_settled(u.id, tick):
		for k: FormationBonus.Kind in active:
			for e: GeneralEffect in FormationBonus.effects(k):
				e.apply(m, u.type)
	return m


## Sets `mods` on every unit of this side and forgets units that are gone.
## One pass counts the settled roles of each group; members of a group then
## share one UnitMods per (armour or not, settled or not), since that is all
## the bonuses depend on, and so do the idle units. Buildings and supply
## trucks share an empty one. Nobody writes to a unit's `mods`, so sharing is
## safe.
func refresh(units: Array[GroupUnit], tick: int) -> void:
	var alive: Dictionary[int, bool] = {}
	# This side's, and which of them can be in a group.
	var mine: Array[GroupUnit] = []
	var joins: PackedByteArray = PackedByteArray()
	for u: GroupUnit in units:
		if u.side == side:
			mine.append(u)
			joins.append(1 if u.can_join_group() else 0)
			if joins[joins.size() - 1] == 1 or u.is_alive():
				alive[u.id] = true
	for id: int in group_of.keys():
		if not alive.has(id):
			group_of.erase(id)
			joined_tick.erase(id)
	for d: Dictionary in [manual, staying, done_since, falling_back]:
		for id: int in d.keys():
			if not group_of.has(id):
				d.erase(id)
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(group_count() * FormationBonus.ROLE_COUNT)
	for k: int in mine.size():
		var u: GroupUnit = mine[k]
		if joins[k] == 1 and is_settled(u.id, tick):
			counts[group_of[u.id] * FormationBonus.ROLE_COUNT + FormationBonus.role_of(u.type)] += 1
	var active: Array = []
	for g: int in group_count():
		var list: Array[FormationBonus.Kind] = FormationBonus.active(
			counts.slice(g * FormationBonus.ROLE_COUNT, (g + 1) * FormationBonus.ROLE_COUNT))
		active.append(list)
	var shared: Dictionary[int, UnitMods] = {}
	var empty: UnitMods = UnitMods.new()
	for k: int in mine.size():
		var u: GroupUnit = mine[k]
		var g: int = group_of.get(u.id, IDLE)
		if joins[k] == 0:
			u.set_mods(empty)
			continue
		var armor: bool = u.type.kind == UnitType.Kind.ARMOR
		var settled: bool = is_settled(u.id, tick)
		var key: int = g * 4 + (2 if armor else 0) + (1 if settled else 0)
		var m: UnitMods = shared.get(key)
		if m == null:
			var list: Array[FormationBonus.Kind] = []
			if g != IDLE:
				list.assign(active[g])
			m = _kept_mods(u, armor, settled, list, tick)
			shared[key] = m
		if u.mods != m:
			u.set_mods(m)


## _mods, kept from tick to tick for as long as what it depends on stays the
## same (armour or not, the skills running, the plan, the formations).
func _kept_mods(u: GroupUnit, armor: bool, settled: bool, active: Array[FormationBonus.Kind], tick: int) -> UnitMods:
	var skills: int = 0
	for i: int in generals.size():
		if skill_active(i, tick):
			skills |= 1 << i
	var g: int = group(u.id)
	var key: Array = [armor, skills, active_plan(g, tick) if g != IDLE else -1, active.duplicate() if settled else []]
	if not _mods_kept.has(key):
		_mods_kept[key] = _mods(u, active, tick)
	return _mods_kept[key]


func hash_parts() -> Array:
	var parts: Array = [generals.map(func(g: General) -> StringName: return g.id), group_of, joined_tick, plans, plan_ticks, manual, staying, done_since, falling_back, report_ticks, report_state, reports.size(),
		skill_ready_tick, skill_until_tick]
	for o: GroupOrder in orders:
		parts.append_array(o.hash_parts())
	return parts
