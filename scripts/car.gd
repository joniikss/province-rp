extends CharacterBody3D

const U = preload("res://scripts/util.gd")

const MODELS := {
	"lastochka": {"name": "Ласточка", "price": 6000, "max": 30.0, "accel": 7.0, "w": 1.6, "len": 3.9, "style": "sedan"},
	"buhanka": {"name": "Буханка", "price": 12000, "max": 25.0, "accel": 6.0, "w": 1.8, "len": 4.3, "style": "van"},
	"comfort": {"name": "Комфорт", "price": 30000, "max": 38.0, "accel": 9.0, "w": 1.8, "len": 4.6, "style": "sedan"},
	"biznes": {"name": "Бизнес", "price": 60000, "max": 46.0, "accel": 11.0, "w": 1.9, "len": 4.9, "style": "sedan"},
	"molniya": {"name": "Молния", "price": 90000, "max": 58.0, "accel": 15.0, "w": 1.9, "len": 4.4, "style": "sport"},
}

var main: Node
var model_id := "lastochka"
var color := Color.WHITE
var max_speed := 30.0
var accel := 7.0
var speed := 0.0
var steer := 0.0
var driver := false
var ai := false
var owned := false
var wheels := []
var front_wheels := []
var wheel_spin := 0.0
var half_len := 2.0

# AI
var node_to := Vector2i.ZERO
var dir := Vector2i(1, 0)
var target := Vector3.ZERO
var stuck_t := 0.0
var wait_t := 0.0
var ignore_t := 0.0

func setup(id: String, c: Color) -> void:
	model_id = id
	color = c
	var m: Dictionary = MODELS[id]
	max_speed = m["max"]
	accel = m["accel"]
	var w: float = m["w"]
	var l: float = m["len"]
	half_len = l / 2.0
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, 1.2, l)
	cs.shape = bs
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)
	var body := Node3D.new()
	add_child(body)
	var paint := U.mat(c, 0.35, 0.3)
	var glass := U.mat(Color(0.12, 0.16, 0.22), 0.1, 0.5)
	var style: String = m["style"]
	var b := U.box(Vector3(w, 0.55, l), c, Vector3(0, 0.6, 0), body)
	b.material_override = paint
	if style == "van":
		var cab := U.box(Vector3(w * 0.98, 0.95, l * 0.95), c, Vector3(0, 1.3, 0.05), body)
		cab.material_override = paint
		U.box(Vector3(w * 1.0, 0.45, 0.05), Color.BLACK, Vector3(0, 1.35, -l * 0.475), body).material_override = glass
		U.box(Vector3(w * 1.0, 0.4, l * 0.7), Color.BLACK, Vector3(0, 1.4, 0.1), body).material_override = glass
	elif style == "sport":
		U.box(Vector3(w * 0.85, 0.4, l * 0.42), Color.BLACK, Vector3(0, 1.05, 0.25), body).material_override = glass
		var roof := U.box(Vector3(w * 0.8, 0.06, l * 0.3), c, Vector3(0, 1.27, 0.3), body)
		roof.material_override = paint
		U.box(Vector3(w, 0.08, 0.35), Color(0.1, 0.1, 0.1), Vector3(0, 1.0, l * 0.47), body)
	else:
		U.box(Vector3(w * 0.9, 0.5, l * 0.48), Color.BLACK, Vector3(0, 1.12, 0.15), body).material_override = glass
		var roof2 := U.box(Vector3(w * 0.86, 0.07, l * 0.42), c, Vector3(0, 1.4, 0.15), body)
		roof2.material_override = paint
	var hl := U.box(Vector3(0.3, 0.15, 0.05), Color.WHITE, Vector3(-w * 0.32, 0.65, -l / 2.0), body)
	hl.material_override = U.glow(Color(1, 0.95, 0.8), 2.0)
	var hr := U.box(Vector3(0.3, 0.15, 0.05), Color.WHITE, Vector3(w * 0.32, 0.65, -l / 2.0), body)
	hr.material_override = hl.material_override
	var tl := U.box(Vector3(0.3, 0.15, 0.05), Color.RED, Vector3(-w * 0.32, 0.65, l / 2.0), body)
	tl.material_override = U.glow(Color(0.9, 0.05, 0.05), 1.2)
	var tr := U.box(Vector3(0.3, 0.15, 0.05), Color.RED, Vector3(w * 0.32, 0.65, l / 2.0), body)
	tr.material_override = tl.material_override
	U.box(Vector3(w * 0.5, 0.12, 0.04), Color(0.95, 0.95, 0.95), Vector3(0, 0.45, l / 2.0 + 0.01), body)
	var wm := CylinderMesh.new()
	wm.top_radius = 0.33
	wm.bottom_radius = 0.33
	wm.height = 0.24
	wm.radial_segments = 12
	for zi in [-1, 1]:
		for xi in [-1, 1]:
			var pivot := Node3D.new()
			pivot.position = Vector3(xi * (w / 2.0 - 0.05), 0.33, zi * l * 0.32)
			body.add_child(pivot)
			var wheel := MeshInstance3D.new()
			wheel.mesh = wm
			wheel.material_override = U.mat(Color(0.08, 0.08, 0.08))
			wheel.rotation.z = PI / 2
			pivot.add_child(wheel)
			wheels.append(wheel)
			if zi == -1:
				front_wheels.append(pivot)

func display_name() -> String:
	return MODELS[model_id]["name"]

func _physics_process(dt: float) -> void:
	if ai:
		_ai(dt)
	else:
		var throttle := 0.0
		var steer_in := 0.0
		var hand := false
		if driver and main:
			var inp: Vector2 = main.get_move_input()
			throttle = inp.y
			steer_in = -inp.x
			hand = Input.is_action_pressed("jump")
		if hand:
			speed = move_toward(speed, 0.0, 25.0 * dt)
		elif throttle > 0.05:
			if speed < 0:
				speed = move_toward(speed, 0.0, 20.0 * dt)
			else:
				speed += accel * throttle * dt * (1.0 - 0.6 * speed / max_speed)
		elif throttle < -0.05:
			if speed > 0:
				speed = move_toward(speed, 0.0, 18.0 * dt * -throttle)
			else:
				speed += 5.0 * throttle * dt
		else:
			speed = move_toward(speed, 0.0, 3.0 * dt)
		speed = clamp(speed, -9.0, max_speed)
		steer = lerp(steer, steer_in, clamp(6.0 * dt, 0.0, 1.0))
		var grip: float = lerp(1.0, 0.4, clamp(abs(speed) / max_speed, 0.0, 1.0))
		var turn: float = steer * 1.9 * grip * clamp(abs(speed) / 6.0, 0.0, 1.0) * sign(speed)
		rotation.y += turn * dt
	var fwd := -global_transform.basis.z
	velocity = fwd * speed
	velocity.y = 0
	move_and_slide()
	position.y = 0.0
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		n.y = 0
		if n.length() > 0.01 and abs(fwd.dot(n.normalized())) > 0.6:
			speed *= 0.2
		else:
			speed *= 0.97
	wheel_spin += speed * dt / 0.33
	for wheel in wheels:
		wheel.rotation = Vector3(-wheel_spin, 0, PI / 2)
	for p in front_wheels:
		p.rotation.y = steer * 0.5

# ---------------- AI traffic ----------------
func ai_start(node: Vector2i, d: Vector2i) -> void:
	ai = true
	dir = d
	node_to = node + d
	var right := Vector3(-d.y, 0, d.x)
	var start: Vector3 = main.node_pos(node) + Vector3(d.x, 0, d.y) * main.B * 0.5 + right * 3.5
	global_position = start
	rotation.y = atan2(-float(d.x), -float(d.y))
	target = main.node_pos(node_to) + right * 3.5
	speed = 8.0

func _pick_next() -> void:
	var options := []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if d == -dir:
			continue
		var n: Vector2i = node_to + d
		if n.x < 0 or n.y < 0 or n.x > main.N or n.y > main.N:
			continue
		options.append(d)
	if options.is_empty():
		options.append(-dir)
	dir = options[randi() % options.size()]
	node_to = node_to + dir
	var right := Vector3(-dir.y, 0, dir.x)
	target = main.node_pos(node_to) + right * 3.5

func _ai(dt: float) -> void:
	var to := target - global_position
	to.y = 0
	if to.length() < 4.0:
		_pick_next()
		to = target - global_position
		to.y = 0
	var desired := atan2(-to.x, -to.z)
	var diff := wrapf(desired - rotation.y, -PI, PI)
	var tgt_speed := 11.0 if abs(diff) < 0.3 else 6.0
	# obstacle avoidance
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	ignore_t = max(0.0, ignore_t - dt)
	if ignore_t <= 0.0:
		for other in main.obstacles():
			if other == self:
				continue
			var lp: Vector3 = other.global_position - global_position
			var ahead := lp.dot(fwd)
			if ahead > 0.5 and ahead < 10.0 and abs(lp.dot(right)) < 2.4:
				tgt_speed = 0.0
				break
	if tgt_speed == 0.0:
		wait_t += dt
		if wait_t > 4.0:
			ignore_t = 1.5
			wait_t = 0.0
	else:
		wait_t = 0.0
	speed = move_toward(speed, tgt_speed, 7.0 * dt)
	rotation.y += clamp(diff * 2.5, -1.4, 1.4) * dt * clamp(speed / 6.0, 0.0, 1.5)
	steer = clamp(diff, -1.0, 1.0)
	# stuck detection
	if tgt_speed > 0.0 and get_real_velocity().length() < 0.5:
		stuck_t += dt
		if stuck_t > 5.0:
			stuck_t = 0.0
			var n := Vector2i(randi() % (main.N + 1), randi() % (main.N + 1))
			var ds := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			var d: Vector2i = ds[randi() % 4]
			if n.x + d.x < 0 or n.x + d.x > main.N or n.y + d.y < 0 or n.y + d.y > main.N:
				d = -d
			ai_start(n, d)
	else:
		stuck_t = 0.0
