class_name AiGenerals
extends RefCounted
## How the AI leads its groups (docs/core_redesign.md sections 6 and 8): once
## a second it reads what its side may know (the battle index, which points it
## holds, enemies it sees now, its groups' reports), gives each group an order
## and a battle plan and uses its generals' command skills, through commands
## only.
##
## Each group has a job (AiPlayer.role_of):
## assault groups attack the next point (or flank a defended one, as the
## difficulty allows) and throw themselves at the HQ for the final push; the
## hold group defends the front point; the recon group screens ahead of it;
## the support group keeps another point; both stay at the one they have
## (_post_for) until it is lost or lies far behind the front. A point or the HQ under
## attack pulls the nearest group that is not assaulting back to it. Orders
## and plans are only sent when they change, and a plan is kept for at least
## PLAN_MIN_SEC, so groups are not jerked around.

## A new order for the same group waits this long after the last one,
## unless it answers a threat.
const ORDER_MIN_SEC: float = 8.0
## Targets closer than this to the last one count as the same (cells).
const SAME_TARGET_CELLS: float = 4.0
## A group on standby (an emergency withdrawal clears its order) gets its
## order again after this long, even if it is the same one.
const STANDBY_SEC: float = 20.0
## A plan is kept at least this long once chosen (section 8: not often).
const PLAN_MIN_SEC: float = 60.0
## A group with this share of its members out of supply is cut off.
const CUT_SHARE: float = 0.5
## A report counts as news for this long.
const REPORT_FRESH_SEC: float = 15.0
## A pinned assault group digs in where it is for this long.
const PINNED_HOLD_SEC: float = 20.0
## When sharing points out, each assault group already sent to one counts
## as this many cells further away.
const CROWD_CELLS: float = 20.0
## A holding group's post: how much a point's distance to the nearest target
## counts against its distance from the group, how much further a point
## another group has counts, and how much better a new one must be (cells).
const POST_REAR: float = 0.7
const POST_CROWD: float = 80.0
const POST_KEEP: float = 40.0
## The support group stands this far behind the front point, towards home
## (cells), when the side holds only one point.
const BEHIND_CELLS: float = 6.0

## An assault group this near its target (cells) charges it.
const CHARGE_CELLS: float = 14.0
## Share of its strength left below which the army gets supplies dropped.
const MEND_BELOW: float = 0.75
## With a seen enemy this near a group (cells) the ambush is laid.
const AMBUSH_CELLS: float = 16.0

var ai: AiPlayer
## Group -> [GroupOrder.Kind, target cell, tick sent].
var _given: Dictionary[int, Array] = {}
## Group -> tick its plan was last switched (absent: never).
var _plan_tick: Dictionary[int, int] = {}
## Group -> tick until which a pinned assault group holds where it is.
var _pinned_until: Dictionary[int, int] = {}
## Holding or support group -> the point it holds.
var _posts: Dictionary[int, Vector2] = {}


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Once a second: orders, then plans.
func think() -> void:
	var a: Army = ai.sim.armies[ai.side]
	if a == null:
		return
	var wants: Dictionary[int, Array] = desired_orders()
	for g: int in wants.keys():
		_give(g, wants[g])
	for g: int in ai.groups.count:
		_plan(g)
	use_skills()


## How well unit type `t` suits group `g`'s job, as a bonus to its score.
func type_fit(g: int, t: UnitType) -> float:
	var role: FormationBonus.Role = FormationBonus.role_of(t)
	match AiPlayer.role_of(g):
		AiPlayer.Role.ASSAULT:
			return 4.0 if role == FormationBonus.Role.ARMOR else (1.0 if role == FormationBonus.Role.INFANTRY else 0.0)
		AiPlayer.Role.HOLD:
			var anti_armor: bool = t.weapon != null and t.weapon.penetration >= 12
			return 3.0 if role == FormationBonus.Role.INFANTRY or anti_armor else 0.0
		AiPlayer.Role.RECON:
			return 4.0 if role == FormationBonus.Role.ARTILLERY or role == FormationBonus.Role.RECON else 0.0
		AiPlayer.Role.SUPPORT:
			return 3.0 if role == FormationBonus.Role.INFANTRY else 0.0
	return 0.0


## The command skills when they are worth it, each on the whole army: 突破 as
## an assault goes in (charging), 空投補給 once the army is worn down to
## MEND_BELOW, 伏擊 with an enemy seen near a group. 破譯 shows what the AI
## makes no use of.
func use_skills() -> void:
	var a: Army = ai.sim.armies[ai.side]
	for i: int in a.generals.size():
		if a.skill_cooldown_left(i, ai.sim.tick) > 0.0:
			continue
		var now: bool = false
		match a.generals[i].skill.id:
			GeneralSkills.BREAKTHROUGH:
				now = range(ai.groups.count).any(charging)
			GeneralSkills.AIRDROP:
				now = _is_worn(a)
			GeneralSkills.AMBUSH:
				now = range(ai.groups.count).any(_foe_near)
		if now:
			ai.send(SimCommand.general_skill(ai.side, i))


## The army's men and vehicles are down to MEND_BELOW of their strength.
func _is_worn(a: Army) -> bool:
	var sum: float = 0.0
	var full: float = 0.0
	for e: GroupUnit in ai.sim.group_units():
		if a.eligible(e):
			sum += e.base_weight() * e.strength()
			full += e.base_weight()
	return full > 0.0 and sum <= full * MEND_BELOW


## An enemy is seen within AMBUSH_CELLS of group `g`.
func _foe_near(g: int) -> bool:
	var at: Vector2 = centre(g)
	return at.x >= 0.0 and ai.enemy_spots().any(func(p: Vector2) -> bool: return p.distance_to(at) <= AMBUSH_CELLS)


## Group `g` is on an assault, within CHARGE_CELLS of its target and with the
## enemy seen there: time for 突破.
func charging(g: int) -> bool:
	var o: GroupOrder = ai.sim.armies[ai.side].orders[g]
	if o.kind != GroupOrder.Kind.ATTACK and o.kind != GroupOrder.Kind.FLANK:
		return false
	var at: Vector2 = centre(g)
	var goal: Vector2 = Vector2(o.target)
	return at.x >= 0.0 and at.distance_to(goal) <= CHARGE_CELLS \
		and ai.enemy_spots().any(func(p: Vector2) -> bool: return p.distance_to(goal) <= AiPlayer.THREAT_CELLS)


# --- Orders -------------------------------------------------------------------

## Group -> [GroupOrder.Kind, target cell, urgent] for every group with
## members following its orders.
func desired_orders() -> Dictionary[int, Array]:
	var out: Dictionary[int, Array] = {}
	var groups: Array[int] = []
	var centres: Dictionary[int, Vector2] = {}
	for g: int in ai.groups.count:
		var c: Vector2 = centre(g)
		if c.x >= 0.0:
			groups.append(g)
			centres[g] = c
	if groups.is_empty():
		return out
	var held: Array[Vector2] = ai.held_points_by_front()
	var push: bool = ai.pushes_for_hq()
	var enemy_hq: Vector2i = ai.enemy_hq_cell()
	var targets: Array[Vector2i] = ai.targets_or_hq()
	var taken: Dictionary[Vector2i, int] = {}
	if ai.plans_attacks and not ai.must_attack():
		# The groups on a strike have no other job.
		out = ai.strike.orders(groups, centres, targets)
		for g: int in out:
			groups.erase(g)
			_posts.erase(g)
	if ai.plans_attacks:
		var assault: Array[int] = []
		for g: int in groups:
			if _role(g) == AiPlayer.Role.ASSAULT:
				assault.append(g)
		out.merge(ai.commander.attack_orders(assault, centres, ([enemy_hq] as Array[Vector2i]) if push else targets))
		for g: int in assault:
			if _pinned(g):
				out[g] = [GroupOrder.Kind.DEFEND, Vector2i(centres[g].floor()), true]
	# Assault groups first: each takes the nearest target not yet taken.
	for g: int in groups:
		if _role(g) != AiPlayer.Role.ASSAULT or out.has(g):
			continue
		if push:
			out[g] = [GroupOrder.Kind.ATTACK, enemy_hq, false]
			continue
		if _pinned(g):
			out[g] = [GroupOrder.Kind.DEFEND, Vector2i(centres[g].floor()), true]
			continue
		var best: Vector2i = targets[0]
		var best_d: float = INF
		for t: Vector2i in targets:
			var d: float = ai.target_distance(centres[g], t) + CROWD_CELLS * taken.get(t, 0)
			if d < best_d:
				best_d = d
				best = t
		taken[best] = taken.get(best, 0) + 1
		out[g] = [GroupOrder.Kind.FLANK if ai.flanks(best) else GroupOrder.Kind.ATTACK, best, false]
	# Holding groups.
	for g: int in _posts.keys():
		if not centres.has(g):
			_posts.erase(g)
	for g: int in groups:
		if out.has(g):
			continue
		match _role(g):
			AiPlayer.Role.HOLD:
				out[g] = [GroupOrder.Kind.DEFEND, _post_for(g, centres[g], held, targets), false] if not held.is_empty() else [GroupOrder.Kind.ATTACK, targets[0], false]
			AiPlayer.Role.RECON:
				var open: Vector2i = ai.commander.point_for_recon(centres[g]) if ai.plans_attacks else Vector2i(-1, -1)
				if open.x >= 0:
					out[g] = [GroupOrder.Kind.ATTACK, open, false]
				elif held.is_empty():
					out[g] = [GroupOrder.Kind.SCREEN, targets[0], false]
				else:
					out[g] = [GroupOrder.Kind.SCREEN, ai.screen_cell(held[0], ai.commander.uncovered(held[0], targets) if ai.plans_attacks else targets), false]
			_:
				out[g] = [GroupOrder.Kind.DEFEND, _post_for(g, centres[g], held, targets) if held.size() >= 2 else _rear_cell(held), false]
	if ai.plans_attacks:
		var others: Array[int] = []
		for g: int in groups:
			if _role(g) != AiPlayer.Role.ASSAULT:
				others.append(g)
		out.merge(ai.commander.defend_orders(others, centres), true)
		return out
	# A place under attack pulls the nearest holding group back to it.
	if not push:
		var spare: Array[int] = []
		for g: int in groups:
			if _role(g) != AiPlayer.Role.ASSAULT:
				spare.append(g)
		for p: Vector2 in ai.threatened_places():
			var near: int = -1
			for g: int in spare:
				if near < 0 or centres[g].distance_squared_to(p) < centres[near].distance_squared_to(p):
					near = g
			if near < 0:
				break
			spare.erase(near)
			out[near] = [GroupOrder.Kind.DEFEND, Vector2i(p.floor()), true]
	return out


## Middle of group `g`'s members following its orders, (-1, -1) for none.
func centre(g: int) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	var n: int = 0
	var a: Army = ai.sim.armies[ai.side]
	for u: SimUnit in ai.sim.group_members(ai.side, g):
		if u.on_map() and a.under_orders(u.id) and not u.retreating:
			sum += Vector2(u.pos) / Simulation.SUBCELL
			n += 1
	for e: GroupUnit in ai.sim.world_members(ai.side, g):
		if a.under_orders(e.id) and not (e is Squad and (e as Squad).riding != null):
			sum += ai.sim.world_cells(e)
			n += 1
	return sum / float(n) if n > 0 else Vector2(-1, -1)


func _role(g: int) -> AiPlayer.Role:
	return AiPlayer.role_of(g)


## The point of `held` group `g` holds: near it, near the front and nobody
## else's. It stays there unless the point is lost or another is better by
## POST_KEEP: sent to whichever point was foremost, holding groups spent
## three quarters of their time walking across the map.
func _post_for(g: int, from: Vector2, held: Array[Vector2], targets: Array[Vector2i]) -> Vector2i:
	var best: Vector2 = held[0]
	var best_cost: float = INF
	for p: Vector2 in held:
		var front: float = INF
		for t: Vector2i in targets:
			front = minf(front, p.distance_to(Vector2(t)))
		var cost: float = from.distance_to(p) + front * POST_REAR
		for other: int in _posts:
			if other != g and _posts[other] == p:
				cost += POST_CROWD
		if _posts.get(g, Vector2.INF) == p:
			cost -= POST_KEEP
		if cost < best_cost:
			best = p
			best_cost = cost
	_posts[g] = best
	return Vector2i(best.floor())


## Where the support group stands when the side holds at most one point: a
## little behind it, or home.
func _rear_cell(held: Array[Vector2]) -> Vector2i:
	var home: Vector2 = ai.sim.home_centre(ai.side)
	if held.is_empty():
		return Vector2i(home.floor())
	var back: Vector2 = held[0] + (home - held[0]).normalized() * minf(BEHIND_CELLS, held[0].distance_to(home))
	return ai.clamp_cell(back)


## A fresh PINNED report for an assault group starts a short hold.
func _pinned(g: int) -> bool:
	var sim: Simulation = ai.sim
	if _pinned_until.get(g, -1) > sim.tick:
		return true
	if ai.has_fresh_report(g, GroupReport.Kind.PINNED, REPORT_FRESH_SEC):
		_pinned_until[g] = sim.tick + roundi(PINNED_HOLD_SEC * Simulation.TICK_RATE)
		return true
	return false


func _give(g: int, want: Array) -> void:
	var kind: int = want[0]
	var cell: Vector2i = want[1]
	var urgent: bool = want[2]
	if cell.x < 0:
		return
	var last: Array = _given.get(g, [])
	if not last.is_empty():
		# Once on its way round the side a group does not turn back to go
		# straight in: which it is depends on how many enemies are in sight.
		var round_side: bool = last[0] == GroupOrder.Kind.FLANK and kind == GroupOrder.Kind.ATTACK
		var same: bool = (last[0] == kind or round_side) and Vector2(last[1]).distance_to(Vector2(cell)) <= SAME_TARGET_CELLS
		var now: GroupOrder = ai.sim.armies[ai.side].orders[g]
		var cleared: bool = now.kind == GroupOrder.Kind.STANDBY \
			and ai.sim.tick - now.issued_tick >= roundi(STANDBY_SEC * Simulation.TICK_RATE)
		if same and not cleared:
			return
		if not urgent and ai.sim.tick - last[2] < roundi(ORDER_MIN_SEC * Simulation.TICK_RATE):
			return
	_given[g] = [kind, cell, ai.sim.tick]
	ai.send(SimCommand.group_order(ai.side, g, kind, cell))


# --- Plans --------------------------------------------------------------------

## The plan group `g` should be on now: its role's, except that a group cut
## off from supply goes for the supply plan, and an assault group told to
## hold digs in with the hold plan.
func desired_plan(g: int) -> BattlePlan.Plan:
	if cut_off_share(g) >= CUT_SHARE:
		return BattlePlan.Plan.SUPPLY
	var last: Array = _given.get(g, [])
	var defending: bool = not last.is_empty() and last[0] == GroupOrder.Kind.DEFEND
	if ai.strike.groups.has(g):
		return BattlePlan.Plan.ASSAULT
	match _role(g):
		AiPlayer.Role.ASSAULT:
			return BattlePlan.Plan.HOLD if defending else BattlePlan.Plan.ASSAULT
		AiPlayer.Role.HOLD:
			return BattlePlan.Plan.HOLD
		AiPlayer.Role.RECON:
			return BattlePlan.Plan.FLANK
	return BattlePlan.Plan.SUPPLY


## Share of group `g`'s members (on the map) standing out of supply.
func cut_off_share(g: int) -> float:
	var n: int = 0
	var cut: int = 0
	for u: SimUnit in ai.sim.group_members(ai.side, g):
		if not u.on_map():
			continue
		n += 1
		if not ai.sim.unit_supplied(u):
			cut += 1
	for e: GroupUnit in ai.sim.world_members(ai.side, g):
		n += 1
		if not ai.sim.world_supplied(e):
			cut += 1
	return float(cut) / float(n) if n > 0 else 0.0


func _plan(g: int) -> void:
	var sim: Simulation = ai.sim
	var a: Army = sim.armies[ai.side]
	if centre(g).x < 0.0:
		return
	var want: BattlePlan.Plan = desired_plan(g)
	if a.plans[g] == want:
		return
	if _plan_tick.has(g) and sim.tick - _plan_tick[g] < roundi(PLAN_MIN_SEC * Simulation.TICK_RATE):
		return
	_plan_tick[g] = sim.tick
	ai.send(SimCommand.set_plan(ai.side, g, want))
