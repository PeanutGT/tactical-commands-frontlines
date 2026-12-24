extends Node
## Watch the combat research grounds (CombatLab) in the real game: open
## scenes/lab/combat_lab.tscn and run it (F6). The panel picks the ground and
## which side fights by the new tactics; both sides are seen all the time, and
## the player may take over his units as in any match. Saves nothing.

const MAIN: PackedScene = preload("res://scenes/main.tscn")
const CELLS_WIDE: float = 56.0

## Kept while the scene reloads.
static var _ground: StringName = &"field"
static var _tactics: Array[bool] = [true, true]
static var _seed: int = 1

var _main: Node
var _score: Label
var _men: Array[int] = [0, 0]


func _ready() -> void:
	_main = MAIN.instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR
	_main.sim_seed = _seed
	# Both sides are watched, so nothing is dark.
	_main.style.fog_unexplored = 0.0
	_main.style.fog_explored = 0.0
	add_child(_main)
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	(_main._hand as Control).visible = false
	var g: CombatLab.Ground = CombatLab.ground(_ground)
	CombatLab.place(_main.sim, g)
	var w: SoldierWorld = _main.sim.squad_world()
	w.tactics = _tactics.duplicate()
	for s: Soldier in w.soldiers:
		_men[s.side] += 1
	_main._after_setup_change()
	_main.view.frame(g.at * float(_main.style.cell_px), CELLS_WIDE * float(_main.style.cell_px))
	_build_panel(g)


func _process(_delta: float) -> void:
	if _main._battle3d._soldiers != null:
		_main._battle3d._soldiers.shown = Callable()
		_main._battle3d._rounds.shown = Callable()
	var w: SoldierWorld = _main.sim.squad_world()
	var men: Array[int] = [0, 0]
	var cars: Array[int] = [0, 0]
	for s: Soldier in w.soldiers:
		men[s.side] += 1 if s.is_ok() else 0
	for v: CombatVehicle in w.vehicles:
		cars[v.side] += 0 if v.dead else 1
	_score.text = "藍：士兵 %d／%d，車輛 %d\n紅：士兵 %d／%d，車輛 %d" % [men[0], _men[0], cars[0], men[1], _men[1], cars[1]]


func _build_panel(g: CombatLab.Ground) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"HudBox"
	panel.position = Vector2(12, 50)
	_main._hud.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.custom_minimum_size.x = 280
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var pick: OptionButton = OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	for o: CombatLab.Ground in CombatLab.grounds():
		pick.add_item(o.title)
		if o.id == g.id:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int) -> void:
		_ground = CombatLab.grounds()[i].id
		_restart())
	box.add_child(pick)
	var about: Label = Label.new()
	about.text = g.about
	about.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	about.custom_minimum_size.x = 280
	box.add_child(about)
	for side: int in 2:
		var on: CheckButton = CheckButton.new()
		on.focus_mode = Control.FOCUS_NONE
		on.text = "%s方用新戰鬥 AI" % ["藍", "紅"][side]
		on.button_pressed = _tactics[side]
		on.toggled.connect(func(to: bool) -> void:
			_tactics[side] = to
			_restart())
		box.add_child(on)
	_score = Label.new()
	box.add_child(_score)
	var row: HBoxContainer = HBoxContainer.new()
	box.add_child(row)
	_button(row, "重來", _restart)
	_button(row, "換一次運氣", func() -> void:
		_seed += 1
		_restart())


func _button(row: HBoxContainer, text: String, on_press: Callable) -> void:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = &"SmallButton"
	b.pressed.connect(on_press)
	row.add_child(b)


func _restart() -> void:
	get_tree().reload_current_scene()
