extends Node3D

const Human = preload("res://scripts/human.gd")

var main: Node
var corners := []
var idx := 0
var human: Node3D
var spd := 1.4

func setup(m: Node, center: Vector3, clockwise: bool, rng: RandomNumberGenerator) -> void:
	main = m
	var o: float = (main.B - main.R) / 2.0 - 2.2
	corners = [center + Vector3(-o, 0.12, -o), center + Vector3(o, 0.12, -o), center + Vector3(o, 0.12, o), center + Vector3(-o, 0.12, o)]
	if not clockwise:
		corners.reverse()
	idx = rng.randi() % 4
	var a: Vector3 = corners[idx]
	var b: Vector3 = corners[(idx + 1) % 4]
	position = a.lerp(b, rng.randf())
	spd = rng.randf_range(1.1, 1.6)
	human = Human.new()
	add_child(human)
	human.build(Human.random_config(rng))

func _process(dt: float) -> void:
	var d2 := global_position.distance_squared_to(main.cam.global_position)
	if d2 > 150.0 * 150.0:
		visible = false
		return
	visible = true
	var tgt: Vector3 = corners[(idx + 1) % 4]
	var to := tgt - position
	to.y = 0
	if to.length() < 0.3:
		idx = (idx + 1) % 4
		return
	var d := to.normalized()
	position += d * spd * dt
	rotation.y = atan2(-d.x, -d.z)
	if d2 < 60.0 * 60.0:
		human.animate(dt, spd)
