class_name AiLoadout
extends RefCounted
## The AI's 編成 (docs/core_redesign.md sections 2 and 8): five generals,
## each group's weight cap, an 8-card
## deck and three skill cards, picked like a player would on the 編成 screen.
##
## The line-up is one general per role (AiPlayer.Role): two armour generals
## lead the assault groups, a guerrilla general holds the front,
## a recon general screens ahead with the guns, a logistics
## general keeps the rear and builds. Which general of each specialty comes
## from the seed, so matches differ but replay. Difficulty does not change
## the 編成 (section 8: only reactions and layout differ).

## Group order and the specialty each group's general has.
const SLOTS: Array[General.Specialty] = [
	General.Specialty.ARMOR, General.Specialty.GUERRILLA, General.Specialty.RECON,
	General.Specialty.ARMOR, General.Specialty.LOGISTICS,
]
## Share of the map's weight cap each group gets (same order); the main
## assault group gets the most. Starting values.
const CAP_SHARES: Array[float] = [0.3, 0.2, 0.15, 0.22, 0.13]
## Every deck has these; then one card of each row of DECK_CHOICES, by the
## seed, so matches show different works and support; then DECK_REST until it
## is full. Only cards the AI knows how to play (AiPlayer, AiObjects).
const DECK_PICKS: Array[StringName] = [
	&"deploy_light", &"deploy_light", &"deploy_medium", &"deploy_heavy", &"obj_camp", &"artillery",
]
const DECK_CHOICES: Array[Array] = [
	[&"obj_mg", &"obj_at_gun", &"obj_wire"],
	[&"fire_suppression", &"field_mend"],
]
const DECK_REST: Array[StringName] = [
	&"deploy_medium", &"deploy_heavy", &"obj_mg", &"fire_suppression", &"obj_at_gun", &"forced_march", &"deploy_light",
]


## A legal 編成 for a map with `deck_size` cards and `total_cap` weight.
static func make(catalog: GeneralCatalog, deck_size: int, total_cap: int, seed_value: int) -> Loadout:
	var rng: SimRng = SimRng.new(seed_value * 4099 + 31)
	var l: Loadout = Loadout.new()
	for spec: General.Specialty in SLOTS:
		var pool: Array[StringName] = []
		for id: StringName in catalog.ids():
			if catalog.find(id).specialty == spec and not l.generals.has(id):
				pool.append(id)
		if not pool.is_empty():
			l.generals.append(pool[rng.next_int(pool.size())])
	if l.generals.size() != GeneralRules.GENERALS_PER_SIDE:
		l.generals = Army.default_lineup(catalog)
	l.caps = caps(total_cap)
	l.deck = deck(deck_size, rng)
	l.skills = SkillCard.ready_ids().slice(0, SkillCard.SKILLS_PER_SIDE)
	return l


## CAP_SHARES of `total`, rounded down, the rest to the first group.
static func caps(total: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var sum: int = 0
	for s: float in CAP_SHARES:
		out.append(floori(total * s))
		sum += out[out.size() - 1]
	out[0] += total - sum
	return out


static func deck(size: int, rng: SimRng) -> Array[StringName]:
	var picks: Array[StringName] = DECK_PICKS.duplicate()
	for row: Array in DECK_CHOICES:
		picks.append(row[rng.next_int(row.size())])
	picks.append_array(DECK_REST)
	var out: Array[StringName] = []
	for id: StringName in picks + Card.pool():
		if out.size() >= size:
			break
		if out.count(id) < (Card.max_copies(id) if picks.has(id) else 1):
			out.append(id)
	return out if Card.validate_deck(out, size) == "" else DeckStore.ai_deck(size)
