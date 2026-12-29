class_name Hud
extends CanvasLayer
## Screen-space overlay: the battle panel, the group bar and report feed,
## the selection and its buttons, the result banner, and (F10) map info, the cell under the
## cursor and the controls.
## Layout and the controls text live in hud.tscn: `frame` holds what shows in a
## match, laid out in full size and drawn at SCALE; `panels` in it is what F11
## puts away (all but the battle panel and the minimap). Menus stay outside.

## Size of the panels of a match on screen. With the setting slim_panels they
## are in full size instead, folded until the mouse is on them.
const SCALE: float = 0.75
## How long the way back is shown once the panels are put away.
const AWAY_NOTE_SEC: float = 3.0
## A panel folds this long after the mouse has left it.
const FOLD_SEC: float = 0.3

const TERRAIN_NAMES: Array[String] = [
	"平地", "樹林", "道路", "水域", "建築", "據點", "敵方出兵區", "我方出兵區", "總部", "橋梁", "淺灘", "瓦礫", "倒木", "沼澤", "高作物田", "泥地", "沙地",
]
const WATCH_HELP: String = """視野　1 全部　2 藍軍　3 紅軍（單看一方時，顯示它的迷霧、群組命令與戰報）
時間　P 暫停　－／＋ 遊戲速度（0.5～3 倍）
鏡頭　滾輪縮放；中鍵或空白鍵＋左鍵拖曳；WASD／方向鍵／邊緣捲動；點小地圖跳過去
　　　旋轉（3D）：按住 Q 或 E；按住 Alt 左右移動滑鼠；Alt＋滾輪；斜線「/」轉回我方在下。拉遠是正上方俯視，越拉近視角越低
J 跳到下一處交火　M 全圖　L 補給範圍與控制區邊界（看全部時顯示藍軍的）
G 格線　F9 2D／3D　F10 收起說明　F11 收起／展開介面　Esc 選單與設定　F12 除錯面板（設定裡開啟開發模式後）"""
@onready var frame: Control = %Frame
@onready var panels: Control = %Panels
@onready var _info: Label = %Info
@onready var _help: Label = %Help
@onready var _hint: Label = %Hint
@onready var _battle_panel: BattlePanel = %BattlePanel
@onready var _result: Label = %Result
@onready var minimap: Minimap = %Minimap
@onready var selection_panel: SelectionPanel = %SelectionPanel
@onready var enemy_panel: EnemyPanel = %EnemyPanel
@onready var group_bar: GroupBar = %GroupBar
@onready var report_feed: ReportFeed = %ReportFeed
@onready var unit_actions: UnitActions = %UnitActions
@onready var hand: HandBar = $Frame/Panels/Hand

## The enemy's cards, under the report feed.
var card_notices: CardNotices = CardNotices.new()
## The legend lies this far below the end of the battle panel, which grows with
## the match's goals and its events (the panel starts 10 px down).
const LEGEND_GAP: float = 16.0

## How far the side panels of a watched match push down what is below them.
var _watch_top: float = 0.0
var _map: GameMap
## What the L overlay's colours and lines mean, shown with it.
var range_legend: RangeLegend = RangeLegend.new()
var _away_note: Label = Label.new()
var _away_left: float = 0.0
var _slim: bool = false
## Seconds until each panel folds; 0 = folded.
var _open_left: Dictionary[Control, float] = {}
var _zoom: float = 1.0
var _cell: Vector2i = Vector2i(-1, -1)
var _selected: int = 0
var _hq_hp: Array[float] = [0.0, 0.0]
var _difficulty: String = ""
## F10 shows map info and the controls.
var _details: bool = false
var _in_match: bool = false
## Frames a second as shown (GameSettings show_fps), and when that was read (ms).
var _fps: int = 0
var _fps_ms: int = 0
const FPS_EVERY_MS: int = 500


func _ready() -> void:
	card_notices.name = "CardNotices"
	_slim = GameSettings.on(&"slim_panels")
	get_viewport().size_changed.connect(_fit_frame)
	_fit_frame()
	_away_note.text = "F11 展開介面"
	_away_note.theme_type_variation = &"HudPanelDim"
	_away_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_away_note.position = Vector2(12, 12)
	_away_note.visible = false
	frame.add_child(_away_note)
	panels.add_child(card_notices)
	panels.move_child(card_notices, report_feed.get_index() + 1)
	# The controls list lies over the panels at the bottom, not under them.
	_help.z_index = 50
	range_legend.visible = false
	range_legend.add_theme_stylebox_override("panel", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1))
	panels.add_child(range_legend)
	range_legend.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	range_legend.grow_horizontal = Control.GROW_DIRECTION_BOTH
	range_legend.offset_top = LEGEND_GAP + BattlePanel.HEAD_H + BattlePanel.SCORE_H
	_help.add_theme_stylebox_override("normal", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1))


func _fit_frame() -> void:
	frame.scale = Vector2.ONE * panel_scale()
	frame.size = get_viewport().get_visible_rect().size / panel_scale()
	_sharpen_text()


## The engine makes letters for a scale of 1 and shrinks them with the panels,
## which blurs them. In a match with small panels they are made at twice the
## size they show at, which shrinks cleanly; elsewhere the engine chooses.
func _sharpen_text() -> void:
	var view: Viewport = get_viewport()
	view.oversampling_override = text_oversampling(view.get_visible_rect().size, Vector2(get_window().size), panel_scale()) if _in_match else 0.0


## `view`: the screen in interface pixels, `window`: in real ones. 0 = the
## engine's own.
static func text_oversampling(view: Vector2, window: Vector2, scale: float) -> float:
	return 0.0 if scale == 1.0 or view.y <= 0.0 else 2.0 * scale * window.y / view.y


static func panel_scale() -> float:
	return 1.0 if GameSettings.on(&"slim_panels") else SCALE


## Opens the panel under the mouse and folds the others. A box or line drawn
## across them opens none.
func _fold_panels(delta: float, mouse: Vector2) -> void:
	for p: Control in [_battle_panel, hand, selection_panel, enemy_panel, group_bar, unit_actions] as Array[Control]:
		var left: float = _open_left.get(p, 0.0)
		var on_it: bool = p.is_visible_in_tree() and _covers(p).has_point(mouse)
		if on_it and (left > 0.0 or Input.get_mouse_button_mask() == 0):
			_open_left[p] = FOLD_SEC
		else:
			_open_left[p] = maxf(0.0, left - delta)
		if (left > 0.0) != (_open_left[p] > 0.0):
			_fold(p, _open_left[p] <= 0.0)


func _covers(p: Control) -> Rect2:
	if p == hand:
		return hand.covers()
	if p == _battle_panel:
		return Rect2(p.global_position, _battle_panel.shown_size() * frame.scale)
	return p.get_global_rect().grow(UnitActions.PAD if p == unit_actions else 0.0)


func _fold(p: Control, on: bool) -> void:
	if p.has_method(&"set_folded"):
		p.call(&"set_folded", on)
	else:
		p.set(&"folded", on)


func _fold_all(on: bool) -> void:
	_open_left.clear()
	for p: Control in [_battle_panel, hand, selection_panel, enemy_panel, group_bar, unit_actions] as Array[Control]:
		_fold(p, on)


## Puts the panels away or brings them back. Keys go on working meanwhile.
func set_panels(on: bool) -> void:
	panels.visible = on
	_away_left = 0.0 if on else AWAY_NOTE_SEC
	_away_note.visible = not on


func _process(delta: float) -> void:
	if _slim:
		_fold_panels(delta, frame.get_viewport().get_mouse_position())
	if _away_left > 0.0:
		_away_left -= delta
		_away_note.visible = _away_left > 0.0
	if GameSettings.on(&"show_fps") and Time.get_ticks_msec() - _fps_ms >= FPS_EVERY_MS:
		_fps_ms = Time.get_ticks_msec()
		_fps = roundi(Engine.get_frames_per_second())
		_refresh()
	var feed: Rect2 = report_feed.get_rect()
	var top: float = feed.end.y + 8.0 if report_feed.visible else feed.position.y
	card_notices.position = Vector2(frame.size.x - 12.0 - card_notices.size.x, top)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_F10:
		return
	set_details(not _details)
	get_viewport().set_input_as_handled()


## Before a match the screens over the map have no use for the hints.
func set_in_match(on: bool) -> void:
	_in_match = on
	_sharpen_text()
	_info.get_parent_control().visible = on
	_hint.visible = on and not _details


## Shows or hides map info and the controls list.
func set_details(on: bool) -> void:
	_details = on
	if on:
		set_panels(true)
	_help.visible = on
	_hint.visible = not on
	_refresh()


## Two AIs are being watched: nothing that gives orders, the controls list
## for a viewer, and room at the top corners for both sides' status.
func setup_watch(sim: Simulation, units: UnitLayer, view: WorldView, style: StylePack) -> void:
	minimap.setup(sim, units, view, style)
	report_feed.setup(sim)
	card_notices.setup(sim)
	_help.text = WATCH_HELP
	_fold_all(_slim)


## Both sides' panels grow with their groups; what lies below them follows.
func keep_below(panels: Array[SideStatus]) -> void:
	var follow: Callable = func() -> void:
		var top: float = 0.0
		for p: SideStatus in panels:
			top = maxf(top, p.custom_minimum_size.y + 8.0)
		_info.get_parent_control().position.y += top - _watch_top
		report_feed.position.y += top - _watch_top
		_watch_top = top
	for p: SideStatus in panels:
		p.minimum_size_changed.connect(follow)
	follow.call()


## The match has started: the minimap, the selection readout, the group bar
## and the report feed go live (the last two only with generals).
func setup_match(sim: Simulation, units: UnitLayer, view: WorldView, style: StylePack) -> void:
	minimap.setup(sim, units, view, style)
	_make_room_for_minimap()
	selection_panel.setup(sim, units)
	enemy_panel.setup(sim, units)
	enemy_panel.below = selection_panel
	group_bar.setup(sim)
	_fold_all(_slim)
	report_feed.setup(sim)
	card_notices.setup(sim)


## A tall minimap pushes the command panel up.
func _make_room_for_minimap() -> void:
	var box: Vector2 = minimap.box_size(minimap.shown_cells())
	if box.y <= Minimap.MAX_SHORT_PX + Minimap.BORDER_PX:
		return
	var up: float = -Minimap.MARGIN_PX - box.y - UnitActions.PAD - 8.0
	unit_actions.offset_top = up
	unit_actions.offset_bottom = up


func show_map(map: GameMap) -> void:
	_map = map
	_refresh()


func set_zoom(zoom: float) -> void:
	_zoom = zoom
	_refresh()


## A setting shown here changed.
func refresh_settings() -> void:
	if _slim != GameSettings.on(&"slim_panels"):
		_slim = not _slim
		_fit_frame()
		_fold_all(_slim)
	_refresh()


## `cell` outside the map hides the cell line.
func set_cursor(cell: Vector2i) -> void:
	_cell = cell
	_refresh()


func set_selection(count: int) -> void:
	_selected = count
	unit_actions.set_selection(count)
	_refresh()


## The deployment panel is up: a shorter selection readout fits below it.
func set_setting_up(on: bool) -> void:
	selection_panel.max_rows = SelectionPanel.SETUP_ROWS if on else SelectionPanel.MAX_ROWS


func set_difficulty(name: String) -> void:
	_difficulty = name
	_battle_panel.visible = true
	_refresh()


## Call whenever the simulation has stepped: the panel and HQ health.
func set_battle(sim: Simulation) -> void:
	_battle_panel.set_battle(sim)
	range_legend.offset_top = LEGEND_GAP + BattlePanel.height(sim) + BattlePanel.EVENT_H * BattlePanel.recent_events(sim).size()
	var hp: Array[float] = [sim.hq_hp(0), sim.hq_hp(1)]
	if hp == _hq_hp:
		return
	_hq_hp = hp
	_refresh()


## The match is over: a big banner in the middle of the screen, its top edge
## in the winner's colour (`winner` -1 for a draw).
func show_result(text: String, winner: int = -1) -> void:
	_result.text = text
	var box: StyleBoxFlat = _result.get_theme_stylebox("normal", "ResultBanner").duplicate() as StyleBoxFlat
	_result.add_theme_stylebox_override("normal", box)
	box.border_color = UiTheme.side_color(winner) if winner >= 0 else UiTheme.UNKNOWN
	_result.visible = true


func _refresh() -> void:
	if _map == null:
		return
	var lines: PackedStringArray = PackedStringArray()
	var head: PackedStringArray = PackedStringArray()
	if _difficulty != "":
		head.append("AI %s" % _difficulty)
	if GameSettings.on(&"show_fps"):
		head.append("%d FPS" % _fps)
	if GameSettings.on(&"dev_mode"):
		head.append("開發模式：F12 除錯面板")
	if not head.is_empty():
		lines.append("｜".join(head))
	if _details:
		var c: MapConfig = _map.config
		lines.append("%s  %d×%d 格｜%s 公尺/格｜縮放 %.2f" % [c.name, _map.width, _map.height, String.num(c.meters_per_cell), _zoom])
		if _map.in_bounds(_cell):
			lines.append("(%d, %d)  %s｜高度 %d" % [_cell.x, _cell.y, TERRAIN_NAMES[_map.terrain_at(_cell)], _map.elevation_at(_cell)])
		if _difficulty != "":
			lines.append("總部 %s %d｜%s %d" % [SideNames.of(0), ceili(_hq_hp[0]), SideNames.of(1), ceili(_hq_hp[1])])
	_info.text = "\n".join(lines)
	_info.visible = not lines.is_empty()
