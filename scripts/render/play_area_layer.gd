class_name PlayAreaLayer
extends Sprite2D
## 2D view of the playable-area mask (map format v3): ground out of play is
## shaded half see-through, so it still reads as terrain but clearly not part
## of the battle. Hidden on maps without a mask.

const OUTSIDE: Color = Color(0.05, 0.06, 0.05, 0.55)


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
			img.set_pixel(x, y, Color(0, 0, 0, 0) if area.bits[y * area.width + x] == 1 else OUTSIDE)
	return img
