class_name DeckStore
extends RefCounted
## Remembers the player's last 編成 (Loadout) between runs, and supplies a
## starter deck. Older saves held only the deck (PATH); it is still read when
## there is no loadout file yet. Saves with deploy orders in the deck keep
## their skill cards (mended()).

const PATH: String = "user://deck.json"
const LOADOUT_PATH: String = "user://loadout.json"
## Starter picks, used in order until the deck is full.
const STARTER: Array[StringName] = [
	&"field_mend", &"fire_suppression", &"forced_march", &"smoke", &"artillery", &"line_barrage",
	&"emergency_withdraw", &"supply_convoy", &"airborne_reinforce", &"drone_recon", &"precision_missile", &"field_repair",
]
## The AI's fallback picks: cards it knows how to play (AiPlayer).
const AI_PICKS: Array[StringName] = [
	&"line_barrage", &"artillery", &"barrage", &"fire_suppression", &"field_mend", &"emergency_withdraw",
	&"airborne_reinforce", &"precision_missile", &"supply_convoy", &"addon_armor", &"field_repair", &"aps",
]


## The saved deck when it is still legal for `size`, else a starter deck.
static func load_deck(size: int) -> Array[StringName]:
	var saved: Array[StringName] = []
	var f: FileAccess = FileAccess.open(PATH, FileAccess.READ)
	if f != null:
		var data: Variant = JSON.parse_string(f.get_as_text())
		if data is Array:
			for id: Variant in data:
				saved.append(StringName(str(id)))
	return mended(saved, size)


## The saved 編成 for a map with this deck size; each part
## that does not fit (another map, a changed roster) falls back as repaired()
## says.
static func load_loadout(deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var saved: Loadout = Loadout.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOADOUT_PATH)) \
			if FileAccess.file_exists(LOADOUT_PATH) else null
	if data is Dictionary:
		saved = Loadout.from_dict(data)
	else:
		saved.deck = load_deck(deck_size)
	return repaired(saved, deck_size, catalog)


static func save_loadout(l: Loadout) -> void:
	var f: FileAccess = FileAccess.open(LOADOUT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(l.to_dict()))


## `l` with each illegal part replaced: more generals than a side starts with
## (an older save) are cut to the first ones, any other wrong line-up is the
## default one; the unit types and the deck have what is not legal replaced.
static func repaired(l: Loadout, deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var out: Loadout = l.copy()
	out.generals = out.generals.slice(0, GeneralRules.START_GENERALS)
	if out.army_problem(catalog) != "":
		out.generals = Army.default_lineup(catalog)
	out.roster = DeployOrder.mended_roster(out.roster)
	out.deck = mended(out.deck, deck_size)
	return out


## The skill cards of `deck` (each once, at most `size`), filled up with
## starter picks: old saves held deploy orders and object cards too.
static func mended(deck: Array[StringName], size: int) -> Array[StringName]:
	return _fill(deck + STARTER, size)


static func save_deck(deck: Array[StringName]) -> void:
	var f: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(deck.map(func(id: StringName) -> String: return str(id))))


static func starter(size: int) -> Array[StringName]:
	return _fill(STARTER, size)


## The deck the AI plays.
static func ai_deck(size: int) -> Array[StringName]:
	var deck: Array[StringName] = _fill(AI_PICKS, size)
	return deck if Card.validate_deck(deck, size) == "" else starter(size)


static func _fill(picks: Array[StringName], size: int) -> Array[StringName]:
	var pool: Array[StringName] = Card.pool()
	var out: Array[StringName] = []
	for id: StringName in picks + pool:
		if out.size() < size and pool.has(id) and not out.has(id):
			out.append(id)
	return out
