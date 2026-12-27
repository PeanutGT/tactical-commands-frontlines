class_name UnitClip
extends RefCounted
## A short piece of real fighting that shows what a unit type does, played by
## ClipStage on the little map lab/clips (tools/make_clip_map.py). Nothing in
## it is acted: it is a match with these units in these places, so it follows
## every change to the rules and numbers. The type shown is always blue, from
## the west. Places are cells (20 m).

const MAP_DIR: String = "res://lab/clips"
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

## Whoever outranges a squad by this much is shown from afar.
const FAR_M: float = 600.0
## Which run of luck to show, where the first does not show it well.
const TAKES: Dictionary[StringName, int] = {&"tank": 3, &"tank_destroyer": 3, &"mrl": 3, &"mortar": 3, &"ifv": 2,
	&"infantry": 4, &"mech_infantry": 4, &"conscripts": 5}

enum Do { ATTACK, MOVE, BOARD, UNLOAD }


## `count` vehicles of a card at most (0: all of them), with `health` left.
class Cast:
	extends RefCounted
	var card: StringName
	var side: int
	var at: Vector2i
	var count: int
	var health: float

	func _init(p_card: StringName, p_side: int, x: int, y: int, p_count: int = 0, p_health: float = 1.0) -> void:
		card = p_card
		side = p_side
		at = Vector2i(x, y)
		count = p_count
		health = p_health


## At `sec`, cast member `who` does `what`: goes to `at`, or gets on or off
## cast member `with`.
class Cue:
	extends RefCounted
	var sec: float
	var who: int
	var what: Do
	var at: Vector2i
	var with: int

	func _init(p_sec: float, p_who: int, p_what: Do, x: int = 0, y: int = 0, p_with: int = 0) -> void:
		sec = p_sec
		who = p_who
		what = p_what
		at = Vector2i(x, y)
		with = p_with


## From `sec` on the camera looks at `at`, `wide` cells across.
class Shot:
	extends RefCounted
	var sec: float
	var at: Vector2
	var wide: float

	func _init(p_sec: float, x: float, y: float, p_wide: float) -> void:
		sec = p_sec
		at = Vector2(x, y)
		wide = p_wide


var cast: Array[Cast] = []
var cues: Array[Cue] = []
var shots: Array[Shot] = []
## The match runs unseen up to `start`, then `length` seconds are shown.
var start: float = 0.0
var length: float = 14.0
var chance: int = 1
## One line under the picture.
var caption: String = ""


## The clip of unit type `id`, picked by what the type is for.
static func of(id: StringName) -> UnitClip:
	var c: UnitClip = UnitClip.new()
	var r: UnitRatings = UnitRatings.of(id)
	c.chance = TAKES.get(id, 1)
	match r.role:
		UnitRatings.Role.ARTILLERY:
			c._artillery(id)
		UnitRatings.Role.TRANSPORT:
			c._transport(id)
		UnitRatings.Role.RECON:
			c._recon(id)
		UnitRatings.Role.ENGINEER, UnitRatings.Role.ANTI_AIR:
			if id == Recovery.CARD:
				c._recovery(id)
			else:
				c._drive(id)
		_:
			c._duel(id, r)
	return c


## Against what it is best at.
func _duel(id: StringName, r: UnitRatings) -> void:
	var t: UnitType = UnitType.of(id)
	var foot: bool = t.kind == UnitType.Kind.INFANTRY
	var best: int = r.good.find(r.good.max())
	if r.role == UnitRatings.Role.ANTI_ARMOR or t.armor >= UnitRatings.HEAVY_ARMOR:
		best = UnitRatings.Target.HEAVY
	shots.append(Shot.new(0.0, 56.5, 19.0, 20.0))
	if best == UnitRatings.Target.INFANTRY and SquadLoadout.is_rifle_card(id):
		# Behind the wall, against men coming over open ground.
		cast.append(Cast.new(id, P, 49, 19))
		cast.append(Cast.new(&"infantry", E, 55, 19))
		cues.append(Cue.new(0.0, 1, Do.MOVE, 52, 19))
		shots[0] = Shot.new(0.0, 52.0, 19.0, 13.0)
		length = 18.0
		caption = "靠掩體和步兵交火"
		return
	if best == UnitRatings.Target.INFANTRY and r.range_m > FAR_M:
		cast.append(Cast.new(id, P, 43, 19))
		cast.append(Cast.new(&"infantry", E, 60, 19))
		shots[0] = Shot.new(0.0, 51.5, 19.0, 24.0)
		caption = "在遠處壓制步兵"
		return
	cast.append(Cast.new(id, P, 51 if foot else 49, 19))
	match best:
		UnitRatings.Target.INFANTRY:
			cast.append(Cast.new(&"infantry", E, 62, 19))
			caption = "對上步兵"
		UnitRatings.Target.LIGHT:
			cast.append(Cast.new(&"apc", E, 62, 19, 3))
			caption = "對上輕型裝甲"
		_:
			cast.append(Cast.new(&"tank", E, 62, 19, 1 if foot else 3))
			caption = "對上重型裝甲"
	if not foot:
		cues.append(Cue.new(0.0, 0, Do.ATTACK, 55, 19))


## The guns, then where their shells fall; scouts of its side see for it.
func _artillery(id: StringName) -> void:
	cast.append(Cast.new(id, P, 38, 19))
	cast.append(Cast.new(&"sf_recon", P, 54, 15))
	cast.append(Cast.new(&"infantry", E, 63, 18))
	cast.append(Cast.new(&"infantry", E, 64, 22))
	shots.append(Shot.new(0.0, 38.5, 19.0, 15.0))
	shots.append(Shot.new(5.0, 62.0, 19.5, 18.0))
	length = 18.0
	caption = "偵察標定，遠處砲擊"


func _recon(id: StringName) -> void:
	cast.append(Cast.new(id, P, 53, 16))
	cast.append(Cast.new(&"mortar", P, 38, 21))
	cast.append(Cast.new(&"infantry", E, 65, 18))
	shots.append(Shot.new(0.0, 59.0, 18.0, 20.0))
	length = 16.0
	caption = "看得遠，替火砲標定目標"


## Drives a squad up and lets it off.
func _transport(id: StringName) -> void:
	cast.append(Cast.new(id, P, 46, 23, 2))
	cast.append(Cast.new(&"infantry", P, 45, 23))
	cast.append(Cast.new(&"infantry", E, 64, 22))
	cues.append(Cue.new(0.0, 1, Do.BOARD, 0, 0, 0))
	cues.append(Cue.new(4.0, 0, Do.MOVE, 53, 23))
	cues.append(Cue.new(20.0, 0, Do.UNLOAD))
	start = 8.0
	length = 22.0
	shots.append(Shot.new(0.0, 54.0, 22.0, 20.0))
	caption = "載步兵上前線，下車作戰"


func _recovery(id: StringName) -> void:
	cast.append(Cast.new(id, P, 54, 20))
	cast.append(Cast.new(&"tank", P, 57, 20, 2, 0.3))
	shots.append(Shot.new(0.0, 55.5, 20.0, 13.0))
	start = 5.0
	caption = "停下來修理附近受損的車輛"


## Nothing to do in a fight yet: it only drives by.
func _drive(id: StringName) -> void:
	cast.append(Cast.new(id, P, 46, 23))
	cues.append(Cue.new(0.0, 0, Do.MOVE, 66, 23))
	shots.append(Shot.new(0.0, 54.0, 23.0, 18.0))
	caption = "行進（目前在對局裡沒有作戰用途）"


# --- Playing it ---------------------------------------------------------------

## A match with the cast in place; `members` gets each one's units.
func make_match(members: Array[Array]) -> Simulation:
	var sim: Simulation = Simulation.new(MapLoader.load_map(MAP_DIR), chance)
	for c: Cast in cast:
		var before: Dictionary = {}
		for u: GroupUnit in units_in(sim):
			before[u] = true
		sim.field_card(c.card, c.side, c.at)
		var got: Array = units_in(sim).filter(func(u: GroupUnit) -> bool: return not before.has(u))
		for i: int in range(got.size() - 1, -1, -1):
			var v: CombatVehicle = got[i] as CombatVehicle
			if v == null:
				continue
			if c.count > 0 and i >= c.count:
				sim.soldier_world.remove_vehicle(v)
				got.remove_at(i)
			else:
				v.hp = v.max_hp * c.health
		members.append(got)
	return sim


static func units_in(sim: Simulation) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	if sim.soldier_world != null:
		out.append_array(sim.soldier_world.squads)
		out.append_array(sim.soldier_world.vehicles)
	return out


## Steps `sim` once and gives the orders due at its new time.
func step(sim: Simulation, members: Array[Array]) -> void:
	for q: Cue in cues:
		if roundi(q.sec * Simulation.TICK_RATE) == sim.tick:
			sim.issue(_command(q, members))
	sim.step()


func _command(q: Cue, members: Array[Array]) -> SimCommand:
	var ids: PackedInt32Array = PackedInt32Array(members[q.who].map(func(u: GroupUnit) -> int: return u.id))
	match q.what:
		Do.BOARD:
			return SimCommand.board(P, ids, (members[q.with][0] as GroupUnit).id)
		Do.UNLOAD:
			return SimCommand.unload(P, ids)
	return SimCommand.move(P, ids, q.at, false, q.what == Do.ATTACK)


func shot_at(sec: float) -> Shot:
	var out: Shot = shots[0]
	for s: Shot in shots:
		if s.sec <= sec:
			out = s
	return out
