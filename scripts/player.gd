extends CharacterBody3D

const U = preload("res://scripts/util.gd")

var main: Node
var human: Dictionary
var model: Node3D
var phase := 0.0
var box_mesh: MeshInstance3D

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	human = U.make_human(Color(0.1, 0.1, 0.12), Color(0.15, 0.17, 0.3))
	model = human["root"]
	add_child(model)
	# white stripes on the tracksuit
	U.box(Vector3(0.05, 0.7, 0.31), Color.WHITE, Vector3(0.2, 1.25, 0), model)
	U.box(Vector3(0.05, 0.7, 0.31), Color.WHITE, Vector3(-0.2, 1.25, 0), model)
	box_mesh = U.box(Vector3(0.6, 0.45, 0.5), Color(0.6, 0.45, 0.25), Vector3(0, 1.45, -0.45), model)
	box_mesh.visible = false

func set_carrying(on: bool) -> void:
	box_mesh.visible = on
	if on:
		human["arms"][0].rotation.x = -1.4
		human["arms"][1].rotation.x = -1.4

func _physics_process(dt: float) -> void:
	if main == null:
		return
	var inp: Vector2 = main.get_move_input()
	var yaw: float = main.cam.yaw
	var dir := Vector3(inp.x, 0, -inp.y).rotated(Vector3.UP, yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var run: bool = Input.is_action_pressed("run") and not main.carrying
	var spd := 8.5 if run else 4.5
	if main.carrying:
		spd = 3.5
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if not is_on_floor():
		velocity.y -= 20.0 * dt
	elif Input.is_action_just_pressed("jump") and not main.carrying:
		velocity.y = 6.5
	move_and_slide()
	if global_position.y < -10.0:
		global_position = main.spawn_point
		velocity = Vector3.ZERO
	var moving := dir.length() > 0.1
	if moving:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), clamp(12.0 * dt, 0.0, 1.0))
		phase += dt * spd * 1.8
	else:
		phase = lerp(phase, round(phase / PI) * PI, clamp(10.0 * dt, 0.0, 1.0))
	U.animate_human(human, phase, 1.0 if moving else 0.0)
	if main.carrying:
		human["arms"][0].rotation.x = -1.4
		human["arms"][1].rotation.x = -1.4
