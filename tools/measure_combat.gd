extends SceneTree
## How well squads and vehicles fight on the research grounds (CombatLab):
##   godot --headless --path . --script res://tools/measure_combat.gd -- [ground] [seeds] [first seed] [tactics]
## `tactics`: which sides use Tactics, west then east (11 by default, 00 none).
## One line per ground and side, averaged over the seeds. Losses are shares of
## what the side began with: men (down for good or bleeding) and vehicles (by
## health). "held" is the seconds until half its men were down. "covered" is the share of men in contact with real cover against the threat.

const EVERY: int = 10

var _tactics: String = "11"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var only: String = args[0] if args.size() > 0 and args[0] != "all" else ""
	var seeds: int = int(args[1]) if args.size() > 1 else 4
	var first: int = int(args[2]) if args.size() > 2 else 1
	_tactics = args[3] if args.size() > 3 else _tactics
	for g: CombatLab.Ground in CombatLab.grounds():
		if only != "" and String(g.id) != only:
			continue
		var sum: Array[Dictionary] = [{}, {}]
		for i: int in seeds:
			var r: Array[Dictionary] = _run(g, first + i)
			for side: int in 2:
				for k: String in r[side]:
					sum[side][k] = sum[side].get(k, 0.0) + r[side][k] / seeds
		for side: int in 2:
			var line: String = ""
			for k: String in sum[side]:
				line += "  %s %.2f" % [k, sum[side][k]]
			print("%s %-10s %s%s" % [_tactics, g.id, "west" if side == 0 else "east", line])
	quit()


func _run(g: CombatLab.Ground, seed_value: int) -> Array[Dictionary]:
	var sim: Simulation = CombatLab.make(g, seed_value)
	var w: SoldierWorld = sim.squad_world()
	w.tactics = [_tactics[0] == "1", _tactics[1] == "1"]
	var men: Array[int] = [0, 0]
	var seen: Array[int] = [0, 0]
	var covered: Array[int] = [0, 0]
	var pinned: Array[int] = [0, 0]
	for s: Soldier in w.soldiers:
		men[s.side] += 1
	var cars: Array[int] = [0, 0]
	for v: CombatVehicle in w.vehicles:
		cars[v.side] += 1
	var held: Array[float] = [g.seconds, g.seconds]
	var usec: int = 0
	for i: int in roundi(g.seconds * Simulation.TICK_RATE):
		var t0: int = Time.get_ticks_usec()
		sim.step()
		usec += Time.get_ticks_usec() - t0
		if i % EVERY != 0:
			continue
		var up: Array[int] = [0, 0]
		for s: Soldier in w.soldiers:
			up[s.side] += 1 if s.is_ok() else 0
			if s.is_ok() and s.squad.in_contact:
				seen[s.side] += 1
				covered[s.side] += 1 if w.cover_against(s.ground_pos(), s.squad.threat, s.side) >= 0.25 else 0
				pinned[s.side] += 1 if s.suppression >= SoldierRules.PRONE_AT else 0
		for side: int in 2:
			if up[side] * 2 <= men[side]:
				held[side] = minf(held[side], float(i) / Simulation.TICK_RATE)
	var out: Array[Dictionary] = [{}, {}]
	for side: int in 2:
		var ok: int = 0
		for s: Soldier in w.soldiers:
			ok += 1 if s.side == side and s.is_ok() else 0
		var health: float = 0.0
		for v: CombatVehicle in w.vehicles:
			health += v.strength() if v.side == side else 0.0
		out[side] = {
			"men lost": 1.0 - float(ok) / maxi(1, men[side]) if men[side] > 0 else 0.0,
			"vehicles lost": 1.0 - health / cars[side] if cars[side] > 0 else 0.0,
			"held": held[side],
			"covered": float(covered[side]) / maxi(1, seen[side]),
			"suppressed": float(pinned[side]) / maxi(1, seen[side]),
			"ms/tick": usec / 1000.0 / (g.seconds * Simulation.TICK_RATE),
		}
	sim.dispose()
	return out
