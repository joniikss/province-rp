extends CharacterBody3D

const U = preload("res://scripts/util.gd")
const MG = preload("res://scripts/meshgen.gd")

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
var spots := []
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
	_build_body(body, m, c)

static var _glass: StandardMaterial3D
static var _dark: StandardMaterial3D
static var _chrome: StandardMaterial3D
static var _tire: StandardMaterial3D
static var _head_m: StandardMaterial3D
static var _tail_m: StandardMaterial3D
static var _plate_m: StandardMaterial3D

static func _shared_mats() -> void:
	if _glass:
		return
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.06, 0.09, 0.12)
	_glass.metallic = 0.6
	_glass.roughness = 0.05
	_dark = U.mat(Color(0.06, 0.06, 0.07), 0.6)
	_chrome = StandardMaterial3D.new()
	_chrome.albedo_color = Color(0.8, 0.8, 0.82)
	_chrome.metallic = 1.0
	_chrome.roughness = 0.2
	_tire = U.mat(Color(0.05, 0.05, 0.05), 0.9)
	_head_m = U.glow(Color(1.0, 0.96, 0.85), 2.5)
	_tail_m = U.glow(Color(0.85, 0.03, 0.03), 1.6)
	var img := Image.create(64, 16, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for x in 64:
		img.set_pixel(x, 0, Color.BLACK)
		img.set_pixel(x, 15, Color.BLACK)
	for y in 16:
		img.set_pixel(0, y, Color.BLACK)
		img.set_pixel(63, y, Color.BLACK)
	for k in 7:
		for y in range(4, 12):
			for x in range(5 + k * 8, 10 + k * 8):
				img.set_pixel(x, y, Color(0.1, 0.1, 0.1) if (x + y + k) % 5 != 0 else Color.WHITE)
	_plate_m = StandardMaterial3D.new()
	_plate_m.albedo_texture = ImageTexture.create_from_image(img)

func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build_body(body: Node3D, m: Dictionary, c: Color) -> void:
	_shared_mats()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = c
	paint.metallic = 0.55
	paint.roughness = 0.22
	var W: float = m["w"] / 2.0
	var L: float = m["len"]
	var hl: float = L / 2.0
	var style: String = m["style"]
	if style == "van":
		_mi(body, MG.extrude_z([
			[-hl, W * 0.94, W * 0.9, 0.32, 0.84, 0.12], [-hl + 0.1, W, W * 0.97, 0.25, 0.95, 0.15],
			[-hl + 0.45, W, W * 0.93, 0.25, 1.5, 0.2], [-hl + 0.85, W, W * 0.92, 0.25, 1.92, 0.25],
			[hl - 0.06, W, W * 0.92, 0.25, 1.92, 0.25], [hl, W * 0.96, W * 0.88, 0.3, 1.86, 0.2]]), paint)
		# windshield + side windows
		var ws := MG.extrude_z([[-0.01, W * 0.86, W * 0.8, 0.0, 0.45, 0.05], [0.01, W * 0.86, W * 0.8, 0.0, 0.45, 0.05]])
		var wsi := _mi(body, ws, _glass, Vector3(0, 1.4, -hl + 0.63))
		wsi.rotation.x = -0.75
		for sx in [-1, 1]:
			var sw := BoxMesh.new()
			sw.size = Vector3(0.02, 0.42, L * 0.62)
			_mi(body, sw, _glass, Vector3(sx * (W * 0.925), 1.5, 0.15))
	else:
		var top := 0.84
		var cab_top := 1.38
		var cab_a := -L * 0.14
		var cab_d := L * 0.3
		if style == "sport":
			top = 0.74
			cab_top = 1.17
			cab_a = -L * 0.08
			cab_d = L * 0.28
		_mi(body, MG.extrude_z([
			[-hl, W * 0.9, W * 0.82, 0.32, top - 0.2, 0.12], [-hl + 0.14, W, W * 0.95, 0.25, top - 0.08, 0.15],
			[-hl + 0.9, W, W * 0.97, 0.25, top, 0.15], [hl - 0.75, W, W * 0.97, 0.25, top + 0.04, 0.15],
			[hl - 0.12, W, W * 0.95, 0.27, top + 0.02, 0.14], [hl, W * 0.92, W * 0.86, 0.32, top - 0.06, 0.12]]), paint)
		var slope_f := 0.62 if style != "sport" else 0.85
		var slope_r := 0.45 if style != "sport" else 0.7
		_mi(body, MG.extrude_z([
			[cab_a, W * 0.93, W * 0.9, top - 0.06, top + 0.0, 0.04], [cab_a + slope_f, W * 0.92, W * 0.76, top - 0.06, cab_top, 0.12],
			[cab_d - slope_r, W * 0.92, W * 0.76, top - 0.06, cab_top, 0.12], [cab_d, W * 0.93, W * 0.9, top - 0.06, top + 0.04, 0.04]]), _glass)
		_mi(body, MG.extrude_z([
			[cab_a + slope_f + 0.04, W * 0.8, W * 0.74, cab_top - 0.04, cab_top + 0.025, 0.05],
			[cab_d - slope_r - 0.04, W * 0.8, W * 0.74, cab_top - 0.04, cab_top + 0.025, 0.05]]), paint)
		# pillars (B pillar)
		for sx in [-1, 1]:
			var bp := BoxMesh.new()
			bp.size = Vector3(0.03, cab_top - top, 0.09)
			_mi(body, bp, paint, Vector3(sx * W * 0.86, (top + cab_top) / 2.0, (cab_a + cab_d) / 2.0 + 0.1))
			var mir := BoxMesh.new()
			mir.size = Vector3(0.14, 0.09, 0.06)
			_mi(body, mir, paint, Vector3(sx * (W + 0.06), top + 0.08, cab_a + 0.15))
	# bumpers, grille, plates
	for zs in [-1, 1]:
		_mi(body, MG.extrude_z([[-0.09, W * 0.96, W * 0.94, 0.0, 0.17, 0.06], [0.09, W * 0.96, W * 0.94, 0.0, 0.17, 0.06]]), _dark, Vector3(0, 0.26, zs * (hl - 0.02)))
		var pl := BoxMesh.new()
		pl.size = Vector3(0.52, 0.12, 0.02)
		_mi(body, pl, _plate_m, Vector3(0, 0.34, zs * (hl + 0.08)))
	var gr := BoxMesh.new()
	gr.size = Vector3(W * 0.9, 0.14, 0.03)
	_mi(body, gr, _dark, Vector3(0, 0.55, -hl - 0.005))
	# lights
	var lamp := MG.extrude_z([[-0.02, 0.13, 0.12, 0.0, 0.12, 0.05], [0.02, 0.13, 0.12, 0.0, 0.12, 0.05]])
	for sx in [-1, 1]:
		_mi(body, lamp, _head_m, Vector3(sx * W * 0.68, 0.52, -hl + 0.03))
		_mi(body, lamp, _tail_m, Vector3(sx * W * 0.7, 0.58, hl - 0.02))
	# wheels
	var tire := CylinderMesh.new()
	tire.top_radius = 0.33
	tire.bottom_radius = 0.33
	tire.height = 0.22
	tire.radial_segments = 18
	var rim := CylinderMesh.new()
	rim.top_radius = 0.2
	rim.bottom_radius = 0.2
	rim.height = 0.235
	rim.radial_segments = 12
	var arch := CylinderMesh.new()
	arch.top_radius = 0.385
	arch.bottom_radius = 0.385
	arch.height = 0.02
	arch.radial_segments = 18
	var wb: float = L * 0.32
	for zi in [-1, 1]:
		for xi in [-1, 1]:
			var a := _mi(body, arch, _dark, Vector3(xi * (W + 0.002), 0.36, zi * wb))
			a.rotation.z = PI / 2
			var pivot := Node3D.new()
			pivot.position = Vector3(xi * (W - 0.1), 0.33, zi * wb)
			body.add_child(pivot)
			var wheel := Node3D.new()
			pivot.add_child(wheel)
			var tm := _mi(wheel, tire, _tire)
			tm.rotation.z = PI / 2
			var rm := _mi(wheel, rim, _chrome)
			rm.rotation.z = PI / 2
			rm.position.x = xi * 0.01
			var spoke := BoxMesh.new()
			spoke.size = Vector3(0.24, 0.05, 0.34)
			_mi(wheel, spoke, _dark, Vector3(xi * 0.004, 0, 0))
			wheels.append(wheel)
			if zi == -1:
				front_wheels.append(pivot)
	# headlights (spots) — enabled at night when driven
	for sx in [-1, 1]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx * W * 0.6, 0.6, -hl - 0.1)
		sp.spot_range = 28.0
		sp.spot_angle = 32.0
		sp.light_energy = 3.0
		sp.light_color = Color(1, 0.95, 0.85)
		sp.rotation.x = -0.08
		sp.visible = false
		body.add_child(sp)
		spots.append(sp)

func set_lights(on: bool) -> void:
	for sp in spots:
		sp.visible = on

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
	position.y = main.ground_y(position) if main else 0.0
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		n.y = 0
		if n.length() > 0.01 and abs(fwd.dot(n.normalized())) > 0.6:
			speed *= 0.2
		else:
			speed *= 0.97
	wheel_spin += speed * dt / 0.33
	for wheel in wheels:
		wheel.rotation.x = -wheel_spin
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
