class_name UnitRatings
extends RefCounted
## What a unit type is for, worked out from the numbers the match itself uses
## (UnitType, SquadLoadout, SoldierWeapon, SoldierRules), so a balance change
## shows on the cards by itself. For the UI only: nothing in the simulation
## reads it. Estimates are at medium range, head on, out of cover.

## What it is mainly for; also the kinds of threat in `weak_to`.
enum Role { ANTI_INFANTRY, ANTI_ARMOR, ASSAULT, ARTILLERY, RECON, TRANSPORT, ANTI_AIR, ENGINEER }
## What it shoots at.
enum Target { INFANTRY, LIGHT, HEAVY }

const ROLE_NAMES: Array[String] = ["反步兵", "反裝甲", "主力", "火砲", "偵察", "載運", "防空", "工程"]
const TARGET_NAMES: Array[String] = ["步兵", "輕裝甲", "重裝甲"]
## Vehicles with this much armour are heavy, about where autocannons stop
## going through.
const HEAVY_ARMOR: int = 10
## Sees this many times as far as the usual type: a scout.
const RECON_SIGHT: float = 1.5
## Attack for its weight against the typical armed type: from here on it is
## good (one mark) and very good (two marks).
const GOOD_AT: float = 1.2
const VERY_GOOD_AT: float = 2.0
## Loss to one kind of threat against its average loss: from here on that
## kind is what to keep it away from.
const WEAK_AT: float = 1.25
const MAX_WEAK: int = 2

var id: StringName = &""
var role: Role = Role.ENGINEER
## Damage per second of the whole card on each Target.
var attack: Array[float] = [0.0, 0.0, 0.0]
## 0 (not its job) to 2 (very good) against each Target.
var good: Array[int] = [0, 0, 0]
var weak_to: Array[Role] = []
var health: float = 0.0
## Metres and metres per second in the match.
var range_m: float = 0.0
var sight_m: float = 0.0
var speed_mps: float = 0.0
var carries: bool = false

static var _all: Dictionary[StringName, UnitRatings] = {}


## Ratings of unit type `unit_id`; null for what is not a ground unit card.
static func of(unit_id: StringName) -> UnitRatings:
	if _all.is_empty():
		_build()
	return _all.get(unit_id)


## The highest `value` (a UnitRatings -> float) of any type, for full bars.
static func most(value: Callable) -> float:
	if _all.is_empty():
		_build()
	var out: float = 0.0
	for r: UnitRatings in _all.values():
		out = maxf(out, value.call(r))
	return out


static func target_of(t: UnitType) -> Target:
	if t.kind == UnitType.Kind.INFANTRY:
		return Target.INFANTRY
	return Target.HEAVY if t.armor >= HEAVY_ARMOR else Target.LIGHT


static func _build() -> void:
	var types: Dictionary[StringName, UnitType] = {}
	for unit_id: StringName in UnitType.ids():
		if DeployOrder.order_for(unit_id) != &"":
			types[unit_id] = UnitType.of(unit_id)
	# On each type: damage per second of every other type's card, by weight.
	var against: Dictionary[StringName, Dictionary] = {}
	for a: StringName in types:
		var guns: Array[SoldierWeapon] = weapons(types[a])
		against[a] = {}
		for b: StringName in types:
			against[a][b] = damage_per_sec(guns, types[b])
	var usual_sight: float = _median(types.values().map(func(t: UnitType) -> float: return t.vision_m))
	for a: StringName in types:
		_all[a] = _measure(types[a], against[a], types)
	_grade(types)
	for a: StringName in types:
		_all[a].role = _role(types[a], _all[a], usual_sight)
	for a: StringName in types:
		_all[a].weak_to = _threats(a, against, types)


static func _measure(t: UnitType, on: Dictionary, types: Dictionary[StringName, UnitType]) -> UnitRatings:
	var r: UnitRatings = UnitRatings.new()
	r.id = t.id
	var foot: bool = t.kind == UnitType.Kind.INFANTRY
	r.health = t.figures * SoldierRules.SOLDIER_HP if foot else t.max_hp * SoldierRules.CARD_DAMAGE_SCALE
	r.speed_mps = SoldierRules.WALK_MPS if foot else SoldierRules.VEHICLE_MPS * t.speed_mps / SoldierRules.CARD_SPEED_REF_MPS
	r.sight_m = t.vision_m * Vision.VISION_SCALE
	r.carries = t.transport_capacity > 0
	for w: SoldierWeapon in weapons(t):
		if w.vs_soldiers or w.vs_vehicles:
			r.range_m = maxf(r.range_m, w.range_m)
	var seen: Array[int] = [0, 0, 0]
	for b: StringName in on:
		var target: Target = target_of(types[b])
		r.attack[target] += on[b]
		seen[target] += 1
	for i: int in seen.size():
		r.attack[i] /= maxi(1, seen[i])
	return r


## Every gun of a fresh card of type `t`, one entry each.
static func weapons(t: UnitType) -> Array[SoldierWeapon]:
	var out: Array[SoldierWeapon] = []
	if t.kind != UnitType.Kind.INFANTRY:
		if t.weapon != null:
			var main: SoldierWeapon = SoldierWeapon.from_card(t.weapon)
			for i: int in t.figures:
				out.append(main)
				if not t.weapon.indirect and main.pierce >= SoldierWorld.MG_FROM_PIERCE:
					out.append(SoldierWeapon.vehicle_mg())
		return out
	# As Simulation.spawn_squad arms them.
	var sq: Squad = Squad.new()
	sq.type = t
	for i: int in t.figures:
		var s: Soldier = Soldier.new()
		s.slot = i
		var gunner: bool = i == 1 and SquadLoadout.is_rifle_card(t.id) and t.figures >= Simulation.SQUAD_MG_FROM
		s.weapon = SoldierWeapon.machine_gun() if gunner else SoldierWeapon.rifle()
		sq.soldiers.append(s)
	SquadLoadout.apply(sq)
	for s: Soldier in sq.soldiers:
		out.append(s.weapon)
	return out


static func damage_per_sec(guns: Array[SoldierWeapon], target: UnitType) -> float:
	var on_foot: bool = target.kind == UnitType.Kind.INFANTRY
	var sum: float = 0.0
	for w: SoldierWeapon in guns:
		if not (w.vs_soldiers if on_foot else w.vs_vehicles):
			continue
		var hit: float = (w.hit_near + w.hit_far) * 0.5
		var men: float = _men_in_blast(w.splash_m, target.figures) if on_foot else 1.0
		sum += SoldierCombat.damage(w, not on_foot, target.armor) * hit * men / w.cooldown_sec
	return sum


## How many men's worth of full damage a blast does in a squad of `men`.
static func _men_in_blast(radius_m: float, men: int) -> float:
	var near: float = PI * radius_m * radius_m / (SoldierRules.SPACING_M * SoldierRules.SPACING_M)
	# Damage falls off to nothing at the edge: a third of it on average.
	return 1.0 + maxf(0.0, minf(near, men) - 1.0) / 3.0


static func _grade(types: Dictionary[StringName, UnitType]) -> void:
	var best: Dictionary[StringName, float] = {}
	var job: Dictionary[StringName, int] = {}
	for target: int in Target.size():
		var usual: Array = []
		for a: StringName in types:
			if _all[a].attack[target] > 0.0:
				usual.append(_all[a].attack[target] / types[a].weight)
		var middle: float = maxf(0.001, _median(usual))
		for a: StringName in types:
			var share: float = _all[a].attack[target] / types[a].weight / middle
			_all[a].good[target] = 2 if share >= VERY_GOOD_AT else (1 if share >= GOOD_AT else 0)
			if share > best.get(a, 0.0):
				best[a] = share
				job[a] = target
	# Whatever it does best is its job, even when others do it better.
	for a: StringName in job:
		_all[a].good[job[a]] = maxi(1, _all[a].good[job[a]])


static func _role(t: UnitType, r: UnitRatings, usual_sight: float) -> Role:
	if t.weapon == null:
		return Role.TRANSPORT if r.carries else Role.ENGINEER
	if t.weapon.targets == Weapon.Targets.AIR_ONLY:
		return Role.ANTI_AIR
	if t.weapon.indirect:
		return Role.ARTILLERY
	if t.vision_m >= usual_sight * RECON_SIGHT:
		return Role.RECON
	if t.transport_capacity >= t.weight:
		return Role.TRANSPORT
	if t.weapon.targets == Weapon.Targets.ARMOR_ONLY:
		return Role.ANTI_ARMOR
	if t.weapon.penetration >= HEAVY_ARMOR:
		return Role.ASSAULT
	return Role.ANTI_INFANTRY


## The kinds of enemy that take the biggest share of its health for their
## weight, worst first. Kinds it is itself very good against are left out: they
## would read as "beats tanks, fears tanks".
static func _threats(b: StringName, against: Dictionary[StringName, Dictionary], types: Dictionary[StringName, UnitType]) -> Array[Role]:
	var sum: Dictionary[Role, float] = {}
	var count: Dictionary[Role, int] = {}
	for a: StringName in types:
		var kind: Role = _all[a].role
		if kind in [Role.ANTI_INFANTRY, Role.ANTI_ARMOR, Role.ASSAULT, Role.ARTILLERY]:
			sum[kind] = sum.get(kind, 0.0) + against[a][b] / types[a].weight
			count[kind] = count.get(kind, 0) + 1
	var bodies: Dictionary[Role, Array] = {}
	for a: StringName in types:
		bodies.get_or_add(_all[a].role, [0, 0, 0])[target_of(types[a])] += 1
	var mean: float = 0.0
	for kind: Role in sum:
		sum[kind] /= count[kind]
		mean += sum[kind] / sum.size()
	var out: Array[Role] = []
	for kind: Role in sum:
		var usual_body: int = bodies[kind].find(bodies[kind].max())
		if sum[kind] >= mean * WEAK_AT and _all[b].good[usual_body] < 2:
			out.append(kind)
	out.sort_custom(func(x: Role, y: Role) -> bool: return sum[x] > sum[y])
	return out.slice(0, MAX_WEAK)


static func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	values.sort()
	return values[values.size() / 2]
