extends TestCase
## Foot soldiers with a skeleton: their models and animations (ManModels), and
## which one goes with what a soldier does (ManMotion).

const DT: float = 0.05


func _man() -> Soldier:
	var s: Soldier = Soldier.new()
	s.id = 3
	return s


func _run(m: ManMotion, s: Soldier, seconds: float) -> void:
	for i: int in ceili(seconds / DT):
		m.step(s, DT, false, false)


func test_every_movement_is_there_and_fits_the_instance_data() -> void:
	for stance: int in ManMotion.STANCES.size():
		for what: StringName in [&"ready", &"aim", &"run", &"fire", &"reload", &"hit"] as Array[StringName]:
			var c: ManModels.Clip = ManMotion.clip_of(stance, what)
			check(c != null, "%s %s" % [ManMotion.STANCES[stance], what])
			if c != null:
				check_eq(c.loops, what in [&"ready", &"aim", &"run"], "%s repeats or not" % c.name)
	for name: StringName in [&"stand_advance", &"stand_advance_fire", &"crouch_advance", &"crouch_advance_fire", &"go_prone", &"dig", &"wounded", &"die_back", &"die_front"] as Array[StringName]:
		check(ManModels.clip(name) != null, name)
	for c: ManModels.Clip in ManModels.clips():
		# The renderer keeps instance data in half floats: whole up to 2048.
		check(c.first + c.frames <= 2048, "%s has rows a half float holds" % c.name)


func test_men_are_light_and_bound_to_bones() -> void:
	for far: bool in [false, true]:
		var a: Array = ManModels.mesh(UnitModels.Man.RIFLE, far).surface_get_arrays(0)
		var tris: int = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		check(tris <= (1000 if far else 3400), "%d triangles" % tris)
		var bones: Image = (ManModels.material().get_shader_parameter(&"frames") as Texture2D).get_image()
		var custom: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
		var ok: bool = true
		for i: int in range(0, custom.size(), 3):
			ok = ok and maxf(custom[i], custom[i + 1]) < bones.get_width() / ManModels.TEXELS_PER_BONE and custom[i + 2] <= 0.5 + 0.001
		check(ok, "two bones a corner, the stronger one first")


func test_he_does_what_the_simulation_has_him_do() -> void:
	var s: Soldier = _man()
	var m: ManMotion = ManMotion.of(s)
	check_eq(m.clip.name, &"stand_ready", "at the ready")
	s.moving = true
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"stand_run", "runs")
	s.moving = false
	s.aim = Vector2.RIGHT
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"stand_aim", "aims")
	s.fired_tick = 100
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"stand_fire", "fires")
	_run(m, s, 1.0)
	check_eq(m.clip.name, &"stand_aim", "aims again")
	s.hp -= 10.0
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"stand_hit", "flinches")
	s.stance = Soldier.Stance.PRONE
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"go_prone", "gets down")
	_run(m, s, 1.0)
	check_eq(m.clip.name, &"prone_aim", "aims lying")
	s.stance = Soldier.Stance.CROUCH
	m.step(s, DT, false, false)
	check(m.clip.name == &"go_prone" and m.rate < 0.0, "gets up the same way backwards")
	_run(m, s, 1.0)
	check_eq(m.clip.name, &"crouch_aim", "aims kneeling")
	m.step(s, DT, false, true)
	check_eq(m.clip.name, &"dig", "digs")


func test_he_shoots_on_the_move_and_his_steps_keep_up() -> void:
	var s: Soldier = _man()
	var m: ManMotion = ManMotion.of(s)
	s.moving = true
	s.aim = Vector2.RIGHT
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"stand_advance", "weapon up")
	_run(m, s, 0.3)
	var t: float = m.time
	s.fired_tick = 50
	m.step(s, DT, false, false)
	check_eq(m.clip.name, &"stand_advance_fire", "fires as he walks")
	check(absf(m.time - t) < DT * 2.0, "without a break in his step")
	_run(m, s, 1.0)
	check_eq(m.clip.name, &"stand_advance", "goes on")
	s.stance = Soldier.Stance.PRONE
	_run(m, s, 1.5)
	check_eq(m.clip.name, &"prone_run", "crawls: no walking there")
	s = _man()
	s.moving = true
	var rates: Array[float] = []
	for mps: float in [1.0, ManMotion.RUN_MPS, 20.0]:
		m = ManMotion.of(s)
		for i: int in 60:
			m.step(s, DT, false, false, Vector2(i * DT * mps, 0.0))
		rates.append(m.rate)
	check(is_equal_approx(rates[0], ManMotion.RATE_LEAST) and absf(rates[1] - 1.0) < 0.02 and is_equal_approx(rates[2], ManMotion.RATE_MOST), "slow, as made, fast: %s" % [rates])


func test_he_changes_the_magazine_after_enough_shots() -> void:
	var s: Soldier = _man()
	var m: ManMotion = ManMotion.of(s)
	var seen: int = 0
	for shot: int in ManMotion.MAGAZINE * 2:
		s.fired_tick = shot * 30
		for i: int in 30:
			m.step(s, DT, false, false)
			if m.clip.name == &"stand_reload":
				seen += 1
				break
		_run(m, s, 1.5)
	check_eq(seen, 2, "two magazines")


func test_wounded_and_dead_fall_and_stay_down() -> void:
	var s: Soldier = _man()
	var m: ManMotion = ManMotion.of(s)
	s.state = Soldier.State.WOUNDED
	m.step(s, DT, false, false)
	check(str(m.clip.name).begins_with("die_"), "falls")
	_run(m, s, 1.2)
	check_eq(m.clip.name, &"wounded", "lies wounded")
	m.die(s)
	check_eq(m.clip.name, &"wounded", "does not fall twice")
	s.state = Soldier.State.OK
	s.stance = Soldier.Stance.PRONE
	m.step(s, DT, false, false)
	check(str(m.clip.name).begins_with("prone_"), "comes to on his belly")


func test_standing_still_in_time_changes_nothing() -> void:
	var s: Soldier = _man()
	var m: ManMotion = ManMotion.of(s)
	var before: Color = m.custom(0)
	m.step(s, 0.0, false, false)
	check_eq(m.custom(0), before, "a paused match")


func test_the_dead_lie_for_a_while_and_go() -> void:
	var map: GameMap = preload("res://tests/test_squads.gd").open_map()
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 100.0))
	var view: Soldiers3D = Soldiers3D.new()
	view.setup(w, HeightField.new(map))
	w.kill(sq.soldiers[2])
	view.refresh(DT)
	check_eq(view._dead.size(), 1, "one lies there")
	view.refresh(DT)
	check_eq(view._dead.size(), 1, "and only once")
	view.refresh(Soldiers3D.DEAD_LIE_SEC + Soldiers3D.DEAD_SINK_SEC)
	check_eq(view._dead.size(), 0, "gone")
	view.free()
	w.dispose()
