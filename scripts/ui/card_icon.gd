class_name CardIcon
extends Control
## Small picture on a hand card, drawn in code, that tells the kinds of card
## apart: an empty unit frame with a plus for a deploy order (one to three
## bars for light, medium, heavy), chevrons for a buff, a shell burst for
## support, a sandbag wall for an object; unit cards show their map symbol.

var card: StringName = SideState.EMPTY:
	set(value):
		card = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(36, 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if card == SideState.EMPTY:
		return
	var c: Vector2 = size * 0.5
	if Card.is_unit(card):
		UnitSymbol.draw(self, c, 18.0, card, GameMap.Side.PLAYER)
		return
	match Card.kind(card):
		Card.Kind.DEPLOY:
			var r: Rect2 = Rect2(c - Vector2(14, 8), Vector2(28, 18))
			draw_rect(r, Color(UiTheme.FRIEND, 0.18))
			draw_rect(r, UiTheme.FRIEND, false, 1.5)
			var bars: int = maxi(1, Card.deploy_ids().find(card) + 1)
			for i: int in mini(bars, 3):
				draw_rect(Rect2(c + Vector2((i - (bars - 1) * 0.5) * 7.0 - 1.5, -4.0), Vector2(3, 10)), UiTheme.FRIEND)
		Card.Kind.BUFF:
			for y: float in [-5.0, 1.0, 7.0]:
				draw_polyline(PackedVector2Array([c + Vector2(-9, y + 3), c + Vector2(0, y - 4), c + Vector2(9, y + 3)]), UiTheme.GOOD, 2.0, true)
		Card.Kind.SUPPORT:
			for i: int in 8:
				var d: Vector2 = Vector2.from_angle(TAU * i / 8.0)
				draw_line(c + d * 4.0, c + d * (11.0 if i % 2 == 0 else 8.0), Color("ffb04a"), 2.0, true)
			draw_circle(c, 3.0, Color("ffb04a"))
		Card.Kind.OBJECT:
			for row: int in 2:
				for i: int in 3 - row:
					draw_rect(Rect2(c + Vector2((i - (2 - row) * 0.5) * 11.0 - 5.0, 1.0 - row * 7.0), Vector2(10, 6)), Color("d8b078"))
