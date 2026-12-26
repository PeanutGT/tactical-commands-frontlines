class_name AiGroups
extends RefCounted
## The groups the AI keeps its army in, made the way a player makes his: it
## uses the first `count` of the side's groups, each with the job
## BattleSetup.GROUP_JOBS has for that number (AiPlayer.role_of). Once they
## hold CARDS_PER_GROUP units each on average it makes another, which takes
## over some of the others' units, so a growing army splits into more groups
## instead of bigger ones. Sees nothing but its own army; acts through
## commands only.

## Units on the field per group at which one more is made (starting value).
const CARDS_PER_GROUP: int = 4

var ai: AiPlayer
## Groups it uses now.
var count: int = BattleSetup.START_GROUPS


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Once a second, before cards are played. Units in `reserved` are not handed
## to a new group.
func think(reserved: Dictionary[int, bool]) -> void:
	var a: Army = ai.sim.armies[ai.side]
	if a == null or not wants(a):
		return
	count += 1
	_hand_over(a, count - 1, reserved)


## Enough units per group for one more.
func wants(a: Army) -> bool:
	if count >= a.group_count():
		return false
	var units: Array[GroupUnit] = ai.sim.group_units()
	var cards: int = 0
	for g: int in count:
		cards += a.card_count(g, units)
	return cards >= CARDS_PER_GROUP * count


## Moves units to the new group `g` until it has an even share: from groups
## with more than that, those who suit its job best first. A
## section's vehicles go together.
func _hand_over(a: Army, g: int, reserved: Dictionary[int, bool]) -> void:
	var units: Array[GroupUnit] = ai.sim.group_units()
	var counts: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for other: int in count:
		counts.append(a.card_count(other, units))
		total += counts[other]
	var share: int = total / count
	var cards: Dictionary[int, PackedInt32Array] = {}
	var options: Array[Array] = []  # [gain, key, group]
	for u: GroupUnit in units:
		var from: int = a.group(u.id)
		if not a.eligible(u) or from == Army.IDLE or from == g or from >= count or reserved.has(u.id):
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
