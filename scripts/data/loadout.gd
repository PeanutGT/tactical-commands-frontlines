class_name Loadout
extends RefCounted
## What the player picks on the 編成 screen (docs/core_redesign.md section
## 2): the generals it starts with (any mix), the unit types its deploy
## orders may field (`roster`, DeployOrder) and the deck of skill cards.
## The screen edits one of these; start_match reads it. Group i is led by
## generals[i], in the order picked.

var generals: Array[StringName] = []
var deck: Array[StringName] = []
## Deploy order -> its DeployOrder.PICKS unit types.
var roster: Dictionary[StringName, Array] = {}


## The default line-up (Army.default_lineup), the default unit types and the
## starter deck.
static func starter(deck_size: int, catalog: GeneralCatalog) -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = Army.default_lineup(catalog)
	l.deck = DeckStore.starter(deck_size)
	l.roster = DeployOrder.default_roster()
	return l


func copy() -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = generals.duplicate()
	l.deck = deck.duplicate()
	l.roster = roster.duplicate(true)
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


# --- Unit types and cards -----------------------------------------------------

## Brings unit type `id` for its deploy order (when there is room) or leaves
## it at home. False when nothing changed.
func toggle_unit(id: StringName) -> bool:
	var order: StringName = DeployOrder.order_for(id)
	if order == &"":
		return false
	var picks: Array[StringName] = []
	picks.assign(roster.get(order, []))
	if not _toggle(picks, id, DeployOrder.PICKS):
		return false
	roster[order] = picks
	return true


## Adds card `id` to the deck (when it holds fewer than `size`) or takes it
## out. False when nothing changed.
func toggle_card(id: StringName, size: int) -> bool:
	return _toggle(deck, id, size)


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
## unit types, skill cards); "" when it can.
func problem(deck_size: int, catalog: GeneralCatalog) -> String:
	var army: String = army_problem(catalog)
	if army != "":
		return army
	var types: String = DeployOrder.validate_roster(roster)
	if types != "":
		return types
	return Card.validate_deck(deck, deck_size)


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

## Sets `side` of `s` up from this: deck, unit types and generals.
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
	s.setup_side(side, use.deck, use.roster)
	var army_err: Army.Setup = s.setup_army(side, use.generals, catalog)
	if army_err != Army.Setup.OK:
		refused.append("generals refused: %d" % army_err)
	return refused


# --- Saving -------------------------------------------------------------------

func to_dict() -> Dictionary:
	var saved_roster: Dictionary = {}
	for order: StringName in roster:
		saved_roster[str(order)] = roster[order].map(func(id: StringName) -> String: return str(id))
	return {
		"generals": generals.map(func(id: StringName) -> String: return str(id)),
		"deck": deck.map(func(id: StringName) -> String: return str(id)),
		"roster": saved_roster,
	}


## Reads what to_dict() wrote; anything missing comes out empty (problem()
## then says so). Saves from before the skill cards moved into the deck kept
## three of them apart ("skills"); they go in front of its cards.
static func from_dict(d: Dictionary) -> Loadout:
	var l: Loadout = Loadout.new()
	l.generals = _ids(d.get("generals", []))
	l.deck = _ids(d.get("skills", [])) + _ids(d.get("deck", []))
	var saved: Variant = d.get("roster", {})
	if saved is Dictionary:
		for order: Variant in saved:
			l.roster[StringName(str(order))] = _ids(saved[order])
	return l


static func _ids(v: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if v is Array:
		for id: Variant in v:
			out.append(StringName(str(id)))
	return out
