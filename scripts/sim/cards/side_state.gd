class_name SideState
extends RefCounted
## One side's supply and card cycle (sections 6 and 7). A card is in exactly
## one place: the draw pile, a hand slot, cooling down after being played (a
## unit card), on the field (a supply truck), or in a running support effect
## (Simulation.effects).

## Hand slot with no card in it.
const EMPTY: StringName = &""

var supply: float = 0.0
## Draw pile, top first.
var deck: Array[StringName] = []
## Fixed slots; a played card's slot is refilled from the top of the deck.
var hand: Array[StringName] = []
## Cards waiting to go back to the bottom of the deck: [card id, ticks left].
var cooldowns: Array = []
## Skill cards picked on the 編成 screen (SkillCard ids), kept outside the
## hand; slot i is F5+i.
var skills: Array[StringName] = []
## Skill slot active now, -1 before the first pick.
var active_skill: int = -1
## Ticks until the active skill may fire after a switch (also blocks the
## next switch).
var skill_switch: int = 0
## Per skill slot: ticks until it may fire again.
var skill_cooldowns: PackedInt32Array = PackedInt32Array()


## Takes the skill cards picked on the 編成 screen; none active yet.
func set_skills(ids: Array[StringName]) -> void:
	skills = ids.duplicate()
	active_skill = -1
	skill_switch = 0
	skill_cooldowns = PackedInt32Array()
	skill_cooldowns.resize(skills.size())


## Makes skill slot `slot` the active one: the first pick is at once, a
## switch takes `switch_ticks` (and none may start while one runs). False
## when nothing changed.
func pick_skill(slot: int, switch_ticks: int) -> bool:
	if slot < 0 or slot >= skills.size() or slot == active_skill or skill_switch > 0:
		return false
	skill_switch = 0 if active_skill < 0 else switch_ticks
	active_skill = slot
	return true


## Active skill card id, &"" for none.
func active_skill_id() -> StringName:
	return skills[active_skill] if active_skill >= 0 and active_skill < skills.size() else &""


func tick_skills() -> void:
	if skill_switch > 0:
		skill_switch -= 1
	for i: int in skill_cooldowns.size():
		if skill_cooldowns[i] > 0:
			skill_cooldowns[i] -= 1


## Shuffles `cards` with `rng` and deals the hand.
func setup(cards: Array[StringName], hand_size: int, start_supply: float, rng: SimRng) -> void:
	deck = cards.duplicate()
	for i: int in range(deck.size() - 1, 0, -1):
		var j: int = rng.next_int(i + 1)
		var tmp: StringName = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	hand = []
	hand.resize(hand_size)
	hand.fill(EMPTY)
	supply = start_supply
	refill()


## Fills empty hand slots from the top of the deck, left to right.
func refill() -> void:
	for i: int in hand.size():
		if hand[i] == EMPTY and not deck.is_empty():
			hand[i] = deck.pop_front()


## Takes the card out of hand slot `slot` and draws a replacement.
func play(slot: int) -> StringName:
	var id: StringName = hand[slot]
	hand[slot] = EMPTY
	refill()
	return id


## Puts a card at the bottom of the deck, straight into an empty hand slot
## when the deck had run dry.
func return_card(id: StringName) -> void:
	deck.append(id)
	refill()


func start_cooldown(id: StringName, ticks: int) -> void:
	if ticks <= 0:
		return_card(id)
	else:
		cooldowns.append([id, ticks])


## Counts cooldowns down one tick; returns finished cards to the deck in the
## order they started cooling.
func tick_cooldowns() -> void:
	var still: Array = []
	for c: Array in cooldowns:
		c[1] -= 1
		if c[1] <= 0:
			return_card(c[0])
		else:
			still.append(c)
	cooldowns = still


## Adds `amount`, which upkeep can make negative; stays within 0 and `cap`.
func gain(amount: float, cap: float) -> void:
	supply = clampf(supply + amount, 0.0, cap)
