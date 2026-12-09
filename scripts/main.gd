extends Node2D
## Map view: loads a map, lets the player build a deck and pick the AI's
## difficulty, then runs the simulation and the AI at a fixed tick rate,
## builds the render layers and wires input, the hand and the HUD.
##
## Two views of the same match: the 3D view (Battle3D, the default) and the
## flat 2D layers. F9 switches between them; `-- --view=2d` or the project
## setting `tcf/view/mode` ("2d" / "3d") picks the one to start with. Input
## code converts positions through `view`, which forwards to the one showing.

signal map_loaded(map: GameMap)
signal cursor_cell_changed(cell: Vector2i)

## Map folder: the one picked last on the deck screen (MapCatalog), else
## 高台; `-- --map=<folder name under res://maps>` on the command line
## overrides it (e.g. --map=hecheng192).
@export_dir var map_dir: String = ""
@export var sim_seed: int = 1

## Most ticks run in one frame, so a long hitch does not spiral.
const MAX_TICKS_PER_FRAME: int = 8
## Game speeds; -/+ step through them, 1× by default.
const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 3.0]
const DEFAULT_SPEED: int = 1
const VIEW_SETTING: String = "tcf/view/mode"
const TOGGLE_VIEW_KEY: Key = KEY_F9
## Shows / hides the supply range overlay (3D view).
const SUPPLY_KEY: Key = KEY_L
const DEPLOY_REFUSED: Dictionary[Simulation.Deploy, String] = {
	Simulation.Deploy.NOT_IN_HAND: "這張卡已不在手上",
	Simulation.Deploy.NO_SUPPLY: "補給不足",
	Simulation.Deploy.OVER_WEIGHT: "超過權重上限",
	Simulation.Deploy.BAD_PLACE: "只能出在己方出兵區或沒有敵人的己方據點附近",
}
## Why a support card could not be dropped there, per Card.Aim.
const AIM_REFUSED: Array[String] = [
	"不能出在地圖外",
	"要落在己方看得到的地方",
	"運補車隊要從沒有敵人的己方據點出發",
	"要點在看得到的敵方單位或橋上",
	"要點在己方裝甲單位上",
]
const CONVOY_PROMPT: String = "運補車隊：點另一個己方據點或總部當終點（右鍵取消）"
const BARRAGE_PROMPT: String = "彈幕射擊：點第二點畫出彈幕線（最長 200 m；右鍵取消）"
const RESULT_TEXT: Array[String] = ["勝利", "敗北", "平手"]
const END_TEXT: Dictionary[Simulation.End, String] = {
	Simulation.End.HQ_DESTROYED: "總部被摧毀",
	Simulation.End.SCORE: "積分先到門檻",
	Simulation.End.TIME: "時間到",
}

@onready var _terrain: TerrainLayer = $TerrainLayer
@onready var _markers: MapMarkers = $Markers
@onready var _grid: GridOverlay = $Grid
@onready var _units: UnitLayer = $Units
@onready var _fog: FogLayer = $Fog
@onready var _deploy: DeployOverlay = $Deploy
@onready var _selection: SelectionController = $Selection
@onready var _camera: CameraController = $Camera
@onready var _hud: Hud = $Hud
@onready var _hand: HandBar = $Hud/Hand
@onready var _deck_builder: DeckBuilder = $Hud/DeckBuilder
@onready var _battle3d: Battle3D = $Battle3D
@onready var _path_decals: PathDecals = $PathDecals

var map: GameMap
## Null until the player has picked a deck.
var sim: Simulation
var ai: AiPlayer
var style: StylePack = StylePack.nato()
## World <-> screen for input and UI, whichever view is showing.
var view: ActiveView = ActiveView.new()
var is_3d: bool = false
var _view_2d: View2D
var _cursor: Vector2i = Vector2i(-1, -1)
var _tick_time: float = 0.0
var _map_revision: int = 0
## The map changed while the 2D ground was hidden.
var _terrain_2d_stale: bool = false
## 運補車隊 dropped and waiting for its destination: [slot, card, start cell].
var _convoy: Array = []
var paused: bool = false
var speed_index: int = DEFAULT_SPEED
## "再來一局": the reloaded scene starts the next match straight away with
## the saved deck and difficulty, skipping the deck screen.
static var _rematch: bool = false
var _menu: MatchMenu
## Top-centre tag: 暫停 or the game speed when it is not 1×.
var _speed_tag: Label


func _ready() -> void:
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
	_markers.setup(map, style)
	_grid.setup(map, style)
	_grid.visible = false
	map_loaded.emit(map)
	_camera.setup(Vector2(map.width, map.height) * style.cell_px)
	_view_2d = View2D.new(_camera)
	_battle3d.setup_map(map, style)
	set_view_3d(want_3d)
	_deck_builder.deck_confirmed.connect(start_match)
	_deck_builder.map_changed.connect(_on_map_changed)
	_deck_builder.setup(map.config.deck_size, DeckStore.load_deck(map.config.deck_size),
		MapCatalog.saved_difficulty(), MapCatalog.list(), map_dir)
	_build_menu()
	if _rematch:
		_rematch = false
		# A new seed, so the AI does not open the same way again.
		sim_seed = randi_range(1, 1 << 30)
		_deck_builder.visible = false
		start_match(DeckStore.load_deck(map.config.deck_size), MapCatalog.saved_difficulty())


func _build_menu() -> void:
	_menu = MatchMenu.new()
	_menu.name = "MatchMenu"
	_hud.add_child(_menu)
	_menu.resume_requested.connect(func() -> void: set_paused(false))
	_menu.rematch_requested.connect(rematch)
	_menu.menu_requested.connect(back_to_menu)
	_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_speed_tag = Label.new()
	_speed_tag.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_speed_tag.position = Vector2(-60, 80)
	_speed_tag.size = Vector2(120, 28)
	_speed_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_tag.add_theme_font_override("font", UiTheme.stencil(700))
	_speed_tag.add_theme_font_size_override("font_size", 22)
	_speed_tag.add_theme_color_override("font_color", UiTheme.UNKNOWN)
	_speed_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_tag.visible = false
	_hud.add_child(_speed_tag)


## Same map, deck and difficulty again.
func rematch() -> void:
	_rematch = true
	get_tree().reload_current_scene()


## Back to the deck screen.
func back_to_menu() -> void:
	get_tree().reload_current_scene()


## Stops or restarts the clock; pausing opens the Esc menu.
func set_paused(on: bool) -> void:
	if sim == null or sim.winner != Simulation.NO_WINNER:
		return
	paused = on
	if on:
		_menu.show_pause(_speed_text())
	else:
		_menu.close()
	_update_speed_tag()


func change_speed(step: int) -> void:
	if sim == null:
		return
	speed_index = clampi(speed_index + step, 0, SPEEDS.size() - 1)
	_hand.flash("遊戲速度 %s" % _speed_text())
	_update_speed_tag()


func _speed_text() -> String:
	return "%s×" % String.num(SPEEDS[speed_index])


func _update_speed_tag() -> void:
	_speed_tag.visible = paused or speed_index != DEFAULT_SPEED
	_speed_tag.text = "暫停" if paused else _speed_text()


## Another map picked on the deck screen: remember it and start the scene over.
func _on_map_changed(dir: String, deck: Array[StringName], difficulty: AiPlayer.Difficulty) -> void:
	DeckStore.save_deck(deck)
	MapCatalog.save(dir, difficulty)
	get_tree().reload_current_scene()


## Starts the match with the player's `deck` against the AI, which plays the
## starter deck.
func start_match(deck: Array[StringName], difficulty: AiPlayer.Difficulty) -> void:
	DeckStore.save_deck(deck)
	MapCatalog.save(map_dir, difficulty)
	sim = Simulation.new(map, sim_seed)
	sim.setup_side(GameMap.Side.PLAYER, deck)
	sim.setup_side(GameMap.Side.ENEMY, DeckStore.starter(map.config.deck_size))
	ai = AiPlayer.new(sim, GameMap.Side.ENEMY, difficulty, sim_seed)
	_hud.set_difficulty(AiPlayer.NAMES[difficulty])
	_units.setup(sim, style)
	_fog.setup(sim, style)
	_markers.sim = sim
	_map_revision = sim.map_revision
	_deploy.setup(sim, style)
	_selection.setup(sim, _units, style, view)
	_selection.order_note.connect(_hand.flash)
	_selection.focus_requested.connect(view.center_on)
	_hand.setup(sim)
	_hud.setup_match(sim, _units, view, style)
	_hud.minimap.focus_requested.connect(view.center_on)
	_path_decals.setup(_units, style)
	_battle3d.start_match(sim, _units, _fog, style, _selection)
	_hand.drag_changed.connect(_deploy.set_card)
	_hand.card_dropped.connect(_on_card_dropped)


func _process(delta: float) -> void:
	if map == null:
		return
	if sim != null and not paused:
		_tick_time += delta * SPEEDS[speed_index]
		var ticks: int = 0
		while _tick_time >= Simulation.TICK_SEC and ticks < MAX_TICKS_PER_FRAME and sim.winner == Simulation.NO_WINNER:
			sim.step()
			ai.update()
			_units.capture_tick()
			_battle3d.units.capture_tick()
			_tick_time -= Simulation.TICK_SEC
			ticks += 1
		if ticks > 0:
			_selection.prune_dead()
			var held: Array[int] = [sim.points_held(GameMap.Side.PLAYER), sim.points_held(GameMap.Side.ENEMY)]
			_hud.set_score(sim.score, held, sim.ff_penalty[GameMap.Side.PLAYER])
			_hud.set_match(sim.time_left_sec(), [sim.hq_hp(0), sim.hq_hp(1)] as Array[float])
			if sim.map_revision != _map_revision:
				_map_revision = sim.map_revision
				# The 2D ground is rebaked only when it shows (or when F9 shows it).
				_terrain_2d_stale = true
				if not is_3d:
					_rebuild_terrain_2d()
				_battle3d.refresh_ground()
			if sim.winner != Simulation.NO_WINNER:
				_show_result()
		if ticks == MAX_TICKS_PER_FRAME:
			_tick_time = minf(_tick_time, Simulation.TICK_SEC)
		_units.alpha = _tick_time / Simulation.TICK_SEC

	var cell: Vector2i = _screen_cell(get_viewport().get_mouse_position())
	if not map.in_bounds(cell):
		cell = Vector2i(-1, -1)
	_deploy.set_cursor(cell)
	if cell != _cursor:
		_cursor = cell
		cursor_cell_changed.emit(cell)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			_on_escape()
			return
		KEY_P:
			set_paused(not paused)
		KEY_EQUAL, KEY_KP_ADD:
			change_speed(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			change_speed(-1)
		KEY_G:
			_grid.visible = not _grid.visible and not is_3d
		KEY_F, KEY_HOME:
			view.fit()
		SUPPLY_KEY:
			if sim != null:
				_battle3d.set_supply_overlay(not _battle3d.supply_shown)
				_hand.flash("補給範圍：%s（藍＝補給內，紅＝補給外：組織度不恢復、火力 -20%%）" % ("顯示" if _battle3d.supply_shown else "隱藏"))
		TOGGLE_VIEW_KEY:
			set_view_3d(not is_3d)


## Esc backs out of whatever is half done first (a card in hand, a convoy
## or barrage waiting for its second click, an order mode); otherwise it
## opens or closes the pause menu.
func _on_escape() -> void:
	if sim == null or sim.winner != Simulation.NO_WINNER:
		return
	if _hand.dragging_slot >= 0:
		_hand._end_drag()
	elif not _convoy.is_empty():
		_cancel_second_click()
	elif _selection.busy():
		return  # SelectionController cancels its own mode.
	else:
		set_paused(not paused)
	get_viewport().set_input_as_handled()


func _rebuild_terrain_2d() -> void:
	_terrain_2d_stale = false
	_terrain.build(sim.map, style)


func _show_result() -> void:
	var r: String = RESULT_TEXT[sim.winner] if sim.winner != Simulation.DRAW else RESULT_TEXT[2]
	var col: Color = UiTheme.side_color(sim.winner) if sim.winner != Simulation.DRAW else UiTheme.UNKNOWN
	paused = false
	_update_speed_tag()
	_menu.show_result(r, "%s｜積分 %d：%d" % [END_TEXT[sim.end_reason], sim.score[0], sim.score[1]], col, sim.stats)


func _screen_cell(screen_pos: Vector2) -> Vector2i:
	return Vector2i((view.screen_to_world(screen_pos) / float(style.cell_px)).floor())


## Shows the 3D view (true) or the flat 2D layers (false). Both read the same
## match; selection, orders and the minimap follow through `view`.
func set_view_3d(on: bool) -> void:
	is_3d = on
	view.current = _battle3d.view if on else _view_2d
	_battle3d.set_active(on)
	for n: CanvasItem in [_terrain, _units, _fog] as Array[CanvasItem]:
		n.visible = not on
	_grid.visible = _grid.visible and not on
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
## 運補車隊 then waits for a click on its destination.
func _on_card_dropped(slot: int, card: StringName, screen_pos: Vector2) -> void:
	var cell: Vector2i = _screen_cell(screen_pos)
	var r: Simulation.Deploy = sim.can_deploy(GameMap.Side.PLAYER, slot, card, cell)
	if r != Simulation.Deploy.OK:
		_hand.flash(AIM_REFUSED[Card.aim(card)] if r == Simulation.Deploy.BAD_PLACE and Card.is_support(card) else DEPLOY_REFUSED[r])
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


## While a 運補車隊 waits for its destination (or a 彈幕射擊 for the far end
## of its line), a left click picks it and a right click calls it off.
func _input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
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
			_hand.flash("終點要是另一個己方據點或總部" if r == Simulation.Deploy.BAD_PLACE else DEPLOY_REFUSED[r])
	elif mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	_cancel_second_click()
	get_viewport().set_input_as_handled()


func _cancel_second_click() -> void:
	_convoy = []
	_hand.set_prompt("")
	_deploy.set_convoy(Vector2i(-1, -1))
	_deploy.set_line(Vector2i(-1, -1))
