extends TestCase
## Foot soldiers with a skeleton: their models and animations (ManModels), and
## which one goes with what a soldier does (ManMotion).

const DT: float = 0.05


func _man() -> Soldier:
	var s: Soldier = Soldier.new()
	s.id = 3
	s.squad = Squad.new()
	s.squad.type = UnitType.of(&"infantry")
	s.weapon = SoldierWeapon.rifle()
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
	for kind: UnitModels.Man in UnitModels.Man.values():
		for far: bool in [false, true]:
			var a: Array = ManModels.mesh(kind, far).surface_get_arrays(0)
			var tris: int = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			check(tris <= (1150 if far else 3700), "%s: %d triangles" % [UnitModels.Man.find_key(kind), tris])
			var bones: Image = (ManModels.material().get_shader_parameter(&"frames") as Texture2D).get_image()
			var custom: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
			var ok: bool = true
			for i: int in range(0, custom.size(), 3):
				ok = ok and maxf(custom[i], custom[i + 1]) < bones.get_width() / ManModels.TEXELS_PER_BONE and custom[i + 2] <= 0.5 + 0.001
			check(ok, "two bones a corner, the stronger one first")


func _of_kind(kind: UnitModels.Man) -> Soldier:
	var s: Soldier = _man()
	s.id = 0
	match kind:
		UnitModels.Man.LAUNCHER, UnitModels.Man.SNIPER:
			s.squad.type = UnitType.of(&"bazooka" if kind == UnitModels.Man.LAUNCHER else &"sniper")
			s.weapon.name = &"main"
		UnitModels.Man.MG: s.role = Soldier.Role.MG
		UnitModels.Man.MEDIC: s.role = Soldier.Role.MEDIC
	return s


func test_each_kind_has_its_own_way_or_the_riflemans() -> void:
	for want: Array in [[UnitModels.Man.LAUNCHER, &"launcher_stand_ready", &"launcher_stand_fire"], [UnitModels.Man.MG, &"stand_ready", &"mg_stand_fire"],
			[UnitModels.Man.SNIPER, &"stand_ready", &"sniper_stand_fire"], [UnitModels.Man.MEDIC, &"stand_ready", &"stand_fire"]]:
		var s: Soldier = _of_kind(want[0])
		var m: ManMotion = ManMotion.of(s)
		check_eq(m.kind, want[0], "told by what he carries")
		check_eq(m.clip.name, want[1], "at the ready")
		s.fired_tick = 100
		m.step(s, DT, false, false)
		check_eq(m.clip.name, want[2], "fires")
	for kind: UnitModels.Man in UnitModels.Man.values():
		for stance: int in ManMotion.STANCES.size():
			for what: StringName in ManMotion.WHATS:
				if stance != ManMotion.PRONE or not str(what).begins_with("advance"):
					check(ManMotion.clip_of(stance, what, kind) != null, "%s %d %s" % [UnitModels.Man.find_key(kind), stance, what])


func test_a_launcher_is_loaded_after_every_shot() -> void:
	var s: Soldier = _of_kind(UnitModels.Man.LAUNCHER)
	var m: ManMotion = ManMotion.of(s)
	s.fired_tick = 100
	s.cooldown = 8.0
	m.step(s, DT, false, false)
	_run(m, s, 0.8)
	check_eq(m.clip.name, &"launcher_stand_reload", "a new rocket")
	_run(m, s, 2.0)
	check_eq(m.clip.name, &"launcher_stand_ready", "ready again")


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
	for shot: int in ManMotion.MAGAZINE[UnitModels.Man.RIFLE] * 2:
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


func _thrown(struck: Vector3, luck: int, slope: Vector2 = Vector2.ZERO) -> Ragdoll:
	var r: Ragdoll = Ragdoll.start(ManModels.clip(&"stand_aim").first, slope, Vector3.ZERO, struck, luck)
	for i: int in 330:
		r.step(1.0 / 60.0)
	return r


func test_a_man_hit_falls_the_way_the_shot_went_and_lies_still() -> void:
	var back: int = 0
	for luck: int in 12:
		var r: Ragdoll = _thrown(Vector3(0.0, 0.0, -1.0), luck)
		check(r.still, "%d lies still" % luck)
		check(r.point(Ragdoll.P.HEAD).y < 0.6 and r.point(Ragdoll.P.HIPS).y < 0.45, "%d is down: head %.2f, hips %.2f" % [luck, r.point(Ragdoll.P.HEAD).y, r.point(Ragdoll.P.HIPS).y])
		back += int(r.point(Ragdoll.P.NECK).z < 0.0)
	check(back >= 10, "backwards, away from the shot: %d of 12" % back)


func test_he_stays_in_one_piece_and_above_the_ground() -> void:
	var stands: PackedVector3Array = Ragdoll._points(ManModels.rest())
	for luck: int in 12:
		var slope: Vector2 = Vector2(0.3, -0.2) if luck % 2 == 0 else Vector2.ZERO
		var r: Ragdoll = _thrown(Vector3(0.6, 1.0, 0.8), luck, slope)
		for pair: Vector2i in Ragdoll.STIFF:
			var was: float = stands[pair.x].distance_to(stands[pair.y])
			var now: float = r.point(pair.x).distance_to(r.point(pair.y))
			check(absf(now - was) < 0.05, "%d: %s to %s is %.2f, not %.2f" % [luck, pair.x, pair.y, now, was])
		for i: int in Ragdoll.P.size():
			var p: Vector3 = r.point(i)
			check(p.is_finite() and p.y > p.x * slope.x + p.z * slope.y, "%d: point %d is above the ground" % [luck, i])


func test_a_blast_throws_further_than_a_bullet() -> void:
	var shot: float = 0.0
	var blast: float = 0.0
	for luck: int in 8:
		shot += _thrown(Vector3(1.0, 0.0, 0.0), luck).point(Ragdoll.P.HIPS).x
		blast += _thrown(Vector3(1.0, 1.0, 0.0), luck).point(Ragdoll.P.HIPS).x
	check(blast > shot + 8.0 * 0.6, "%.2f against %.2f metres" % [blast / 8.0, shot / 8.0])


## Thrown with a box of half size `half` at `mid` in his way.
func _against(mid: Vector2, half: Vector2, top: float, struck: Vector3, luck: int) -> Ragdoll:
	var r: Ragdoll = Ragdoll.start(ManModels.clip(&"stand_aim").first, Vector2.ZERO, Vector3.ZERO, struck, luck)
	r.walls = RagdollWalls.new(Transform3D.IDENTITY)
	r.walls.still_boxes.append(r.walls.box(mid, Vector2.RIGHT, half, top))
	for i: int in 330:
		r.step(1.0 / 60.0)
	return r


func test_a_house_stops_him() -> void:
	for luck: int in 12:
		var r: Ragdoll = _against(Vector2(3.2, 0.0), Vector2(2.0, 6.0), INF, Vector3(1.0, 1.0, 0.0), luck)
		for i: int in Ragdoll.P.size():
			check(r.point(i).x < 1.2 + 0.03, "%d: point %d is outside the house: %.2f" % [luck, i, r.point(i).x])
		check(r.point(Ragdoll.P.HEAD).y < 0.8, "%d is down" % luck)


func test_a_low_wall_stops_him_or_he_goes_over_it() -> void:
	for luck: int in 12:
		var r: Ragdoll = _against(Vector2(1.0, 0.0), Vector2(0.08, 6.0), 1.0, Vector3(1.0, 0.0, 0.0), luck)
		for i: int in Ragdoll.P.size():
			var p: Vector3 = r.point(i)
			check(absf(p.x - 1.0) > 0.08 - 0.02 or p.y > 0.95, "%d: point %d is not in the wall: %s" % [luck, i, p])


func test_he_slides_off_other_men() -> void:
	for luck: int in 6:
		var alone: Ragdoll = _thrown(Vector3(1.0, 0.0, 0.0), luck)
		var on: Vector3 = alone.point(Ragdoll.P.CHEST)
		var r: Ragdoll = Ragdoll.start(ManModels.clip(&"stand_aim").first, Vector2.ZERO, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), luck)
		r.walls = RagdollWalls.new(Transform3D.IDENTITY)
		r.walls.add_man(Vector2(on.x, on.z), 0.35)
		for i: int in 330:
			r.step(1.0 / 60.0)
		var c: Vector3 = r.point(Ragdoll.P.CHEST)
		check(Vector2(c.x - on.x, c.z - on.z).length() > 0.25, "%d lies beside him: %.2f" % [luck, Vector2(c.x - on.x, c.z - on.z).length()])


func test_a_standing_man_stops_him() -> void:
	for luck: int in 6:
		var r: Ragdoll = Ragdoll.start(ManModels.clip(&"stand_aim").first, Vector2.ZERO, Vector3.ZERO, Vector3(1.0, 0.0, 0.0), luck)
		r.walls = RagdollWalls.new(Transform3D.IDENTITY)
		r.walls.add_man(Vector2(0.75, 0.0), 1.7)
		for i: int in 330:
			r.step(1.0 / 60.0)
			var c: Vector3 = r.point(Ragdoll.P.CHEST)
			check(Vector2(c.x - 0.75, c.z).length() > RagdollWalls.MAN, "%d: his chest is never in him" % luck)


func test_a_launcher_does_not_lie_through_his_head() -> void:
	for luck: int in 12:
		var r: Ragdoll = Ragdoll.start(ManModels.clip(&"launcher_stand_aim").first, Vector2.ZERO, Vector3.ZERO, Vector3(0.0, luck % 2, -1.0), luck)
		r.tube = true
		for i: int in 330:
			r.step(1.0 / 60.0)
		var gun: Transform3D = r._bones[ManModels.bone(&"weapon")]
		var a: Vector3 = gun * Vector3(0.0, Ragdoll.TUBE_UP, -0.7)
		var b: Vector3 = gun * Vector3(0.0, Ragdoll.TUBE_UP, 0.7)
		var d: float = Geometry3D.get_closest_point_to_segment(r.point(Ragdoll.P.HEAD), a, b).distance_to(r.point(Ragdoll.P.HEAD))
		check(d > Ragdoll.TUBE + Ragdoll.HELMET - 0.05, "%d: %.2f from his head" % [luck, d])


func test_what_stands_round_him_is_found() -> void:
	var map: GameMap = preload("res://tests/test_squads.gd").open_map()
	var mpc: float = map.config.meters_per_cell
	map.terrain[map.index_of(Vector2i(6, 5))] = Terrain.Type.BUILDING
	map.cover_objects.append(CoverObject.make(CoverObject.Kind.LOW_WALL, Vector2(5.5, 6.0) * mpc))
	map.cover_objects.append(CoverObject.make(CoverObject.Kind.TRENCH, Vector2(5.5, 5.0) * mpc))
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	var k: float = Soldiers3D.MAN_SCALE / mpc
	var place: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(5.5, 0.0, 5.5))
	var walls: RagdollWalls = RagdollWalls.new(place)
	walls.look_round(w, HeightField.new(map), Vector2(5.5, 5.5))
	check_eq(walls.still_boxes.size(), 2, "the house and the wall, not the trench")
	check(absf(walls.still_boxes[0].mid.x - 1.0 / k) < 0.01, "in his own metres")
	check(absf(walls.still_boxes[1].top - RoundFlight.HEIGHT[CoverObject.Kind.LOW_WALL]) < 0.01, "as high as shots find it")
	w.dispose()


func test_rows_come_back_and_run_out() -> void:
	var men: Array[Ragdoll] = []
	for i: int in ManModels.FALLEN_MOST:
		men.append(Ragdoll.start(0, Vector2.ZERO, Vector3.ZERO, Vector3.ZERO, i))
	check(men[-1] != null, "room for all of them")
	check(Ragdoll.start(0, Vector2.ZERO, Vector3.ZERO, Vector3.ZERO, 1) == null, "and for no more")
	men.clear()
	check(Ragdoll.start(0, Vector2.ZERO, Vector3.ZERO, Vector3.ZERO, 1) != null, "until they are gone")


func test_the_wounded_gets_up_from_where_he_was_thrown() -> void:
	var map: GameMap = preload("res://tests/test_squads.gd").open_map()
	var w: SoldierWorld = SoldierWorld.new(map, 1)
	var sq: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 100.0))
	var view: Soldiers3D = Soldiers3D.new()
	view.set_zoom(64.0)
	view.setup(w, HeightField.new(map))
	view.refresh(DT)
	var s: Soldier = sq.soldiers[2]
	for o: Soldier in sq.soldiers:
		if ManModels.has(UnitModels.man_of(o)):
			s = o
	s.struck = Vector3(1.0, 0.0, 0.0)
	w.wound(s)
	view.refresh(DT)
	var m: ManMotion = view._motions[s.id]
	check(m.thrown != null and m.shown() < 0, "thrown down")
	for i: int in 120:
		view.refresh(DT)
	check(m.thrown != null and m.thrown.still and view._falling.is_empty(), "lies as he fell")
	s.state = Soldier.State.OK
	s.hp = 50.0
	view.refresh(DT)
	check(m.thrown == null and m.shown() >= 0, "up again")
	view.free()
	w.dispose()
