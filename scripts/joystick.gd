extends Control

var touch_idx := -1
var value := Vector2.ZERO
var radius := 85.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		if touch_idx != -1:
			touch_idx = -1
			value = Vector2.ZERO
		return
	if e is InputEventScreenTouch:
		if e.pressed and touch_idx == -1 and get_global_rect().has_point(e.position):
			touch_idx = e.index
			_update(e.position)
		elif not e.pressed and e.index == touch_idx:
			touch_idx = -1
			value = Vector2.ZERO
			queue_redraw()
	elif e is InputEventScreenDrag and e.index == touch_idx:
		_update(e.position)

func _update(p: Vector2) -> void:
	var c := get_global_rect().get_center()
	var v := (p - c) / radius
	if v.length() > 1.0:
		v = v.normalized()
	value = v
	queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	draw_circle(c, radius + 10, Color(0, 0, 0, 0.3))
	draw_arc(c, radius + 10, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0)
	draw_circle(c + value * radius, 38, Color(1, 1, 1, 0.55))
