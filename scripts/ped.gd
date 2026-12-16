extends Node3D

const U = preload("res://scripts/util.gd")

var main: Node
var corners := []
var idx := 0
var human: Dictionary
var phase := 0.0
var spd := 1.4
var pause_t := 0.0

func setup(m: Node, center: Vector3, clockwise: bool) -> void:
	main = m
	var o: float = (main.B - main.R) / 2.0 - 1.5
	corners = [center + Vector3(-o, 0, -o), center + Vector3(o, 0, -o), center + Vector3(o, 0, o), center + Vector3(-o, 0, o)]
	if not clockwise:
		corners.reverse()
	idx = randi() % 4
	var a: Vector3 = corners[idx]
	var b: Vector3 = corners[(idx + 1) % 4]
	position = a.lerp(b, randf())
	spd = randf_range(1.1, 1.7)
	var shirts := [Color(0.7, 0.1, 0.1), Color(0.2, 0.3, 0.6), Color(0.3, 0.3, 0.3), Color(0.85, 0.8, 0.7), Color(0.2, 0.45, 0.25), Color(0.5, 0.3, 0.55)]
	human = U.make_human(shirts[randi() % shirts.size()], Color(0.12, 0.12, 0.18))
	add_child(human["root"])

func _process(dt: float) -> void:
	if global_position.distance_squared_to(main.cam.global_position) > 160.0 * 160.0:
		return
	var tgt: Vector3 = corners[(idx + 1) % 4]
	var to := tgt - position
	to.y = 0
	if to.length() < 0.3:
		idx = (idx + 1) % 4
		return
	var d := to.normalized()
	position += d * spd * dt
	rotation.y = atan2(-d.x, -d.z)
	phase += dt * spd * 4.0
	U.animate_human(human, phase, 0.8)
