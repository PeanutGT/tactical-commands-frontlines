class_name BattleEvent
extends RefCounted
## Something that moved the battle, for the panel's recent-events list
## (docs/core_redesign.md section 3). Data only; the view words it.

enum Kind {
	## Deployment is over: the index starts counting.
	DEPLOY_OVER,
	## Shields are down (time, or an enemy near an HQ).
	DECISIVE,
	## A key site changed hands: `side` holds it now (NO_SIDE: nobody), `was` held it.
	SITE,
	## `side` lost a supply truck.
	TRUCK_LOST,
	## `side` lost an object (or its blueprint); `delta` is its war value.
	OBJECT_LOST,
	## `side` reached ±WIN_INDEX and is holding it.
	HOLD_STARTED,
	## `side` dropped back below ±WIN_INDEX before winning.
	HOLD_BROKEN,
	## The fuzzy control level changed: `side` leads at `level` (signed,
	## Battle.control_level), NO_SIDE when level.
	CONTROL_LEVEL,
}

var tick: int = 0
var kind: Kind = Kind.DEPLOY_OVER
var side: int = BattleIndex.NO_SIDE
var was: int = BattleIndex.NO_SIDE
## Index of the key site (Battle.sites), or -1.
var site: int = -1
## For CONTROL_LEVEL: the new level, −3..3 from the player's side.
var level: int = 0
## For OBJECT_LOST: the FieldObject id.
var card: StringName = &""
## Change to the index this caused, from the player's side (0: none direct).
var delta: float = 0.0


static func make(p_tick: int, p_kind: Kind, p_side: int = BattleIndex.NO_SIDE, p_delta: float = 0.0) -> BattleEvent:
	var e: BattleEvent = BattleEvent.new()
	e.tick = p_tick
	e.kind = p_kind
	e.side = p_side
	e.delta = p_delta
	return e
