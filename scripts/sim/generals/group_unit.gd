class_name GroupUnit
extends RefCounted
## Something a general's group holds (docs/core_redesign.md sections 6 and
## 10): a squad of soldiers or one vehicle in the soldier world (Squad,
## CombatVehicle), or a card unit of the older unit simulation (SimUnit).
## Army only needs these fields; `type` is the card it came from, which sets
## its role for formation bonuses and its weight.

var id: int = 0
var side: int = GameMap.Side.PLAYER
var type: UnitType
## Bonuses from its general and group (Army.refresh); none while idle.
var mods: UnitMods = UnitMods.new()
## Who hit it last from the soldiers' world, 0 for support, for the results
## screen only (Simulation._record_kill).
var hurt_by: int = 0
## Damage of its shots: 1 in supply, less cut off (set by the match once a second).
var fire_scale: float = 1.0
## Support card and skill effects on a squad or vehicle (Support,
## SkillPlay), as the match tick each one lasts until: faster (強行軍、裝甲
## 突擊、緊急撤退), quicker fire (火力壓制), anti-tank hits halved (主動防護).
## SimUnit keeps its own countdowns instead.
var boost_until: int = 0
var rapid_until: int = 0
## 強行軍: no morale comes back from the end of the boost until this tick.
var tired_until: int = 0
var aps_until: int = 0
## When a card or skill last mended it, for the view only (SkillMarks).
var mended_tick: int = -100000
## 伏擊 (GeneralSkills): waiting for its first shot, and the tick it fired it.
var ambush_armed: bool = false
var ambush_tick: int = -100000
## When it last fired (GeneralSkills.fired).
var fired_tick: int = -100000

## Where a squad or vehicle was told to go; its `target` is the free spot
## there it was given (`has_spot` once it has one, Traffic.spot_for).
var goal: Vector2 = Vector2.INF
var has_spot: bool = false
## An attack arrow's common pace on open ground, m/s; 0 for its own.
var cap_mps: float = 0.0
## Under way, but standing to shoot while others go on (Tactics).
var overwatch: bool = false


## Its own best speed on open ground, m/s.
func top_mps() -> float:
	return type.speed_mps


## top_mps, held to the arrow's pace.
func pace_mps() -> float:
	return minf(top_mps(), cap_mps) if cap_mps > 0.0 else top_mps()


## Takes new bonuses (Army.refresh). Units with health of their own keep the
## share of it (and of organization or morale) they had.
func set_mods(m: UnitMods) -> void:
	mods = m


func is_alive() -> bool:
	return true


## Whether it may be put in a group at all (alive, and not a building or a
## supply truck on its run).
func can_join_group() -> bool:
	return is_alive()


## What it counts as: one card on the field
## (a section's vehicles share one key).
func section_key() -> int:
	return id


## Share of full fighting strength left, 0..1 (the group card's bar).
func strength() -> float:
	return 1.0


## Weight against the map's cap before the generals' additions.
func base_weight() -> int:
	return type.weight


## Whether what the generals add to its card's weight counts on this one: on
## one vehicle of a section, not on each.
func carries_extra_weight() -> bool:
	return true
