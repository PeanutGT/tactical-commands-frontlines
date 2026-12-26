extends TestCase
## Skill cards and deploy orders on screen (section 7): the skill bar's
## words, F5–F7 and Space through the selection controller, and the deploy
## order's unit picker.

const P: int = GameMap.Side.PLAYER
const SKILLS: Array[StringName] = [&"line_barrage", &"emergency_withdraw", &"airborne_reinforce"]
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]


func _sim() -> Simulation:
	var rows: Array[String] = []
	rows.append("pppp" + ".".repeat(26))
	rows.append("pppp" + ".".repeat(26))
	for i: int in 6:
		rows.append(".".repeat(30))
	rows.append(".".repeat(26) + "eeee")
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 4)
	sim.setup_side(P, DeckStore.starter(8), SKILLS)
	sim.setup_army(P, LINEUP)
	return sim


func _ctl(sim: Simulation, notes: Array[String]) -> SelectionController:
	var ctl: SelectionController = SelectionController.new()
	ctl.setup(sim, UnitLayer.new(), StylePack.new(), null)
	ctl.order_note.connect(func(t: String) -> void: notes.append(t))
	return ctl


func _kinds(sim: Simulation) -> Array:
	return sim._pending.map(func(c: SimCommand) -> SimCommand.Kind: return c.kind)


func test_skill_states_read_plainly() -> void:
	var s: SideState = SideState.new()
	s.set_skills([&"line_barrage", &"emergency_withdraw", &"blockade"] as Array[StringName])
	check_eq(SkillText.state(s, 0), "未啟用", "not active")
	check_eq(SkillText.state(s, 2), "未開放", "封鎖 not ready")
	s.pick_skill(0, 300)
	check_eq(SkillText.state(s, 0), "可發動", "first pick ready at once")
	s.pick_skill(1, 300)
	check_eq(SkillText.state(s, 1), "切換中 15 秒", "switching")
	s.skill_cooldowns[0] = 41
	check_eq(SkillText.state(s, 0), "冷卻 3 秒", "cooling, seconds rounded up")
	check_eq(SkillBar.row_text(s, 0), "F5 線狀砲擊 6｜冷卻 3 秒", "a skill bar row")
	check_eq(SkillText.refusal(SkillPlay.Use.SWITCHING, &"emergency_withdraw", s), "切換技能中，還要 15 秒", "why not now")
	check_eq(SkillText.refusal(SkillPlay.Use.OK, &"line_barrage", s), "", "nothing to say")


func test_f_key_activates_and_space_fires_for_the_group() -> void:
	var sim: Simulation = _sim()
	sim.sides[P].supply = 20.0
	var notes: Array[String] = []
	var ctl: SelectionController = _ctl(sim, notes)
	ctl.pick_skill(1)
	check_eq(_kinds(sim), [SimCommand.Kind.SKILL_PICK], "F6 makes 緊急撤退 active")
	sim.step()
	ctl.active_group = 0
	ctl.fire_skill()
	check_eq(_kinds(sim), [SimCommand.Kind.SKILL_USE], "Space fires it for the current general")
	check_eq(sim._pending[0].group, 0, "group 1")
	check_eq(ctl.skill_slot, -1, "put away once fired")
	ctl.free()


func test_space_on_a_placed_skill_waits_for_a_click() -> void:
	var sim: Simulation = _sim()
	sim.sides[P].supply = 20.0
	var notes: Array[String] = []
	var ctl: SelectionController = _ctl(sim, notes)
	ctl.pick_skill(0)
	sim.step()
	ctl.fire_skill()
	check(_kinds(sim).is_empty(), "nothing fired yet")
	check(ctl.busy(), "waiting for the click")
	check_eq(notes[notes.size() - 1], SkillText.fire_prompt(&"line_barrage"), "told to click the map")
	ctl.free()


func test_switch_is_refused_while_one_runs() -> void:
	var sim: Simulation = _sim()
	var notes: Array[String] = []
	var ctl: SelectionController = _ctl(sim, notes)
	ctl.pick_skill(0)
	sim.step()
	ctl.pick_skill(1)
	sim.step()
	sim._pending.clear()
	ctl.pick_skill(2)
	check(_kinds(sim).is_empty(), "no third pick while switching")
	check(notes[notes.size() - 1].begins_with("切換技能中"), "and the player is told")
	ctl.free()


func test_picker_lists_the_groups_establishment() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_heavy", SideState.EMPTY] as Array[StringName]
	s.supply = 20.0
	var opts: Array = DeployPicker.options(sim, P, 0, &"deploy_heavy", Vector2i(1, 1), 0)
	var ids: Array = opts.map(func(o: Array) -> StringName: return o[0])
	check(ids.has(&"tank") and not ids.has(&"mrl"), "賀蘭策's heavy units")
	for o: Array in opts:
		if o[0] == &"breakthrough_tank":
			check_eq(o[1], Simulation.Deploy.OK, "a breakthrough tank fits")
	for i: int in GeneralRules.MAX_UNITS:
		sim.armies[P].assign(sim.spawn(UnitType.of(&"light_tank"), P, Vector2i(2, 2)), 4, 0, sim.group_units())
	var full: Array = DeployPicker.options(sim, P, 0, &"deploy_heavy", Vector2i(1, 1), 4)
	for o: Array in full:
		check_eq(o[1], Simulation.Deploy.GROUP_FULL, "蘇霽月 has ten units: no room for %s" % o[0])
