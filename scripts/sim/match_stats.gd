class_name MatchStats
extends RefCounted
## One side's tally for the post-match screen. The simulation counts it as
## the match runs; nothing reads it back into the rules.

## Killer type for support fire, buildings, objects and the unknown.
const OTHER: StringName = &""


## One unit type's line in the loss table.
class Tally:
	var deployed: int = 0
	var lost: int = 0
	## Enemy units it destroyed.
	var kills: int = 0
	## Enemy unit type (or OTHER) -> how many of the lost it destroyed.
	var lost_to: Dictionary[StringName, int] = {}


## Unit type id (OTHER for kills by none of them) -> its tally.
var by_type: Dictionary[StringName, Tally] = {}

## Units put on the field from cards (supply trucks included).
var deployed: int = 0
## Own units destroyed (buildings not counted).
var lost: int = 0
## Enemy units this side destroyed (buildings not counted).
var kills: int = 0
## Damage done to enemy units and buildings.
var damage: float = 0.0
## Supply spent on cards.
var supply_spent: float = 0.0
## Cards played, unit and support.
var cards_played: int = 0
## Most capture points held at one time.
var peak_points: int = 0
## Enemy objects destroyed (blueprints not counted).
var objects_destroyed: int = 0


func tally(type_id: StringName) -> Tally:
	if not by_type.has(type_id):
		by_type[type_id] = Tally.new()
	return by_type[type_id]


func note_deployed(type_id: StringName, n: int = 1) -> void:
	deployed += n
	tally(type_id).deployed += n


func note_lost(type_id: StringName, killer: StringName) -> void:
	lost += 1
	var t: Tally = tally(type_id)
	t.lost += 1
	t.lost_to[killer] = t.lost_to.get(killer, 0) + 1


func note_kill(killer: StringName) -> void:
	kills += 1
	tally(killer).kills += 1


func hash_parts() -> Array:
	return [deployed, lost, kills, damage, supply_spent, cards_played, peak_points, objects_destroyed]
