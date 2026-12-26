class_name AiRecruit
extends RefCounted
## The AI takes on more generals during the battle, as a player can
## (Simulation.can_recruit): once its generals lead CARDS_PER_GENERAL units
## each on average it saves up for another, and the new one takes over some
## of the others' units, so its army splits into more groups instead of
## bigger ones. Sees nothing but its own army; acts through commands only.

## Units on the field per general at which one more is wanted (starting value).
const CARDS_PER_GENERAL: int = 4
## Leaves this long for a sent recruit command to be carried out.
const RETRY_TICKS: int = 5 * Simulation.TICK_RATE

var ai: AiPlayer
var _seed: int = 0
var _asked_tick: int = -RETRY_TICKS
## Groups seen so far (-1: not looked yet).
var _known: int = -1


func _init(p_ai: AiPlayer, seed_value: int) -> void:
	ai = p_ai
	_seed = seed_value


## Once a second, before cards are played. Returns the supply to keep back:
## the price of a general while one is wanted, else 0. Units in `reserved`
## are not handed to a new general.
func think(reserved: Dictionary[int, bool]) -> float:
	var a: Army = ai.sim.armies[ai.side]
	if a == null:
		return 0.0
	if _known >= 0 and a.group_count() > _known:
		for g: int in range(_known, a.group_count()):
			_hand_over(a, g, reserved)
	_known = a.group_count()
	if ai.sim.tick - _asked_tick < RETRY_TICKS or not wants(a) or _hq_threatened():
		return 0.0
	var id: StringName = pick(a)
	if not ai.sim.can_recruit(ai.side, id):
		return float(GeneralRules.RECRUIT_COST)
	_asked_tick = ai.sim.tick
	ai.send(SimCommand.recruit(ai.side, id))
	return float(GeneralRules.RECRUIT_COST)


## Enough units per general, and income left to keep more of them.
func wants(a: Army) -> bool:
	if ai.sim.map.config.supply_cap < GeneralRules.RECRUIT_COST or AiUpkeep.net(ai.sim, ai.side) < AiUpkeep.RECRUIT_NET:
		return false
	var units: Array[GroupUnit] = ai.sim.group_units()
	var cards: int = 0
	for g: int in a.group_count():
		cards += a.card_count(g, units)
	return cards >= CARDS_PER_GENERAL * a.group_count()


## The next general: of the specialty AiLoadout.SLOTS has for the next group
## when one is free, else anybody; which one comes from the seed.
func pick(a: Army) -> StringName:
	var spec: General.Specialty = AiLoadout.SLOTS[a.group_count() % AiLoadout.SLOTS.size()]
	var free: Array[StringName] = a.recruits()
	var fitting: Array[StringName] = free.filter(func(id: StringName) -> bool: return a.catalog.find(id).specialty == spec)
	var pool: Array[StringName] = fitting if not fitting.is_empty() else free
	return pool[posmod(_seed + a.group_count(), pool.size())]


## An enemy seen near the HQ: no time to save.
func _hq_threatened() -> bool:
	var hq: SimUnit = ai.sim.hq[ai.side]
	if hq == null:
		return false
	var at: Vector2 = ai.cells_of(hq)
	return ai.enemy_spots().any(func(p: Vector2) -> bool: return p.distance_to(at) <= AiPlayer.THREAT_CELLS)


## Moves units to the new group `g` until it has an even share: from groups
## with more than that, those who suit the new general best first. A
## section's vehicles go together.
func _hand_over(a: Army, g: int, reserved: Dictionary[int, bool]) -> void:
	var units: Array[GroupUnit] = ai.sim.group_units()
	var counts: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for other: int in a.group_count():
		counts.append(a.card_count(other, units))
		total += counts[other]
	var share: int = total / a.group_count()
	var cards: Dictionary[int, PackedInt32Array] = {}
	var options: Array[Array] = []  # [gain, key, group]
	for u: GroupUnit in units:
		var from: int = a.group(u.id)
		if not a.eligible(u) or from == Army.IDLE or from == g or reserved.has(u.id):
			continue
		var key: int = u.section_key()
		if not cards.has(key):
			cards[key] = PackedInt32Array()
			options.append([ai.generals.type_fit(g, u.type) - ai.generals.type_fit(from, u.type), key, from])
		cards[key].append(u.id)
	options.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var ids: PackedInt32Array = PackedInt32Array()
	for o: Array in options:
		if counts[g] >= share:
			break
		if counts[o[2]] > share:
			counts[o[2]] -= 1
			counts[g] += 1
			ids.append_array(cards[o[1]])
	if not ids.is_empty():
		ai.send(SimCommand.assign(ai.side, ids, g))
