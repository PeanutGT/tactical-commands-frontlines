extends "res://tools/film_combat.gd"
## One rifleman standing in the open and a howitzer shell from far away that
## lands beside him, in a real match:
##   godot --path . --resolution 1600x900 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_shell.gd -- [cells wide] [slow 0..1] [lands this many metres from him] [length s]
## The match runs at `slow` times its speed from just before the shell lands.

const HIM: Vector2 = Vector2(30.0, 40.0)
const GUN_AWAY: float = 22.0
const FIRE_SEC: float = 1.0
const SPLASH_M: float = 14.0
const YAW: float = PI

var _s: Soldier
var _fired: bool = false
var _time: float = 0.0
var _lands: float = 0.0
var _wide: float = 12.0
var _slow: float = 1.0
var _beside: float = 4.0
var _long: float = 9.0


func _process(delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	elif _frames > 4:
		_time += delta
		_main._battle3d._soldiers.shown = Callable()
		_main._battle3d._rounds.shown = Callable()
		if not _fired and _time >= FIRE_SEC:
			_fire()
		Engine.time_scale = _slow if _fired and _time > _lands - 0.35 and _time < _lands + 1.6 else 1.0
		_look()
	return _frames > 4 and _time > _long


func _begin() -> void:
	_wide = _arg(0, 12.0)
	_slow = _arg(1, 1.0)
	_beside = _arg(2, 4.0)
	_long = _arg(3, 9.0)
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	var world: SoldierWorld = _main.sim.soldier_world
	_at = Vector2(CombatLab.X0, 0.0) + HIM
	var sq: Squad = world.add_squad(GameMap.Side.PLAYER, _at * map.config.meters_per_cell, 4)
	for s: Soldier in sq.soldiers:
		if _s == null and ManModels.has(UnitModels.man_of(s)):
			_s = s
	for s: Soldier in sq.soldiers:
		s.mounted = s != _s
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	_main._order_marks.visible = false
	_look()


func _fire() -> void:
	_fired = true
	var flight: RoundFlight = _main.sim.soldier_world.rounds
	var him: Vector2 = _s.ground_pos()
	var from: Vector2 = him + Vector2(GUN_AWAY * _main.map.config.meters_per_cell, 0.0)
	var r: Round = flight._round(CrossFire.shell(120.0, 0, 1.0, SPLASH_M), UnitMods.new(), from, 2.0, GameMap.Side.ENEMY, 1.0)
	r.explosive = true
	flight._lob_to(r, him + Vector2(_beside, _beside * 0.3))
	_lands = _time + RoundFlight.LOB_SEC + from.distance_to(him) / RoundFlight.LOB_MPS
	print("lands at %.2f s" % _lands)


func _look() -> void:
	var rig: CameraRig3D = _main._battle3d.camera
	rig.max_px_per_cell = maxf(rig.max_px_per_cell, root.size.x / _wide)
	rig.set_yaw(YAW)
	rig.frame(_at + Vector2(_wide * 0.08, _wide * 0.05), _wide)
