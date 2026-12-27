class_name GeneralSkills
extends RefCounted
## What each general's command skill (指揮技, docs/core_redesign.md section 5)
## does when the player uses it. Skills that only change stats while they run
## (突破) do it through Army._mods; the rest act here. Starting values below
## are invented.

const BREAKTHROUGH: StringName = &"breakthrough"
const AMBUSH: StringName = &"ambush"
const AIRDROP: StringName = &"airdrop_supply"
const DECRYPT: StringName = &"decrypt"
## SupportEffect card id of a running 破譯 (ends the enemy reveal).
const DECRYPT_EFFECT: StringName = &"general_decrypt"

## 伏擊: the first volley of each member does this much more damage. The
## volley is every shot within AMBUSH_VOLLEY_SEC of the unit's first shot
## after the skill; a unit that has not fired yet keeps the bonus.
const AMBUSH_BONUS: float = 0.5
const AMBUSH_VOLLEY_SEC: float = 3.0
const AMBUSH_VOLLEY_TICKS: int = int(AMBUSH_VOLLEY_SEC * Simulation.TICK_RATE)
## 空投補給: each member gets back this share of its full strength.
const AIRDROP_SHARE: float = 0.2


## Uses general `i`'s command skill on the whole army of `side`; false
## (nothing happens) with no such general or while it cools down.
static func use(sim: Simulation, side: int, i: int) -> bool:
	var a: Army = sim.armies[side]
	if a == null or not a.start_skill(i, sim.tick):
		return false
	var skill: CommandSkill = a.generals[i].skill
	var members: Array[GroupUnit] = sim.group_units().filter(func(u: GroupUnit) -> bool: return a.eligible(u))
	match skill.id:
		AMBUSH:
			for u: GroupUnit in members:
				u.ambush_armed = true
		AIRDROP:
			for m: GroupUnit in members:
				if m is Squad:
					Support.mend_squad(sim.soldier_world, m as Squad, AIRDROP_SHARE)
				elif m is CombatVehicle:
					var v: CombatVehicle = m as CombatVehicle
					v.hp = minf(v.max_hp, v.hp + v.max_hp * AIRDROP_SHARE)
				else:
					var u: SimUnit = m as SimUnit
					u.hp = minf(u.max_hp(), u.hp + u.max_hp() * AIRDROP_SHARE)
		DECRYPT:
			var e: SupportEffect = SupportEffect.new()
			e.card = DECRYPT_EFFECT
			e.side = side
			e.skill = true
			e.ticks_left = maxi(1, roundi(skill.duration_sec * Simulation.TICK_RATE))
			sim.vision.reveal[side] += 1
			sim.effects.append(e)
	# Stat changes of a lasting skill (突破) apply from this tick.
	a.refresh(sim.group_units(), sim.tick)
	return true


## Damage multiplier of `u`'s shot at `tick` from 伏擊.
static func ambush_mult(u: GroupUnit, tick: int) -> float:
	if u.ambush_armed or tick - u.ambush_tick <= AMBUSH_VOLLEY_TICKS:
		return 1.0 + AMBUSH_BONUS
	return 1.0


## `u` fires at `tick`: an armed ambush turns into its first volley.
static func fired(u: GroupUnit, tick: int) -> void:
	u.fired_tick = tick
	if u.ambush_armed:
		u.ambush_armed = false
		u.ambush_tick = tick


## 破譯 is running for `side`: the enemy's hand and next card are shown.
static func decrypting(sim: Simulation, side: int) -> bool:
	for e: SupportEffect in sim.effects:
		if e.side == side and e.card == DECRYPT_EFFECT:
			return true
	return false
