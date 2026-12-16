class_name MatchStats
extends RefCounted
## One side's tally for the post-match screen. The simulation counts it as
## the match runs; nothing reads it back into the rules.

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
## Highest battle index reached from this side's point of view.
var peak_index: int = 0


func hash_parts() -> Array:
	return [deployed, lost, kills, damage, supply_spent, cards_played, peak_points, peak_index]
