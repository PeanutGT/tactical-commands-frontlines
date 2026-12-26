class_name AiSkills
extends RefCounted
## When the AI wants the three big skill cards (docs/core_redesign.md
## sections 7 and 8); AiPlayer plays them from its hand like any other card:
## - 緊急撤退 for a group mostly cut off from supply with enemies near it;
## - 線狀砲擊 on a seen cluster of enemies (only what its side sees now);
## - 空降增援 ahead of the front when the weight allows.
## Difficulty sets how big a cluster it shells and whether it drops
## paratroopers (AiPlayer).

## Enemies within this of a cut-off group make it worth pulling out (cells).
const WITHDRAW_ENEMY_CELLS: float = 10.0
## Enemies within this of the cluster's middle count for the barrage (cells).
const CLUSTER_CELLS: float = 5.0
## Paratroopers land at most this far ahead of the front point (cells).
const AIRBORNE_AHEAD_CELLS: float = 8.0

var ai: AiPlayer


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Where to play `card` now; (-1, -1) for nowhere.
func cell_for(card: StringName) -> Vector2i:
	match card:
		&"emergency_withdraw":
			return _member_cell(_cut_off_group(ai.enemy_spots()))
		&"line_barrage":
			var c: Vector2 = cluster_spot(ai.shell_spots(), ai.cluster_min())
			return Vector2i(c.floor()) if c.x >= 0.0 else Vector2i(-1, -1)
		&"airborne_reinforce":
			return _drop_cell() if ai.drops_paratroopers() else Vector2i(-1, -1)
	return Vector2i(-1, -1)


## A cell where one of group `g`'s units stands, so a card dropped there is
## for that group (SkillPlay.group_at).
func _member_cell(g: int) -> Vector2i:
	if g < 0:
		return Vector2i(-1, -1)
	var a: Army = ai.sim.armies[ai.side]
	for u: GroupUnit in ai.own_units():
		if a.group(u.id) == g:
			var at: Vector2i = (u as SimUnit).cell() if u is SimUnit else Vector2i(ai.sim.world_cells(u).floor())
			if SkillPlay.group_at(ai.sim, ai.side, at) == g:
				return at
	return Vector2i(-1, -1)


## A group with CUT_SHARE of its members out of supply and a seen enemy near
## its middle; -1 for none.
func _cut_off_group(enemies: Array[Vector2]) -> int:
	var a: Army = ai.sim.armies[ai.side]
	if a == null:
		return -1
	for g: int in ai.groups.count:
		if ai.generals.cut_off_share(g) < AiGenerals.CUT_SHARE:
			continue
		var c: Vector2 = ai.generals.centre(g)
		if c.x < 0.0:
			continue
		for e: Vector2 in enemies:
			if e.distance_to(c) <= WITHDRAW_ENEMY_CELLS:
				return g
	return -1


## cluster on enemy spots (cells): the spot with at least `n - 1` others
## within CLUSTER_CELLS (the most), (-1, -1) for none.
static func cluster_spot(spots: Array[Vector2], n: int) -> Vector2:
	var best: Vector2 = Vector2(-1, -1)
	var best_n: int = n - 1
	for i: int in spots.size():
		var k: int = 0
		for j: int in spots.size():
			if i != j and spots[i].distance_to(spots[j]) <= CLUSTER_CELLS:
				k += 1
		if k >= best_n and (best.x < 0.0 or k > best_n):
			best = spots[i]
			best_n = k
	return best


## A cell the side sees between its front point and the next point to take,
## as far ahead as it can see (up to AIRBORNE_AHEAD_CELLS); (-1, -1) when
## the drop would not fit under the weight cap or no such cell is in sight.
func _drop_cell() -> Vector2i:
	var sim: Simulation = ai.sim
	if sim.committed_weight(ai.side) + SkillPlay.airborne_weight() > sim.map.config.weight_cap:
		return Vector2i(-1, -1)
	var held: Array[Vector2] = ai.held_points_by_front()
	if held.is_empty():
		return Vector2i(-1, -1)
	var goal: Vector2 = Vector2(ai.targets_or_hq()[0])
	var dir: Vector2 = (goal - held[0]).normalized()
	var reach: float = minf(AIRBORNE_AHEAD_CELLS, held[0].distance_to(goal))
	var step: float = reach
	while step >= 1.0:
		var c: Vector2i = ai.clamp_cell(held[0] + dir * step)
		if sim.vision.cell_visible(ai.side, c) and SkillPlay.airborne_cells(sim, c).size() >= SkillPlay.AIRBORNE_SQUADS:
			return c
		step -= 1.0
	return Vector2i(-1, -1)
