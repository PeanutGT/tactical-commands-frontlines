class_name InfluenceSource
extends RefCounted
## One thing that pushes its side's influence onto the ground around it.
## Position is in world metres: x east and y south from the map's top-left
## corner, z height (unused by influence for now).

var side: int = GameMap.Side.PLAYER
var pos_m: Vector3 = Vector3.ZERO
## Influence at the source itself; falls off linearly to 0 at radius_m.
var strength: float = 0.0
var radius_m: float = 0.0


static func make(p_side: int, p_pos_m: Vector3, p_strength: float, p_radius_m: float) -> InfluenceSource:
	var s: InfluenceSource = InfluenceSource.new()
	s.side = p_side
	s.pos_m = p_pos_m
	s.strength = p_strength
	s.radius_m = p_radius_m
	return s
