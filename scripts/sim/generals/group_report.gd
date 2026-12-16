class_name GroupReport
extends RefCounted
## 戰報 (docs/core_redesign.md section 6): a general reports contact, its
## group being pinned down, or its supply being cut. The player sees only a
## vague line (which side of the map, which general), never what the enemy
## has; clicking it jumps to the group.

enum Kind { CONTACT, PINNED, SUPPLY_CUT }

const KIND_COUNT: int = 3

var kind: Kind = Kind.CONTACT
var group: int = 0
var tick: int = 0
## Centre of the group when it reported, in cells.
var at: Vector2 = Vector2.ZERO


static func make(p_kind: Kind, p_group: int, p_tick: int, p_at: Vector2) -> GroupReport:
	var r: GroupReport = GroupReport.new()
	r.kind = p_kind
	r.group = p_group
	r.tick = p_tick
	r.at = p_at
	return r
