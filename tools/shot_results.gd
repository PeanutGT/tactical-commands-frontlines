extends SceneTree
## Pictures of the battle panel and the results screen in both ways to win,
## from a made-up match (nothing is played; not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_results.gd -- --out=<folder>

const MINUTES: int = 41
const TYPES: Array[StringName] = [&"infantry", &"tank", &"ifv", &"javelin", &"spg", &"scout_car", &"mortar", &"apc"]

var _out: String = "user://"


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.3, 0.34, 0.26)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	_run()


func _run() -> void:
	for mode: VictoryScore.Goal in [VictoryScore.Goal.FRONT, VictoryScore.Goal.MORALE] as Array[VictoryScore.Goal]:
		var name: String = "front" if mode == VictoryScore.Goal.FRONT else "morale"
		var sim: Simulation = _match(mode)
		var panels: VBoxContainer = VBoxContainer.new()
		panels.position = Vector2(60, 40)
		panels.add_theme_constant_override("separation", 60)
		root.add_child(panels)
		_panel(panels, sim)
		if mode == VictoryScore.Goal.FRONT:
			var late: Simulation = _match(mode)
			for i: int in late.poi_owner.size():
				late.poi_owner[i] = GameMap.Side.PLAYER if late.map.poi_name[i] == "北村" else GameMap.Side.ENEMY
			late.battle.count_points(late, late.tick)
			late.battle.score.leader = GameMap.Side.ENEMY
			late.battle.score.hold_ticks[1] = 100 * Simulation.TICK_RATE
			_panel(panels, late)
		await _save("panel_" + name)
		panels.queue_free()
		var menu: MatchMenu = MatchMenu.new()
		root.add_child(menu)
		var end: Simulation.End = Simulation.End.POINTS if mode == VictoryScore.Goal.FRONT else Simulation.End.MORALE
		menu.show_result("敗北", ResultSummary.from_sim(sim, end, GameMap.Side.ENEMY), UiTheme.HOSTILE)
		await _save("result_%s_1" % name)
		menu.results.show_page(ResultsView.Page.LOSSES)
		menu.results.losses.open(1)
		await _save("result_%s_2" % name)
		menu.results.show_page(ResultsView.Page.CHART)
		await _save("result_%s_3" % name)
		menu.results.pick_metric(menu.results._metrics.find(BattleTimeline.Metric.ARMY))
		menu.results.chart._pointer = 620.0
		await _save("result_%s_4" % name)
		menu.queue_free()
	quit()


func _panel(parent: Control, sim: Simulation) -> void:
	var p: BattlePanel = BattlePanel.new()
	parent.add_child(p)
	p.set_battle(sim)


## 河谷（新）, 41 minutes in, with made-up owners, losses and curves.
func _match(mode: VictoryScore.Goal) -> Simulation:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hegu288"), 1)
	sim.setup_army(GameMap.Side.PLAYER, Loadout.starter(sim.map.config.deck_size, GeneralCatalog.shared()).generals)
	for g: int in 4:
		var r: GroupRecord = sim.armies[0].records[g]
		r.used = true
		r.kills = 5 + g * 2
		r.losses = 9 - g
		r.control_sec = 700 + g * 130
		r.supply_cuts = g
	var b: Battle = sim.battle
	b.score.goals = VictoryScore.of([mode, VictoryScore.Goal.HQ])
	b.score.morale = [612.0, 748.0]
	for i: int in sim.poi_owner.size():
		sim.poi_owner[i] = sim.map.poi_home[i] if sim.map.poi_home[i] >= 0 else [0, 1, 1, -1][i % 4]
	sim.tick = 60 * Simulation.TICK_RATE
	b.count_points(sim, sim.tick)
	for side: int in 2:
		for k: int in TYPES.size():
			sim.stats[side].note_deployed(TYPES[k], [22, 10, 7, 5, 4, 3, 3, 2][k] - side)
	for side: int in 2:
		for n: int in 32 - side:
			var killer: StringName = ([&"tank", &"javelin", &"spg", &"infantry", MatchStats.OTHER] as Array[StringName])[rng.randi_range(0, 4)]
			sim.stats[side].note_lost(TYPES[[0, 0, 0, 1, 2, 3, 0, 1][n % 8]], killer)
			sim.stats[1 - side].note_kill(killer)
		sim.stats[side].supply_spent = 412.0 + 24.0 * side
		sim.stats[side].peak_points = 9 + 4 * side
		sim.stats[side].objects_destroyed = 1 + 2 * side
	var army: Array[float] = [60.0, 60.0]
	var lost: Array[float] = [0.0, 0.0]
	var share: Array[float] = [30.0, 28.0]
	for s: int in MINUTES * 60 / BattleRules.TIMELINE_SEC:
		var tick: int = s * BattleRules.TIMELINE_SEC * Simulation.TICK_RATE
		for side: int in 2:
			army[side] += rng.randf_range(-0.1, 0.35)
			var fight: bool = s in range(110, 122) or s in range(260, 272) or (side == 0 and s in range(365, 377))
			if fight:
				army[side] -= 3.0 - side
				lost[side] += 3.0 - side
			if s % 40 == 20 + side * 9:
				share[side] = minf(share[side] + 3.0 + side * 2.0, 85.0 if side == 1 else 45.0)
		var row: Array[PackedFloat32Array] = [PackedFloat32Array(share), PackedFloat32Array([1000.0 - lost[0] * 2.0 - s * 0.4, 1000.0 - lost[1] * 2.0]),
			PackedFloat32Array(army), PackedFloat32Array(lost), PackedFloat32Array([s * 0.83, s * 0.88])]
		b.timeline.record(tick, row)
	for k: int in 5:
		var e: BattleEvent = BattleEvent.make((300 + k * 420) * Simulation.TICK_RATE, BattleEvent.Kind.POINT, k % 2, 5.0 if k % 2 == 0 else -5.0)
		e.point = k
		b._add(e)
	var o: BattleEvent = BattleEvent.make(2100 * Simulation.TICK_RATE, BattleEvent.Kind.OBJECT_LOST, 0, -4.0)
	o.card = &"obj_mg"
	b._add(o)
	sim.tick = MINUTES * 60 * Simulation.TICK_RATE
	var last: BattleEvent = BattleEvent.make(sim.tick - 100, BattleEvent.Kind.POINT, 1, -5.0)
	last.was = 0
	last.point = 3
	b._add(last)
	return sim


func _save(name: String) -> void:
	for i: int in 6:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
