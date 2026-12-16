extends Node3D

var main: Node
var camera: Camera3D
var yaw := 0.0
var pitch := -0.3
var dist := 5.5
var last_drag := 10.0

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 70
	camera.far = 900
	add_child(camera)
	camera.current = true

func drag(rel: Vector2) -> void:
	yaw -= rel.x * 0.006
	pitch = clamp(pitch - rel.y * 0.004, -1.2, 0.25)
	last_drag = 0.0

func _process(dt: float) -> void:
	if main == null:
		return
	last_drag += dt
	var car = main.current_car
	var tgt: Node3D = car if car else main.player
	var want_dist := 9.0 if car else 5.5
	var h := 1.9 if car else 1.6
	dist = lerp(dist, want_dist, clamp(3.0 * dt, 0.0, 1.0))
	var tp := tgt.global_position + Vector3(0, h, 0)
	global_position = global_position.lerp(tp, clamp(12.0 * dt, 0.0, 1.0))
	if car and last_drag > 1.5 and abs(car.speed) > 2.0:
		var behind: float = car.rotation.y if car.speed > 0 else car.rotation.y + PI
		yaw = lerp_angle(yaw, behind, clamp(2.5 * dt, 0.0, 1.0))
		pitch = lerp(pitch, -0.25, clamp(2.0 * dt, 0.0, 1.0))
	rotation = Vector3(pitch, yaw, 0)
	# keep camera out of walls
	var back := global_transform.basis.z
	var from := global_position
	var to := from + back * dist
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var d := dist
	if hit:
		d = max(0.8, from.distance_to(hit["position"]) - 0.3)
	camera.position = Vector3(0, 0, d)
