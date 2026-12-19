class_name Loadout
extends RefCounted
## What the player picks on the 編成 screen (docs/core_redesign.md section
## 2): five generals (any mix, but at least one carrying engineers), each
## group's weight cap (adding up to no more than the map's), the deck and
## the skill cards. The screen edits one of these; start_match reads it.
## Group i is led by generals[i] with cap caps[i], in the order picked.

var generals: Array[StringName] = []
var caps: PackedInt32Array = PackedInt32Array()
var deck: Array[StringName] = []
var skills: Array[StringName] = []


## The default line-up (Army.default_lineup), even caps, the starter deck
## and the first skill cards.
static func starter(deck_size: int, total_cap: int, catalog: GeneralCatalog) -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = Army.default_lineup(catalog)
	l.caps = Army.even_caps(total_cap, l.generals.size())
	l.deck = DeckStore.starter(deck_size)
	l.skills = default_skills()
	return l


static func default_skills() -> Array[StringName]:
	return SkillCard.ready_ids().slice(0, SkillCard.SKILLS_PER_SIDE)


func copy() -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = generals.duplicate()
	l.caps = caps.duplicate()
	l.deck = deck.duplicate()
	l.skills = skills.duplicate()
	return l


# --- Generals and caps --------------------------------------------------------

## Adds general `id` (when there is room) or takes it out with its cap.
## A new general's cap is an even share of `total_cap`, cut to what is left.
## False when nothing changed.
func toggle_general(id: StringName, total_cap: int) -> bool:
	var i: int = generals.find(id)
	if i >= 0:
		generals.remove_at(i)
		caps.remove_at(i)
		return true
	if generals.size() >= GeneralRules.GENERALS_PER_SIDE:
		return false
	var share: int = total_cap / GeneralRules.GENERALS_PER_SIDE
	generals.append(id)
	caps.append(clampi(share, 0, maxi(0, total_cap - allocated())))
	return true


## Sets group `i`'s cap, cut to 0..what the other groups leave of
## `total_cap`. Returns the cap it got.
func set_cap(i: int, value: int, total_cap: int) -> int:
	if i < 0 or i >= caps.size():
		return 0
	var others: int = allocated() - caps[i]
	caps[i] = clampi(value, 0, maxi(0, total_cap - others))
	return caps[i]


## Moves group `i` (its general and cap) one place up, so it takes number
## key i (groups are 1–5 in the match). False for the first group or an
## index out of range.
func move_up(i: int) -> bool:
	if i <= 0 or i >= generals.size() or i >= caps.size():
		return false
	var g: StringName = generals[i]
	generals[i] = generals[i - 1]
	generals[i - 1] = g
	var c: int = caps[i]
	caps[i] = caps[i - 1]
	caps[i - 1] = c
	return true


## Splits `total_cap` evenly over the generals picked so far.
func spread_caps(total_cap: int) -> void:
	caps = Army.even_caps(total_cap, generals.size()) if not generals.is_empty() else PackedInt32Array()


## Sum of the group caps.
func allocated() -> int:
	var sum: int = 0
	for c: int in caps:
		sum += c
	return sum


func has_engineers(catalog: GeneralCatalog) -> bool:
	for id: StringName in generals:
		var g: General = catalog.find(id)
		if g != null and g.has_engineers():
			return true
	return false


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
## caps, deck, skill cards); "" when it can.
func problem(deck_size: int, total_cap: int, catalog: GeneralCatalog) -> String:
	var army: String = army_problem(total_cap, catalog)
	if army != "":
		return army
	var cards: String = Card.validate_deck(deck, deck_size)
	if cards != "":
		return cards
	return SkillCard.validate(skills)


## Generals and caps only.
func army_problem(total_cap: int, catalog: GeneralCatalog) -> String:
	match Army.check(generals, caps, total_cap, catalog):
		Army.Setup.OK:
			return ""
		Army.Setup.WRONG_COUNT:
			return "將領要 %d 位，目前 %d 位" % [GeneralRules.GENERALS_PER_SIDE, generals.size()]
		Army.Setup.NO_ENGINEERS:
			return "至少要有一位將領帶工兵"
		Army.Setup.CAPS_OVER_TOTAL:
			return "編組上限加總 %d，超過地圖上限 %d" % [allocated(), total_cap]
		Army.Setup.UNKNOWN_GENERAL:
			return "名單裡沒有這位將領"
		Army.Setup.DUPLICATE_GENERAL:
			return "同一位將領選了兩次"
		_:
			return "編組上限不對"


# --- Starting -----------------------------------------------------------------

## Sets `side` of `s` up from this: deck and skill cards, generals and group
## caps. When something does not fit the map, the side starts with
## DeckStore.repaired() instead; returns what was refused (empty when all
## went in as picked).
func start_side(s: Simulation, side: int, catalog: GeneralCatalog = GeneralCatalog.shared()) -> Array[String]:
	var cfg: MapConfig = s.map.config
	var refused: Array[String] = []
	var use: Loadout = self
	var why: String = problem(cfg.deck_size, cfg.weight_cap, catalog)
	if why != "":
		refused.append(why)
		use = DeckStore.repaired(self, cfg.deck_size, cfg.weight_cap, catalog)
	s.setup_side(side, use.deck, use.skills)
	var army_err: Army.Setup = s.setup_army(side, use.generals, use.caps, catalog)
	if army_err != Army.Setup.OK:
		refused.append("generals refused: %d" % army_err)
	return refused


# --- Saving -------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"generals": generals.map(func(id: StringName) -> String: return str(id)),
		"caps": Array(caps),
		"deck": deck.map(func(id: StringName) -> String: return str(id)),
		"skills": skills.map(func(id: StringName) -> String: return str(id)),
	}


## Reads what to_dict() wrote; anything missing comes out empty (problem()
## then says so).
static func from_dict(d: Dictionary) -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = _ids(d.get("generals", []))
	var caps_in: Variant = d.get("caps", [])
	if caps_in is Array:
		for c: Variant in caps_in:
			l.caps.append(int(c))
	l.deck = _ids(d.get("deck", []))
	l.skills = _ids(d.get("skills", []))
	return l


static func _ids(v: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if v is Array:
		for id: Variant in v:
			out.append(StringName(str(id)))
	return out
