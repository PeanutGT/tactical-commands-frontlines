class_name DeckStore
extends RefCounted
## Remembers the player's last 編成 (Loadout) between runs, and supplies a
## starter deck. Older saves held only the deck (PATH); it is still read when
## there is no loadout file yet.

const PATH: String = "user://deck.json"
const LOADOUT_PATH: String = "user://loadout.json"
## Starter picks, used in order until the deck is full: mostly deploy
## orders (section 7), then buffs and support.
const STARTER: Array[StringName] = [
	&"forced_march", &"deploy_light", &"deploy_light", &"deploy_medium", &"deploy_medium", &"deploy_heavy",
	&"supply_convoy", &"field_mend", &"fire_suppression", &"smoke", &"deploy_light", &"artillery",
]
## The AI's picks: deploy orders, the barrage (lines) and a convoy in an
## 8-card deck.
const AI_PICKS: Array[StringName] = [
	&"deploy_light", &"deploy_light", &"deploy_medium", &"deploy_medium", &"deploy_heavy", &"barrage",
	&"supply_convoy", &"fire_suppression", &"deploy_heavy", &"deploy_light", &"artillery", &"forced_march",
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


## The saved 編成 for a map with this deck size and weight cap; each part
## that does not fit (another map, a changed roster) falls back as repaired()
## says.
static func load_loadout(deck_size: int, total_cap: int, catalog: GeneralCatalog) -> Loadout:
	var saved: Loadout = Loadout.new()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOADOUT_PATH)) \
			if FileAccess.file_exists(LOADOUT_PATH) else null
	if data is Dictionary:
		saved = Loadout.from_dict(data)
	else:
		saved.deck = load_deck(deck_size)
	return repaired(saved, deck_size, total_cap, catalog)


static func save_loadout(l: Loadout) -> void:
	var f: FileAccess = FileAccess.open(LOADOUT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(l.to_dict()))


## `l` with each illegal part replaced: generals or caps by the default
## line-up with even caps (caps alone are spread evenly when only they are
## wrong, e.g. on a map with a smaller cap), the deck by the starter deck,
## the skill cards by the defaults.
static func repaired(l: Loadout, deck_size: int, total_cap: int, catalog: GeneralCatalog) -> Loadout:
	var out: Loadout = l.copy()
	var even: PackedInt32Array = Army.even_caps(total_cap, out.generals.size()) if not out.generals.is_empty() else PackedInt32Array()
	if Army.check(out.generals, out.caps, total_cap, catalog) != Army.Setup.OK:
		if Army.check(out.generals, even, total_cap, catalog) == Army.Setup.OK:
			out.caps = even
		else:
			out.generals = Army.default_lineup(catalog)
			out.caps = Army.even_caps(total_cap, out.generals.size())
	out.deck = mended(out.deck, deck_size)
	if SkillCard.validate(out.skills) != "":
		out.skills = Loadout.default_skills()
	return out


## `deck` when it is legal for `size`; one that is only out of date (cards no
## longer in the pool, such as the old object cards) has starter picks in
## their place; any other the starter deck.
static func mended(deck: Array[StringName], size: int) -> Array[StringName]:
	var pool: Array[StringName] = Card.pool()
	var out: Array[StringName] = []
	for id: StringName in deck:
		if pool.has(id):
			out.append(id)
	if out.size() < deck.size() and deck.size() == size:
		for id: StringName in STARTER + pool:
			if out.size() < size and out.count(id) < Card.max_copies(id):
				out.append(id)
	return out if Card.validate_deck(out, size) == "" else starter(size)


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
	var out: Array[StringName] = []
	for id: StringName in picks + Card.pool():
		if out.size() == size:
			break
		if out.count(id) < (Card.max_copies(id) if picks.has(id) else 1):
			out.append(id)
	return out
