extends TestCase
## Squad flags (task 5): a dot per soldier in its state, and the counts the
## readout shows.

const P: int = GameMap.Side.PLAYER


func _world() -> SoldierWorld:
	var rows: Array[String] = []
	for y: int in 10:
		rows.append(".".repeat(20))
	return SoldierWorld.new(map_from_rows(rows, [], 20.0), 1)


func test_each_soldier_shows_its_state() -> void:
	var w: SoldierWorld = _world()
	var sq: Squad = w.add_squad(P, Vector2(100, 100))
	var s: Array[Soldier] = sq.soldiers
	s[1].suppression = SoldierRules.PRONE_AT
	w.wound(s[2])
	w.kill(s[3])
	s[4].morale = SoldierRules.MORALE_BREAK - 1.0
	check_eq(SquadMarks.state_of(s[0]), SquadMarks.Mark.OK, "fine")
	check_eq(SquadMarks.state_of(s[1]), SquadMarks.Mark.SUPPRESSED, "pinned down")
	check_eq(SquadMarks.state_of(s[2]), SquadMarks.Mark.WOUNDED, "wounded")
	check_eq(SquadMarks.state_of(s[3]), SquadMarks.Mark.DEAD, "dead")
	check_eq(SquadMarks.state_of(s[4]), SquadMarks.Mark.SUPPRESSED, "broken counts as pinned")
	var n: PackedInt32Array = SquadMarks.counts(sq)
	check_eq(n[SquadMarks.Mark.OK], s.size() - 4, "the rest fine")
	check_eq(n[SquadMarks.Mark.WOUNDED], 1, "one wounded")
	check_eq(SquadMarks.summary(sq), "可戰 %d｜壓制 2｜受傷 1｜陣亡 1" % (s.size() - 4), "readout line")
	w.dispose()


func test_flag_kind_follows_the_unit() -> void:
	var w: SoldierWorld = _world()
	var sq: Squad = w.add_squad(P, Vector2(100, 100))
	var v: CombatVehicle = w.add_vehicle(P, Vector2(200, 100), &"apc")
	check_eq(SquadMarks.flag_of(sq), SquadMarks.Flag.INFANTRY, "infantry cross")
	check_eq(SquadMarks.flag_of(v), SquadMarks.Flag.VEHICLE, "vehicle track")
	w.dispose()
