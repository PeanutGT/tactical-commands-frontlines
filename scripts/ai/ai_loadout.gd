class_name AiLoadout
extends RefCounted
## The AI's 編成 (docs/core_redesign.md sections 2 and 8): the generals it
## starts with, an 8-card deck and three skill cards, picked like a player would on the 編成 screen.
##
## The line-up is the first of SLOTS, one general per role (AiPlayer.Role): an
## armour general leads the assault, a guerrilla general holds the front, a
## recon general screens ahead with the guns. AiRecruit takes on the rest
## during the battle: a second armour general, a logistics general who keeps
## the rear and builds, then round again. Which general of each specialty comes
## from the seed, so matches differ but replay. Difficulty does not change
## the 編成 (section 8: only reactions and layout differ).

## Group order and the specialty each group's general has.
const SLOTS: Array[General.Specialty] = [
	General.Specialty.ARMOR, General.Specialty.GUERRILLA, General.Specialty.RECON,
	General.Specialty.ARMOR, General.Specialty.LOGISTICS,
]
## Every deck has these; then one card of each row of DECK_CHOICES, by the
## seed, so matches show different support; then DECK_REST until it is full.
## Only cards the AI knows how to play (AiPlayer).
const DECK_PICKS: Array[StringName] = [
	&"deploy_light", &"deploy_light", &"deploy_medium", &"deploy_medium", &"deploy_heavy", &"artillery",
]
const DECK_CHOICES: Array[Array] = [
	[&"fire_suppression", &"field_mend"],
]
const DECK_REST: Array[StringName] = [
	&"deploy_heavy", &"fire_suppression", &"forced_march", &"deploy_light",
]


## A legal 編成 for a map with `deck_size` cards.
static func make(catalog: GeneralCatalog, deck_size: int, seed_value: int) -> Loadout:
	var rng: SimRng = SimRng.new(seed_value * 4099 + 31)
	var l: Loadout = Loadout.new()
	for spec: General.Specialty in SLOTS.slice(0, GeneralRules.START_GENERALS):
		var pool: Array[StringName] = []
		for id: StringName in catalog.ids():
			if catalog.find(id).specialty == spec and not l.generals.has(id):
				pool.append(id)
		if not pool.is_empty():
			l.generals.append(pool[rng.next_int(pool.size())])
	if l.generals.size() != GeneralRules.START_GENERALS:
		l.generals = Army.default_lineup(catalog)
	l.deck = deck(deck_size, rng)
	l.skills = SkillCard.ready_ids().slice(0, SkillCard.SKILLS_PER_SIDE)
	return l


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
