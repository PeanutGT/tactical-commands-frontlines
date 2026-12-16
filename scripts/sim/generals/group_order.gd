class_name GroupOrder
extends RefCounted
## A general's order for its group (docs/core_redesign.md section 6). The
## general places its units, keeps them in line, pulls back shaken ones and
## keeps idle ones in supply (GroupLeader).
##
## STANDBY: stay put. ATTACK: attack-move together to `target`. DEFEND: hold
## a line at `target`, infantry dig in. SCREEN: a thin line at `target`
## facing the enemy, no digging in. FLANK: march to `waypoint`, to one side of
## `target`, then attack `target` from there.

enum Kind { STANDBY, ATTACK, DEFEND, SCREEN, FLANK }

const KIND_COUNT: int = 5
const NAMES: Array[String] = ["待命", "攻擊", "防守", "掩護", "迂迴"]
const NO_CELL: Vector2i = Vector2i(-1, -1)

var kind: Kind = Kind.STANDBY
var target: Vector2i = NO_CELL
## FLANK only: where the group goes first.
var waypoint: Vector2i = NO_CELL
## FLANK: false on the way to the waypoint, true once it turned to attack.
var turned: bool = false
## Which way the line faces (cells, unit length), fixed when the order (or
## FLANK's turn) is carried out.
var forward: Vector2 = Vector2.ZERO
var issued_tick: int = 0


static func make(p_kind: Kind, p_target: Vector2i, tick: int) -> GroupOrder:
	var o: GroupOrder = GroupOrder.new()
	o.kind = p_kind
	o.target = p_target if p_kind != Kind.STANDBY else NO_CELL
	o.issued_tick = tick
	return o


## Every order but STANDBY needs a target cell.
static func needs_target(k: Kind) -> bool:
	return k != Kind.STANDBY


func hash_parts() -> Array:
	return [kind, target, waypoint, turned, forward, issued_tick]
