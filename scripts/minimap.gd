extends Control

var main: Node

func _process(_dt: float) -> void:
	queue_redraw()

func _to_map(p: Vector3) -> Vector2:
	var span: float = main.N * main.B + 40.0
	return Vector2((p.x + main.HALF + 20.0) / span * size.x, (p.z + main.HALF + 20.0) / span * size.y)

func map_to_world(p: Vector2) -> Vector3:
	var span: float = main.N * main.B + 40.0
	return Vector3(p.x / size.x * span - main.HALF - 20.0, 0.0, p.y / size.y * span - main.HALF - 20.0)

func _draw() -> void:
	if main == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.14, 0.12, 0.85))
	var span: float = main.N * main.B + 40.0
	var s: float = size.x / span
	for i in main.N:
		for j in main.N:
			var c: Vector3 = main.block_center(i, j)
			var p := _to_map(c)
			var half: float = (main.B - main.R) / 2.0 * s
			var col := Color(0.45, 0.45, 0.48)
			if main.parks.has(Vector2i(i, j)):
				col = Color(0.3, 0.5, 0.3)
			draw_rect(Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0), col)
	for key in main.places:
		var pl: Dictionary = main.places[key]
		var mp := _to_map(pl["pos"])
		draw_circle(mp, 6, pl["color"])
		draw_circle(mp, 6, Color.BLACK, false, 1.5)
		if size.x > 300 and pl["title"] != "":
			draw_string(ThemeDB.fallback_font, mp + Vector2(9, 5), pl["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	if main.checkpoint.visible:
		var cp := _to_map(main.checkpoint.global_position)
		draw_circle(cp, 7, Color(1, 0.1, 0.1))
		draw_circle(cp, 7, Color.WHITE, false, 2.0)
	for car in main.my_cars:
		if car != main.current_car:
			draw_rect(Rect2(_to_map(car.global_position) - Vector2(3, 3), Vector2(6, 6)), Color(0.3, 0.8, 1.0))
	var pp: Vector3 = main.current_car.global_position if main.current_car else main.player.global_position
	var mp2 := _to_map(pp)
	var yaw: float = main.current_car.rotation.y if main.current_car else main.player.model.rotation.y
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([mp2 + f * 9, mp2 - f * 6 + r * 6, mp2 - f * 6 - r * 6]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.6), false, 2.0)
