extends TestCase
## Sight and range on the ground (UnitReach, ReachLayer) and the advanced
## options (FireLines, ViewOptions).

const Match = preload("res://tests/test_squads_in_match.gd")
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _field(wall: bool = false) -> Simulation:
	var rows: Array[String] = []
	for y: int in 40:
		rows.append(".".repeat(20) + ("#" if wall and y >= 10 and y < 30 else ".") + ".".repeat(59))
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	var sim: Simulation = Simulation.new(map, 5)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	sim.setup_army(P, Match.LINEUP)
	return sim


func _reach(sim: Simulation, e: GroupUnit) -> UnitReach:
	return UnitReach.of(sim.vision, UnitReach.posts(sim, P, PackedInt32Array([e.id])))


func _lines(sim: Simulation, layer: UnitLayer) -> FireLines:
	var f: FireLines = FireLines.new()
	f._sim = sim
	f._layer = layer
	return f


func test_houses_cut_sight_and_direct_fire() -> void:
	for wall: bool in [false, true] as Array[bool]:
		var sim: Simulation = _field(wall)
		var e: GroupUnit = sim.field_card(&"tank", P, Vector2i(15, 20))
		var r: UnitReach = _reach(sim, e)
		var behind: Vector2i = UnitReach.posts(sim, P, PackedInt32Array([e.id]))[0].cell + Vector2i(9, 0)
		check_eq(r.has(behind, UnitReach.SEEN), not wall, "sight, wall %s" % wall)
		check_eq(r.has(behind, UnitReach.IN_RANGE), not wall, "range, wall %s" % wall)


func test_mortar_lobs_over_houses_but_not_at_its_feet() -> void:
	var sim: Simulation = _field(true)
	var e: GroupUnit = sim.field_card(&"mortar", P, Vector2i(15, 20))
	var post: UnitReach.Post = UnitReach.posts(sim, P, PackedInt32Array([e.id]))[0]
	var r: UnitReach = _reach(sim, e)
	check(post.lobs, "indirect")
	check(r.has(post.cell + Vector2i(ceili(post.nearest) + 7, 0), UnitReach.IN_RANGE), "over the houses")
	if post.nearest > 1.0:
		check(not r.has(post.cell, UnitReach.IN_RANGE), "not at its feet")


func test_enemy_shows_only_in_sight_and_only_base_values() -> void:
	var sim: Simulation = _field()
	var e: GroupUnit = sim.field_card(&"tank", E, Vector2i(40, 20))
	var ids: PackedInt32Array = PackedInt32Array([e.id])
	sim.vision.seen[P] = {}
	check(UnitReach.posts(sim, P, ids).is_empty(), "unseen")
	sim.vision.seen[P][e.id] = true
	var before: Array = UnitReach.posts(sim, P, ids)[0].key()
	var mods: UnitMods = UnitMods.new()
	mods.add(UnitMods.Stat.RANGE, 0.5)
	e.mods = mods
	check_eq(UnitReach.posts(sim, P, ids)[0].key(), before, "his bonuses are not told")


func test_aims_and_paths() -> void:
	var sim: Simulation = _field()
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(40, 20)) as Squad
	var layer: UnitLayer = UnitLayer.new()
	layer.view_side = P
	layer.inspected[foe.id] = true
	foe.soldiers[0].aim = Vector2.RIGHT
	foe.soldiers[0].aim_at = Vector2(5, 5)
	var f: FireLines = _lines(sim, layer)
	sim.vision.seen[P] = {}
	check(f.aims().is_empty(), "an unseen enemy's aim is not shown")
	sim.vision.seen[P][foe.id] = true
	check_eq(f.aims().size(), 1, "one man aims")
	ViewOptions.is_on(ViewOptions.Option.PATHS)
	var was: Array[bool] = ViewOptions._on.duplicate()
	var flight: RoundFlight = sim.soldier_world.rounds
	for on: bool in [false, true] as Array[bool]:
		ViewOptions._on[ViewOptions.Option.PATHS] = on
		f.collect(0.0)
		for by: int in [foe.id, foe.id + 5000] as Array[int]:
			flight.shooter = by
			flight._note(ShotEvent.Kind.TRACER, E, Vector3.ZERO, Vector3.ONE, 1.0)
		f.collect(0.0)
		check_eq(f._ways.size(), 1 if on else 0, "only the watched unit's rounds, on %s" % on)
	f.collect(FireLines.PATH_SEC + 0.1)
	check(f._ways.is_empty(), "they fade")
	ViewOptions._on = was
	f.free()
	layer.free()


func test_showing_changes_nothing() -> void:
	var a: Simulation = _field()
	var b: Simulation = _field()
	for sim: Simulation in [a, b] as Array[Simulation]:
		sim.field_card(&"infantry", P, Vector2i(20, 20))
		sim.field_card(&"infantry", E, Vector2i(30, 20))
	var ids: PackedInt32Array = PackedInt32Array()
	for sq: Squad in a.soldier_world.squads:
		ids.append(sq.id)
	for i: int in 200:
		a.step()
		b.step()
		if i % 10 == 0:
			UnitReach.of(a.vision, UnitReach.posts(a, P, ids))
	check_eq(a.state_hash(), b.state_hash(), "same match")


func test_one_button_for_each_option() -> void:
	var t: ViewToggles = ViewToggles.new()
	check_eq(t.get_child_count(), ViewOptions.KEYS.size(), "one button each")
	t.free()
