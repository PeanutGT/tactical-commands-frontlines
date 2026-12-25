extends SceneTree
## What an object card is worth in a fight: the same attack on the same
## defenders with and without it.
##   godot --headless --path . --script res://tools/measure_objects.gd -- [attack] [arm] [seeds] [first seed]
## `attack`: an ATTACKS key, `arm`: an ARMS key, or all. Flat open ground; two squads of
## infantry hold the middle (nobody leads them), a general attacks from the
## east. What an arm adds stands or lies ready when the attack sets out.
## One line per arm, averaged over the seeds: shares of the men lost, seconds
## until half the defenders were down, the distance (m) the first attacker
## was seen at, and how often the defenders still had more men left at the end.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SIZE: Vector2i = Vector2i(64, 32)
const MID: Vector2i = Vector2i(20, 16)
const START_X: int = 42
const SECONDS: float = 220.0
const ATTACKS: Dictionary[String, Array] = {
	"infantry": [&"infantry", &"infantry", &"infantry"],
	"many": [&"infantry", &"infantry", &"infantry", &"infantry", &"infantry"],
	"armor": [&"infantry", &"infantry", &"tank"],
}
## Added to the defence: [card, cell from the middle]; "squad" is another
## squad of infantry, for what the supply buys otherwise; "house" puts the two squads into houses.
const ARMS: Dictionary[String, Array] = {
	"nothing": [],
	"wire": [[&"obj_wire", 5, -2], [&"obj_wire", 5, 2]],
	"mg": [[&"obj_mg", 1, 0]],
	"obs_post": [[&"obj_obs_post", 0, 0]],
	"squad": [[&"infantry", 0, 0]],
	"mortar": [[&"mortar", -6, 0]],
	"mortar+obs": [[&"mortar", -6, 0], [&"obj_obs_post", 0, 0]],
	"trench": [[&"trench", 0, 0]],
	"trench+wire": [[&"trench", 0, 0], [&"obj_wire", 3, -2], [&"obj_wire", 3, 2]],
	"house_empty": [[&"walls", 0, 0]],
	"house": [[&"house", 0, 0]],
}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var attack: String = args[0] if args.size() > 0 else "all"
	var arm: String = args[1] if args.size() > 1 else "all"
	var seeds: int = int(args[2]) if args.size() > 2 else 6
	var first: int = int(args[3]) if args.size() > 3 else 1
	for a: String in ATTACKS:
		for k: String in ARMS:
			if (attack != "all" and attack != a) or (arm != "all" and arm != k):
				continue
			var sum: PackedFloat64Array = PackedFloat64Array([0, 0, 0, 0, 0])
			for i: int in seeds:
				var r: PackedFloat64Array = _run(ATTACKS[a], ARMS[k], first + i)
				for j: int in sum.size():
					sum[j] += r[j] / seeds
			print("%-9s %-11s defenders lost %3.0f%%  attackers lost %3.0f%%  held %4.0f s  seen at %3.0f m  won %3.0f%%" % [
				a, k, sum[0] * 100.0, sum[1] * 100.0, sum[2], sum[3], sum[4] * 100.0])
	quit()


func _map(houses: bool) -> GameMap:
	var config: MapConfig = MapConfig.new()
	config.id = "measure"
	config.size = SIZE
	config.weight_cap = CombatLab.GROUP_CAP * GeneralRules.GENERALS_PER_SIDE
	var px: PackedByteArray = PackedByteArray()
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var t: Terrain.Type = Terrain.Type.PLAIN
			if y < 2 and x < 2:
				t = Terrain.Type.PLAYER_SPAWN
			elif y < 2 and x >= SIZE.x - 2:
				t = Terrain.Type.ENEMY_SPAWN
			elif houses and x in [MID.x + 1, MID.x + 2] and (y in [MID.y - 3, MID.y - 2] or y in [MID.y + 2, MID.y + 3]):
				t = Terrain.Type.BUILDING
			var c: Vector3i = Terrain.RGB[t]
			px.append_array(PackedByteArray([c.x, c.y, c.z, 255]))
	return GameMap.build(config, px, SIZE.x, SIZE.y, PackedByteArray())


## [defenders lost, attackers lost, held, seen at, won].
func _run(attack: Array, extra: Array, seed_value: int) -> PackedFloat64Array:
	var houses: bool = not extra.is_empty() and extra[0][0] in [&"house", &"walls"]
	var sim: Simulation = Simulation.new(_map(houses), seed_value)
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	var caps: PackedInt32Array = Army.even_caps(CombatLab.GROUP_CAP * GeneralRules.GENERALS_PER_SIDE, GeneralRules.GENERALS_PER_SIDE)
	for side: int in 2:
		sim.setup_army(side, Army.default_lineup(catalog), caps, catalog)
	var mine: Array[Squad] = []
	for dy: int in [-2, 2]:
		mine.append(sim.field_card(&"infantry", P, MID + Vector2i(0, dy)) as Squad)
	for sq: Squad in mine:
		sq.facing = Vector2.RIGHT
	for x: Array in extra:
		var at: Vector2i = MID + Vector2i(x[1], x[2])
		if FieldObject.is_object(x[0]):
			ObjectWorks.finish(sim, ObjectWorks.place(sim, P, x[0], at))
		elif x[0] == &"trench":
			var dug: Array[Vector2i] = []
			for dy: int in range(-4, 5):
				dug.append(at + Vector2i(0, dy))
			sim.change_cells(dug, Simulation.KEEP, Works.Type.TRENCH)
		elif x[0] == &"house":
			for i: int in 2:
				sim.issue(SimCommand.garrison(P, PackedInt32Array([mine[i].id]), MID + Vector2i(1, [-2, 2][i])))
		elif x[0] != &"walls":
			var e: GroupUnit = sim.field_card(x[0], P, at)
			if e is Squad:
				(e as Squad).facing = Vector2.RIGHT
	for i: int in 25 * Simulation.TICK_RATE:
		sim.step()
	for i: int in attack.size():
		sim.field_card(attack[i], E, Vector2i(START_X, MID.y - 2 * (attack.size() - 1) + 4 * i), 0)
	sim.issue(SimCommand.group_order(E, 0, GroupOrder.Kind.ATTACK, MID))
	var w: SoldierWorld = sim.squad_world()
	var begun: Array[int] = _standing(w)
	var held: float = SECONDS
	var seen_at: float = -1.0
	for i: int in roundi(SECONDS * Simulation.TICK_RATE):
		sim.step()
		if i % 5 != 0:
			continue
		if seen_at < 0.0:
			for e: GroupUnit in w.group_units():
				if e.side == E and sim.vision.sees_id(P, e.id, E):
					seen_at = maxf(seen_at, SquadLeader.pos_of(e).distance_to((Vector2(MID) + Vector2(0.5, 0.5)) * 20.0))
		if held == SECONDS and _standing(w)[P] * 2 <= begun[P]:
			held = float(i) / Simulation.TICK_RATE
		var up: Array[int] = _standing(w)
		if up[P] == 0 or up[E] == 0:
			break
	var left: Array[int] = _standing(w)
	var cars: float = 0.0
	for v: CombatVehicle in w.vehicles:
		if v.side == E and not v.dead:
			cars += 1.0
	var out: PackedFloat64Array = PackedFloat64Array([1.0 - float(left[P]) / begun[P], 1.0 - float(left[E]) / begun[E], held, seen_at,
		1.0 if left[P] > left[E] and cars == 0.0 else 0.0])
	sim.dispose()
	return out


func _standing(w: SoldierWorld) -> Array[int]:
	var n: Array[int] = [0, 0]
	for s: Soldier in w.soldiers:
		n[s.side] += 1 if s.is_ok() else 0
	return n
