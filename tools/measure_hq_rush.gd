extends SceneTree
## How an HQ stands up to a rush at the start of a match, with nobody but its
## own guns (HqDefence) to defend it:
##   godot --headless --path . --script res://tools/measure_hq_rush.gd -- [map] [seeds] [force] [guns|bare]
## The attackers (a FORCES key, or all) set out under a general FROM_CELLS in front of the enemy
## HQ. One line per run: when the HQ fell, what is left of it, of the guns and
## of the attackers after SECONDS at most.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const FROM_CELLS: float = 34.0
const SECONDS: float = 480.0
## The weight either side may place before the battle is 4 a point: 32 to 40.
const FORCES: Dictionary[String, Array] = {
	"raid": [&"tank", &"infantry", &"infantry"],
	"half": [&"tank", &"tank", &"infantry", &"infantry", &"infantry", &"infantry"],
	"all_in": [&"tank", &"tank", &"tank", &"tank", &"infantry", &"infantry", &"infantry", &"infantry", &"infantry", &"infantry", &"infantry", &"infantry"],
}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "hegu"
	var seeds: int = int(args[1]) if args.size() > 1 else 2
	var force: String = args[2] if args.size() > 2 else "all"
	var arm: String = args[3] if args.size() > 3 else "both"
	for f: String in FORCES:
		for guns: bool in [false, true]:
			if (force != "all" and force != f) or (arm != "both" and (arm == "guns") != guns):
				continue
			for i: int in seeds:
				_run(dir, f, guns, i + 1)
	quit()


func _run(dir: String, force: String, guns: bool, seed_value: int) -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/" + dir), seed_value)
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	for side: int in 2:
		sim.setup_army(side, Army.default_lineup(catalog), catalog)
	if not guns:
		for u: SimUnit in sim.units.duplicate():
			if u.type.is_object():
				sim.units.erase(u)
				sim._by_id.erase(u.id)
	var h: SimUnit = sim.hq[E]
	var hq_at: Vector2 = Vector2(h.pos) / Simulation.SUBCELL
	var start: Vector2 = hq_at.move_toward(sim.home_centre(P), FROM_CELLS)
	var list: Array = FORCES[force]
	for i: int in list.size():
		var at: Vector2i = Vector2i(start + Vector2(-2.0 * (i % 2), 3.0 * (i - list.size() * 0.5)))
		for off: Vector2i in Simulation.slot_offsets(200):
			if Movement.passable(sim.map, at + off, true):
				at += off
				break
		sim.field_card(list[i], P, at, 0)
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(hq_at)))
	var w: SoldierWorld = sim.squad_world()
	var begun: Vector2i = _left(w)
	var had: int = _guns(sim)
	while sim.tick < SECONDS * Simulation.TICK_RATE and sim.winner == Simulation.NO_WINNER and _left(w) != Vector2i.ZERO:
		sim.step()
	var left: Vector2i = _left(w)
	print("%-8s %-6s %-4s seed %d: %s at %3.0f s, HQ %5.0f, guns %d/%d, men left %d/%d, vehicles left %d/%d" % [dir, force, "guns" if guns else "bare", seed_value,
		"HQ FELL" if sim.winner == P else "held   ", float(sim.tick) / Simulation.TICK_RATE, sim.hq_hp(E), _guns(sim), had, left.x, begun.x, left.y, begun.y])
	sim.dispose()


## Player's men on their feet and vehicles running.
func _left(w: SoldierWorld) -> Vector2i:
	var n: Vector2i = Vector2i.ZERO
	for s: Soldier in w.soldiers:
		n.x += 1 if s.side == P and s.is_ok() else 0
	for v: CombatVehicle in w.vehicles:
		n.y += 1 if v.side == P and not v.dead else 0
	return n


func _guns(sim: Simulation) -> int:
	return sim.units.filter(func(u: SimUnit) -> bool: return u.side == E and u.type.is_object()).size()
