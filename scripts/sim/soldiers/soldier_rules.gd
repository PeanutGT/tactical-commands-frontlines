class_name SoldierRules
extends RefCounted
## Starting values for individual soldiers (docs/soldiers_supply.md,
## core_redesign.md section 10). Every distance is in metres and every time
## in seconds; the map's metersPerCell converts to cells. Tune here only.

const TICK_RATE: int = 20
const TICK_SEC: float = 1.0 / TICK_RATE

## Metres per elevation level before MapConfig.size_scale (the 3D view draws one level one cell high).
const LEVEL_HEIGHT_M: float = 20.0

# --- Squads and movement ---
const SQUAD_SIZE: int = 9
## Gap between neighbours in a formation.
const SPACING_M: float = 5.0
## Infantry on foot and a vehicle of the prototype; unit cards have their own
## (UnitType.FIELD_MPS). Not a real walking pace: a squad reaches the nearest point of
## 河谷 (about 830 m) in some 3 minutes (tools/measure_walk.gd).
const WALK_MPS: float = 4.5
const VEHICLE_MPS: float = 8.0
## Speed factor per Soldier.Stance (stand, crouch, prone).
const STANCE_SPEED: Array[float] = [1.0, 0.6, 0.25]
## A soldier further than this from where it should be runs to catch up.
const CATCH_UP_M: float = 3.0
const RUN_FACTOR: float = 2.0
## The squad leader slows down when anyone lags further than this behind.
const COHESION_M: float = 20.0
const COHESION_SLOW: float = 0.3
## Cells of its way a squad remembers, for men cut off by a cliff or a wall.
const TRAIL_CELLS: int = 64
## How fast a squad turns to face its way (fraction of the gap per second).
const TURN_RATE: float = 3.0
## Paths searched per tick at most; other orders wait their turn.
const PATHS_PER_TICK: int = 3
## Cells the path search may close in one tick (a long search goes on next
## tick), and how hard it leans on the straight line (Pathfinder.begin).
const PATH_CELLS_PER_TICK: int = 600
const PATH_WEIGHT: float = 1.4

# --- Fire and movement (a squad ordered on under contact) ---
## One half goes this far forward of the other, then they swap; a half that
## has not made it swaps anyway after BOUND_MAX_SEC.
const BOUND_M: float = 15.0
const BOUND_MAX_SEC: float = 20.0
## Fewer fit soldiers than this stay together.
const BOUND_MIN_MEN: int = 4
## How far the half that holds looks for cover.
const BOUND_COVER_M: float = 10.0

# --- Thinking and level of detail ---
## Each squad looks for enemies this often (staggered by id).
const THINK_SEC: float = 0.5
## Squads with no enemy within this distance update their soldiers only
## every FAR_UPDATE_TICKS ticks.
const NEAR_M: float = 700.0
const FAR_UPDATE_TICKS: int = 4
## Group bonuses (Army.refresh) are worked out every this many ticks (and at
## once when a squad changes group), so a squad settles up to this late.
const GROUP_REFRESH_TICKS: int = 5

# --- Generals leading squads (core_redesign.md sections 6 and 10) ---
## The generals think once a second (SquadLeader.think), half a second off
## the whole second.
const LEADER_TICKS: int = TICK_RATE
const LEADER_PHASE: int = TICK_RATE / 2
## Gap between squads (or vehicles) side by side in a general's line.
const GROUP_LINE_SPACING_M: float = 50.0
## A screen (掩護) is a thinner, wider line.
const GROUP_SCREEN_SPACING_M: float = 100.0
## Recon and artillery stand this far behind the front rank.
const GROUP_REAR_RANK_M: float = 60.0
## A squad within this of its spot is in place.
const GROUP_ARRIVE_M: float = 15.0
## Squads whose standing soldiers' average morale drops below this fall
## back GeneralRules.FALLBACK_M towards home; they rejoin once back there and
## their morale is up to GROUP_REJOIN_MORALE.
const GROUP_FALLBACK_MORALE: float = 40.0
const GROUP_REJOIN_MORALE: float = 80.0
## A squad with at least this share of its standing soldiers prone from
## suppression (or broken) counts as pinned down for 戰報.
const GROUP_PINNED_SOLDIERS: float = 0.5

## Spatial hash bucket size.
const HASH_CELL_M: float = 25.0
## Line-of-sight answers kept before the cache starts over.
const LOS_CACHE_MAX: int = 50000

# --- Soldiers ---
const SOLDIER_HP: float = 100.0
const MORALE_START: float = 100.0
const MORALE_LOSS_SQUADMATE: float = 12.0
## Of that, this much already when he goes down wounded.
const MORALE_LOSS_WOUNDED: float = 6.0
## On top when it is the leader.
const MORALE_LOSS_LEADER: float = 10.0
## Lost per second while pinned (suppression at PINNED_AT or more).
const MORALE_PINNED_PER_SEC: float = 2.0
const MORALE_RECOVER_PER_SEC: float = 2.0
## Recovery is this much slower while nobody leads the squad.
const LEADERLESS_RECOVER: float = 0.5
## Seconds until the next man takes over from a fallen leader.
const LEADER_GAP_SEC: float = 8.0
## Below this morale a soldier is shaken: he stops shooting and falls back
## to cover SHAKEN_BACK_M away from the threat until he is up to MORALE_RALLY.
const MORALE_BREAK: float = 30.0
const MORALE_RALLY: float = 50.0
const SHAKEN_BACK_M: float = 30.0
## A squad's special weapon (machine gun, missile) lying with a fallen man
## is picked up by a rifleman within FETCH_M; it takes FETCH_SEC.
const FETCH_M: float = 45.0
const FETCH_REACH_M: float = 2.0
const FETCH_SEC: float = 2.0

# --- Weapons ---
const RIFLE_RANGE_M: float = 300.0
const RIFLE_DAMAGE: float = 35.0
const RIFLE_COOLDOWN_SEC: float = 1.5
const RIFLE_HIT_NEAR: float = 0.5
const RIFLE_HIT_FAR: float = 0.12
const RIFLE_SUPPRESS: float = 8.0

const MG_RANGE_M: float = 400.0
const MG_DAMAGE: float = 25.0
const MG_COOLDOWN_SEC: float = 0.4
const MG_HIT_NEAR: float = 0.3
const MG_HIT_FAR: float = 0.06
const MG_SUPPRESS: float = 14.0

const VEHICLE_MG_RANGE_M: float = 450.0
const VEHICLE_MG_DAMAGE: float = 30.0
const VEHICLE_MG_COOLDOWN_SEC: float = 0.3
const VEHICLE_MG_HIT_NEAR: float = 0.35
const VEHICLE_MG_HIT_FAR: float = 0.08
const VEHICLE_MG_SUPPRESS: float = 16.0

## Damage factor of small arms against a vehicle's armour.
const VEHICLE_ARMOR: float = 0.05
const VEHICLE_HP: float = 600.0

# --- Card vehicles in a match (Peanut 2026-12-21: one entity per vehicle) ---
## Card weapons and health are for a whole formation in the old unit model:
## damage and each vehicle's share of the health are multiplied by this so a
## card gun sits on the rifle's scale (infantry card 10 damage, rifle 35).
const CARD_DAMAGE_SCALE: float = 3.5
## Card ranges were compressed (infantry 5 cells, 100 m; rifle 300 m).
const CARD_RANGE_SCALE: float = 3.0
## A vehicle without a gun does not follow an attack nearer to a known enemy.
const UNARMED_WARY_M: float = 300.0
## Hit chance of a card vehicle's main gun at point blank and at max range.
const MAIN_GUN_HIT_NEAR: float = 0.7
const MAIN_GUN_HIT_FAR: float = 0.2
## Shells at somebody the side's recon sees (Vision.marked) aim as if their
## chance were this much better: they fall about 30% closer (starting value).
const MARKED_LOB: float = 2.0
## Each point of armour above the weapon's penetration cuts damage this much
## more (rifle, penetration 0, against a tank's 14: about 5 %).
const ARMOR_K: float = 1.4
## Guns that lob (自走砲、火箭車、迫擊砲) leave targets closer than this; a
## miss lands this far off the target.
const INDIRECT_MIN_M: float = 80.0
const INDIRECT_SCATTER_MIN_M: float = 8.0
const INDIRECT_SCATTER_MAX_M: float = 35.0
## Armour and damage by the side a shot comes from: the front is what lies
## within 60 degrees of the heading, the rear the same behind.
const FRONT_DOT: float = 0.5
const SIDE_ARMOR: float = 0.6
const REAR_ARMOR: float = 0.4
const SIDE_DAMAGE: float = 1.3
const REAR_DAMAGE: float = 1.7
## Cosine and sine of the turn in one tick: hulls 40 degrees a second (2 a
## tick), turrets 60 (3 a tick). Constants, so no trigonometry in the sim.
const HULL_TURN: Vector2 = Vector2(0.99939083, 0.03489950)
const TURRET_TURN: Vector2 = Vector2(0.99862953, 0.05233596)
## A vehicle's machine gun swings on its own mount, 120 degrees a second (6 a
## tick); a man turns 180 (9 a tick).
const MG_TURN: Vector2 = Vector2(0.99452190, 0.10452846)
const MAN_TURN: Vector2 = Vector2(0.98768834, 0.15643447)
## A vehicle drives only when it points this much (cosine) its way, and its
## main gun fires only when the turret points this much at the target.
const DRIVE_DOT: float = 0.7
const AIM_DOT: float = 0.99
## A gunner still laying the gun looks again this soon.
const AIM_RETRY_SEC: float = 0.2
## The same for a man with his rifle and for a machine gun on its mount
## (within 15 degrees), who look again sooner.
const HAND_AIM_DOT: float = 0.96592583
const HAND_RETRY_SEC: float = 0.1
## Out of contact, a gun stays on what it was laid on this long.
const AIM_HOLD_TICKS: int = 30
## A halted vehicle keeps its front to the last anti-armour shot this long.
const FACE_THREAT_SEC: float = 12.0
## Vehicles look out for each other (Traffic) every this many ticks.
const VEHICLE_PUSH_TICKS: int = 4
## Rounds carried (3B), by weapon name; a card weapon ("main") by its card.
const AMMO: Dictionary[StringName, int] = {&"rifle": 90, &"mg": 300, &"vehicle_mg": 500}
const CARD_AMMO: Dictionary[StringName, int] = {&"sniper": 25, &"javelin": 4, &"loitering": 3, &"bazooka": 6,
	&"thermobaric": 4, &"spg": 20, &"mrl": 8, &"mortar": 24, &"aa_vehicle": 40}
const CARD_AMMO_DEFAULT: int = 30
## Share of a full load refilled each second in supply.
const AMMO_REFILL_PER_SEC: float = 0.05
## Gap between the vehicles of one card when they come in.
const SECTION_SPACING_M: float = 18.0
## Damage each passenger takes when its vehicle is destroyed.
const PASSENGER_DAMAGE: float = 70.0
## Most damage a building coming down does to each man in it (evenly spread
## from none: about three in ten go down).
const COLLAPSE_DAMAGE: float = 140.0
## A squad boards when its leader is this close to the vehicle.
const BOARD_RANGE_M: float = 15.0
## Passengers get off this far behind the vehicle.
const UNLOAD_BACK_M: float = 10.0

## Each shot spreads half its suppression to the target's neighbours within this.
const SUPPRESS_SPLASH_M: float = 6.0
const SUPPRESS_SPLASH_FACTOR: float = 0.5
const SUPPRESS_MAX: float = 100.0
const SUPPRESS_DECAY_PER_SEC: float = 15.0
## At this much suppression a soldier goes prone...
const PRONE_AT: float = 40.0
## ...and at this much it stops moving.
const PINNED_AT: float = 70.0
## Hit chance × (1 − this × suppression / 100) for a suppressed shooter.
const SUPPRESS_ACCURACY: float = 0.6
## Behind cover and at PRONE_AT or more a man ducks: his shots come this many
## times further apart.
const DUCKED_RELOAD: float = 2.0
## Hit chance factor per target Stance (stand, crouch, prone).
const STANCE_HIT: Array[float] = [1.0, 0.75, 0.5]
const MOVING_HIT: float = 0.8
## Hit chance factor of a shooter on the move.
const FIRE_ON_MOVE: float = 0.5
## A pinned man counts as this many times further away (squared) when others
## pick a target, so fire shifts to whoever still shoots back.
const PINNED_TARGET_SCORE: float = 3.0

# --- Cover (hit chance × (1 − cover)) ---
const COVER_FOREST: float = 0.35
## In a collapsed building, and among felled trees.
const COVER_RUBBLE: float = 0.5
const COVER_FELLED: float = 0.2
const COVER_BESIDE_BUILDING: float = 0.45
## In a building (Garrison): at a window.
const COVER_BUILDING: float = 0.5
const COVER_TRENCH: float = 0.6
const COVER_MG_NEST: float = 0.6
const COVER_OBS_POST: float = 0.3
## How far from its formation slot a soldier goes looking for cover.
const COVER_SEARCH_M: float = 45.0
## Keep this far inside a cover cell's edge.
const COVER_INSET_M: float = 1.0

## A place this much further away (per metre) is worth that much less cover.
const COVER_TRAVEL_COST: float = 0.004
## Squadmates keep this far apart in cover.
const COVER_ELBOW_M: float = 2.2
## A building covers a side when at least this share of the way to the
## shooter points at it.
const COVER_BUILDING_SIDE: float = 0.38
## Behind a halted or wrecked vehicle: its cover, and how far behind it one
## may stand.
const COVER_VEHICLE: float = 0.5
const VEHICLE_LEE_M: float = 4.5
## Full cover would take this share off the suppression of a shot.
const COVER_STEADIES: float = 0.6
## Soldiers look for a better place this often (in squad thinks), or at once
## when their spot or the threat has moved this far.
const COVER_RETHINK: int = 6
const COVER_SEARCHES_PER_TICK: int = 20
const COVER_STALE_M: float = 5.0
const THREAT_STALE_M: float = 40.0
## A squad stays in cover this long after losing sight of the enemy or
## being shot at.
const ALERT_SEC: float = 5.0

# --- Wounds and medics ---
## Chance that lethal damage wounds instead of killing.
const WOUND_CHANCE: float = 0.6
const BLEED_OUT_SEC: float = 30.0
const REVIVE_SEC: float = 4.0
const REVIVE_REACH_M: float = 2.0
const REVIVED_HP: float = 40.0
