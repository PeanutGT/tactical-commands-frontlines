extends Node3D
## Soldier prototype scene (task 0, docs/soldiers_supply.md): a test battle
## of individual soldiers on a real map, drawn with Soldiers3D. Not part of
## the game; run it on its own:
##   godot --path . res://scenes/proto/soldier_proto.tscn -- --map=hegu --per-side=200 --seed=7
## P pauses, R restarts, F3 hides the readout. The camera pans and zooms
## like the battle view (WASD, wheel, middle-drag).

const MAX_STEPS_PER_FRAME: int = 4
## Window over which the readout averages tick times (seconds).
const STATS_SEC: float = 5.0

@onready var camera: CameraRig3D = $Camera
@onready var terrain: Terrain3D = $Terrain
@onready var soldiers: Soldiers3D = $Soldiers
@onready var readout: Label = $Hud/Readout

var map_name: String = "hegu"
var per_side: int = 200
var seed_value: int = 7
var paused: bool = false
var world: SoldierWorld
var map: GameMap

var _carry: float = 0.0
var _tick_ms: Array[float] = []


func _ready() -> void:
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_name = arg.trim_prefix("--map=")
		elif arg.begins_with("--per-side="):
			per_side = int(arg.trim_prefix("--per-side="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	map = MapLoader.load_map("res://maps/" + map_name)
	terrain.build(map, StylePack.nato())
	camera.setup(Vector2(map.width, map.height), ViewMath3D.LEVEL_H, StylePack.nato().cell_px)
	restart()


func _exit_tree() -> void:
	if world != null:
		world.dispose()


func restart() -> void:
	if world != null:
		world.dispose()
	world = SoldierBattle.make(map, per_side, seed_value)
	soldiers.setup(world, terrain.field)
	_tick_ms.clear()
	_carry = 0.0
	var mid: Vector2 = Vector2.ZERO
	for sq: Squad in world.squads:
		mid += sq.anchor
	if not world.squads.is_empty():
		camera.frame(mid / world.squads.size() / map.config.meters_per_cell, 160.0)


## Advances the battle by real time at TICK_RATE and redraws it.
func _process(delta: float) -> void:
	if world == null:
		return
	if not paused:
		_carry += delta
		var steps: int = 0
		while _carry >= SoldierRules.TICK_SEC and steps < MAX_STEPS_PER_FRAME:
			step_once()
			_carry -= SoldierRules.TICK_SEC
			steps += 1
		_carry = minf(_carry, SoldierRules.TICK_SEC)
	soldiers.refresh()
	if readout.visible:
		readout.text = stats_text()


func step_once() -> void:
	var t0: int = Time.get_ticks_usec()
	world.step()
	_tick_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	var keep: int = roundi(STATS_SEC * SoldierRules.TICK_RATE)
	if _tick_ms.size() > keep:
		_tick_ms = _tick_ms.slice(_tick_ms.size() - keep)


func stats_text() -> String:
	var avg: float = 0.0
	var worst: float = 0.0
	for t: float in _tick_ms:
		avg += t
		worst = maxf(worst, t)
	avg /= maxi(1, _tick_ms.size())
	var ok: Array[int] = [0, 0]
	for s: Soldier in world.soldiers:
		if s.is_ok():
			ok[s.side] += 1
	return "%s, %d per side, seed %d%s\ntick avg %.2f ms, worst %.2f ms (last %d s)\nfps %d, draw calls %d, figures %d\nstanding: player %d, enemy %d   [P] pause  [R] restart  [F3] hide" % [
		map_name, per_side, seed_value, "  PAUSED" if paused else "",
		avg, worst, roundi(STATS_SEC), Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		soldiers.drawn(), ok[0], ok[1]]


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_P:
			paused = not paused
		KEY_R:
			restart()
		KEY_F3:
			readout.visible = not readout.visible
