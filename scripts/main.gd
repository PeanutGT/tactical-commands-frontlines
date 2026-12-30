extends Node2D
## Map view: loads a map, opens on the start screen (StartMenu) over it, lets
## the player pick a 編成 (generals, unit types, skill cards) and the AI's
## difficulty, or two AIs to watch fight each other (WatchSetup), then runs the simulation and the AI at a fixed tick rate,
## builds the render layers and wires input, the hand and the HUD.
##
## Two views of the same match: the 3D view (Battle3D, the default) and the
## flat 2D layers. F9 switches between them; `-- --view=2d` or the project
## setting `tcf/view/mode` ("2d" / "3d") picks the one to start with. Input
## code converts positions through `view`, which forwards to the one showing.

signal map_loaded(map: GameMap)
signal cursor_cell_changed(cell: Vector2i)

## Map folder: the one picked last on the 編成 screen (MapCatalog), else
## 高台; `-- --map=<folder name under res://maps>` on the command line
## overrides it (e.g. --map=hecheng192).
@export_dir var map_dir: String = ""
@export var sim_seed: int = 1

## Most ticks run in one frame, so a long hitch does not spiral.
const MAX_TICKS_PER_FRAME: int = 8
## Game speeds; -/+ step through them, 1× by default.
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 3.0]
## Screen pixels per cell at which the fighting is at its quietest and loudest.
const HEARD_FAR_PX: float = 4.0
const HEARD_CLOSE_PX: float = 50.0
const DEFAULT_SPEED: int = 1
## Edges of sight and range on the ground: own, then the enemy's.
const REACH_COLORS: Array[Color] = [Color(0.8, 0.95, 1.0, 0.6), Color(1.0, 0.75, 0.2, 0.9), Color(1.0, 0.75, 0.8, 0.5), Color(1.0, 0.25, 0.2, 0.9)]
const VIEW_SETTING: String = "tcf/view/mode"
const TOGGLE_VIEW_KEY: Key = KEY_F9
## Puts the panels away and brings them back.
const PANELS_KEY: Key = KEY_F11
const FIT_KEY: Key = KEY_M
## The debug panel, in developer mode only.
const DEBUG_KEY: Key = KEY_F12
## On a wide map (at least WIDE_ASPECT times as wide as deep) the match opens
## on the player's HQ with this many cells across the screen, not the whole map.
const WIDE_ASPECT: float = 2.0
const START_VIEW_CELLS: float = 120.0
## and with the HQ this many cells below the middle, looking at the front.
const START_AHEAD_CELLS: float = 14.0
## What the panels cover at the top and the bottom in a match and while
## watching (pixels, before Hud.SCALE).
const COVERED_MATCH: Vector2 = Vector2(130, 212)
const COVERED_WATCH: Vector2 = Vector2(130, 72)
## Shows / hides the supply range overlay (3D view).
const SUPPLY_KEY: Key = KEY_L
const DEPLOY_REFUSED: Dictionary[Simulation.Deploy, String] = {
	Simulation.Deploy.NOT_IN_HAND: "這張卡已不在手上",
	Simulation.Deploy.NO_SUPPLY: "補給不足",
	Simulation.Deploy.OVER_WEIGHT: "超過權重上限",
	Simulation.Deploy.BAD_PLACE: "要拖到己方據點附近（沒有據點時用總部）",
	Simulation.Deploy.POINT_FULL: "這個據點已經在訓練 %d 支部隊" % Training.MAX_PER_PLACE,
	Simulation.Deploy.BAD_UNIT: "這個編組不能出這個兵種",
}
## Why a skill card could not be dropped there, per Card.Aim.
const AIM_REFUSED: Array[String] = [
	"不能出在地圖外",
	"要落在己方看得到的地方",
	"運補車隊要從沒有敵人的己方據點出發",
	"要點在看得到的敵方單位或橋上",
	"要點在己方裝甲單位上",
	"200 m 內要有己方單位",
	"200 m 內要有群組裡的部隊",
	"沒有訓練中的部隊",
]
const CONVOY_PROMPT: String = "運補車隊：點另一個己方據點或總部當終點（右鍵取消）"
const BARRAGE_PROMPT: String = "彈幕射擊：點第二點畫出彈幕線（最長 200 m；右鍵取消）"
const RESULT_TEXT: Array[String] = ["勝利", "敗北", "平手"]

@onready var _terrain: TerrainLayer = $TerrainLayer
@onready var _markers: MapMarkers = $Markers
@onready var _grid: GridOverlay = $Grid
@onready var _units: UnitLayer = $Units
@onready var _fog: FogLayer = $Fog
@onready var _deploy: DeployOverlay = $Deploy
@onready var _selection: SelectionController = $Selection
@onready var _camera: CameraController = $Camera
@onready var _hud: Hud = $Hud
@onready var _hand: HandBar = $Hud/Frame/Panels/Hand
@onready var _formation: FormationScreen = $Hud/FormationScreen
@onready var _battle3d: Battle3D = $Battle3D
@onready var _path_decals: PathDecals = $PathDecals
@onready var _order_marks: OrderMarks = $OrderMarks

var map: GameMap
## Null until the player has picked a 編成.
var sim: Simulation
var ai: AiPlayer
var style: StylePack = StylePack.nato()
## World <-> screen for input and UI, whichever view is showing.
var view: ActiveView = ActiveView.new()
var is_3d: bool = false
var _view_2d: View2D
var _cursor: Vector2i = Vector2i(-1, -1)
var _tick_time: float = 0.0
## Until the engines being heard are chosen again, seconds.
var _engines_in: float = 0.0
var _map_revision: int = 0
## The map changed while the 2D ground was hidden.
var _terrain_2d_stale: bool = false
## 運補車隊 dropped and waiting for its destination: [slot, card, start cell].
var _convoy: Array = []
var paused: bool = false
## Set before a match to play it without the AI commander or its army, and
## without remembering its 編成 and map (the combat research grounds).
var practice: bool = false
## The clock already stood still when the Esc menu opened.
var _paused_before_menu: bool = false
## Before the battle: both sides place units for free (BattleSetup); the
## simulation does not step until 開戰.
var setting_up: bool = false
var _setup: SetupPanel
var _setup_control: SetupController
var speed_index: int = DEFAULT_SPEED
## What the scene opens with after it is loaded (again). REMATCH and WATCH
## start the match straight away with what was saved.
enum Opening { START, FORMATION, REMATCH, WATCH_SETUP, WATCH }
static var _opening: Opening = Opening.START
var _start_menu: StartMenu
var _watch_setup: WatchSetup
var _drift_area: Rect2
## Set while two AIs are being watched: blue's AI (`ai` is red's), the
## controls, and the last fight J went to.
var blue_ai: AiPlayer
var _watch_hud: WatchHud
var _fight: int = -1
var _menu: MatchMenu
var _settings: SettingsPanel
## Made the first time it is opened in a match.
var _debug: DebugPanel
## Top-centre tag: 暫停 or the game speed when it is not 1×.
var _speed_tag: Label
var sfx: Sfx
var _battle_sounds: BattleSounds = BattleSounds.new()
var _works_2d: WorksLayer
## Cover objects and the shading of ground out of play (map format v3).
var _cover_2d: CoverObjectsLayer
var _play_area_2d: PlayAreaLayer
var _supply_2d: SupplyLayer
var _track_marks: TrackMarks
## Sight and range of the selection and of the enemy looked at.
var _reach: Array[ReachLayer] = []
var _fire_lines: FireLines
## The supply range overlay is on (L), in whichever view shows.
var supply_shown: bool = false
## Last under-attack alert: where (cell) and when (ms); J jumps there.
var _alert_cell: Vector2 = Vector2(-1, -1)
var _alert_ms: int = -100000
var _attack_watch: AttackWatch = AttackWatch.new()
## Shells already heard being fired, and the point owners last tick.
var _heard_shells: Dictionary = {}
var _point_owner: Array[int] = []
var _cards_played: int = 0
## Last card-drop check for the pointer: [slot, cell, tick / 10] and result.
var _drag_check: Array = []
var _drag_ok: bool = false
## Deploy order dropped and waiting for its unit type: [slot, card, cell].
var _picking: Array = []
var _deploy_picker: DeployPicker
## The player's units in training at the last look (_check_training).
var _in_training: Array[Training] = []
## What the panels cover, as last given to _set_covered.
var _panel_px: Vector2 = Vector2.ZERO

## Gap between under-attack alerts, and how far from the last one a new one
## must be to sound sooner.
const ALERT_GAP_MS: int = 8000
## How often the engines to hear are chosen.
const ENGINES_SEC: float = 0.1
const ALERT_NEW_PLACE_CELLS: float = 20.0
const ALERT_KEY: Key = KEY_J
## Behind the start screen the camera goes slowly round the middle of the
## map: this many cells across the screen, a round this long.
const DRIFT_VIEW_CELLS: float = 70.0
const DRIFT_ROUND_SEC: float = 150.0
## How close J goes to a fight (cells across the screen).
const FIGHT_VIEW_CELLS: float = 60.0


func _ready() -> void:
	GameSettings.apply_all()
	map_loaded.connect(_hud.show_map)
	cursor_cell_changed.connect(_hud.set_cursor)
	_selection.selection_changed.connect(_hud.set_selection)
	_camera.zoom_changed.connect(_hud.set_zoom)
	_battle3d.camera.zoom_changed.connect(_hud.set_zoom)

	var want_3d: bool = str(ProjectSettings.get_setting(VIEW_SETTING, "3d")) != "2d"
	if map_dir == "":
		map_dir = MapCatalog.saved_map()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_dir = "res://maps".path_join(arg.trim_prefix("--map="))
		elif arg.begins_with("--view="):
			want_3d = arg.trim_prefix("--view=") != "2d"
	map = MapLoader.load_map(map_dir)
	if map == null:
		return
	if not map.unknown_colors.is_empty():
		var first: MapParser.UnknownColor = map.unknown_colors[0]
		push_warning("%s: %d unrecognised colours, first at %s rgb %s" % [map.config.id, map.unknown_colors.size(), first.pos, first.rgb])

	_terrain.build(map, style)
	_build_feedback_layers()
	_markers.setup(map, style)
	_grid.setup(map, style)
	_grid.visibility_layer = Battle3D.DECAL_LAYER
	_grid.visible = false
	map_loaded.emit(map)
	var play: Rect2 = map.play_bounds_cells(GameMap.VIEW_EDGE_M)
	_camera.set_home(ViewMath3D.home_yaw_of(map))
	_camera.setup(Vector2(map.width, map.height) * style.cell_px, Rect2(play.position * style.cell_px, play.size * style.cell_px))
	_view_2d = View2D.new(_camera)
	_battle3d.setup_map(map, style)
	set_view_3d(want_3d)
	_formation.formation_confirmed.connect(start_match)
	_formation.map_changed.connect(_on_map_changed)
	_formation.setup(_saved_loadout(), map.config.deck_size,
		MapCatalog.saved_difficulty(), MapCatalog.list(), map_dir)
	_formation.pick_goals(MapCatalog.saved_goals())
	_formation.back_requested.connect(_leave_formation)
	_build_menu()
	_build_start_screens()
	var opening: Opening = _opening
	_opening = Opening.START
	if opening == Opening.REMATCH or opening == Opening.WATCH:
		# A new seed, so the AI does not open the same way again.
		sim_seed = randi_range(1, 1 << 30)
	match opening:
		Opening.START:
			show_start()
		Opening.FORMATION:
			show_formation()
		Opening.WATCH_SETUP:
			show_watch_setup()
		Opening.REMATCH:
			var again: Loadout = _saved_loadout()
			if again.problem(map.config.deck_size, GeneralCatalog.shared()) == "":
				start_match(again, MapCatalog.saved_difficulty(), MapCatalog.saved_goals())
			else:
				show_formation()
		Opening.WATCH:
			start_watch(WatchPlan.load_saved())


func _build_start_screens() -> void:
	var click: Callable = func() -> void: sfx.play(&"click")
	_start_menu = StartMenu.new()
	_start_menu.name = "StartMenu"
	_hud.add_child(_start_menu)
	_start_menu.setup(map, view, style.cell_px)
	_start_menu.play_requested.connect(show_formation)
	_start_menu.watch_requested.connect(show_watch_setup)
	_start_menu.settings_requested.connect(open_settings)
	_start_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_start_menu.button_pressed.connect(click)
	_watch_setup = WatchSetup.new()
	_watch_setup.name = "WatchSetup"
	_hud.add_child(_watch_setup)
	_watch_setup.setup(WatchPlan.load_saved(), MapCatalog.list(), map_dir, map, style)
	_watch_setup.back_requested.connect(_leave_watch_setup)
	_watch_setup.watch_requested.connect(_on_watch_requested)
	_watch_setup.button_pressed.connect(click)


func show_start() -> void:
	# Looks at every cell, so it is not asked for each frame.
	_drift_area = map.play_bounds_cells(GameMap.VIEW_EDGE_M)
	_show_screen(_start_menu)
	_start_menu.open()


## The 編成 screen.
func show_formation() -> void:
	_show_screen(_formation)


func show_watch_setup() -> void:
	_show_screen(_watch_setup)
	_watch_setup.open()


## Shows one of the screens before a match, or none (null) once it begins.
## The camera is the player's only in a match.
func _show_screen(screen: Control) -> void:
	for c: Control in [_start_menu, _formation, _watch_setup] as Array[Control]:
		c.visible = c == screen
	_hud.set_in_match(screen == null)
	_battle3d.camera.set_process(screen == null)
	_camera.set_process(screen == null)


## Back to the start screen, keeping what was picked.
func _leave_formation() -> void:
	sfx.play(&"click")
	DeckStore.save_loadout(_formation.loadout)
	show_start()


func _leave_watch_setup() -> void:
	_watch_setup.plan.save()
	show_start()


func _on_watch_requested(dir: String, plan: WatchPlan) -> void:
	plan.save()
	if dir == map_dir:
		sim_seed = randi_range(1, 1 << 30)
		start_watch(plan)
		return
	MapCatalog.save(dir, MapCatalog.saved_difficulty(), MapCatalog.saved_goals())
	_reload(Opening.WATCH)


## Starts the scene over, opening with `opening`.
func _reload(opening: Opening) -> void:
	_opening = opening
	get_tree().reload_current_scene()


## The start screen's slow trip round the middle of the map.
func _drift() -> void:
	var turn: float = Time.get_ticks_msec() / 1000.0 * TAU / DRIFT_ROUND_SEC
	var at: Vector2 = _drift_area.get_center() + Vector2(cos(turn), sin(turn)) * _drift_area.size * 0.22
	view.frame(at * float(style.cell_px), map.std_cells(DRIFT_VIEW_CELLS) * float(style.cell_px))


## The last 編成, fitted to this map.
func _saved_loadout() -> Loadout:
	return DeckStore.load_loadout(map.config.deck_size, GeneralCatalog.shared())


## Sound, the 2D works and supply layers and the 3D tread marks.
func _build_feedback_layers() -> void:
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	_works_2d = WorksLayer.new()
	_works_2d.name = "Works2D"
	_terrain.add_sibling(_works_2d)
	_works_2d.setup(map, style)
	_cover_2d = CoverObjectsLayer.new()
	_cover_2d.name = "Cover2D"
	_works_2d.add_sibling(_cover_2d)
	_cover_2d.setup(map, style)
	_play_area_2d = PlayAreaLayer.new()
	_play_area_2d.name = "PlayArea2D"
	_cover_2d.add_sibling(_play_area_2d)
	_play_area_2d.setup(map, style)
	_supply_2d = SupplyLayer.new()
	_supply_2d.name = "Supply2D"
	_play_area_2d.add_sibling(_supply_2d)
	_supply_2d.visible = false
	for n: String in ["ReachEnemy", "ReachOwn"] as Array[String]:
		var reach: ReachLayer = ReachLayer.new()
		reach.name = n
		reach.visible = false
		_path_decals.add_sibling(reach)
		_reach.push_front(reach)
	_fire_lines = FireLines.new()
	_fire_lines.name = "FireLines"
	_order_marks.add_sibling(_fire_lines)
	_track_marks = TrackMarks.new()
	_track_marks.name = "TrackMarks"
	_track_marks.visibility_layer = Battle3D.DECAL_LAYER
	_terrain.add_sibling(_track_marks)


func _build_menu() -> void:
	_menu = MatchMenu.new()
	_menu.name = "MatchMenu"
	_hud.add_child(_menu)
	_menu.resume_requested.connect(func() -> void: set_menu(false))
	_menu.rematch_requested.connect(rematch)
	_menu.menu_requested.connect(back_to_menu)
	_menu.start_screen_requested.connect(func() -> void: _reload(Opening.START))
	_menu.settings_requested.connect(open_settings)
	_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_menu.button_pressed.connect(func() -> void: sfx.play(&"click"))
	_settings = SettingsPanel.new()
	_settings.name = "SettingsPanel"
	_hud.add_child(_settings)
	_settings.button_pressed.connect(func() -> void: sfx.play(&"click"))
	_settings.changed.connect(_on_setting_changed)
	_settings.closed.connect(_on_settings_closed)
	_speed_tag = Label.new()
	_speed_tag.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_speed_tag.position = Vector2(-300, 118)
	_speed_tag.size = Vector2(600, 28)
	_speed_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_tag.add_theme_font_override("font", UiTheme.stencil(700))
	_speed_tag.add_theme_font_size_override("font_size", 22)
	_speed_tag.add_theme_color_override("font_color", UiTheme.UNKNOWN)
	_speed_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_tag.visible = false
	_hud.frame.add_child(_speed_tag)


func open_settings() -> void:
	_hud.move_child(_settings, -1)
	# Else Enter would still press what is behind.
	get_viewport().gui_release_focus()
	_settings.open()


func _on_settings_closed() -> void:
	if _start_menu.visible:
		_start_menu.open()


func _on_setting_changed(_id: StringName) -> void:
	_hud.refresh_settings()
	# The view itself stays where the player has it.
	_battle3d.camera.covered = _panel_px * Hud.panel_scale()
	_camera.covered = _battle3d.camera.covered
	if _debug != null and not GameSettings.on(&"dev_mode"):
		_debug.shut_down()


## Shows or hides the debug panel (developer mode, in a match).
func toggle_debug() -> void:
	if sim == null or not GameSettings.on(&"dev_mode"):
		return
	if _debug == null:
		_debug = DebugPanel.new()
		_debug.name = "DebugPanel"
		_hud.add_child(_debug)
		_debug.setup(sim, _selection, view, style.cell_px)
		_debug.edited.connect(_after_debug_edit)
		_debug.see_all_changed.connect(_see_all)
		# Under the menu, over everything else.
		_hud.move_child(_debug, _menu.get_index())
		_debug.position = Vector2(get_viewport_rect().size.x - DebugPanel.WIDTH - 24.0, 118.0)
	_debug.toggle()


## The debug panel changed the match: shows it, also while the clock stands still.
func _after_debug_edit() -> void:
	# Those of the last tick have been shown.
	sim.shots.clear()
	sim.deaths.clear()
	_units.capture_tick()
	_battle3d.units.capture_tick()
	_show_changed_ground()
	_selection.prune_dead()
	_hud.set_battle(sim)
	if setting_up:
		_setup.refresh()


## The whole map without fog, or the player's own view again.
func _see_all(on: bool) -> void:
	if is_watching():
		return
	var viewer: int = Viewer.ALL if on else GameMap.Side.PLAYER
	_units.view_side = viewer
	_fog.view_side = viewer
	_markers.view_side = viewer
	_hud.minimap.view_side = viewer


## Same map, 編成 and difficulty again (or the same two AIs).
func rematch() -> void:
	_reload(Opening.WATCH if is_watching() else Opening.REMATCH)


## Back to the 編成 screen, or to picking the two AIs.
func back_to_menu() -> void:
	_reload(Opening.WATCH_SETUP if is_watching() else Opening.FORMATION)


## Two AIs are playing and nobody gives orders.
func is_watching() -> bool:
	return blue_ai != null


## Stops or restarts the clock (P). The map, the selection and orders go on
## working; the orders run when the clock does.
func set_paused(on: bool) -> void:
	if sim == null or sim.winner != Simulation.NO_WINNER:
		return
	paused = on
	if not on:
		_menu.close()
	_selection.show_pending = on
	_update_speed_tag()


## Opens or closes the Esc menu. The clock stands still under it and goes
## back to what it was doing before.
func set_menu(on: bool) -> void:
	if sim == null or sim.winner != Simulation.NO_WINNER or on == _menu.visible:
		return
	if on:
		_paused_before_menu = paused
		set_paused(true)
		_menu.show_pause(_speed_text())
	else:
		_menu.close()
		set_paused(_paused_before_menu)


func change_speed(step: int) -> void:
	if sim == null:
		return
	set_speed(clampi(speed_index + step, 0, SPEEDS.size() - 1))


func set_speed(index: int) -> void:
	speed_index = index
	_hand.flash("遊戲速度 %s" % _speed_text())
	_update_speed_tag()


func _speed_text() -> String:
	return "%s×" % String.num(SPEEDS[speed_index])


func _update_speed_tag() -> void:
	if is_watching():
		# The speed shows on the bar.
		_watch_hud.show_clock(paused, speed_index)
		_speed_tag.visible = paused
		_speed_tag.text = "暫停　P 繼續"
		return
	_speed_tag.visible = paused or speed_index != DEFAULT_SPEED
	var waiting: int = PendingOrders.count(sim, GameMap.Side.PLAYER) if paused and sim != null else 0
	var more: String = "可以看地圖、下命令" if waiting == 0 else "已下 %d 道命令，繼續後執行" % waiting
	_speed_tag.text = "暫停　%s　P 繼續" % more if paused else _speed_text()


## Another map picked on the 編成 screen: remember it and start the scene over.
func _on_map_changed(dir: String, loadout: Loadout, difficulty: AiPlayer.Difficulty, goals: int) -> void:
	DeckStore.save_loadout(loadout)
	MapCatalog.save(dir, difficulty, goals)
	_reload(Opening.FORMATION)


## Starts the match with the player's 編成 against the AI and its own 編成
## (AiLoadout: generals, unit types, skill cards).
func start_match(loadout: Loadout, difficulty: AiPlayer.Difficulty, goals: int = VictoryScore.DEFAULT_GOALS) -> void:
	if not practice:
		DeckStore.save_loadout(loadout)
		MapCatalog.save(map_dir, difficulty, goals)
	SideNames.watching = false
	_new_sim()
	sim.battle.score.goals = goals
	var err: Array[String] = loadout.start_side(sim, GameMap.Side.PLAYER)
	if not err.is_empty():
		push_warning("formation refused, using defaults: %s" % "; ".join(err))
	if sim.armies[GameMap.Side.PLAYER] != null:
		sim.armies[GameMap.Side.PLAYER].auto_rejoin = true
	var ai_err: Array[String] = AiPlayer.setup(sim, GameMap.Side.ENEMY, sim_seed)
	if not ai_err.is_empty():
		push_warning("AI formation refused, using defaults: %s" % "; ".join(ai_err))
	ai = null
	if not practice:
		ai = AiPlayer.new(sim, GameMap.Side.ENEMY, difficulty, sim_seed)
		BattleSetup.auto(sim, GameMap.Side.ENEMY, sim_seed)
	_hud.set_difficulty(AiPlayer.NAMES[difficulty])
	_start_view()
	_selection.order_note.connect(_hand.flash)
	_selection.focus_requested.connect(view.center_on)
	_selection.mark_under = _battle3d.mark_under
	_selection.figure_under = _battle3d.figure_under
	_hand.setup(sim)
	_hud.setup_match(sim, _units, view, style)
	_hud.selection_panel.focus = func() -> int: return _selection.focus_soldier
	_hud.group_bar.group_pressed.connect(_selection.select_group)
	_hud.group_bar.order_pressed.connect(_selection.arm_group_order)
	_hud.group_bar.plan_pressed.connect(_selection.set_group_plan)
	_hud.group_bar.assign_pressed.connect(_selection.assign_selection)
	_hud.group_bar.skill_pressed.connect(_selection.use_general_skill)
	_hud.group_bar.new_group_pressed.connect(_selection.group_selection)
	_hud.group_bar.member_pressed.connect(_selection.select_ids)
	_selection.active_group_changed.connect(_hud.group_bar.set_active)
	_hud.unit_actions.action_pressed.connect(_selection.do_action)
	_hud.unit_actions.state_of = _selection.action_state
	_hud.unit_actions.refused.connect(_hand.flash)
	_selection.build_placed.connect(_hud.unit_actions.show_build.bind(false))
	_selection.ordered.connect(func() -> void: sfx.play(&"order"))
	_hand.drag_changed.connect(func(id: StringName) -> void:
		_selection.end_build()
		_deploy.set_card(id))
	_selection.object_armed.connect(_deploy.set_card)
	_hand.card_dropped.connect(_on_card_dropped)
	_hand.training_cancelled.connect(func(id: int) -> void: sim.issue(SimCommand.cancel_training(GameMap.Side.PLAYER, id)))
	_hand.training_place_pressed.connect(func(at: Vector2) -> void: view.center_on(at * float(style.cell_px)))
	_build_card_rework_ui()
	_begin_setup()
	_frame_start()


## Starts a match between the two AIs of `plan` for the player to watch:
## both sides are placed and the clock runs at once, the whole map shows
## without fog, and nothing on the screen gives orders.
func start_watch(plan: WatchPlan) -> void:
	SideNames.watching = true
	_new_sim()
	var ais: Array[AiPlayer] = plan.start(sim)
	blue_ai = ais[GameMap.Side.PLAYER]
	ai = ais[GameMap.Side.ENEMY]
	_start_view()
	_hud.set_difficulty("")
	_hud.setup_watch(sim, _units, view, style)
	_menu.set_watching()
	for n: Node in [_hand, _selection, _hud.group_bar] as Array[Node]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	_hand.visible = false
	_watch_hud = WatchHud.new()
	_watch_hud.name = "WatchHud"
	_hud.panels.add_child(_watch_hud)
	_hud.move_child(_menu, -1)
	var levels: Array[String] = []
	for side: int in 2:
		levels.append(AiPlayer.NAMES[plan.difficulty[side]])
	_watch_hud.setup(sim, levels, SPEEDS)
	_hud.keep_below(_watch_hud.status)
	_watch_hud.view_picked.connect(watch_as)
	_watch_hud.pause_pressed.connect(func() -> void: set_paused(not paused))
	_watch_hud.speed_picked.connect(set_speed)
	_watch_hud.next_fight_pressed.connect(next_fight)
	_hud.set_battle(sim)
	watch_as(Viewer.ALL)
	_update_speed_tag()
	_set_covered(COVERED_WATCH)


## Whose eyes a viewer sees the match with: a GameMap.Side (its fog, its
## generals' orders and reports) or Viewer.ALL.
func watch_as(side: int) -> void:
	_units.view_side = side
	_fog.view_side = side
	_markers.view_side = side
	_hud.minimap.view_side = side
	_hud.report_feed.show_side(side)
	_hud.card_notices.view_side = side
	_order_marks.visible = side != Viewer.ALL
	var own: int = GameMap.Side.PLAYER if side == Viewer.ALL else side
	_order_marks.side = own
	_battle3d.supply_side = own
	_supply_2d.side = own
	_show_supply()
	_watch_hud.show_view(side)


## Goes to the biggest fight on the map; again, to the next one.
func next_fight() -> void:
	var fights: Array[Vector2] = WatchHud.fights(sim)
	if fights.is_empty():
		return
	_fight = (_fight + 1) % fights.size()
	view.frame(fights[_fight] * float(style.cell_px), map.std_cells(FIGHT_VIEW_CELLS) * float(style.cell_px))


func _new_sim() -> void:
	_show_screen(null)
	if sim != null:
		sim.dispose()
	sim = Simulation.new(map, sim_seed)
	# Now, while the match loads, rather than when the first troops arrive.
	sim.squad_world()


## Points every layer of the picture at the new match.
func _start_view() -> void:
	_units.setup(sim, style)
	_fog.setup(sim, style)
	_markers.sim = sim
	_map_revision = sim.map_revision
	_deploy.setup(sim, style)
	_selection.setup(sim, _units, style, view)
	_selection.marks = _order_marks
	_order_marks.setup(sim, view, style, _selection)
	_hud.minimap.focus_requested.connect(view.center_on)
	_hud.report_feed.report_pressed.connect(_on_report_pressed)
	_path_decals.setup(_units, style)
	_reach[0].setup(sim, _units, _units.selected, style, REACH_COLORS[0], REACH_COLORS[1])
	_reach[1].setup(sim, _units, _units.inspected, style, REACH_COLORS[2], REACH_COLORS[3])
	_fire_lines.setup(sim, _units, view, style)
	_fire_lines.place = _battle3d.screen_of
	_units.group_of = _selection.group_of
	_supply_2d.setup(sim, style)
	_track_marks.setup(_battle3d.units, style)
	_point_owner = sim.points.owner.duplicate()
	_battle3d.start_match(sim, _units, _fog, style, _selection)
	_hud.minimap.point_signs = _battle3d.point_signs
	_cover_2d.start_match(sim.scenery)


## Opens the pre-battle deployment: the hand waits, the setup panel shows.
func _begin_setup() -> void:
	if _setup == null:
		_setup = SetupPanel.new()
		_hud.panels.add_child(_setup)
		_setup.position = Vector2(12, 50)
		_setup_control = SetupController.new()
		_hud.add_child(_setup_control)
		_hud.move_child(_setup_control, 0)
		_setup_control.changed.connect(_after_setup_change)
		_setup.auto_pressed.connect(_setup_control.auto)
		_setup.undo_pressed.connect(_setup_control.undo)
		_setup.clear_pressed.connect(_setup_control.clear_all)
		_setup.start_pressed.connect(_end_setup)
	setting_up = true
	_hud.set_setting_up(true)
	_setup.setup(sim)
	_setup.visible = true
	_setup.set_can_undo(false)
	_setup_control.start(sim, _setup, _selection, view, style.cell_px)
	sim._update_supply()
	supply_shown = true
	_show_supply()
	_hud.set_battle(sim)
	_hand.visible = false


func _end_setup() -> void:
	setting_up = false
	_hud.set_setting_up(false)
	_setup.clear_pick()
	_setup.visible = false
	_setup_control.finish()
	supply_shown = false
	_show_supply()
	_hand.visible = true
	_hand.flash("開戰！")


func _after_setup_change() -> void:
	_setup.refresh()
	_setup.set_can_undo(_setup_control.can_undo())
	_units.capture_tick()
	_battle3d.units.capture_tick()


## Section 7: the deploy order's unit picker.
func _build_card_rework_ui() -> void:
	_deploy_picker = DeployPicker.new()
	_hud.frame.add_child(_deploy_picker)
	_deploy_picker.chosen.connect(_on_deploy_type_chosen)
	_deploy_picker.cancelled.connect(_cancel_deploy_pick)
	_hud.group_bar.neighbours = [_hud.minimap]
	# The menu covers whatever was added after it.
	_hud.move_child(_menu, -1)


func _on_deploy_type_chosen(unit_type: StringName, group: int) -> void:
	if _picking.is_empty():
		return
	var r: Simulation.Deploy = sim.can_deploy(GameMap.Side.PLAYER, _picking[0], _picking[1], _picking[2], Vector2i(-1, -1), unit_type, group)
	if r == Simulation.Deploy.OK and _spent_while_paused(_picking[0], _picking[1], _picking[2], group):
		pass
	elif r == Simulation.Deploy.OK:
		sim.issue(SimCommand.deploy_order(GameMap.Side.PLAYER, _picking[0], _picking[1], _picking[2], unit_type, group))
	else:
		_hand.flash(DEPLOY_REFUSED[r], true)
	_cancel_deploy_pick()


func _cancel_deploy_pick() -> void:
	_picking = []
	_deploy_picker.close()


## Tells both cameras what the panels cover and shows the whole map between.
func _set_covered(panel_px: Vector2) -> void:
	_panel_px = panel_px
	var px: Vector2 = panel_px * Hud.panel_scale()
	_battle3d.camera.set_covered(px.x, px.y)
	_camera.set_covered(px.x, px.y)


## A report clicked: select that group and jump to it (to where it reported
## if nobody is left in it).
func _on_report_pressed(r: GroupReport) -> void:
	if is_watching() or not _selection.select_group(r.group, true):
		view.center_on(r.at * float(style.cell_px))


func _frame_start() -> void:
	_set_covered(COVERED_MATCH)
	if float(map.width) < float(map.height) * WIDE_ASPECT:
		return
	for g: CellGroup in map.hqs:
		if g.owner == GameMap.Side.PLAYER:
			var ahead: Vector2 = ViewMath3D.screen_to_ground(Vector2.UP, _camera.turn) * map.std_cells(START_AHEAD_CELLS)
			view.frame((g.center + ahead) * float(style.cell_px), map.std_cells(START_VIEW_CELLS) * float(style.cell_px))


func _process(delta: float) -> void:
	if map == null:
		return
	var measured: bool = _debug != null and _debug.visible
	if measured:
		_debug.perf.frame(Time.get_ticks_usec())
	if _start_menu.visible:
		_drift()
	sfx.closeness = _closeness()
	_engines_in -= delta
	if _engines_in <= 0.0:
		_engines_in = ENGINES_SEC
		var engines: Array[BattleSounds.Cue] = []
		if sim != null and not paused and not setting_up and sim.winner == Simulation.NO_WINNER:
			engines = EngineSounds.running(sim, _units.view_side)
		sfx.play_engines(engines, _heard, delta)
	else:
		sfx.glide_engines(delta)
	_battle3d.match_speed = SPEEDS[speed_index] if not paused else 0.0
	_fire_lines.match_speed = _battle3d.match_speed
	_scale_lines()
	if sim != null and not paused and not setting_up:
		_tick_time += delta * SPEEDS[speed_index]
		var ticks: int = 0
		while _tick_time >= Simulation.TICK_SEC and ticks < MAX_TICKS_PER_FRAME and sim.winner == Simulation.NO_WINNER:
			var t0: int = Time.get_ticks_usec()
			sim.step()
			var t1: int = Time.get_ticks_usec()
			if _debug == null or not _debug.ai_stopped:
				if blue_ai != null:
					blue_ai.update()
				if ai != null:
					ai.update()
			if measured:
				_debug.perf.tick(t1 - t0, Time.get_ticks_usec() - t1)
			_units.capture_tick()
			_battle3d.units.capture_tick()
			_tick_time -= Simulation.TICK_SEC
			ticks += 1
		if ticks > 0:
			_selection.prune_dead()
			_tick_feedback()
			_hud.set_battle(sim)
			_show_changed_ground()
			if sim.winner != Simulation.NO_WINNER:
				_show_result()
		if ticks == MAX_TICKS_PER_FRAME:
			_tick_time = minf(_tick_time, Simulation.TICK_SEC)
		_units.alpha = _tick_time / Simulation.TICK_SEC

	if paused:
		_update_speed_tag()
	var cell: Vector2i = _screen_cell(get_viewport().get_mouse_position())
	if not map.in_bounds(cell):
		cell = Vector2i(-1, -1)
	_deploy.set_cursor(cell)
	_markers.yaw = _battle3d.camera.yaw if is_3d else _camera.turn
	_units.yaw = _camera.turn
	_update_cursor()
	if cell != _cursor:
		_cursor = cell
		cursor_cell_changed.emit(cell)


func _show_changed_ground() -> void:
	if sim.map_revision == _map_revision:
		return
	_map_revision = sim.map_revision
	# The 2D ground is rebaked only when it shows (or when F9 shows it).
	_terrain_2d_stale = true
	if not is_3d:
		_rebuild_terrain_2d()
	_battle3d.refresh_ground()
	_works_2d.refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE:
		_on_escape()
		return
	if sim == null:
		return
	if is_watching() and WatchHud.VIEW_KEYS.has(key.physical_keycode):
		watch_as(WatchHud.VIEWS[WatchHud.VIEW_KEYS.find(key.physical_keycode)])
		return
	match key.physical_keycode:
		KEY_P:
			set_paused(not paused)
		KEY_EQUAL, KEY_KP_ADD:
			change_speed(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			change_speed(-1)
		KEY_G:
			_grid.visible = not _grid.visible
		FIT_KEY, KEY_HOME:
			view.fit()
		SUPPLY_KEY:
			supply_shown = not supply_shown
			_show_supply()
			_hand.flash("補給範圍與控制區邊界：%s" % ("顯示" if supply_shown else "隱藏"))
		ALERT_KEY:
			if is_watching():
				next_fight()
			elif _alert_cell.x >= 0.0:
				view.center_on(_alert_cell * float(style.cell_px))
		TOGGLE_VIEW_KEY:
			set_view_3d(not is_3d)
		PANELS_KEY:
			_hud.set_panels(not _hud.panels.visible)
		DEBUG_KEY:
			toggle_debug()


## Esc backs out of whatever is half done first (a card in hand, a convoy
## or barrage waiting for its second click, an order mode); otherwise it
## opens or closes the menu.
func _on_escape() -> void:
	if _settings.visible:
		_settings.close()
		get_viewport().set_input_as_handled()
		return
	if _formation.visible:
		_leave_formation()
	elif _watch_setup.visible:
		_leave_watch_setup()
	if sim == null or sim.winner != Simulation.NO_WINNER:
		return
	if _menu.visible:
		set_menu(false)
	elif setting_up and _setup_control.cancel():
		pass
	elif _hand.dragging_slot >= 0:
		_hand._end_drag()
	elif not _picking.is_empty():
		_cancel_deploy_pick()
	elif not _convoy.is_empty():
		_cancel_second_click()
	elif _debug != null and _debug.disarm():
		pass
	elif _hud.card_notices.close():
		pass
	elif _selection.busy():
		return  # SelectionController cancels its own mode.
	elif _selection.inspecting():
		_selection.inspect(null)
	else:
		set_menu(not _menu.visible)
	get_viewport().set_input_as_handled()


func _show_supply() -> void:
	# Nothing is controlled before the battle runs: no border during setup.
	var with_zone: bool = supply_shown and not setting_up
	_battle3d.set_supply_overlay(supply_shown and is_3d, with_zone)
	_supply_2d.zone_shown = with_zone
	_supply_2d.visible = supply_shown and not is_3d
	_hud.range_legend.visible = with_zone


## Sounds and alerts for what happened in the ticks just run.
func _tick_feedback() -> void:
	var me: int = GameMap.Side.PLAYER
	var cues: Array[BattleSounds.Cue] = []
	if sim.soldier_world != null:
		cues = _battle_sounds.fresh(sim.soldier_world.rounds)
	for sh: Simulation.Shot in sim.shots:
		if sh.flown:
			continue  # Among the rounds already.
		if sh.from == sh.to or sh.splash > 0:
			cues.append(_card_cue(&"explosion", sh.to))
		else:
			cues.append(_card_cue(&"cannon" if sh.big else &"rifle", sh.from))
	var flying: Dictionary = {}
	for sh: Simulation.Shell in sim.shells:
		flying[sh] = true
		if not _heard_shells.has(sh) and sh.src != null:
			cues.append(_card_cue(&"cannon", sh.src.pos))
	_heard_shells = flying
	for u: SimUnit in sim.deaths:
		if u.type.vehicle and _on_screen(u.pos) and (Viewer.owns(_units.view_side, u.side) or Viewer.cell_visible(sim.vision, _units.view_side, u.cell())):
			cues.append(_card_cue(&"vehicle_lost", u.pos))
	sfx.play_battle(cues, _heard)
	if sim.stats[me].cards_played > _cards_played:
		sfx.play(&"deploy")
	_cards_played = sim.stats[me].cards_played
	if not is_watching():
		_check_training()
	for i: int in sim.points.owner.size():
		var own: int = sim.points.owner[i]
		if i < _point_owner.size() and own != _point_owner[i]:
			sfx.play(Sfx.point_sound(_point_owner[i], own, Viewer.ALL if is_watching() else me))
	_point_owner = sim.points.owner.duplicate()
	if not is_watching():
		_check_under_attack()


## Says what became of the player's units in training since the last look.
func _check_training() -> void:
	for t: Training in _in_training:
		var where: String = TrainingList.place_name(sim, t.place)
		var what: String = UnitType.of(t.unit_type).display_name
		match t.state:
			Training.State.DONE:
				_hand.flash("%s在%s完成訓練" % [what, where])
				sfx.play(&"deploy")
			Training.State.LOST:
				_hand.flash("%s失守，%s訓練取消，退回 %d 補給" % [where, what, t.paid], true)
			Training.State.CANCELLED:
				_hand.flash("取消%s訓練，退回 %d 補給" % [what, t.paid])
	_in_training = sim.trainings.filter(func(t: Training) -> bool: return t.side == GameMap.Side.PLAYER)


## The sound `id` of a card unit at sub-cell position `pos`.
func _card_cue(id: StringName, pos: Vector2i) -> BattleSounds.Cue:
	var at_m: Vector2 = Vector2(pos) / float(Simulation.SUBCELL) * map.config.meters_per_cell
	return BattleSounds.Cue.new(id, Vector3(at_m.x, at_m.y, 0.0), _units.view_side)


## How the viewer hears `cue` (BattleSounds.hearing): his own rounds always,
## others where he sees the ground, as the picture shows them.
func _heard(cue: BattleSounds.Cue) -> Vector2:
	var cell: Vector2i = map.cell_of_m(cue.at_m)
	if not Viewer.owns(_units.view_side, cue.side) and not (map.in_bounds(cell) and Viewer.cell_visible(sim.vision, _units.view_side, cell)):
		return Vector2(BattleSounds.SILENT_DB, 0.0)
	var at: Vector2 = view.world_to_screen(cue.at_m / map.config.meters_per_cell * float(style.cell_px))
	return BattleSounds.hearing(at, get_viewport().get_visible_rect().size, _closeness())


## 0 with a cell HEARD_FAR_PX wide on screen, 1 at HEARD_CLOSE_PX.
func _closeness() -> float:
	return clampf(inverse_lerp(log(HEARD_FAR_PX), log(HEARD_CLOSE_PX), log(maxf(view.screen_scale() * style.cell_px, 1.0))), 0.0, 1.0)


## A player unit (or the HQ) hit this tick out of sight: say so, ping the
## minimap and remember the place for J.
func _check_under_attack() -> void:
	var now: int = Time.get_ticks_msec()
	for e: GroupUnit in _attack_watch.hit(sim, GameMap.Side.PLAYER):
		var cell: Vector2 = sim.world_cells(e) if not (e is SimUnit) else Vector2((e as SimUnit).pos) / float(Simulation.SUBCELL)
		if _on_screen(Vector2i(cell * float(Simulation.SUBCELL))):
			continue
		var far: bool = _alert_cell.x < 0.0 or cell.distance_to(_alert_cell) > ALERT_NEW_PLACE_CELLS
		if now - _alert_ms < ALERT_GAP_MS and not far:
			continue
		if now - _alert_ms < 1500:
			continue
		_alert_ms = now
		_alert_cell = cell
		_hud.minimap.ping(cell)
		sfx.play(&"alert")
		_hand.flash(("總部遭受攻擊！" if e.type.structure and not (e is SimUnit and (e as SimUnit).type.is_object()) else "我方%s遭受攻擊！" % e.type.display_name) + "（J 前往）", true)
		return


## Whether sub-cell position `pos` is inside the screen (with a margin).
func _on_screen(pos: Vector2i) -> bool:
	var at: Vector2 = view.world_to_screen(Vector2(pos) / float(Simulation.SUBCELL) * float(style.cell_px))
	return get_viewport().get_visible_rect().grow(-8.0).has_point(at)


## Pointer for what a click would do at the mouse.
func _update_cursor() -> void:
	var mode: int = Cursors.Mode.NORMAL
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var over_ui: Control = get_viewport().gui_get_hovered_control()
	if _debug != null and _debug.armed() and over_ui == null:
		mode = Cursors.Mode.TARGET
	elif sim == null or is_watching() or _menu.visible or sim.winner != Simulation.NO_WINNER:
		mode = Cursors.Mode.NORMAL
	elif _hand.dragging_slot >= 0:
		var c: Vector2i = _screen_cell(mouse)
		var key: Array = [_hand.dragging_slot, c, sim.tick / 10]
		if key != _drag_check:
			_drag_check = key
			_drag_ok = sim.can_deploy(GameMap.Side.PLAYER, _hand.dragging_slot, _hand.drag_card(), c) == Simulation.Deploy.OK
		mode = Cursors.Mode.CARD if _drag_ok else Cursors.Mode.CARD_BAD
	elif over_ui != null:
		mode = Cursors.Mode.NORMAL
	elif not _convoy.is_empty():
		mode = Cursors.Mode.TARGET
	elif setting_up and _setup_control.cursor_mode(mouse) >= 0:
		mode = _setup_control.cursor_mode(mouse) as Cursors.Mode
	else:
		mode = _selection.cursor_mode(mouse)
	Cursors.apply(mode)


func _rebuild_terrain_2d() -> void:
	_terrain_2d_stale = false
	_terrain.build(sim.map, style)


func _show_result() -> void:
	var r: String = RESULT_TEXT[sim.winner] if sim.winner != Simulation.DRAW else RESULT_TEXT[2]
	var col: Color = UiTheme.side_color(sim.winner) if sim.winner != Simulation.DRAW else UiTheme.UNKNOWN
	if is_watching() and sim.winner != Simulation.DRAW:
		r = SideNames.of(sim.winner) + "勝利"
	paused = false
	_selection.show_pending = false
	_update_speed_tag()
	sfx.play(&"victory" if sim.winner == GameMap.Side.PLAYER or is_watching() else &"defeat")
	_menu.show_result(r, ResultSummary.from_sim(sim, sim.end_reason, sim.winner), col)


func _screen_cell(screen_pos: Vector2) -> Vector2i:
	return Vector2i((view.screen_to_world(screen_pos) / float(style.cell_px)).floor())


## Shows the 3D view (true) or the flat 2D layers (false). Both read the same
## match; selection, orders and the minimap follow through `view`.
func set_view_3d(on: bool) -> void:
	is_3d = on
	view.current = _battle3d.view if on else _view_2d
	_battle3d.set_active(on)
	for n: CanvasItem in [_terrain, _units, _fog, _works_2d, _cover_2d, _play_area_2d] as Array[CanvasItem]:
		n.visible = not on
	_track_marks.active = on
	_markers.places_shown = not on
	if sim != null:
		_show_supply()
	_grid.on_ground = on
	if not on and _terrain_2d_stale:
		_rebuild_terrain_2d()
	_path_decals.active = on
	_camera.enabled = not on
	_camera.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if on:
		get_viewport().canvas_transform = Transform2D.IDENTITY
		_hud.set_zoom(_battle3d.camera.zoom_2d())
	else:
		_camera.make_current()
		_hud.set_zoom(_camera.zoom.x)


## A card from the hand let go over the map: play it there, or say why not.
## A deploy order then waits for its unit type and group (DeployPicker),
## 運補車隊 for a click on its destination.
func _on_card_dropped(slot: int, card: StringName, screen_pos: Vector2) -> void:
	var cell: Vector2i = _screen_cell(screen_pos)
	var r: Simulation.Deploy = sim.can_deploy(GameMap.Side.PLAYER, slot, card, cell)
	if r == Simulation.Deploy.OK and _spent_while_paused(slot, card, cell, Army.IDLE):
		return
	if r != Simulation.Deploy.OK:
		var why: String = DEPLOY_REFUSED[r]
		if r == Simulation.Deploy.BAD_PLACE and Card.is_support(card):
			why = AIM_REFUSED[Card.aim(card)]
		_hand.flash(why, true)
	elif Card.is_deploy(card):
		_picking = [slot, card, cell]
		var g: int = Hotkeys.order_group(sim.armies[GameMap.Side.PLAYER], _selection.selected_ids(), _selection.active_group)
		_deploy_picker.open(sim, slot, card, cell, g, screen_pos)
	elif card == &"supply_convoy":
		_convoy = [slot, card, cell]
		_hand.set_prompt(CONVOY_PROMPT)
		_deploy.set_convoy(cell)
	elif card == &"barrage":
		_convoy = [slot, card, cell]
		_hand.set_prompt(BARRAGE_PROMPT)
		_deploy.set_line(cell)
	else:
		sim.issue(SimCommand.deploy(GameMap.Side.PLAYER, slot, card, cell))


## Whether orders given since the clock stopped already use this hand slot or
## the supply the card needs; says so.
func _spent_while_paused(slot: int, card: StringName, cell: Vector2i, group: int) -> bool:
	var me: int = GameMap.Side.PLAYER
	if not Card.is_deploy(card) and PendingOrders.slot_played(sim, me, slot):
		_hand.flash("這張牌已經打出，繼續後生效", true)
		return true
	if sim.sides[me].supply < PendingOrders.supply(sim, me) + PendingOrders.cost(sim, me, card):
		_hand.flash("補給不足（先前下的牌還沒扣）", true)
		return true
	return false


## While a 運補車隊 waits for its destination (or a 彈幕射擊 for the far end
## of its line), a left click picks it and a right click calls it off.
func _input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if setting_up:
		return  # SetupController's.
	if not _picking.is_empty() and mb != null and mb.pressed and not _deploy_picker.get_global_rect().has_point(mb.position):
		# A click off the deploy order's picker calls it off.
		_cancel_deploy_pick()
		get_viewport().set_input_as_handled()
		return
	if _convoy.is_empty() or mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and _convoy[1] == &"barrage":
		var end: Vector2i = _screen_cell(mb.position)
		if sim.map.in_bounds(end):
			sim.issue(SimCommand.deploy(GameMap.Side.PLAYER, _convoy[0], _convoy[1], _convoy[2], end))
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		var dest: Vector2i = _screen_cell(mb.position)
		var r: Simulation.Deploy = sim.can_deploy(GameMap.Side.PLAYER, _convoy[0], _convoy[1], _convoy[2], dest)
		if r == Simulation.Deploy.OK:
			sim.issue(SimCommand.deploy(GameMap.Side.PLAYER, _convoy[0], _convoy[1], _convoy[2], dest))
		else:
			_hand.flash("終點要是另一個己方據點或總部" if r == Simulation.Deploy.BAD_PLACE else DEPLOY_REFUSED[r], true)
	elif mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	_cancel_second_click()
	get_viewport().set_input_as_handled()


func _cancel_second_click() -> void:
	_convoy = []
	_hand.set_prompt("")
	_deploy.set_convoy(Vector2i(-1, -1))
	_deploy.set_line(Vector2i(-1, -1))


## Keeps lines on the ground as wide on screen at every zoom.
func _scale_lines() -> void:
	var px: float = 1.0 / maxf(view.screen_scale(), 0.001)
	# Seen from low down, lines across the view look thinner.
	if _battle3d.visible:
		px /= sqrt(sin(deg_to_rad(_battle3d.camera.tilt)))
	_path_decals.px = px
	_grid.px = px
	for r: ReachLayer in _reach:
		r.set_texels(_battle3d.decal_texels if _battle3d.visible else 1.0)
