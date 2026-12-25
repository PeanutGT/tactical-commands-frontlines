class_name DeployOrder
extends RefCounted
## Deploy orders (docs/core_redesign.md section 7 部署令): a light, medium or
## heavy order is not tied to a unit type. When it is played the player picks
## a type from the establishment (編制) of the group it is played for, within
## the order's weight class; the unit is trained at a capture point (Training)
## and then joins that group, or the idle slot.
## Static rules only; Simulation plays them.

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


## Unit types `order` may field for group `g` of `army` (Army.IDLE: any
## general's establishment), in unit card order. With no army every ground
## type of the order's class.
static func choices(order: StringName, army: Army, g: int) -> Array[StringName]:
	var allowed: Dictionary[StringName, bool] = {}
	if army != null:
		if g == Army.IDLE:
			for gen: General in army.generals:
				for id: StringName in gen.units:
					allowed[id] = true
		elif army.valid_group(g):
			for id: StringName in army.generals[g].units:
				allowed[id] = true
	var out: Array[StringName] = []
	for id: StringName in UnitType.ids():
		if order_for(id) == order and (army == null or allowed.has(id)):
			out.append(id)
	return out


## Supply `order` costs played for group `g`: the card's cost plus what the
## group's general adds to every card played into it (at least 0).
static func cost(order: StringName, army: Army, g: int) -> int:
	var c: int = Card.cost(order)
	if army != null and army.valid_group(g):
		c += army.generals[g].card_cost_delta()
	return maxi(0, c)
