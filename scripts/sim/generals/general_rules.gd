class_name GeneralRules
extends RefCounted
## Starting values for generals and groups (docs/core_redesign.md sections 5
## and 6).

## Generals each side picks; each leads one group.
const GENERALS_PER_SIDE: int = 5
## A unit that just joined a group gets no formation bonus, and does not count
## towards one, for this long.
const SETTLE_SEC: float = 5.0
const SETTLE_TICKS: int = int(SETTLE_SEC * Simulation.TICK_RATE)
## Each formation bonus (編制加成) is this much.
const FORMATION_BONUS: float = 0.10
## 突擊: this many armour and infantry units.
const ASSAULT_ARMOR: int = 2
const ASSAULT_INFANTRY: int = 1
## 守備: infantry and engineers.
const DEFENSE_INFANTRY: int = 2
const DEFENSE_ENGINEERS: int = 1
## 砲兵: artillery and recon units.
const ARTILLERY_GUNS: int = 1
const ARTILLERY_RECON: int = 1
