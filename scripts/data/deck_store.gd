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


## The saved 編成 for a map with this deck size. Unit types and cards that do
## not fit (another map, a changed roster) are replaced as in repaired();
## generals who do not fit are left out for the player to pick again
## (Loadout.drop_misfits). The starter line-up when nothing was saved.
static func load_loadout(deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var saved: Loadout = Loadout.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOADOUT_PATH)) \
			if FileAccess.file_exists(LOADOUT_PATH) else null
	if data is Dictionary:
		saved = Loadout.from_dict(data)
	else:
		saved.generals = Army.default_lineup(catalog)
		saved.deck = load_deck(deck_size)
	return fitted(saved, deck_size, catalog)


## `l` as the 編成 screen opens with it: see load_loadout.
static func fitted(l: Loadout, deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var out: Loadout = l.copy()
	out.drop_misfits(catalog)
	out.roster = DeployOrder.mended_roster(out.roster)
	out.deck = mended(out.deck, deck_size)
	return out


static func save_loadout(l: Loadout) -> void:
	var f: FileAccess = FileAccess.open(LOADOUT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(l.to_dict()))


## `l` made fit to start a match: fitted(), and the default general for each
## specialty it has none of.
static func repaired(l: Loadout, deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var out: Loadout = fitted(l, deck_size, catalog)
	for id: StringName in Army.default_lineup(catalog):
		if out.general_of(catalog.find(id).specialty, catalog) == null:
			out.toggle_general(id, catalog)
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
