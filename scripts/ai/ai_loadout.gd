class_name AiLoadout
extends RefCounted
## The AI's 編成 (docs/core_redesign.md sections 2 and 8): its generals, the unit types of its deploy orders and a deck of skill cards,
## picked like a player would on the 編成 screen.
##
## The line-up is one general of each specialty; which one comes from the
## seed, so matches differ but replay. Difficulty does not change the 編成
## (section 8: only reactions and layout differ).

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
## Every group's job has something to field: infantry and a mortar for the
## foot and recon groups, a carrier and tanks for the armour, and always
## something against tanks.
const ROSTER: Dictionary[StringName, Array] = {
	&"deploy_light": [[&"infantry"], [&"apc"], [&"sf_recon", &"scout_car"], [&"bazooka", &"mech_infantry"]],
	&"deploy_medium": [[&"javelin"], [&"mortar"], [&"light_tank", &"ifv"], [&"tank_destroyer", &"spg", &"thermobaric"]],
}


## A legal 編成 for a map with `deck_size` cards.
static func make(catalog: GeneralCatalog, deck_size: int, seed_value: int) -> Loadout:
	var rng: SimRng = SimRng.new(seed_value * 4099 + 31)
	var l: Loadout = Loadout.new()
	for spec: int in General.Specialty.size():
		var pool: Array[StringName] = catalog.ids().filter(func(id: StringName) -> bool: return catalog.find(id).specialty == spec)
		if not pool.is_empty():
			l.generals.append(pool[rng.next_int(pool.size())])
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
