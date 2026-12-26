class_name GeneralRules
extends RefCounted
## Starting values for generals and groups (docs/core_redesign.md sections 5
## and 6).

## Generals each side starts with; each leads one group.
const START_GENERALS: int = 3
## Supply one more general costs during the battle; there is no limit on how
## many a side takes on.
const RECRUIT_COST: int = 12
## A general commands at most this many units. Their weight is only held to
## the map's cap for the whole side.
const MAX_UNITS: int = 10
## A unit that just joined a group gets no formation bonus, and does not count
## towards one, for this long.
const SETTLE_SEC: float = 5.0
const SETTLE_TICKS: int = int(SETTLE_SEC * Simulation.TICK_RATE)
## Each formation bonus (編制加成) is this much.
const FORMATION_BONUS: float = 0.10
## 突擊: this many armour and infantry units.
const ASSAULT_ARMOR: int = 2
const ASSAULT_INFANTRY: int = 1
## 守備: this many infantry units (was two and an engineer).
const DEFENSE_INFANTRY: int = 3
## 砲兵: artillery and recon units.
const ARTILLERY_GUNS: int = 1
const ARTILLERY_RECON: int = 1

# --- Section 6: generals' orders, plans and reports ---------------------------

## Generals think once a second, half a second after the battle index update.
const LEADER_TICKS: int = Simulation.TICK_RATE
const LEADER_PHASE: int = Simulation.TICK_RATE / 2
## Gap between units in a general's line, metres (掩護 spreads it wider).
const LINE_SPACING_M: float = 40.0
const SCREEN_SPACING_M: float = 80.0
## Artillery and recon stand this far behind the front rank.
const REAR_RANK_M: float = 60.0
## A unit this close to its spot has arrived; one further off with nothing
## to do is sent back to it.
const ARRIVE_M: float = 30.0
## 迂迴: the flank waypoint sits this far to the side of the target.
const FLANK_OFFSET_M: float = 400.0
## A flank side that reaches out less than this share of the offset (map
## edge, river) is only used when the other side is no better.
const FLANK_MIN_SHARE: float = 0.5
## 迂迴 turns into the attack once this share of the group reached the waypoint.
const FLANK_ARRIVED_SHARE: float = 0.5
## A unit below this share of its organization falls back FALLBACK_M towards
## its HQ, and rejoins at REJOIN_ORG.
const FALLBACK_ORG: float = 0.35
const REJOIN_ORG: float = 0.8
const FALLBACK_M: float = 200.0

## 作戰計畫: switching takes this long, with no plan in effect meanwhile.
const PLAN_TRANSITION_SEC: float = 10.0
const PLAN_TRANSITION_TICKS: int = int(PLAN_TRANSITION_SEC * Simulation.TICK_RATE)
## A plan matching the general's specialty: its upsides are this much stronger.
const PLAN_SPECIALTY_BONUS: float = 0.20
const PLAN_ASSAULT_SPEED: float = 0.15
const PLAN_ASSAULT_VS_STRUCTURE: float = 0.20
const PLAN_HOLD_DAMAGE_TAKEN: float = -0.20
const PLAN_HOLD_SPEED: float = -0.15
const PLAN_FLANK_VISION: float = 0.15
const PLAN_FLANK_FIREPOWER: float = -0.10
const PLAN_SUPPLY_RANGE: float = 0.40
const PLAN_SUPPLY_SPEED: float = -0.10

## 戰報: an enemy seen this close to a group member is contact.
const CONTACT_M: float = 400.0
## 受困 when this share of the group is suppressed or routing; 補給斷 when
## this share is out of supply.
const PINNED_SHARE: float = 0.5
const CUT_SHARE: float = 0.5
## The same report for the same group is not repeated sooner than this.
const REPORT_COOLDOWN_SEC: float = 30.0
const REPORT_COOLDOWN_TICKS: int = int(REPORT_COOLDOWN_SEC * Simulation.TICK_RATE)
## Reports kept per side.
const REPORTS_KEPT: int = 20
