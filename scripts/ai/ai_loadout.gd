class_name AiLoadout
extends RefCounted
## The AI's 編成 (docs/core_redesign.md sections 2 and 8): the generals it
## starts with, the unit types of its deploy orders and a deck of skill cards,
## picked like a player would on the 編成 screen.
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
## seed, so matches show different skills; then DECK_REST until it is full.
## Only cards the AI knows how to play (AiPlayer).
const DECK_PICKS: Array[StringName] = [
	&"line_barrage", &"artillery", &"fire_suppression", &"field_mend", &"emergency_withdraw", &"airborne_reinforce",
]
const DECK_CHOICES: Array[Array] = [
	[&"precision_missile", &"barrage"],
	[&"addon_armor", &"field_repair", &"aps", &"armored_assault"],
]
const DECK_REST: Array[StringName] = [&"supply_convoy", &"barrage", &"precision_missile", &"addon_armor"]
## Unit types it brings for each deploy order: one of each row, by the seed.
## Every general has something of his to field: infantry and a mortar for
## the foot and recon generals, a carrier and tanks for the armour, and
## always something against tanks.
const ROSTER: Dictionary[StringName, Array] = {
	&"deploy_light": [[&"infantry"], [&"apc"], [&"sf_recon", &"scout_car"], [&"bazooka", &"mech_infantry"]],
	&"deploy_medium": [[&"javelin"], [&"mortar"], [&"light_tank", &"ifv"], [&"tank_destroyer", &"spg", &"thermobaric"]],
}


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
	l.roster = roster(rng)
	return l


## One legal set of unit types (heavy: there are only four).
static func roster(rng: SimRng) -> Dictionary[StringName, Array]:
	var out: Dictionary[StringName, Array] = {}
	for order: StringName in ROSTER:
		out[order] = ROSTER[order].map(func(row: Array) -> StringName: return row[rng.next_int(row.size())])
	return DeployOrder.mended_roster(out)


static func deck(size: int, rng: SimRng) -> Array[StringName]:
	var picks: Array[StringName] = DECK_PICKS.duplicate()
	for row: Array in DECK_CHOICES:
		picks.append(row[rng.next_int(row.size())])
	return DeckStore._fill(picks + DECK_REST, size)
