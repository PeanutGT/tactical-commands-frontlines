class_name BattleEvent
extends RefCounted
## Something that moved the battle, for the panel's recent-events list and
## the results screen. Data only; the view words it.

enum Kind {
	## Deployment is over: the score starts counting.
	DEPLOY_OVER,
	## Shields are down (time, or an enemy near an HQ).
	DECISIVE,
	## A point changed hands: `side` holds it now (NO_SIDE: nobody), `was` held it.
	POINT,
	## `side` lost a supply truck.
	TRUCK_LOST,
	## `side` lost an object (or its blueprint).
	OBJECT_LOST,
	## `side` went over the point line and its count runs (VictoryScore).
	HOLD_STARTED,
	## `side` dropped below the line before winning.
	HOLD_BROKEN,
	## `side`'s morale fell to BattleRules.MORALE_LOW.
	MORALE_LOW,
}

var tick: int = 0
var kind: Kind = Kind.DEPLOY_OVER
var side: int = VictoryScore.NO_SIDE
var was: int = VictoryScore.NO_SIDE
## For POINT: index in map.pois, or -1.
var point: int = -1
## For OBJECT_LOST: the FieldObject id.
var card: StringName = &""
## How much it was worth, positive in the player's favour: a point's share of
## the map in per cent, or the value lost. For colour and picking key events.
var delta: float = 0.0


static func make(p_tick: int, p_kind: Kind, p_side: int = VictoryScore.NO_SIDE, p_delta: float = 0.0) -> BattleEvent:
	var e: BattleEvent = BattleEvent.new()
	e.tick = p_tick
	e.kind = p_kind
	e.side = p_side
	e.delta = p_delta
	return e
