# Tactical Commands: Frontlines

PC RTS card game built with Godot 4 (GDScript). Design: `docs/TCF_交接摘要.md`.

## Run
1. Install Godot 4.7 (standard build, not .NET): https://godotengine.org/download
2. Open Godot, Import, pick `project.godot` in this folder, then press F5.

Before the match, on the 編成 screen, pick three generals, four unit types for each deploy order and eight skill cards, then 開始. The game opens on a start screen: 開始作戰 leads to the 編成 screen, 觀看 AI 對戰 lets you pick a map and two AIs and watch them fight (1/2/3 whose view, J next fight, P pause). Each specialty column lists its establishment (編制); a group's number is its number key in the match, and ↑ moves a group up. The soldier prototype scene uses the last 編成 for the player's generals and caps. Drag a card from the hand onto your spawn zone to play it.

Controls: left-click select, left-drag box select (Shift adds), right-click move (on an enemy: attack), Ctrl + right-click force-attack any unit, right-click an own APC or IFV with infantry selected to board, right-click a building with infantry selected to occupy it (one squad each), H hand group members back to their general (others: hold position), K stop, R retreat (half refund), U unload or leave a building; formation shapes, bridge work and field works are buttons beside the selection (infantry also T to dig a trench). Camera: wheel zoom, middle-drag or Space + left-drag pan, WASD / arrows / screen edge scroll, F fit map, G grid. Generals (top-left group bar): 1-5 or a row click selects that group (twice to jump to it), Ctrl+1-5 puts the selection in it, Tab goes to the next general, 0 selects idle units (Ctrl+0 takes the selection out of its group), 6-9 are free control groups; Z attack, X defend, C screen, V flank (then click the map for the target), Y standby; B with infantry selected opens the build menu (1-8 pick, Esc back); F1-F4 pick up a skill card from the hand and F5-F7 the light, medium and heavy deploy orders, which are always there (or drag the cards), then click the map; a deploy order dropped on the map asks for the group and one of the four unit types you brought for it on the 編成 screen; switch the battle plan (10 s to take effect); ordering a group member yourself takes it over until H. Click a report (top-right) to jump to that group.

## Test
```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
```

## Layout
- `scripts/sim/` simulation data and rules. No nodes, no rendering, no engine physics; integer grids so it stays deterministic. `Simulation` runs at 20 ticks/s and changes only through `SimCommand`s; randomness comes from `SimRng`.
- `scripts/data/` loading maps from disk.
- `scripts/render/`, `scripts/input/`, `scripts/ui/` what the player sees and touches.
- `scenes/main.tscn` the map view.
- `art/terrain/` ground pictures (made from the generated sources by `tools/prepare_terrain.py`), `art/units/` greyscale top-down unit pictures (`gen_units.py`), `shaders/terrain.gdshader` the ground shader. `StylePack.nato()` uses them; `StylePack.dev()` is the old flat-colour look.
- `maps/<id>/` `terrain.png` (1 px = 1 cell), `height.png` (4 grey levels), `map.json`. Map PNGs must be imported as **Image** (Import dock, Import As: Image).

The earlier TypeScript + Phaser version was removed; it is in git history up to commit `5777bc0`.
