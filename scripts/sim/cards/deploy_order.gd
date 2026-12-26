class_name DeployOrder
extends RefCounted
## Deploy orders (docs/core_redesign.md section 7 部署令): light, medium and
## heavy, always at hand. Before the battle each side brings PICKS unit types
## for each order (its roster, Peanut 2026-12-27); playing the order fields
## one of them: into a general's group when it is in his establishment (編制),
## any of them into the idle slot. The unit is trained at a capture point
## (Training).
## Static rules only; Simulation plays them.

## Unit types a side brings for each order.
const PICKS: int = 4
## What a side brings when nothing else is picked.
const DEFAULT_ROSTER: Dictionary[StringName, Array] = {
	&"deploy_light": [&"infantry", &"mech_infantry", &"apc", &"sf_recon"],
	&"deploy_medium": [&"ifv", &"light_tank", &"javelin", &"mortar"],
	&"deploy_heavy": [&"tank", &"heavy_tank", &"mrl", &"breakthrough_tank"],
}
## Unit card cost bounds of each order (starting values): light up to
## LIGHT_MAX_COST, medium up to MEDIUM_MAX_COST, heavy above that.
const LIGHT_MAX_COST: int = 3
const MEDIUM_MAX_COST: int = 5


## Deploy order (Card.DEPLOY id) a unit type of `unit_id` falls under; &""
## for air units and unknown ids.
static func order_for(unit_id: StringName) -> StringName:
	var t: UnitType = UnitType.of(unit_id)
	if t == null or t.kind == UnitType.Kind.AIR or t.structure:
		return &""
	if t.cost <= LIGHT_MAX_COST:
		return &"deploy_light"
	if t.cost <= MEDIUM_MAX_COST:
		return &"deploy_medium"
	return &"deploy_heavy"


## Unit types `order` may field for group `g` of `army`, in unit card order:
## those of `roster` (empty: every ground type of the order's class) in the
## general's establishment. Army.IDLE takes the whole roster, or with an
## empty one any general's establishment.
static func choices(order: StringName, army: Army, g: int, roster: Dictionary[StringName, Array] = {}) -> Array[StringName]:
	var limited: bool = army != null
	var allowed: Dictionary[StringName, bool] = {}
	if army != null:
		if g == Army.IDLE:
			limited = roster.is_empty()
			for gen: General in army.generals:
				for id: StringName in gen.units:
					allowed[id] = true
		elif army.valid_group(g):
			for id: StringName in army.generals[g].units:
				allowed[id] = true
	var out: Array[StringName] = []
	for id: StringName in class_types(order):
		if (not limited or allowed.has(id)) and in_roster(roster, id):
			out.append(id)
	return out


## Every unit type of `order`'s class, in unit card order.
static func class_types(order: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in UnitType.ids():
		if order_for(id) == order:
			out.append(id)
	return out


## Whether a side that brought `roster` may field `unit_id`; an empty roster
## (scenarios, tests) allows everything.
static func in_roster(roster: Dictionary[StringName, Array], unit_id: StringName) -> bool:
	return roster.is_empty() or (roster.get(order_for(unit_id), []) as Array).has(unit_id)


static func default_roster() -> Dictionary[StringName, Array]:
	return mended_roster({})


## "" when `roster` has PICKS different types of its class for each order,
## else why not.
static func validate_roster(roster: Dictionary[StringName, Array]) -> String:
	for order: StringName in Card.deploy_ids():
		var picks: Array = roster.get(order, [])
		if picks.size() != PICKS:
			return "%s要帶 %d 種兵種，目前 %d 種" % [Card.display_name(order), PICKS, picks.size()]
		for i: int in picks.size():
			if order_for(picks[i]) != order:
				return "%s不能帶 %s" % [Card.display_name(order), picks[i]]
			if picks.find(picks[i]) != i:
				return "%s重複帶了%s" % [Card.display_name(order), UnitType.of(picks[i]).display_name]
	return ""


## `roster` with what is not legal left out and the gaps filled from
## DEFAULT_ROSTER, then from the rest of the class.
static func mended_roster(roster: Dictionary[StringName, Array]) -> Dictionary[StringName, Array]:
	var out: Dictionary[StringName, Array] = {}
	for order: StringName in Card.deploy_ids():
		var picks: Array[StringName] = []
		for id: StringName in (roster.get(order, []) as Array) + DEFAULT_ROSTER[order] + class_types(order):
			if picks.size() < PICKS and order_for(id) == order and not picks.has(id):
				picks.append(id)
		out[order] = picks
	return out


## Supply `order` costs played for group `g`: the card's cost plus what the
## group's general adds to every card played into it (at least 0).
static func cost(order: StringName, army: Army, g: int) -> int:
	var c: int = Card.cost(order)
	if army != null and army.valid_group(g):
		c += army.generals[g].card_cost_delta()
	return maxi(0, c)
