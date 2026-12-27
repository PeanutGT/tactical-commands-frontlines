extends TestCase
## Recon squads and vehicles (Vision) and the last-seen marks (Sightings).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## Open ground 80 cells (1600 m) long, woods at x = 30 and 31.
static func _sim() -> Simulation:
	var rows: Array[String] = []
	for y: int in 12:
		rows.append("p" + ".".repeat(29) + "ff" + ".".repeat(47) + "e")
	return Simulation.new(map_from_rows(rows), 5)


## Sight worked out anew, without anybody moving or shooting.
static func _look(sim: Simulation) -> void:
	var eyes: Array[Vision.Eye] = sim._world_eyes()
	sim.vision.update(sim.units, sim.poi_owner, eyes)
	sim.sightings.update(sim, eyes)


static func _put(sim: Simulation, e: GroupUnit, cell: Vector2) -> void:
	(e as Squad).center = cell * sim.map.config.meters_per_cell


func test_recon_standing_still_is_hard_to_spot() -> void:
	var sim: Simulation = _sim()
	sim.field_card(&"infantry", P, Vector2i(5, 5))
	var plain: Squad = sim.field_card(&"infantry", E, Vector2i(15, 5)) as Squad
	var scout: Squad = sim.field_card(&"sf_recon", E, Vector2i(15, 7)) as Squad
	_look(sim)
	check(sim.vision.sees_id(P, plain.id, E), "200 m off: infantry shows")
	check(not sim.vision.sees_id(P, scout.id, E), "recon does not")
	scout.moving = true
	_look(sim)
	check(sim.vision.sees_id(P, scout.id, E), "on the move it does")
	scout.moving = false
	GeneralSkills.fired(scout, sim.tick)
	_look(sim)
	check(sim.vision.sees_id(P, scout.id, E), "and after a shot")
	scout.fired_tick = -100000
	_put(sim, scout, Vector2(10, 5))
	_look(sim)
	check(sim.vision.sees_id(P, scout.id, E), "and from close by")


func test_recon_marks_what_it_sees_for_the_guns() -> void:
	var sim: Simulation = _sim()
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(18, 5)) as Squad
	sim.field_card(&"infantry", P, Vector2i(8, 5))
	_look(sim)
	var w: SoldierWorld = sim.soldier_world
	var gun: SoldierWeapon = SoldierWeapon.from_card(UnitType.of(&"spg").weapon)
	check(sim.vision.sees_id(P, foe.id, E) and is_equal_approx(w._marked(gun, P, foe.id), 1.0), "seen by infantry only")
	sim.field_card(&"scout_car", P, Vector2i(6, 5))
	_look(sim)
	check(is_equal_approx(w._marked(gun, P, foe.id), SoldierRules.MARKED_LOB), "seen by recon too")
	check(is_equal_approx(w._marked(SoldierWeapon.rifle(), P, foe.id), 1.0), "rifles gain nothing")


func test_firing_gives_a_hidden_enemy_away_to_recon() -> void:
	for recon: bool in [false, true]:
		var sim: Simulation = _sim()
		sim.field_card(&"sf_recon" if recon else &"infantry", P, Vector2i(20, 5))
		var foe: Squad = sim.field_card(&"infantry", E, Vector2i(30, 5)) as Squad
		_look(sim)
		check(not sim.vision.sees_id(P, foe.id, E), "hidden in the woods")
		GeneralSkills.fired(foe, sim.tick)
		_look(sim)
		check_eq(sim.vision.sees_id(P, foe.id, E), recon, "after a shot, recon %s" % recon)


func test_a_lost_enemy_leaves_a_mark_that_fades() -> void:
	var sim: Simulation = _sim()
	var own: Squad = sim.field_card(&"infantry", P, Vector2i(5, 5)) as Squad
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(15, 5)) as Squad
	_look(sim)
	check_eq(sim.sightings.lost(P).size(), 0, "in sight: no mark")
	_put(sim, own, Vector2(60, 5))
	_put(sim, foe, Vector2(35, 5))
	_look(sim)
	var marks: Array[Sightings.Mark] = SightingMarks.shown(sim, P)
	check_eq(marks.size(), 1, "one mark")
	check_eq(marks[0].type.id, &"infantry", "of its kind")
	check(marks[0].at.distance_to(Vector2(15.5, 5.5)) < 1.0, "where it was seen, not where it is: %s" % marks[0].at)
	check_eq(SightingMarks.shown(sim, Viewer.ALL).size(), 0, "none for a spectator")
	var fresh: float = SightingMarks.alpha(sim, marks[0])
	sim.tick += 30 * Simulation.TICK_RATE
	_look(sim)
	check(SightingMarks.alpha(sim, marks[0]) < fresh, "fading")
	sim.tick += 16 * Simulation.TICK_RATE
	_look(sim)
	check_eq(sim.sightings.lost(P).size(), 0, "gone after 45 s")


func test_no_mark_for_the_dead_or_for_a_spot_seen_empty() -> void:
	var sim: Simulation = _sim()
	var own: Squad = sim.field_card(&"infantry", P, Vector2i(5, 5)) as Squad
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(15, 5)) as Squad
	_look(sim)
	_put(sim, foe, Vector2(60, 5))
	_look(sim)
	check_eq(sim.sightings.lost(P).size(), 0, "one looks at the empty spot")
	_put(sim, foe, Vector2(15, 5))
	_look(sim)
	_put(sim, own, Vector2(60, 5))
	for s: Soldier in foe.soldiers:
		s.state = Soldier.State.DEAD
	_look(sim)
	check_eq(sim.sightings.lost(P).size(), 0, "seen to fall")
