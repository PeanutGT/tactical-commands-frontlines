extends SceneTree
## Simulation and view cost with both sides held at a given weight:
##   godot --headless --path . --script res://tools/measure_full.gd -- --map=hegu --weight=200 [--seconds=60]
##   godot --path . --resolution 1600x900 --script res://tools/measure_full.gd -- --map=hegu --weight=200 [--out=<folder>]
## Fields a mix of cards for each side a few hundred metres apart across the
## middle of the map, so they fight at once, tops them up every few seconds and
## orders every general to attack the middle (no AI, so that any weight fights
## the same way; the AI's own think is timed by measure_battle.gd). The camera shows the middle of the fight. Headless, it
## times every tick (budget: 50 ms). With a window, the match runs live with
## vsync off and it times the frames, those with a tick in them apart, and
## lists the long ones with what the simulation did in them. With --offscreen
## frames are drawn but not sent to the screen: Windows can hold those up for
## half a second (an empty project shows it too), which is not the game's time.

const MIX: Array[StringName] = [&"infantry", &"tank", &"infantry", &"light_tank", &"javelin", &"ifv", &"infantry", &"scout_car", &"apc", &"spg"]
const TOP_UP: int = 5 * Simulation.TICK_RATE
## Cells from the middle of the map to the front row of each side; the other
## rows stand behind it, so any weight starts at the same distance.
const APART: float = 5.0
const WARM_UP: int = 3 * Simulation.TICK_RATE
## Frames longer than this are listed with what they spent their time on.
const HITCH_MS: float = 120.0
const PHASES: Array[String] = ["paths", "move", "think", "hash", "soldiers", "vehicle fire", "leaders", "rounds"]

var _main: Node
var _sim: Simulation
var _weight: int = 200
var _seconds: float = 60.0
var _out: String = ""
var _offscreen: bool = false
var _frame: int = 0
var _next: int = 0
var _last_us: int = 0
var _last_tick: int = 0
var _plain: Array[float] = []
var _ticking: Array[float] = []
var _weights: Array[float] = []
var _fighting: Array[float] = []
var _parts: Dictionary[StringName, int] = {}
var _phases: PackedInt64Array = PackedInt64Array()
var _revision: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--weight="):
			_weight = int(arg.trim_prefix("--weight="))
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--offscreen":
			_offscreen = true
	RenderingServer.render_loop_enabled = not _offscreen
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 5:
		return false
	if _sim == null:
		_start()
		if DisplayServer.get_name() == "headless":
			_run_headless()
			return true
		return false
	if _offscreen:
		RenderingServer.force_draw(false)
	var now: int = Time.get_ticks_usec()
	var span: float = (now - _last_us) / 1000.0
	_last_us = now
	_note_hitch(span)
	if _sim.tick != _last_tick:
		_last_tick = _sim.tick
		_top_up()
		if _sim.tick > WARM_UP:
			_ticking.append(span)
	elif _sim.tick > WARM_UP:
		_plain.append(span)
	if _sim.tick < _seconds * Simulation.TICK_RATE and _sim.winner == Simulation.NO_WINNER:
		return false
	var all: Array[float] = _plain.duplicate()
	all.append_array(_ticking)
	_report("frame", all)
	_report("frame without a tick", _plain)
	_report("frame with a tick", _ticking)
	_state()
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		root.get_texture().get_image().save_png(_out.path_join("full_%d.png" % _weight))
	return true


func _start() -> void:
	var map: GameMap = _main.map
	map.config.weight_cap = maxi(map.config.weight_cap, _weight + 20)
	_main._formation.visible = false
	_main.practice = true
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.HARD)
	_main._end_setup()
	_sim = _main.sim
	_sim.profile = true
	_main.ai = null
	# The enemy's own setup stands far off at its headquarters.
	_sim.soldier_world.soldiers.clear()
	_sim.soldier_world.squads.clear()
	_sim.soldier_world.vehicles.clear()
	_top_up()
	var view: WorldView = _main.view
	view.center_on(Vector2(map.width, map.height) * 0.5 * float(_main.style.cell_px))
	_last_us = Time.get_ticks_usec()


## Both sides back to the weight asked for, close enough to fight soon.
func _top_up() -> void:
	if _sim.tick < _next:
		return
	_next = _sim.tick + TOP_UP
	for side: int in 2:
		_weights.append(float(_sim.field_weight(side)))
		var squads: Array[Squad] = _sim.squads_of(side)
		_fighting.append(100.0 * squads.filter(func(q: Squad) -> bool: return q.in_contact).size() / maxi(1, squads.size()))
	top_up(_sim, _weight)


static func top_up(sim: Simulation, weight: int) -> void:
	var map: GameMap = sim.map
	var mid: Vector2 = Vector2(map.width, map.height) * 0.5
	for side: int in 2:
		var back: Vector2 = mid.direction_to(sim.home_centre(side))
		var n: int = 0
		while sim.field_weight(side) < weight and n < 200:
			var t: UnitType = UnitType.of(MIX[n % MIX.size()])
			var at: Vector2i = Vector2i(mid + back * (APART + (n / 10) * 2.0) + back.orthogonal() * ((n % 10) * 3.0 - 13.5))
			at = at.clamp(Vector2i.ONE, Vector2i(map.width - 2, map.height - 2))
			sim.field_card(t.id, side, TestCase.passable_near(map, at, t.vehicle), _emptiest(sim, side))
			n += 1
		for g: int in sim.armies[side].group_count():
			sim.issue(SimCommand.group_order(side, g, GroupOrder.Kind.ATTACK, Vector2i(mid)))


## Names what a frame over HITCH_MS spent its time on in the simulation, and
## whether the ground changed in it (the view then redraws it).
func _note_hitch(span: float) -> void:
	var world: SoldierWorld = _sim.soldier_world
	world.profile = true
	if span > HITCH_MS and _sim.tick > WARM_UP:
		var parts: PackedStringArray = []
		var sum: float = 0.0
		for p: StringName in _sim.profile_us:
			var ms: float = (_sim.profile_us[p] - _parts.get(p, 0)) / 1000.0
			sum += ms
			if ms >= 5.0:
				parts.append("%s %.0f" % [p, ms])
		for i: int in _phases.size():
			var ms: float = (world.phase_us[i] - _phases[i]) / 1000.0
			if ms >= 5.0:
				parts.append("(%s %.0f)" % [PHASES[i], ms])
		print("hitch at tick %d: %.0f ms, simulation %.0f [%s]%s" % [_sim.tick, span, sum, ", ".join(parts),
			", ground changed" if _sim.map_revision != _revision else ""])
	_revision = _sim.map_revision
	_parts = _sim.profile_us.duplicate()
	_phases = world.phase_us.duplicate()


static func _emptiest(sim: Simulation, side: int) -> int:
	var a: Army = sim.armies[side]
	var units: Array[GroupUnit] = sim.group_units()
	var best: int = 0
	for g: int in a.group_count():
		if a.card_count(g, units) < a.card_count(best, units):
			best = g
	return best


func _run_headless() -> void:
	_main.set_process(false)
	_sim.soldier_world.profile = true
	var steps: Array[float] = []
	while _sim.tick < _seconds * Simulation.TICK_RATE and _sim.winner == Simulation.NO_WINNER:
		var t0: int = Time.get_ticks_usec()
		_sim.step()
		if _sim.tick > WARM_UP:
			steps.append((Time.get_ticks_usec() - t0) / 1000.0)
		_top_up()
	_report("tick (simulation)", steps)
	var names: Array[String] = ["paths", "move", "think", "hash", "soldiers", "vehicle fire", "leaders"]
	var parts: PackedStringArray = []
	for i: int in names.size():
		parts.append("%s %.1f" % [names[i], _sim.soldier_world.phase_us[i] / 1000.0 / _sim.tick])
	print("of a tick, avg ms: " + ", ".join(parts))
	var over: int = 0
	for v: float in steps:
		if v > 50.0:
			over += 1
	print("ticks over 50 ms: %d of %d" % [over, steps.size()])
	_state()


func _state() -> void:
	var sum: float = 0.0
	for w: float in _weights.slice(2):
		sum += w
	var men: int = 0
	for s: Soldier in _sim.soldier_world.soldiers:
		if s.state != Soldier.State.DEAD:
			men += 1
	var contact: float = 0.0
	for c: float in _fighting.slice(2):
		contact += c
	print("squads in contact: %.0f %%, lost %d and %d" % [contact / maxi(1, _fighting.size() - 2), _sim.stats[0].lost, _sim.stats[1].lost])
	print("weight just before topping up: %.0f a side; at the end %d soldiers, %d vehicles, %.0f s" % [
		sum / maxi(1, _weights.size() - 2), men, _sim.vehicles_of(0).size() + _sim.vehicles_of(1).size(), _sim.tick / float(Simulation.TICK_RATE)])


static func _report(what: String, list: Array[float]) -> void:
	if list.is_empty():
		return
	var s: Array[float] = list.duplicate()
	s.sort()
	var sum: float = 0.0
	for v: float in s:
		sum += v
	print("%s: n %d, avg %.2f ms, median %.2f, p95 %.2f, p99 %.2f, worst %.1f" % [what, s.size(), sum / s.size(), s[s.size() / 2],
		s[int(s.size() * 0.95)], s[int(s.size() * 0.99)], s[-1]])
