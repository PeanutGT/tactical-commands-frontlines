extends TestCase
## Looking at an enemy (EnemySighting, EnemyPanel): a click shows it and
## leaves the selection, and nothing the player cannot see gets through.

const Match = preload("res://tests/test_squads_in_match.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _ctl(sim: Simulation) -> SelectionController:
	return Match.new()._ctl(sim)


func _drop(ctl: SelectionController) -> void:
	ctl._layer.free()
	ctl.free()


func _show(sim: Simulation, units: Array[GroupUnit]) -> void:
	for e: GroupUnit in units:
		sim.vision.seen[P][e.id] = true


func _section(sim: Simulation, id: StringName, cell: Vector2i) -> Array[CombatVehicle]:
	var first: CombatVehicle = sim.field_card(id, E, cell) as CombatVehicle
	return sim.soldier_world.vehicles.filter(func(v: CombatVehicle) -> bool: return v.section_key() == first.section_key())


func _panel(sim: Simulation, layer: UnitLayer) -> EnemyPanel:
	var p: EnemyPanel = EnemyPanel.new()
	p.setup(sim, layer)
	return p


func test_a_click_on_an_enemy_keeps_the_selection() -> void:
	var sim: Simulation = Match.new()._sim()
	var own: Squad = sim.field_card(&"infantry", P, Vector2i(3, 2)) as Squad
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(12, 5)) as Squad
	sim.vision.seen[P] = {}
	_show(sim, [foe])
	var ctl: SelectionController = _ctl(sim)
	var at: Vector2 = foe.soldiers[0].ground_pos() / sim.map.config.meters_per_cell * float(ctl._style.cell_px)
	ctl.select_ids(PackedInt32Array([own.id]))
	ctl._select_click(at, false)
	check(ctl._layer.inspected.has(foe.id), "looked at")
	check_eq(ctl.selected_ids(), PackedInt32Array([own.id]), "own squad still selected")
	ctl._select_click(Vector2(8, 9) * float(ctl._style.cell_px), false)
	check(not ctl.inspecting(), "a click on the ground stops looking")
	check(ctl.selected_ids().is_empty(), "and deselects")
	sim.vision.seen[P] = {}
	ctl._select_click(at, false)
	check(not ctl.inspecting(), "an unseen enemy cannot be clicked")
	_drop(ctl)


func test_only_what_is_in_sight_is_told() -> void:
	var sim: Simulation = Match.new()._sim()
	var cars: Array[CombatVehicle] = _section(sim, &"tank", Vector2i(12, 5))
	sim.vision.seen[P] = {}
	check(EnemySighting.take(sim, P, cars[0].id) == null, "nothing in sight, nothing told")
	_show(sim, [cars[0]])
	cars[0].hp = cars[0].max_hp * 0.5
	cars[1].hp = cars[1].max_hp * 0.1
	var s: EnemySighting = EnemySighting.take(sim, P, cars[1].id)
	check_eq(s.count(EnemySighting.Body.FIT), 1, "one vehicle seen")
	check_eq(s.count(EnemySighting.Body.UNSEEN), cars.size() - 1, "the rest unknown")
	check(absf(s.strength - 0.5) < 0.01, "health of the one in sight only")
	cars[1].dead = true
	sim.vision.fog[P].fill(Vision.Fog.EXPLORED)
	s = EnemySighting.take(sim, P, cars[0].id)
	check_eq(s.count(EnemySighting.Body.LOST), 0, "a wreck in the fog is not told")
	sim.vision.fog[P].fill(Vision.Fog.VISIBLE)
	s = EnemySighting.take(sim, P, cars[0].id)
	check_eq(s.count(EnemySighting.Body.LOST), 1, "one in sight is")


func test_out_of_sight_keeps_the_last_look() -> void:
	var sim: Simulation = Match.new()._sim()
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(12, 5)) as Squad
	_show(sim, [foe])
	var ctl: SelectionController = _ctl(sim)
	ctl.inspect(foe)
	var p: EnemyPanel = _panel(sim, ctl._layer)
	p.refresh()
	check_eq(p._last.count(EnemySighting.Body.FIT), foe.soldiers.size(), "all standing")
	sim.vision.seen[P] = {}
	for s: Soldier in foe.soldiers:
		s.state = Soldier.State.DEAD
	sim.tick += EnemyPanel.DIED_TICKS + 1
	p.refresh()
	check(p._last != null and p._last.count(EnemySighting.Body.LOST) == 0, "its end out of sight stays unknown")
	sim.tick += roundi(EnemyPanel.KEEP_SEC * Simulation.TICK_RATE)
	p.refresh()
	check(p._last == null and not ctl.inspecting(), "an old look goes away")
	p.free()
	_drop(ctl)


func test_a_kill_in_sight_closes_the_panel() -> void:
	var sim: Simulation = Match.new()._sim()
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(12, 5)) as Squad
	_show(sim, [foe])
	var ctl: SelectionController = _ctl(sim)
	ctl.inspect(foe)
	var p: EnemyPanel = _panel(sim, ctl._layer)
	p.refresh()
	for s: Soldier in foe.soldiers:
		s.state = Soldier.State.DEAD
	sim.tick += 1
	p.refresh()
	check(p._last == null and not ctl.inspecting(), "gone")
	p.free()
	_drop(ctl)


func test_every_enemy_kind_can_be_looked_at() -> void:
	var sim: Simulation = Match.new()._sim()
	for u: SimUnit in sim.units:
		if u.side == E:
			sim.vision.seen[P][u.id] = true
			check(EnemySighting.take(sim, P, u.id) != null, String(u.type.id))
	for id: StringName in [&"infantry", &"sniper", &"mortar", &"ifv", &"recovery_vehicle"] as Array[StringName]:
		var e: GroupUnit = sim.field_card(id, E, Vector2i(12, 5))
		_show(sim, [e])
		check(EnemySighting.take(sim, P, e.id) != null, String(id))
