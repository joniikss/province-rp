extends CharacterBody3D

const U = preload("res://scripts/util.gd")
const Human = preload("res://scripts/human.gd")

var main: Node
var model: Node3D
var box_mesh: MeshInstance3D
var look := {}

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(60)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	rebuild_model()

func default_look() -> Dictionary:
	return {"female": false, "skin": Human.SKINS[0], "shirt": Color(0.1, 0.1, 0.12), "pants": Color(0.1, 0.1, 0.13),
		"shoes": Color(0.95, 0.95, 0.95), "hair": "buzz", "hair_color": Human.HAIRS[0], "long_sleeves": true, "build": 1.0}

func rebuild_model() -> void:
	var rot := 0.0
	if model:
		rot = model.rotation.y
		model.queue_free()
	if look.is_empty():
		look = default_look()
	model = Human.new()
	add_child(model)
	model.build(look)
	model.rotation.y = rot
	box_mesh = U.box(Vector3(0.6, 0.45, 0.5), Color(0.6, 0.45, 0.25), Vector3(0, 1.25, -0.45), model)
	box_mesh.visible = main != null and main.carrying

func set_carrying(on: bool) -> void:
	box_mesh.visible = on
	model.carrying = on

func _physics_process(dt: float) -> void:
	if main == null:
		return
	var inp: Vector2 = main.get_move_input()
	var yaw: float = main.cam.yaw
	var dir := Vector3(inp.x, 0, -inp.y).rotated(Vector3.UP, yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var run: bool = Input.is_action_pressed("run") and not main.carrying
	var spd := 8.0 if run else 4.0
	if main.carrying:
		spd = 3.2
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if not is_on_floor():
		velocity.y -= 20.0 * dt
	elif Input.is_action_just_pressed("jump") and not main.carrying:
		velocity.y = 6.0
	move_and_slide()
	if global_position.y < -10.0:
		global_position = main.spawn_point
		velocity = Vector3.ZERO
	if dir.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), clamp(12.0 * dt, 0.0, 1.0))
	var hv := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	model.animate(dt, hv)
