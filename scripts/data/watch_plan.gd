class_name WatchPlan
extends RefCounted
## A match of two AIs to watch: how good each one is and which line-up it
## brings (the seed AiLoadout picks its generals from), one entry per
## GameMap.Side, and the way to win. Kept in user://prefs.cfg beside the map pick.

const SECTION: String = "watch"

var difficulty: Array[int] = [AiPlayer.Difficulty.NORMAL, AiPlayer.Difficulty.NORMAL]
var lineup: Array[int] = [1, 2]
var mode: VictoryScore.Mode = VictoryScore.Mode.FRONT


## The last plan watched, or the default one.
static func load_saved(path: String = MapCatalog.PREFS) -> WatchPlan:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	var p: WatchPlan = WatchPlan.new()
	for side: int in 2:
		p.difficulty[side] = clampi(int(cfg.get_value(SECTION, "difficulty%d" % side, p.difficulty[side])), 0, AiPlayer.NAMES.size() - 1)
		p.lineup[side] = int(cfg.get_value(SECTION, "lineup%d" % side, p.lineup[side]))
	p.mode = clampi(int(cfg.get_value(SECTION, "victory", p.mode)), 0, VictoryScore.Mode.size() - 1) as VictoryScore.Mode
	return p


func save(path: String = MapCatalog.PREFS) -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	for side: int in 2:
		cfg.set_value(SECTION, "difficulty%d" % side, difficulty[side])
		cfg.set_value(SECTION, "lineup%d" % side, lineup[side])
	cfg.set_value(SECTION, "victory", mode)
	cfg.save(path)


## Another set of generals for `side`: the next seed that changes who comes.
func reroll(side: int, cfg: MapConfig) -> void:
	var before: Array[StringName] = loadout(side, cfg).generals
	for tries: int in 20:
		lineup[side] += 1
		if loadout(side, cfg).generals != before:
			return


func loadout(side: int, cfg: MapConfig) -> Loadout:
	return AiLoadout.make(GeneralCatalog.shared(), cfg.deck_size, lineup[side])


## Gives both sides of `sim` their 編成 and first troops, and returns the two
## AIs, blue first. Call before the first tick.
func start(sim: Simulation) -> Array[AiPlayer]:
	sim.battle.score.mode = mode
	for side: int in 2:
		var err: Array[String] = loadout(side, sim.map.config).start_side(sim, side)
		if not err.is_empty():
			push_warning("AI formation refused, using defaults: %s" % "; ".join(err))
	var out: Array[AiPlayer] = []
	for side: int in 2:
		out.append(AiPlayer.new(sim, side, difficulty[side] as AiPlayer.Difficulty, lineup[side]))
		BattleSetup.auto(sim, side, lineup[side])
	return out
