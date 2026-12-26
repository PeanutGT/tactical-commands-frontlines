class_name AiUpkeep
extends RefCounted
## What the AI can afford to keep (Upkeep): it counts what is still in
## training, fields only units that leave NET_FLOOR a minute to replace
## losses with. Sees nothing but its own side.

## Supply a minute it wants left after paying for a new unit (starting value).
const NET_FLOOR: float = 2.0


## Supply a minute `side` will have once all it has in training is out.
static func net(sim: Simulation, side: int) -> float:
	return sim.supply_rate(side) * 60.0 - Upkeep.of_training(sim, side)


## Whether `id` can be kept when `left` a minute is left without it; units
## that cost nothing to keep always can.
static func can_keep(id: StringName, left: float) -> bool:
	var u: float = Upkeep.of_card(id)
	return u <= 0.0 or left - u >= NET_FLOOR
