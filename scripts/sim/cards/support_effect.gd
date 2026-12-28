class_name SupportEffect
extends RefCounted
## A skill card in play. Its card goes back to the
## bottom of the deck when the effect ends.

var card: StringName = &""
var side: int = GameMap.Side.PLAYER
## Cell the card was dropped on.
var cell: Vector2i = Vector2i.ZERO
## Ticks until the effect begins or the shells land (Card.WAIT_SEC); 0 once
## it has.
var delay: int = 0
## Ticks the effect still runs once begun; at 0 it ends.
var ticks_left: int = 0
## Unit the card was played on (附加裝甲), 0 for none.
var target_id: int = 0
## What the card was aimed at when it was played: the enemy unit a 精準飛彈
## follows or the own card unit to repair or armour (0 for none), the own
## vehicle section to repair or armour, the group to withdraw.
var unit_id: int = 0
var section: int = 0
var group: int = Army.IDLE
## 彈幕射擊: direction the line of shells runs along.
var dir: Vector2 = Vector2.RIGHT
## 彈幕射擊: middle of the line (cells) and half its length.
var at: Vector2 = Vector2.ZERO
var half: float = 0.0
## From a general's command skill (破譯): no card goes back to the deck.
var skill: bool = false


## For replay checks.
func hash_parts() -> Array:
	return [card, side, cell, delay, ticks_left, target_id, unit_id, section, group, dir, at, half, skill]
