extends SceneTree
## What every skill card and command skill does to squads and vehicles:
##   godot --headless --path . --script res://tools/measure_skills.gd -- [plain|res://maps/hegu] [scene]
## `plain` (the default) is an open field with a point and an HQ a side; a
## real map takes about 10 s to load for every scene.
## `scene`: only those whose name holds it (march, fire, heal, shell, guard, see, field),
## so the parts can run side by side.
## Each one is played through its real command (from the hand, paid for)
## next to the same scene without it, over SEEDS seeds. The other
## side holds its fire unless the scene is about its fire. No AI plays.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEEDS: int = 3
const LINEUP: Array[StringName] = [&"su_jiyue", &"casimir_lerot", &"augusta_black", &"yan_huaijin"]
const NONE: StringName = &""

var _dir: String = "plain"
var _spot: Vector2i
var _why: String = ""
var _only: String = ""


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_dir = args[0]
	if args.size() > 1:
		_only = args[1]
	_spot = _open_spot(_map())
	print("%s, open ground at %s" % [_dir, _spot])
	if _wants("march"):
		for card: StringName in [&"forced_march", &"armored_assault", &"emergency_withdraw", &"breakthrough"]:
			_row(card, "m moved in 9 s: squad, tank, apc", _march)
	if _wants("fire"):
		_row(&"fire_suppression", "damage done in 12 s: squad at men, tank at tank, spg at men", _fire)
		_row(&"ambush", "damage done in the first volley: squad at men, tank at tank, spg at men", _volley)
	if _wants("heal"):
		for card: StringName in [&"field_mend", &"airdrop_supply", &"field_repair"]:
			_row(card, "strength % (from 50): squad, tank, its section mate, scout car", _heal)
	for card: StringName in [&"artillery", &"line_barrage", &"barrage", &"precision_missile"]:
		if _wants("shell_" + card):
			for foe: StringName in [&"infantry", &"tank", &"scout_car"]:
				_row(card, "enemy hp % lost: " + foe, _shell.bind(foe))
	if _wants("guard"):
		for card: StringName in [&"aps", &"addon_armor"]:
			_row(card, "hp % lost in 10 s to tanks: tank section, apcs", _under_fire)
	if _wants("see"):
		_row(&"smoke", "shots at us in 10 s; % of the time seen", _hidden)
		_row(&"drone_recon", "enemies seen far off, of 3", _seen)
		_row(&"decrypt", "enemies seen far off, of 3", _seen)
	if _wants("field"):
		_row(&"airborne_reinforce", "squads, men", _drop)
		_row(&"call_reserves", "seconds until trained, units in", _train)
		_row(&"supply_convoy", "supply after 90 s", _convoy)
	quit()


func _wants(part: String) -> bool:
	return _only == "" or part.contains(_only)


func _row(card: StringName, what: String, scene: Callable) -> void:
	var sums: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
	_why = ""
	for seed_value: int in range(1, SEEDS + 1):
		for with: int in 2:
			var got: Array = scene.call(_match(seed_value), card if with == 1 else NONE)
			sums[with].resize(got.size())
			for i: int in got.size():
				sums[with][i] += float(got[i]) / SEEDS
	var parts: PackedStringArray = PackedStringArray()
	for i: int in sums[0].size():
		parts.append("%.1f -> %.1f" % [sums[0][i], sums[1][i]])
	print("%-20s %s\n    %s%s" % [card, what, "   ".join(parts), "   REFUSED: " + _why if _why != "" else ""])


func _map() -> GameMap:
	if _dir != "plain":
		return MapLoader.load_map(_dir)
	var rows: Array[String] = []
	for y: int in 40:
		rows.append(("hh" if y in [19, 20] else "pp") + ".".repeat(8) + ("yyy" if y in [30, 31, 32] else "...") + ".".repeat(64)
			+ ("yyy" if y in [8, 9, 10] else "...") + ".".repeat(8) + ("hh" if y in [19, 20] else "ee"))
	var map: GameMap = TestCase.map_from_rows(rows)
	map.config.hand_size = 4
	map.config.supply_cap = 30
	map.config.start_points = 1
	return map


func _match(seed_value: int) -> Simulation:
	var map: GameMap = _map()
	map.config.weight_cap = 400
	var sim: Simulation = Simulation.new(map, seed_value)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	sim.setup_army(P, LINEUP)
	sim.setup_army(E, LINEUP)
	return sim


## A cell with open ground 30 cells to its right and 6 up and down.
func _open_spot(map: GameMap) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_n: int = -1
	for y: int in range(8, map.height - 8, 2):
		for x: int in range(6, map.width - 34, 2):
			var n: int = 0
			for dy: int in range(-6, 7):
				for dx: int in range(-4, 31):
					var c: Vector2i = Vector2i(x + dx, y + dy)
					var t: int = map.terrain_at(c)
					n += 1 if (t == Terrain.Type.PLAIN or t == Terrain.Type.ROAD) and map.elevation_at(c) == map.elevation_at(Vector2i(x, y)) else 0
			if n > best_n:
				best_n = n
				best = Vector2i(x, y)
	return best


## Plays `card` (a skill card or a general's command skill) as a player would.
func _play(sim: Simulation, card: StringName, at: Vector2i, at2: Vector2i = Vector2i(-1, -1)) -> void:
	if card == NONE:
		sim.step()
		return
	for i: int in LINEUP.size():
		if sim.armies[P].generals[i].skill.id == card:
			sim.issue(SimCommand.general_skill(P, i))
			sim.step()
			if sim.armies[P].skill_cooldown_left(i, sim.tick) <= 0.0:
				_why = "not started"
			return
	var s: SideState = sim.sides[P]
	s.hand[0] = card
	s.supply = 15.0
	sim.issue(SimCommand.deploy(P, 0, card, at, at2))
	sim.step()
	if sim.last_deploy[P] != Simulation.Deploy.OK:
		_why = Simulation.Deploy.keys()[sim.last_deploy[P]]
	while sim.effects.any(func(e: SupportEffect) -> bool: return e.delay > 0):
		sim.step()


func _put(sim: Simulation, id: StringName, side: int, off: Vector2i, g: int = Army.IDLE) -> GroupUnit:
	return sim.field_card(id, side, passable_near(sim.map, _spot + off, id), g)


static func passable_near(map: GameMap, cell: Vector2i, id: StringName) -> Vector2i:
	for off: Vector2i in Simulation.slot_offsets(64):
		if map.in_bounds(cell + off) and Movement.passable(map, cell + off, UnitType.of(id).vehicle):
			return cell + off
	return cell


static func _cell(sim: Simulation, u: GroupUnit) -> Vector2i:
	return Vector2i(sim.world_cells(u).floor())


## Steps `sec` seconds; `quiet`: this side does not shoot.
func _run(sim: Simulation, sec: float, quiet: int = -1, each: Callable = Callable()) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		if quiet >= 0:
			for s: Soldier in sim.soldier_world.soldiers:
				if s.side == quiet:
					s.cooldown = 9.0
			for v: CombatVehicle in sim.soldier_world.vehicles:
				if v.side == quiet:
					v.cooldown = 9.0
					v.mg_cooldown = 9.0
		sim.step()
		if each.is_valid():
			each.call()


## Health left, all the men of a squad or a vehicle's whole section.
static func _hp(sim: Simulation, u: GroupUnit) -> float:
	var hp: float = 0.0
	if u is Squad:
		for s: Soldier in (u as Squad).soldiers:
			hp += s.hp if s.is_ok() else 0.0
		return hp
	for v: CombatVehicle in sim.soldier_world.section((u as CombatVehicle).section):
		hp += v.hp if not v.dead else 0.0
	return hp


static func _full(sim: Simulation, u: GroupUnit) -> float:
	var hp: float = 0.0
	if u is Squad:
		for s: Soldier in (u as Squad).soldiers:
			hp += s.max_hp()
		return hp
	for v: CombatVehicle in sim.soldier_world.section((u as CombatVehicle).section):
		hp += v.max_hp
	return hp


# --- Scenes --------------------------------------------------------------------

func _march(sim: Simulation, card: StringName) -> Array:
	var us: Array[GroupUnit] = [_put(sim, &"infantry", P, Vector2i(0, -4), 0), _put(sim, &"tank", P, Vector2i(0, 0), 0), _put(sim, &"apc", P, Vector2i(0, 4), 0)]
	_run(sim, 1.0)
	if card == &"emergency_withdraw":
		_play(sim, card, _cell(sim, us[1]))
	for u: GroupUnit in us:
		sim.issue(SimCommand.move(P, PackedInt32Array([u.id]), _cell(sim, u) + Vector2i(28, 0)))
	_run(sim, 3.0)
	if card != &"emergency_withdraw":
		_play(sim, card, _cell(sim, us[1]))
	else:
		sim.step()
	var from: Array = us.map(func(u: GroupUnit) -> Vector2: return sim.world_cells(u))
	_run(sim, 9.0)
	var out: Array = []
	for i: int in us.size():
		out.append(sim.world_cells(us[i]).distance_to(from[i]) * sim.map.config.meters_per_cell)
	return out


func _fire(sim: Simulation, card: StringName) -> Array:
	return _damage(sim, card, 12.0, false)


func _volley(sim: Simulation, card: StringName) -> Array:
	return _damage(sim, card, 12.0, true)


## Three duels far apart: what ours do to targets that never die or shoot.
func _damage(sim: Simulation, card: StringName, sec: float, first: bool) -> Array:
	var out: Array = [0.0, 0.0, 0.0]
	var pairs: Array = [[&"infantry", &"infantry", 6], [&"tank", &"tank", 12], [&"spg", &"infantry", 22]]
	for k: int in pairs.size():
		var one: Simulation = _match(sim._seed)
		var u: GroupUnit = _put(one, pairs[k][0], P, Vector2i(0, 0), 0)
		one.step()
		_play(one, card, _cell(one, u))
		var foe: GroupUnit = _put(one, pairs[k][1], E, Vector2i(pairs[k][2], 0))
		_put(one, &"sf_recon", P, Vector2i(pairs[k][2] - 5, 4))
		var sum: Array[float] = [0.0]
		var shooter: GroupUnit = u
		_run(one, sec, E, func() -> void:
			if not first or (shooter.fired_tick >= 0 and one.tick - maxi(shooter.ambush_tick, 0) <= 200):
				sum[0] += _full(one, foe) - _hp(one, foe)
			if foe is Squad:
				for s: Soldier in (foe as Squad).soldiers:
					s.state = Soldier.State.OK
					s.hp = s.max_hp()
			else:
				for v: CombatVehicle in one.soldier_world.section((foe as CombatVehicle).section):
					v.hp = v.max_hp)
		out[k] = sum[0]
	return out


func _heal(sim: Simulation, card: StringName) -> Array:
	var sq: Squad = _put(sim, &"infantry", P, Vector2i(0, 0), 0) as Squad
	var tank: CombatVehicle = _put(sim, &"tank", P, Vector2i(4, 0), 0) as CombatVehicle
	var car: CombatVehicle = _put(sim, &"scout_car", P, Vector2i(0, 5), 0) as CombatVehicle
	sim.step()
	for s: Soldier in sq.soldiers:
		s.hp = s.max_hp() * 0.5
	for v: CombatVehicle in sim.vehicles_of(P):
		v.hp = v.max_hp * 0.5
	_play(sim, card, _cell(sim, tank))
	var mate: CombatVehicle = sim.soldier_world.section(tank.section)[-1]
	return [100.0 * _hp(sim, sq) / _full(sim, sq), 100.0 * tank.strength(), 100.0 * mate.strength(), 100.0 * car.strength()]


func _shell(sim: Simulation, card: StringName, foe_id: StringName) -> Array:
	var foe: GroupUnit = _put(sim, foe_id, E, Vector2i(14, 0))
	_put(sim, &"sf_recon", P, Vector2i(6, 5))
	_run(sim, 1.0, P)
	for q: Squad in sim.squads_of(P):
		for s: Soldier in q.soldiers:
			s.hp = 1000000.0
	var at: Vector2i = _cell(sim, foe)
	var before: float = _hp(sim, foe)
	_play(sim, card, at, at + Vector2i(0, 5) if card == &"barrage" else Vector2i(-1, -1))
	_run(sim, 7.0, P)
	return [100.0 * (before - _hp(sim, foe)) / _full(sim, foe)]


func _under_fire(sim: Simulation, card: StringName) -> Array:
	var out: Array = []
	for id: StringName in [&"tank", &"apc"]:
		var one: Simulation = _match(sim._seed)
		var u: GroupUnit = _put(one, id, P, Vector2i(0, 0))
		one.step()
		_play(one, card, _cell(one, u))
		_put(one, &"tank", E, Vector2i(12, 0))
		_run(one, 10.0, P)
		out.append(100.0 * (1.0 - _hp(one, u) / _full(one, u)))
	return out


func _hidden(sim: Simulation, card: StringName) -> Array:
	var u: GroupUnit = _put(sim, &"infantry", P, Vector2i(0, 0))
	var foe: GroupUnit = _put(sim, &"infantry", E, Vector2i(9, 0))
	_run(sim, 0.5, E)
	_play(sim, card, _cell(sim, u))
	var before: int = sim.soldier_world.shots_fired
	var seen: Array[int] = [0]
	_run(sim, 10.0, P, func() -> void: seen[0] += 1 if sim.vision.sees_id(E, u.id, P) else 0)
	return [sim.soldier_world.shots_fired - before, 100.0 * seen[0] / (10.0 * Simulation.TICK_RATE), 0.0 if foe == null else 1.0]


func _seen(sim: Simulation, card: StringName) -> Array:
	var foes: Array[GroupUnit] = [_put(sim, &"infantry", E, Vector2i(14, 0)), _put(sim, &"tank", E, Vector2i(16, 4)), _put(sim, &"scout_car", E, Vector2i(12, -4))]
	sim.step()
	_play(sim, card, _spot + Vector2i(14, 0))
	_run(sim, 1.0)
	var n: int = 0
	for f: GroupUnit in foes:
		n += 1 if sim.vision.sees_id(P, f.id, E) else 0
	return [n]


func _drop(sim: Simulation, card: StringName) -> Array:
	_put(sim, &"infantry", P, Vector2i(0, 0))
	_run(sim, 1.0)
	_play(sim, card, _spot + Vector2i(5, 0))
	_run(sim, 1.0)
	var men: int = 0
	for q: Squad in sim.squads_of(P):
		men += q.soldiers.size()
	return [sim.squads_of(P).size(), men]


func _train(sim: Simulation, card: StringName) -> Array:
	var p: int = sim.poi_owner.find(P)
	var at: Vector2i = Vector2i(sim.map.pois[p].center.floor())
	for order: Array in [[&"deploy_light", &"infantry"], [&"deploy_heavy", &"tank"]]:
		sim.sides[P].supply = 15.0
		var r: Dictionary[StringName, Array] = sim.sides[P].roster
		if r.has(order[0]) and not r[order[0]].has(order[1]):
			r[order[0]].append(order[1])
		sim.issue(SimCommand.deploy_order(P, 0, order[0], at, order[1], 0))
		sim.step()
		if sim.last_deploy[P] != Simulation.Deploy.OK:
			_why = "order: " + Simulation.Deploy.keys()[sim.last_deploy[P]]
	_play(sim, card, at)
	var t0: int = sim.tick
	while not sim.trainings.is_empty() and sim.tick - t0 < 2000:
		sim.step()
	return [float(sim.tick - t0) / Simulation.TICK_RATE, sim.squads_of(P).size() + sim.vehicles_of(P).size()]


func _convoy(sim: Simulation, card: StringName) -> Array:
	var p: int = sim.poi_owner.find(P)
	var at: Vector2i = passable_near(sim.map, Vector2i(sim.map.pois[p].center.floor()), &"tank")
	sim.map.config.supply_cap = 1000
	sim.sides[P].supply = 15.0
	_play(sim, card, at, Vector2i(sim.hq[P].pos / Simulation.SUBCELL))
	for i: int in 90 * Simulation.TICK_RATE:
		sim.step()
	return [sim.sides[P].supply - 15.0]
