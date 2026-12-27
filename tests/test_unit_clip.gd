extends TestCase
## The fighting shown on the details page (UnitClip) is a real match that
## shows the type doing something.


func _ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for order: StringName in Card.deploy_ids():
		out.append_array(DeployOrder.class_types(order))
	return out


func test_every_type_has_a_clip() -> void:
	for id: StringName in _ids():
		var c: UnitClip = UnitClip.of(id)
		check_eq(c.cast[0].card, id, "%s leads its clip" % id)
		check(c.caption != "" and not c.shots.is_empty(), "%s: caption and camera" % id)


func test_clips_show_what_they_say() -> void:
	# One of each kind: a duel, guns, a lift and a repair.
	for id: StringName in [&"heavy_tank", &"spg", &"apc", &"recovery_vehicle"]:
		var c: UnitClip = UnitClip.of(id)
		var members: Array[Array] = []
		var sim: Simulation = c.make_match(members)
		check_eq(members.size(), c.cast.size(), "%s: everybody is there" % id)
		var before: float = _strength(members[-1])
		for i: int in roundi((c.start + c.length) * Simulation.TICK_RATE):
			c.step(sim, members)
		check(_strength(members[0]) > 0.4, "%s holds out" % id)
		if id == &"recovery_vehicle":
			check(_strength(members[1]) > before, "the tanks are mended")
		else:
			check(_strength(members[-1]) < before, "%s: the enemy loses men" % id)
		if id == &"apc":
			check((members[1][0] as Squad).riding == null, "the squad got off")
		sim.dispose()


func _strength(units: Array) -> float:
	var sum: float = 0.0
	for u: GroupUnit in units:
		sum += u.strength()
	return sum / units.size()


func test_preview_squads_match_the_field() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map(UnitClip.MAP_DIR), 1)
	for id: StringName in [&"infantry", &"sniper", &"javelin", &"sf_recon"]:
		var sq: Squad = sim.spawn_squad(UnitType.of(id), 0, Vector2i(50, 19))
		check_eq(UnitPreview.men_of(UnitType.of(id)), sq.soldiers.map(UnitModels.man_of), "figures of %s" % id)
	sim.dispose()
