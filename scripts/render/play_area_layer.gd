class_name PlayAreaLayer
extends Sprite2D
## 2D view of the playable-area mask (map format v3): ground out of play is
## shaded half see-through, so it still reads as terrain but clearly not part
## of the battle. Hidden on maps without a mask.

const OUTSIDE: Color = Color(0.05, 0.06, 0.05, 0.55)
## Mountains nobody can cross.
const ROCK: Color = Color(0.36, 0.29, 0.25, 0.85)


func setup(map: GameMap, style: StylePack) -> void:
	visible = map.play_area != null
	if not visible:
		return
	texture = ImageTexture.create_from_image(shade_image(map.play_area))
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# One mask pixel is play_area.cell_m metres; one map cell is cell_px world px.
	var px_per_pixel: float = float(style.cell_px) * map.play_area.cell_m / map.config.meters_per_cell
	scale = Vector2.ONE * px_per_pixel


## One pixel per mask pixel: OUTSIDE out of play, clear in play.
static func shade_image(area: PlayArea) -> Image:
	var img: Image = Image.create_empty(area.width, area.height, false, Image.FORMAT_RGBA8)
	for y: int in area.height:
		for x: int in area.width:
			var i: int = y * area.width + x
			var col: Color = Color(0, 0, 0, 0) if area.bits[i] == 1 else OUTSIDE
			img.set_pixel(x, y, ROCK if not area.rock.is_empty() and area.rock[i] == 1 else col)
	return img
