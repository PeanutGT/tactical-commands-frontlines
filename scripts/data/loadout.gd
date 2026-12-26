class_name Loadout
extends RefCounted
## What the player picks on the 編成 screen (docs/core_redesign.md section
## 2): the generals it starts with (any mix), the deck and the skill cards.
## The screen edits one of these; start_match reads it. Group i is led by
## generals[i], in the order picked.

var generals: Array[StringName] = []
var deck: Array[StringName] = []
var skills: Array[StringName] = []


## The default line-up (Army.default_lineup), the starter deck and the first
## skill cards.
static func starter(deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = Army.default_lineup(catalog)
	l.deck = DeckStore.starter(deck_size)
	l.skills = default_skills()
	return l


static func default_skills() -> Array[StringName]:
	return SkillCard.ready_ids().slice(0, SkillCard.SKILLS_PER_SIDE)


func copy() -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = generals.duplicate()
	l.deck = deck.duplicate()
	l.skills = skills.duplicate()
	return l


# --- Generals -----------------------------------------------------------------

## Adds general `id` (when there is room) or takes it out. False when nothing
## changed.
func toggle_general(id: StringName) -> bool:
	return _toggle(generals, id, GeneralRules.START_GENERALS)


## Moves group `i` one place up, so it takes number key i. False for the
## first group or an index out of range.
func move_up(i: int) -> bool:
	if i <= 0 or i >= generals.size():
		return false
	var g: StringName = generals[i]
	generals[i] = generals[i - 1]
	generals[i - 1] = g
	return true


# --- Cards --------------------------------------------------------------------

## Adds one copy of card `id` to the deck (when it holds fewer than `size`)
## or takes every copy out. False when nothing changed.
func toggle_card(id: StringName, size: int) -> bool:
	if deck.has(id):
		while deck.has(id):
			deck.erase(id)
		return true
	return _toggle(deck, id, size)


## Adds one more copy of card `id` (when the deck holds fewer than `size`
## cards and fewer than Card.max_copies of it). False when nothing changed.
func add_card(id: StringName, size: int) -> bool:
	if deck.size() >= size or deck.count(id) >= Card.max_copies(id):
		return false
	deck.append(id)
	return true


## Takes one copy of card `id` out of the deck. False when it held none.
func remove_card(id: StringName) -> bool:
	var i: int = deck.rfind(id)
	if i < 0:
		return false
	deck.remove_at(i)
	return true


func toggle_skill(id: StringName) -> bool:
	return _toggle(skills, id, SkillCard.SKILLS_PER_SIDE)


static func _toggle(list: Array[StringName], id: StringName, size: int) -> bool:
	if list.has(id):
		list.erase(id)
		return true
	if list.size() >= size:
		return false
	list.append(id)
	return true


# --- Checking -----------------------------------------------------------------

## Why the match cannot start with this, in the screen's order (generals,
## deck, skill cards); "" when it can.
func problem(deck_size: int, catalog: GeneralCatalog) -> String:
	var army: String = army_problem(catalog)
	if army != "":
		return army
	var cards: String = Card.validate_deck(deck, deck_size)
	if cards != "":
		return cards
	return SkillCard.validate(skills)


## Generals only.
func army_problem(catalog: GeneralCatalog) -> String:
	if generals.size() != GeneralRules.START_GENERALS:
		return "將領要 %d 位，目前 %d 位" % [GeneralRules.START_GENERALS, generals.size()]
	match Army.check(generals, catalog):
		Army.Setup.OK:
			return ""
		Army.Setup.UNKNOWN_GENERAL:
			return "名單裡沒有這位將領"
		_:
			return "同一位將領選了兩次"


# --- Starting -----------------------------------------------------------------

## Sets `side` of `s` up from this: deck, skill cards and generals.
## When something does not fit the map, the side starts with
## DeckStore.repaired() instead; returns what was refused (empty when all
## went in as picked).
func start_side(s: Simulation, side: int, catalog: GeneralCatalog = GeneralCatalog.shared()) -> Array[String]:
	var cfg: MapConfig = s.map.config
	var refused: Array[String] = []
	var use: Loadout = self
	var why: String = problem(cfg.deck_size, catalog)
	if why != "":
		refused.append(why)
		use = DeckStore.repaired(self, cfg.deck_size, catalog)
	s.setup_side(side, use.deck, use.skills)
	var army_err: Army.Setup = s.setup_army(side, use.generals, catalog)
	if army_err != Army.Setup.OK:
		refused.append("generals refused: %d" % army_err)
	return refused


# --- Saving -------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"generals": generals.map(func(id: StringName) -> String: return str(id)),
		"deck": deck.map(func(id: StringName) -> String: return str(id)),
		"skills": skills.map(func(id: StringName) -> String: return str(id)),
	}


## Reads what to_dict() wrote; anything missing comes out empty (problem()
## then says so).
static func from_dict(d: Dictionary) -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = _ids(d.get("generals", []))
	l.deck = _ids(d.get("deck", []))
	l.skills = _ids(d.get("skills", []))
	return l


static func _ids(v: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if v is Array:
		for id: Variant in v:
			out.append(StringName(str(id)))
	return out
