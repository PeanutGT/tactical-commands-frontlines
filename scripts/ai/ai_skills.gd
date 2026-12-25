class_name AiSkills
extends RefCounted
## The AI's skill cards (docs/core_redesign.md sections 7 and 8), used when
## the situation calls for them and only through commands, so the 15 s
## switch and each card's cooldown hold for it as for the player:
## - 緊急撤退 for a group mostly cut off from supply with enemies near it;
## - 線狀砲擊 on a seen cluster of enemies (only what its side sees now);
## - 空降增援 ahead of the front when weight and supply allow.
## The wanted card is made active first (SKILL_PICK) and fired once the switch
## is over. While a wanted card waits only for supply, the AI holds its hand
## cards back (saving()). Difficulty sets how often it looks, how big a
## cluster it shells and whether it drops paratroopers (AiPlayer).

## Enemies within this of a cut-off group make it worth pulling out (cells).
const WITHDRAW_ENEMY_CELLS: float = 10.0
## Enemies within this of the cluster's middle count for the barrage (cells).
const CLUSTER_CELLS: float = 5.0
## Paratroopers land at most this far ahead of the front point (cells).
const AIRBORNE_AHEAD_CELLS: float = 8.0

var ai: AiPlayer
## Last think's wish: [skill id, cell, group]; [] for none.
var want: Array = []


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Picks or fires a skill card when due. Returns the supply to keep back
## from the hand cards for the card it wants (0 for none).
func think() -> float:
	var sim: Simulation = ai.sim
	var s: SideState = sim.sides[ai.side]
	if s.skills.is_empty():
		return 0.0
	if sim.tick % ai.skill_every_ticks() != 0:
		return _keep()
	want = wanted()
	if s.active_skill < 0:
		# The first pick takes effect at once: the wanted card, else the barrage.
		var first: int = s.skills.find(&"line_barrage") if want.is_empty() else s.skills.find(want[0])
		ai.send(SimCommand.pick_skill(ai.side, maxi(first, 0)))
		return _keep()
	if want.is_empty():
		return 0.0
	var slot: int = s.skills.find(want[0])
	if slot != s.active_skill:
		if s.skill_switch <= 0:
			ai.send(SimCommand.pick_skill(ai.side, slot))
		return _keep()
	if SkillPlay.can_use(sim, ai.side, want[1], want[2]) == SkillPlay.Use.OK:
		ai.send(SimCommand.use_skill(ai.side, want[1], want[2]))
		want = []
		return 0.0
	return _keep()


## What to fire now, most pressing first: [id, cell, group], [] for nothing.
## A card cooling down is no wish.
func wanted() -> Array:
	var sim: Simulation = ai.sim
	var s: SideState = sim.sides[ai.side]
	var enemies: Array[Vector2] = ai.enemy_spots()
	var none: Vector2i = Vector2i(-1, -1)
	if _ready(s, &"emergency_withdraw"):
		var g: int = _cut_off_group(enemies)
		if g >= 0:
			return [&"emergency_withdraw", none, g]
	if _ready(s, &"line_barrage"):
		var c: Vector2 = cluster_spot(ai.shell_spots(), ai.cluster_min())
		if c.x >= 0.0:
			return [&"line_barrage", Vector2i(c.floor()), -1]
	if _ready(s, &"airborne_reinforce") and ai.drops_paratroopers():
		var cell: Vector2i = _drop_cell()
		if cell.x >= 0:
			return [&"airborne_reinforce", cell, -1]
	return []


func _ready(s: SideState, id: StringName) -> bool:
	var slot: int = s.skills.find(id)
	return slot >= 0 and s.skill_cooldowns[slot] <= 0


## Supply the wanted card costs: hand cards may only spend what is above it.
func _keep() -> float:
	return 0.0 if want.is_empty() else float(SkillCard.cost(want[0]))


## A group with CUT_SHARE of its members out of supply and a seen enemy near
## its middle; -1 for none.
func _cut_off_group(enemies: Array[Vector2]) -> int:
	var a: Army = ai.sim.armies[ai.side]
	if a == null:
		return -1
	for g: int in a.group_count():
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
	var w: int = UnitType.of(SkillPlay.AIRBORNE_UNIT).weight * SkillPlay.AIRBORNE_SQUADS
	if sim.committed_weight(ai.side) + w > sim.map.config.weight_cap:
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
