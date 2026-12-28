class_name CardPlay
extends RefCounted
## One card a side has played (Simulation.card_plays): which and when. It
## holds no place and no unit type, so it can be shown to the other side.

var side: int
var card: StringName
## Tick it was played, and tick its effect begins (the same for a card with
## no wait, as a deploy order).
var tick: int
var start_tick: int


func _init(p_side: int, p_card: StringName, p_tick: int) -> void:
	side = p_side
	card = p_card
	tick = p_tick
	start_tick = p_tick + roundi(Card.wait_sec(p_card) * Simulation.TICK_RATE)
