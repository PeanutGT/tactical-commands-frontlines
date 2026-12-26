class_name Loadout
extends RefCounted
## What the player picks on the 編成 screen (docs/core_redesign.md section
## 2): its generals (one of each specialty), the unit types its deploy
## orders may field (`roster`, DeployOrder) and the deck of skill cards.
## The screen edits one of these; start_match reads it.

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

## Picks general `id` in place of the one of his specialty, or takes him out.
## False when nothing changed. The generals stay in order of specialty.
func toggle_general(id: StringName, catalog: GeneralCatalog = GeneralCatalog.shared()) -> bool:
	var gen: General = catalog.find(id)
	if gen == null:
		return false
	if generals.has(id):
		generals.erase(id)
		return true
	generals = generals.filter(func(o: StringName) -> bool: return catalog.find(o) != null and catalog.find(o).specialty != gen.specialty)
	generals.append(id)
	generals.sort_custom(func(x: StringName, y: StringName) -> bool: return catalog.find(x).specialty < catalog.find(y).specialty)
	return true


## The general picked for specialty `spec`, null for none.
func general_of(spec: int, catalog: GeneralCatalog) -> General:
	for id: StringName in generals:
		var gen: General = catalog.find(id)
		if gen != null and gen.specialty == spec:
			return gen
	return null


## The generals with only the first one of each specialty kept, and unknown
## ones gone: older saves held any mix of three (Peanut, 2026-12-27: the gaps
## stay empty for the player to fill).
func drop_misfits(catalog: GeneralCatalog) -> void:
	var saved: Array[StringName] = generals
	generals = []
	for spec: int in General.Specialty.size():
		for id: StringName in saved:
			var gen: General = catalog.find(id)
			if gen != null and gen.specialty == spec:
				generals.append(id)
				break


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
	match Army.check(generals, catalog):
		Army.Setup.UNKNOWN_GENERAL:
			return "名單裡沒有這位將領"
		Army.Setup.DUPLICATE_GENERAL:
			return "同一位將領選了兩次"
	var missing: PackedStringArray = PackedStringArray()
	for spec: int in General.Specialty.size():
		if general_of(spec, catalog) == null:
			missing.append(catalog.specialty_name(spec))
	if not missing.is_empty():
		return "四種專長各要一位將領，還缺：%s" % "、".join(missing)
	if generals.size() != GeneralRules.GENERALS:
		return "每種專長只能選一位將領"
	return ""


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
