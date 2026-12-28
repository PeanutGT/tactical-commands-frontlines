extends TestCase
## The decal picture covers the ground on screen (DecalWindow).


func test_follows_the_camera() -> void:
	var cam: CameraRig3D = CameraRig3D.new()
	cam.map_size = Vector2(100, 100)
	cam.target = Vector2(40, 60)
	var view: Vector2 = Vector2(1600, 900)
	for ppc: float in [8.0, 64.0] as Array[float]:
		for tilt: float in [90.0, 30.0] as Array[float]:
			for yaw: float in [0.0, 1.2, -2.5] as Array[float]:
				cam.px_per_cell = ppc
				cam.tilt = tilt
				cam.yaw = yaw
				var w: DecalWindow = DecalWindow.of(cam, view, view)
				var uv: Transform2D = w.to_uv()
				check((uv * cam.target).distance_to(Vector2(0.5, 0.5)) < 0.001, "middle stays the middle")
				var right: Vector2 = ViewMath3D.screen_to_ground(Vector2(1.0, 0.0), yaw)
				var step: Vector2 = w.from_cells * (cam.target + right) - w.from_cells * cam.target
				check(step.distance_to(Vector2(ppc * w.texels, 0.0)) < 0.01, "right on screen is right in the picture: %s" % step)
				check(w.texels >= 1.0, "no coarser than the screen")
	var big: DecalWindow = DecalWindow.of(cam, view, view * 4.0)
	check(maxi(big.size.x, big.size.y) <= int(DecalWindow.MOST_TEXELS) + 1, "bounded")
	cam.free()
