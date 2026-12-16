extends Node3D

const U = preload("res://scripts/util.gd")
const Car = preload("res://scripts/car.gd")
const Player = preload("res://scripts/player.gd")
const Cam = preload("res://scripts/cam.gd")
const Hud = preload("res://scripts/hud.gd")
const Ped = preload("res://scripts/ped.gd")
const TX = preload("res://scripts/textures.gd")
const MG = preload("res://scripts/meshgen.gd")
const Human = preload("res://scripts/human.gd")

const N := 6
const B := 70.0
const R := 14.0
const HALF := N * B / 2.0
const SAVE_PATH := "user://save.json"
const ADMIN_PASSWORD := "zarechny777"

var player: CharacterBody3D
var cam: Node3D
var hud: CanvasLayer
var cars := []
var my_cars := []
var current_car = null
var parks := {}
var places := {}
var checkpoint: MeshInstance3D
var passenger: Node3D
var spawn_point := Vector3.ZERO
var hospital_point := Vector3.ZERO
var dealer_center := Vector3.ZERO

var money := 5000
var hunger := 100.0
var health := 100.0
var nickname := ""
var job := ""
var job_state := 0
var job_target := Vector3.ZERO
var job_origin := Vector3.ZERO
var carrying := false
var game_minutes := 9.0 * 60.0
var started := false
var save_t := 0.0
var cam_idx := -1
var near_place := ""
var is_admin := false
var god_mode := false

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var lamp_mat: StandardMaterial3D
var lamp_lights := []
var lamp_positions := []
var facade_mats := []
var is_night := false
var lamp_t := 0.0
var mat_asphalt: StandardMaterial3D
var mat_sidewalk: StandardMaterial3D
var mat_grass: StandardMaterial3D
var mat_concrete: StandardMaterial3D
var mat_roof: StandardMaterial3D
var rng := RandomNumberGenerator.new()

func node_pos(n: Vector2i) -> Vector3:
	return Vector3(-HALF + n.x * B, 0, -HALF + n.y * B)

func block_center(i: int, j: int) -> Vector3:
	return Vector3(-HALF + (i + 0.5) * B, 0, -HALF + (j + 0.5) * B)

func ground_y(p: Vector3) -> float:
	if abs(p.x) > HALF or abs(p.z) > HALF:
		return 0.0
	var rx := fposmod(p.x + HALF, B)
	var rz := fposmod(p.z + HALF, B)
	if rx > R / 2.0 and rx < B - R / 2.0 and rz > R / 2.0 and rz < B - R / 2.0:
		return 0.12
	return 0.0

func obstacles() -> Array:
	var arr := cars.duplicate()
	if current_car == null:
		arr.append(player)
	return arr

func get_move_input() -> Vector2:
	if not started or hud.dialog_open or hud.typing:
		return Vector2.ZERO
	var v := Vector2(Input.get_axis("left", "right"), Input.get_axis("down", "up"))
	var j: Vector2 = hud.joystick.value
	v += Vector2(j.x, -j.y)
	if v.length() > 1.0:
		v = v.normalized()
	return v

func _ready() -> void:
	rng.seed = 1337
	_setup_input()
	_setup_env()
	_build_city()
	cam = Cam.new()
	cam.main = self
	add_child(cam)
	player = Player.new()
	player.main = self
	add_child(player)
	player.global_position = spawn_point
	_make_checkpoint()
	_spawn_traffic(12)
	_spawn_peds(26)
	hud = Hud.new()
	hud.main = self
	add_child(hud)
	var saved := _load_game()
	if my_cars.is_empty():
		_give_car("lastochka", Color(0.85, 0.8, 0.65), block_center(2, 2) + Vector3(12, 0, 16), PI)
	cam.global_position = player.global_position
	hud.show_start(saved.get("nick", ""), _on_start)
	if "--autotest" in OS.get_cmdline_user_args() or "--shots" in OS.get_cmdline_user_args():
		var t = load("res://scripts/autotest.gd").new()
		t.main = self
		add_child(t)

func _on_start(nick: String) -> void:
	nickname = nick
	started = true
	hud.chat("Добро пожаловать на сервер Province RP, %s!" % nickname, "ffcc33")
	hud.chat("[Подсказка] Вы появились на площади г. Заречный.", "aaddff")
	hud.chat("[Подсказка] Ваша машина стоит рядом (синяя точка на карте).", "aaddff")
	hud.chat("[Подсказка] Устройтесь на работу в Центре занятости (жёлтая точка).", "aaddff")
	hud.chat("[Подсказка] Следите за сытостью — ешьте в кафе.", "aaddff")
	save_game()

func _setup_input() -> void:
	var keys := {
		"enter": [KEY_F], "action": [KEY_E], "run": [KEY_SHIFT], "jump": [KEY_SPACE], "menu": [KEY_M],
		"up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)

# ---------------- environment ----------------
func _setup_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.45, 0.78)
	sky_mat.sky_horizon_color = Color(0.66, 0.74, 0.84)
	sky_mat.ground_horizon_color = Color(0.6, 0.64, 0.68)
	sky_mat.ground_bottom_color = Color(0.25, 0.27, 0.3)
	sky_mat.sun_angle_max = 25.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.glow_hdr_scale = 1.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.74, 0.82)
	env.fog_density = 0.0022
	env.fog_aerial_perspective = 0.35
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 85.0
	sun.shadow_blur = 1.5
	sun.light_color = Color(1.0, 0.96, 0.9)
	add_child(sun)
	lamp_mat = U.glow(Color(1.0, 0.82, 0.5), 0.0)
	for k in 8:
		var o := OmniLight3D.new()
		o.omni_range = 18.0
		o.light_energy = 4.0
		o.omni_attenuation = 1.2
		o.light_color = Color(1.0, 0.8, 0.5)
		o.shadow_enabled = false
		o.visible = false
		add_child(o)
		lamp_lights.append(o)

func _update_daylight() -> void:
	var t := fmod(game_minutes, 1440.0) / 60.0
	var e := sin((t - 6.0) / 12.0 * PI)
	var ang := (t - 6.0) / 12.0 * PI
	sun.rotation = Vector3(-clamp(ang, 0.12, PI - 0.12) if e > 0 else -0.6, 0.6, 0)
	sun.light_energy = clamp(e * 1.6, 0.0, 1.15)
	sun.visible = e > 0.02
	var warm: float = clamp(1.0 - e * 2.5, 0.0, 1.0)
	sun.light_color = Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.65, 0.4), warm)
	var day: float = clamp(e * 2.0 + 0.15, 0.0, 1.0)
	sky_mat.energy_multiplier = lerp(0.05, 1.0, day)
	sky_mat.sky_horizon_color = Color(0.66, 0.74, 0.84).lerp(Color(0.95, 0.6, 0.4), warm * day)
	env.ambient_light_energy = lerp(0.25, 1.0, day)
	env.fog_light_color = Color(0.68, 0.74, 0.82) * lerp(0.08, 1.0, day)
	var night := day < 0.4
	lamp_mat.emission_energy_multiplier = 2.5 if night else 0.0
	for m in facade_mats:
		m.emission_energy_multiplier = lerp(1.1, 0.0, clamp(day * 2.0, 0.0, 1.0))
	is_night = night

func _update_lamp_lights() -> void:
	var cp: Vector3 = cam.global_position
	for o in lamp_lights:
		o.visible = false
	if not is_night:
		return
	var best := []
	for p in lamp_positions:
		var d: float = p.distance_squared_to(cp)
		if d < 60.0 * 60.0:
			best.append([d, p])
	best.sort_custom(func(a, b): return a[0] < b[0])
	for k in min(best.size(), lamp_lights.size()):
		lamp_lights[k].global_position = best[k][1] + Vector3(0, 5.6, 0)
		lamp_lights[k].visible = true

# ---------------- city ----------------
func _build_city() -> void:
	var world := Node3D.new()
	world.name = "City"
	add_child(world)
	mat_asphalt = TX.material(TX.asphalt(), 6.0, 0.85, 0.7)
	mat_sidewalk = TX.material(TX.sidewalk(), 2.0, 0.8, 0.6)
	mat_grass = TX.material(TX.grass(), 5.0, 0.95, 0.5)
	mat_concrete = TX.material(TX.concrete(Color(0.55, 0.54, 0.52)), 4.0, 0.9, 0.5)
	mat_roof = TX.material(TX.concrete(Color(0.22, 0.22, 0.24), 44), 4.0, 0.9, 0.5)
	var facades := [
		["panel", Color(0.78, 0.77, 0.74)], ["panel", Color(0.86, 0.84, 0.78)], ["panel", Color(0.72, 0.76, 0.8)],
		["brick", Color(0.6, 0.3, 0.22)], ["brick", Color(0.72, 0.45, 0.32)], ["brick", Color(0.78, 0.72, 0.6)],
		["stucco", Color(0.88, 0.78, 0.6)], ["stucco", Color(0.75, 0.82, 0.78)],
	]
	var walls := []
	for i in facades.size():
		var fm := TX.facade_material(TX.facade(facades[i][0], facades[i][1], 100 + i))
		facade_mats.append(fm)
		walls.append([facades[i][0], fm])
	# ground
	var ground := StaticBody3D.new()
	var gcs := CollisionShape3D.new()
	var gbs := BoxShape3D.new()
	gbs.size = Vector3(3000, 2, 3000)
	gcs.shape = gbs
	gcs.position.y = -1.0
	ground.add_child(gcs)
	var grass := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2(1800, 1800)
	grass.mesh = gp
	grass.material_override = mat_grass
	ground.add_child(grass)
	var asphalt := MeshInstance3D.new()
	var ap := PlaneMesh.new()
	ap.size = Vector2(N * B + R, N * B + R)
	asphalt.mesh = ap
	asphalt.position.y = 0.01
	asphalt.material_override = mat_asphalt
	ground.add_child(asphalt)
	world.add_child(ground)
	var lim := HALF + 60.0
	for s in [-1, 1]:
		_wall(world, Vector3(s * lim, 5, 0), Vector3(2, 10, lim * 2))
		_wall(world, Vector3(0, 5, s * lim), Vector3(lim * 2, 10, 2))

	var special := {
		Vector2i(2, 2): "square", Vector2i(3, 2): "jobcenter", Vector2i(2, 3): "cafe",
		Vector2i(3, 3): "hospital", Vector2i(4, 4): "dealer", Vector2i(1, 4): "warehouse",
	}
	for pk in [Vector2i(0, 1), Vector2i(5, 0), Vector2i(4, 1), Vector2i(1, 2), Vector2i(5, 3), Vector2i(0, 5), Vector2i(3, 5)]:
		parks[pk] = true
	parks[Vector2i(2, 2)] = true

	var trees := []
	var curbs := []
	var balconies := []
	var bushes := []
	var inner := B - R
	for i in N:
		for j in N:
			var c := block_center(i, j)
			# raised sidewalk slab with collision
			var slab := U.static_box(world, Vector3(inner, 0.14, inner), c + Vector3(0, 0.05, 0), mat_sidewalk)
			slab.name = "slab"
			for s in [-1, 1]:
				curbs.append(Transform3D(Basis().scaled(Vector3(inner + 0.3, 1, 1)), c + Vector3(0, 0.07, s * (inner / 2.0))))
				curbs.append(Transform3D(Basis(Vector3.UP, PI / 2).scaled(Vector3(1, 1, inner + 0.3)), c + Vector3(s * (inner / 2.0), 0.07, 0)))
			var key := Vector2i(i, j)
			if special.has(key):
				_build_special(world, special[key], c, walls, trees)
			elif parks.has(key):
				U.box(Vector3(inner - 8, 0.04, inner - 8), Color.WHITE, c + Vector3(0, 0.13, 0), world).material_override = mat_grass
				for t in 16:
					trees.append(c + Vector3(rng.randf_range(-21, 21), 0.12, rng.randf_range(-21, 21)))
				for t in 10:
					bushes.append(c + Vector3(rng.randf_range(-22, 22), 0.12, rng.randf_range(-22, 22)))
				for k in 4:
					_bench(world, c + Vector3([-8.0, 8.0, 0.0, 0.0][k], 0.12, [0.0, 0.0, -8.0, 8.0][k]), [PI / 2, -PI / 2, 0.0, PI][k])
			else:
				for lx in [-1, 1]:
					for lz in [-1, 1]:
						if rng.randf() < 0.1:
							for t in 3:
								trees.append(c + Vector3(lx * 13 + rng.randf_range(-6, 6), 0.12, lz * 13 + rng.randf_range(-6, 6)))
							continue
						var w := float(rng.randi_range(5, 7) * 3)
						var d := float(rng.randi_range(4, 6) * 3)
						var fac: Array = walls[rng.randi() % walls.size()]
						var floors: int
						if fac[0] == "panel":
							floors = [5, 9, 9, 12, 5][rng.randi() % 5]
						else:
							floors = [3, 4, 5, 5][rng.randi() % 4]
						var pos := c + Vector3(lx * 13.5, 0, lz * 13.5)
						_building(world, pos, w, d, floors, fac, lz, balconies)
			if not special.has(key):
				var o := inner / 2.0 - 1.2
				for k in 4:
					var along := rng.randf_range(-20, 20)
					var p: Vector3 = [Vector3(along, 0.12, -o), Vector3(along, 0.12, o), Vector3(-o, 0.12, along), Vector3(o, 0.12, along)][k]
					trees.append(c + p)
	for t in 140:
		var a := rng.randf() * TAU
		var r := rng.randf_range(HALF + 18, HALF + 58)
		trees.append(Vector3(cos(a) * r, 0, sin(a) * r))
	var curb := BoxMesh.new()
	curb.size = Vector3(1, 0.16, 0.3)
	_multimesh(world, curb, curbs, mat_concrete)
	_make_balconies(world, balconies)
	_make_trees(world, trees)
	_make_bushes(world, bushes)
	_make_road_marks(world)
	_make_lamps(world)

func _multimesh(world: Node, mesh: Mesh, xf: Array, material: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if material:
		mmi.material_override = material
	world.add_child(mmi)
	return mmi

func _building(world: Node, pos: Vector3, w: float, d: float, floors: int, fac: Array, front: int, balconies: Array) -> void:
	var h := floors * 3.0 + 0.6
	var center := pos + Vector3(0, h / 2.0, 0)
	U.static_box(world, Vector3(w, h, d), center, fac[1])
	# plinth
	U.box(Vector3(w + 0.12, 0.7, d + 0.12), Color.WHITE, pos + Vector3(0, 0.35, 0), world).material_override = mat_concrete
	# roof + parapet + machine room
	U.box(Vector3(w + 0.3, 0.35, d + 0.3), Color.WHITE, pos + Vector3(0, h + 0.17, 0), world).material_override = mat_roof
	if floors >= 5:
		U.box(Vector3(3, 2.2, 3), Color.WHITE, pos + Vector3(rng.randf_range(-w / 4, w / 4), h + 1.3, 0), world).material_override = mat_concrete
	var fz := front * (d / 2.0)
	# entrances (podyezd)
	var n_ent: int = max(1, int(w / 9.0))
	for k in n_ent:
		var ex := -w / 2.0 + (k + 0.5) * w / n_ent
		var door := U.box(Vector3(1.4, 2.3, 0.12), Color(0.28, 0.18, 0.12), pos + Vector3(ex, 1.15, fz + front * 0.04), world)
		door.material_override = U.mat(Color(0.3, 0.2, 0.13), 0.6, 0.2)
		U.box(Vector3(2.4, 0.15, 1.4), Color.WHITE, pos + Vector3(ex, 2.75, fz + front * 0.7), world).material_override = mat_concrete
		U.box(Vector3(0.5, 0.2, 0.06), Color.WHITE, pos + Vector3(ex, 2.55, fz + front * 0.08), world).material_override = U.glow(Color(1, 0.9, 0.7), 1.0)
	if fac[0] == "panel" and rng.randf() < 0.75:
		var cols: int = int(w / 6.0)
		for f in range(1, floors):
			for k in cols:
				var bx := -w / 2.0 + (k + 0.5) * w / cols
				balconies.append(Transform3D(Basis(Vector3.UP, 0.0 if front < 0 else PI), pos + Vector3(bx, f * 3.0 + 0.3, fz + front * 0.6)))
	elif fac[0] != "panel" and rng.randf() < 0.45:
		var names := ["ПРОДУКТЫ", "АПТЕКА", "ШАУРМА", "ЦВЕТЫ", "САЛОН СВЯЗИ", "МАГАЗИН 24", "ХЛЕБ", "ОПТИКА"]
		var sx := w * 0.3 * (1 if rng.randf() < 0.5 else -1)
		var glass := U.box(Vector3(5.0, 2.4, 0.1), Color.WHITE, pos + Vector3(sx, 1.6, fz + front * 0.06), world)
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.2, 0.25, 0.3)
		gm.metallic = 0.7
		gm.roughness = 0.05
		gm.emission_enabled = true
		gm.emission = Color(1.0, 0.9, 0.7)
		gm.emission_energy_multiplier = 0.3
		glass.material_override = gm
		var sb := U.box(Vector3(5.4, 0.7, 0.15), Color.WHITE, pos + Vector3(sx, 3.3, fz + front * 0.1), world)
		sb.material_override = U.mat([Color(0.1, 0.35, 0.65), Color(0.7, 0.1, 0.1), Color(0.1, 0.5, 0.2)][rng.randi() % 3], 0.5)
		var l := Label3D.new()
		l.text = names[rng.randi() % names.size()]
		l.font_size = 64
		l.pixel_size = 0.009
		l.outline_size = 0
		l.modulate = Color.WHITE
		l.position = pos + Vector3(sx, 3.3, fz + front * 0.2)
		l.rotation.y = 0.0 if front > 0 else PI
		world.add_child(l)

func _make_balconies(world: Node, xf: Array) -> void:
	if xf.is_empty():
		return
	var parts := []
	var xs := []
	var slab := BoxMesh.new()
	slab.size = Vector3(2.6, 0.15, 1.2)
	parts.append(slab)
	xs.append(Transform3D(Basis(), Vector3(0, 0, 0)))
	var front := BoxMesh.new()
	front.size = Vector3(2.6, 1.0, 0.07)
	parts.append(front)
	xs.append(Transform3D(Basis(), Vector3(0, 0.55, -0.58)))
	for s in [-1, 1]:
		var side := BoxMesh.new()
		side.size = Vector3(0.07, 1.0, 1.2)
		parts.append(side)
		xs.append(Transform3D(Basis(), Vector3(s * 1.27, 0.55, 0)))
	var mesh := MG.merge(parts, xs)
	_multimesh(world, mesh, xf, TX.material(TX.concrete(Color(0.82, 0.8, 0.76), 55), 3.0, 0.9, 0.5))

func _bench(world: Node, p: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = yaw
	world.add_child(n)
	var wood := U.mat(Color(0.45, 0.28, 0.15), 0.8)
	var iron := U.mat(Color(0.12, 0.12, 0.12), 0.5, 0.6)
	U.box(Vector3(1.8, 0.06, 0.45), Color.WHITE, Vector3(0, 0.45, 0), n).material_override = wood
	U.box(Vector3(1.8, 0.4, 0.05), Color.WHITE, Vector3(0, 0.75, 0.22), n).material_override = wood
	for s in [-1, 1]:
		U.box(Vector3(0.06, 0.45, 0.45), Color.WHITE, Vector3(s * 0.8, 0.22, 0), n).material_override = iron

func _wall(parent: Node, pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)

func _sign(parent: Node, text: String, pos: Vector3, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = 0.02
	l.outline_size = 16
	l.modulate = col
	l.position = pos
	parent.add_child(l)

func _place(key: String, title: String, pos: Vector3, col: Color) -> void:
	pos.y = 0.12
	places[key] = {"pos": pos, "title": title, "color": col}
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 0.05
	mi.mesh = cm
	mi.material_override = U.glow(col, 2.0)
	mi.position = pos + Vector3(0, 0.03, 0)
	add_child(mi)
	var arrow := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.5, 0.5, 0.1)
	arrow.mesh = pm
	arrow.material_override = mi.material_override
	arrow.rotation.z = PI
	arrow.position = pos + Vector3(0, 1.6, 0)
	arrow.name = "arrow_" + key
	add_child(arrow)
	var l := Label3D.new()
	l.text = title
	l.font_size = 48
	l.pixel_size = 0.012
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos + Vector3(0, 2.3, 0)
	add_child(l)

func _build_special(world: Node, kind: String, c: Vector3, walls: Array, trees: Array) -> void:
	var front := c + Vector3(0, 0, 25)
	match kind:
		"square":
			var tiles := TX.material(TX.sidewalk(), 1.2, 0.7, 0.8)
			U.box(Vector3(B - R - 4, 0.04, B - R - 4), Color.WHITE, c + Vector3(0, 0.13, 0), world).material_override = tiles
			var f := StaticBody3D.new()
			f.position = c + Vector3(0, 0.12, 0)
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 5.0
			cyl.height = 1.0
			cs.shape = cyl
			cs.position.y = 0.5
			f.add_child(cs)
			var base := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 5.0
			cm.bottom_radius = 5.2
			cm.height = 0.8
			cm.radial_segments = 40
			base.mesh = cm
			base.material_override = TX.material(TX.concrete(Color(0.7, 0.68, 0.64), 66), 2.0, 0.6, 0.8)
			base.position.y = 0.4
			f.add_child(base)
			var water := MeshInstance3D.new()
			var wm := CylinderMesh.new()
			wm.top_radius = 4.7
			wm.bottom_radius = 4.7
			wm.height = 0.1
			wm.radial_segments = 40
			water.mesh = wm
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = Color(0.15, 0.35, 0.5)
			wmat.metallic = 0.3
			wmat.roughness = 0.02
			water.material_override = wmat
			water.position.y = 0.72
			f.add_child(water)
			var col := MeshInstance3D.new()
			col.mesh = MG.loft([[0.0, 0.9, 0.9], [0.4, 0.7, 0.7], [0.6, 0.4, 0.4], [3.4, 0.3, 0.3], [3.6, 0.6, 0.6], [3.8, 0.0, 0.0]], 20, 2.0)
			col.material_override = base.material_override
			f.add_child(col)
			world.add_child(f)
			_sign(world, "ЗАРЕЧНЫЙ", c + Vector3(0, 5.2, 0), Color(1, 1, 1))
			for k in 12:
				var a := k / 12.0 * TAU
				trees.append(c + Vector3(cos(a) * 21, 0.12, sin(a) * 21))
			for k in 8:
				var a2 := (k + 0.5) / 8.0 * TAU
				_bench(world, c + Vector3(cos(a2) * 8.5, 0.12, sin(a2) * 8.5), -a2 - PI / 2)
			spawn_point = c + Vector3(0, 0.3, 14)
		"jobcenter", "cafe", "hospital":
			var colw: Color = {"jobcenter": Color(0.75, 0.78, 0.85), "cafe": Color(0.85, 0.65, 0.5), "hospital": Color(0.92, 0.92, 0.9)}[kind]
			var h: float = {"jobcenter": 12.6, "cafe": 6.6, "hospital": 15.6}[kind]
			var fm := TX.facade_material(TX.facade("stucco" if kind != "jobcenter" else "panel", colw, 300 + h))
			facade_mats.append(fm)
			var pos := c + Vector3(0, h / 2.0, -3)
			U.static_box(world, Vector3(40, h, 34), pos, fm)
			U.box(Vector3(40.4, 0.4, 34.4), Color.WHITE, Vector3(pos.x, h + 0.2, pos.z), world).material_override = mat_roof
			U.box(Vector3(40.2, 0.7, 34.2), Color.WHITE, Vector3(pos.x, 0.35, pos.z), world).material_override = mat_concrete
			var title: String = {"jobcenter": "ЦЕНТР ЗАНЯТОСТИ", "cafe": "КАФЕ «ПЕЛЬМЕННАЯ»", "hospital": "БОЛЬНИЦА"}[kind]
			var sc: Color = {"jobcenter": Color(0.4, 0.8, 1), "cafe": Color(1, 0.6, 0.2), "hospital": Color(1, 0.3, 0.3)}[kind]
			_sign(world, title, Vector3(c.x, h - 2.0, c.z + 14.1), sc)
			var door := U.box(Vector3(4, 3.0, 0.2), Color.WHITE, Vector3(c.x, 1.5, c.z + 14.05), world)
			var dm := StandardMaterial3D.new()
			dm.albedo_color = Color(0.15, 0.2, 0.25)
			dm.metallic = 0.7
			dm.roughness = 0.05
			door.material_override = dm
			U.box(Vector3(7, 0.25, 3), Color.WHITE, Vector3(c.x, 3.4, c.z + 15.4), world).material_override = mat_concrete
			if kind == "hospital":
				hospital_point = front + Vector3(0, 0.3, -2)
				U.box(Vector3(3, 0.8, 0.1), Color.WHITE, Vector3(c.x + 8, h - 2, c.z + 14.15), world).material_override = U.glow(Color(1, 0.1, 0.1), 2.0)
				U.box(Vector3(0.8, 3, 0.1), Color.WHITE, Vector3(c.x + 8, h - 2, c.z + 14.15), world).material_override = U.glow(Color(1, 0.1, 0.1), 2.0)
			var names := {"jobcenter": "Центр занятости", "cafe": "Кафе", "hospital": "Больница"}
			var pc := {"jobcenter": Color(1, 0.85, 0.1), "cafe": Color(1, 0.5, 0.1), "hospital": Color(1, 0.2, 0.2)}
			_place(kind, names[kind], front + Vector3(0, 0, -6), pc[kind])
		"dealer":
			dealer_center = c
			var pos := c + Vector3(0, 4, -15)
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(0.35, 0.5, 0.6)
			gm.metallic = 0.8
			gm.roughness = 0.05
			U.static_box(world, Vector3(40, 8, 20), pos, gm)
			U.box(Vector3(41, 0.6, 21), Color.WHITE, Vector3(pos.x, 8.3, pos.z), world).material_override = U.mat(Color(0.9, 0.9, 0.92), 0.4, 0.5)
			_sign(world, "АВТОСАЛОН", Vector3(c.x, 6.5, c.z - 4.9), Color(1, 1, 0.4))
			U.box(Vector3(B - R - 4, 0.04, 30), Color.WHITE, c + Vector3(0, 0.13, 10), world).material_override = mat_asphalt
			var ids := ["lastochka", "comfort", "biznes", "molniya"]
			var cols := [Color(0.8, 0.1, 0.1), Color(0.15, 0.25, 0.65), Color(0.05, 0.05, 0.06), Color(0.95, 0.72, 0.05)]
			for k in ids.size():
				var show := Car.new()
				show.setup(ids[k], cols[k])
				show.set_physics_process(false)
				add_child(show)
				show.global_position = c + Vector3(-15 + k * 10, 0.12, 0)
				show.rotation.y = PI * 0.85
			_place("dealer", "Автосалон", front + Vector3(0, 0, -2), Color(0.3, 1, 0.4))
		"warehouse":
			var pos := c + Vector3(0, 5, -14)
			U.static_box(world, Vector3(44, 10, 22), pos, TX.material(TX.concrete(Color(0.55, 0.5, 0.45), 77), 3.0, 0.9, 0.8))
			U.box(Vector3(10, 6, 0.2), Color.WHITE, Vector3(c.x - 8, 3.0, c.z - 2.9), world).material_override = U.mat(Color(0.35, 0.38, 0.4), 0.5, 0.6)
			_sign(world, "СКЛАД", Vector3(c.x + 8, 8, c.z - 2.9), Color(1, 0.9, 0.6))
			U.box(Vector3(B - R - 4, 0.04, 30), Color.WHITE, c + Vector3(0, 0.13, 12), world).material_override = mat_asphalt
			var crate := TX.material(TX.concrete(Color(0.6, 0.45, 0.26), 88), 1.0, 0.9, 1.0)
			for k in 9:
				U.box(Vector3(0.9, 0.9, 0.9), Color.WHITE, c + Vector3(6 + (k % 3) * 1.0, 0.57 + float(k / 3) * 0.9, -0.3), world).material_override = crate
			var truck := Node3D.new()
			truck.position = c + Vector3(-12, 0.12, 20)
			world.add_child(truck)
			U.static_box(truck, Vector3(2.6, 3.2, 7), Vector3(0, 2.0, 0), U.mat(Color(0.88, 0.88, 0.88), 0.5))
			U.static_box(truck, Vector3(2.5, 2.4, 2.2), Vector3(0, 1.6, 4.8), U.mat(Color(0.15, 0.35, 0.7), 0.3, 0.4))
			job_origin = c
			_place("warehouse", "Склад (грузчик)", c + Vector3(0, 0, 25), Color(0.8, 0.6, 0.3))

func warehouse_a() -> Vector3:
	return block_center(1, 4) + Vector3(7, 0.12, 2.5)

func warehouse_b() -> Vector3:
	return block_center(1, 4) + Vector3(-12, 0.12, 15.5)

func _tree_mesh(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	var mesh := ArrayMesh.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.1 if kind == "birch" else 0.18
	trunk.bottom_radius = 0.2 if kind == "birch" else 0.3
	trunk.height = 4.5 if kind == "birch" else 3.0
	trunk.radial_segments = 8
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0, trunk.height / 2.0, 0)))
	st.set_material(TX.material(TX.birch_bark(), 1.0, 0.9) if kind == "birch" else U.mat(Color(0.3, 0.22, 0.15), 0.95))
	st.commit(mesh)
	st.clear()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blobs := [[Vector3(0, 5.2, 0), 1.9], [Vector3(0.9, 4.4, 0.3), 1.4], [Vector3(-0.8, 4.6, -0.4), 1.5], [Vector3(0.2, 6.3, -0.2), 1.3], [Vector3(-0.3, 4.0, 0.9), 1.2]]
	if kind != "birch":
		blobs = [[Vector3(0, 4.3, 0), 2.4], [Vector3(1.3, 3.8, 0.4), 1.7], [Vector3(-1.2, 3.9, -0.5), 1.8], [Vector3(0.3, 5.4, -0.2), 1.7]]
	for bl in blobs:
		var sp := SphereMesh.new()
		sp.radius = bl[1]
		sp.height = bl[1] * 1.7
		sp.radial_segments = 10
		sp.rings = 6
		st.append_from(sp, 0, Transform3D(Basis(), bl[0]))
	st.set_material(TX.material(TX.leaves(Color(0.36, 0.55, 0.2) if kind == "birch" else Color(0.25, 0.42, 0.16), 90 + kind.length()), 2.0, 0.95, 1.0))
	st.commit(mesh)
	return mesh

func _make_trees(world: Node, xf: Array) -> void:
	var a := []
	var b := []
	for i in xf.size():
		var s := 0.8 + fmod(float(i) * 0.37, 0.55)
		var t := Transform3D(Basis(Vector3.UP, float(i) * 1.3).scaled(Vector3(s, s, s)), xf[i])
		if i % 3 == 0:
			b.append(t)
		else:
			a.append(t)
	_multimesh(world, _tree_mesh("birch"), a)
	_multimesh(world, _tree_mesh("oak"), b)

func _make_bushes(world: Node, xf: Array) -> void:
	var sp := SphereMesh.new()
	sp.radius = 0.9
	sp.height = 1.1
	sp.radial_segments = 10
	sp.rings = 5
	var t := []
	for p in xf:
		t.append(Transform3D(Basis().scaled(Vector3(1.3, 1, 1)), p + Vector3(0, 0.4, 0)))
	_multimesh(world, sp, t, TX.material(TX.leaves(Color(0.22, 0.4, 0.15), 97), 1.5, 0.95, 1.0))

func _make_road_marks(world: Node) -> void:
	var xf := []
	var zebra := []
	for k in N + 1:
		var line := -HALF + k * B
		var t := -HALF
		while t < HALF:
			var rel := fposmod(t + HALF, B)
			if rel > R / 2.0 + 5.0 and rel < B - R / 2.0 - 7.0:
				xf.append(Transform3D(Basis(), Vector3(line, 0.03, t + 1.5)))
				xf.append(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(t + 1.5, 0.03, line)))
			t += 6.0
	# zebra crossings at every intersection
	for i in N + 1:
		for j in N + 1:
			var c := node_pos(Vector2i(i, j))
			for s in [-1, 1]:
				for k in 7:
					var off := -5.25 + k * 1.75
					zebra.append(Transform3D(Basis(), c + Vector3(off, 0.03, s * (R / 2.0 + 2.0))))
					zebra.append(Transform3D(Basis(Vector3.UP, PI / 2), c + Vector3(s * (R / 2.0 + 2.0), 0.03, off)))
	var paint := U.mat(Color(0.85, 0.85, 0.82), 0.6)
	var dash := BoxMesh.new()
	dash.size = Vector3(0.18, 0.02, 3.0)
	_multimesh(world, dash, xf, paint)
	var zb := BoxMesh.new()
	zb.size = Vector3(0.9, 0.02, 3.2)
	_multimesh(world, zb, zebra, paint)

func _make_lamps(world: Node) -> void:
	var xf := []
	var o := (B - R) / 2.0 - 0.5
	for i in N:
		for j in N:
			var c := block_center(i, j)
			for a in [-17.0, 17.0]:
				xf.append(Transform3D(Basis(Vector3.UP, 0.0), c + Vector3(a, 0.12, o)))
				xf.append(Transform3D(Basis(Vector3.UP, PI), c + Vector3(a, 0.12, -o)))
				xf.append(Transform3D(Basis(Vector3.UP, PI / 2), c + Vector3(o, 0.12, a)))
				xf.append(Transform3D(Basis(Vector3.UP, -PI / 2), c + Vector3(-o, 0.12, a)))
	for t in xf:
		lamp_positions.append(t.origin + t.basis * Vector3(0, 0, 1.2))
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.11
	pole.height = 6.0
	pole.radial_segments = 8
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 3.0, 0)))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.08, 0.08, 1.4)
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0, 5.95, 0.65)))
	var housing := BoxMesh.new()
	housing.size = Vector3(0.35, 0.14, 0.7)
	st.append_from(housing, 0, Transform3D(Basis(), Vector3(0, 5.9, 1.25)))
	st.set_material(U.mat(Color(0.22, 0.23, 0.24), 0.5, 0.6))
	st.commit(mesh)
	st.clear()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulb := BoxMesh.new()
	bulb.size = Vector3(0.28, 0.05, 0.55)
	st.append_from(bulb, 0, Transform3D(Basis(), Vector3(0, 5.81, 1.25)))
	st.set_material(lamp_mat)
	st.commit(mesh)
	var mmi := _multimesh(world, mesh, xf)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_checkpoint() -> void:
	checkpoint = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.5
	cm.bottom_radius = 2.5
	cm.height = 2.0
	cm.cap_top = false
	cm.cap_bottom = false
	checkpoint.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 0.05, 0.05, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	checkpoint.material_override = m
	checkpoint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	checkpoint.visible = false
	add_child(checkpoint)

func _set_checkpoint(p: Vector3, radius: float = 2.5) -> void:
	job_target = p
	checkpoint.visible = true
	checkpoint.global_position = p + Vector3(0, 1.0, 0)
	(checkpoint.mesh as CylinderMesh).top_radius = radius
	(checkpoint.mesh as CylinderMesh).bottom_radius = radius

# ---------------- spawning ----------------
func _random_color() -> Color:
	var cols := [Color(0.8, 0.1, 0.1), Color(0.1, 0.2, 0.6), Color(0.9, 0.9, 0.9), Color(0.1, 0.1, 0.1), Color(0.5, 0.5, 0.55), Color(0.15, 0.45, 0.2), Color(0.85, 0.75, 0.2), Color(0.45, 0.2, 0.1)]
	return cols[rng.randi() % cols.size()]

func _spawn_traffic(count: int) -> void:
	var ids := ["lastochka", "lastochka", "buhanka", "comfort", "biznes", "comfort"]
	var used := {}
	for k in count:
		var n := Vector2i(rng.randi_range(0, N), rng.randi_range(0, N))
		var ds := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var d: Vector2i = ds[rng.randi() % 4]
		var nn: Vector2i = n + d
		if nn.x < 0 or nn.x > N or nn.y < 0 or nn.y > N:
			d = -d
		var key := "%s_%s" % [n, d]
		if used.has(key):
			continue
		used[key] = true
		var car := Car.new()
		car.main = self
		car.setup(ids[rng.randi() % ids.size()], _random_color())
		add_child(car)
		car.ai_start(n, d)
		cars.append(car)

func _spawn_peds(count: int) -> void:
	for k in count:
		var i := rng.randi_range(0, N - 1)
		var j := rng.randi_range(0, N - 1)
		var p := Ped.new()
		add_child(p)
		p.setup(self, block_center(i, j), rng.randf() < 0.5, rng)

func _give_car(id: String, col: Color, pos: Vector3, yaw: float):
	var car := Car.new()
	car.main = self
	car.setup(id, col)
	car.owned = true
	add_child(car)
	car.global_position = Vector3(pos.x, 0, pos.z)
	car.rotation.y = yaw
	cars.append(car)
	my_cars.append(car)
	return car

# ---------------- input ----------------
func _input(e: InputEvent) -> void:
	if not started or hud.dialog_open:
		cam_idx = -1
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if cam_idx == -1 and not hud.joystick.get_global_rect().has_point(e.position) and not hud.point_on_button(e.position):
				cam_idx = e.index
		elif e.index == cam_idx:
			cam_idx = -1
	elif e is InputEventScreenDrag and e.index == cam_idx:
		cam.drag(e.relative)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu") and started:
		open_menu()

# ---------------- main loop ----------------
func _process(dt: float) -> void:
	_update_daylight()
	if not started:
		hud.update_stats(money, health, hunger, game_minutes, current_car, "")
		return
	game_minutes += dt
	if god_mode:
		hunger = 100.0
		health = 100.0
	hunger = max(0.0, hunger - dt * 0.08)
	if hunger <= 0.0:
		health = max(0.0, health - dt * 0.6)
	lamp_t -= dt
	if lamp_t <= 0.0:
		lamp_t = 0.5
		_update_lamp_lights()
	if current_car:
		current_car.set_lights(is_night)
	if health <= 0.0:
		_die()
	if Input.is_action_just_pressed("enter") and not hud.dialog_open and not hud.typing:
		_toggle_car()
	_update_places()
	_update_job(dt)
	if passenger and is_instance_valid(passenger):
		passenger.animate(dt, 0.0)
	for k in places:
		var arrow := get_node_or_null("arrow_" + k)
		if arrow:
			arrow.position.y = places[k]["pos"].y + 1.6 + sin(Time.get_ticks_msec() / 300.0) * 0.15
			arrow.rotation.y += dt * 2.0
	checkpoint.rotation.y += dt
	hud.update_stats(money, health, hunger, game_minutes, current_car, _job_text())
	save_t += dt
	if save_t > 20.0:
		save_t = 0.0
		save_game()

func _job_text() -> String:
	match job:
		"taxi":
			return "Работа: Таксист\n" + ("Везите пассажира к красной метке" if job_state == 1 else "Заберите пассажира (красная метка)")
		"loader":
			return "Работа: Грузчик\n" + ("Отнесите ящик в грузовик" if carrying else "Возьмите ящик со склада")
	return ""

func _toggle_car() -> void:
	if current_car:
		_exit_car()
		return
	if carrying:
		hud.chat("Сначала отнесите ящик.", "ff6666")
		return
	var best = null
	var bd := 3.8
	for c in cars:
		var d: float = c.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = c
	if best == null:
		return
	if best.ai:
		hud.chat("Это чужая машина. Купите свою в автосалоне.", "ff6666")
		return
	if not best.owned:
		return
	current_car = best
	best.driver = true
	player.visible = false
	player.collision_layer = 0
	player.process_mode = Node.PROCESS_MODE_DISABLED
	hud.chat("Вы сели в «%s»." % best.display_name(), "cccccc")

func _exit_car() -> void:
	var car = current_car
	if car == null:
		return
	if abs(car.speed) > 4.0:
		hud.chat("Остановитесь, чтобы выйти.", "ff6666")
		return
	car.driver = false
	car.speed = 0.0
	car.set_lights(false)
	var space := get_world_3d().direct_space_state
	var base: Vector3 = car.global_position + Vector3(0, 1.0, 0)
	var dirs := [-car.global_transform.basis.x, car.global_transform.basis.x, car.global_transform.basis.z * 1.6, -car.global_transform.basis.z * 1.6]
	var out: Vector3 = base + dirs[0] * 1.8
	for d in dirs:
		var to: Vector3 = base + d * 1.8
		var q := PhysicsRayQueryParameters3D.create(base, to + d * 0.4, 1 | 2, [car.get_rid()])
		if space.intersect_ray(q).is_empty():
			out = to
			break
	player.global_position = Vector3(out.x, 0.1, out.z)
	player.velocity = Vector3.ZERO
	player.visible = true
	player.collision_layer = 4
	player.process_mode = Node.PROCESS_MODE_INHERIT
	current_car = null

func _die() -> void:
	if current_car:
		current_car.driver = false
		current_car.speed = 0.0
		current_car = null
		player.visible = true
		player.collision_layer = 4
		player.process_mode = Node.PROCESS_MODE_INHERIT
	var fee := int(money * 0.1)
	money -= fee
	health = 100.0
	hunger = 40.0
	player.global_position = hospital_point
	hud.chat("Вы потеряли сознание и очнулись в больнице. Лечение: $%d" % fee, "ff6666")

# ---------------- places / dialogs ----------------
func _update_places() -> void:
	near_place = ""
	var hint := ""
	if current_car == null:
		for k in places:
			if player.global_position.distance_to(places[k]["pos"]) < 2.2:
				near_place = k
				hint = "Нажмите ДЕЙСТВ. (E) — " + places[k]["title"]
				break
		if hint == "":
			for c in my_cars:
				if c.global_position.distance_to(player.global_position) < 3.8:
					hint = "Нажмите СЕСТЬ (F), чтобы сесть в «%s»" % c.display_name()
					break
	hud.set_hint(hint)
	if near_place != "" and Input.is_action_just_pressed("action") and not hud.dialog_open:
		_open_place(near_place)

const CAFE_MENU := [["Чай", 10, 10.0], ["Шаурма", 50, 40.0], ["Пельмени", 80, 70.0], ["Комплексный обед", 140, 100.0]]

func _open_place(k: String) -> void:
	if k == "jobcenter":
		hud.show_dialog("Центр занятости", ["Таксист  (нужна своя машина, $100–500 за поездку)", "Грузчик на складе  ($45 за ящик)", "Уволиться с работы"], _on_jobcenter)
	elif k == "cafe":
		var items := []
		for m in CAFE_MENU:
			items.append("%s — $%d  (+%d сытости)" % [m[0], m[1], int(m[2])])
		hud.show_dialog("Кафе «Пельменная»", items, _on_cafe)
	elif k == "hospital":
		hud.show_dialog("Больница", ["Вылечиться — $200"], _on_hospital)
	elif k == "dealer":
		var items2 := []
		for id in Car.MODELS.keys():
			var md: Dictionary = Car.MODELS[id]
			items2.append("%s — $%s  (макс. %d км/ч)" % [md["name"], hud._fmt(md["price"]), int(md["max"] * 3.6)])
		hud.show_dialog("Автосалон", items2, _on_dealer)
	elif k == "warehouse":
		hud.show_dialog("Склад", ["Начать работу грузчиком", "Уволиться"], _on_warehouse)

func _on_jobcenter(i: int) -> void:
	_set_job(["taxi", "loader", ""][i])

func _on_warehouse(i: int) -> void:
	_set_job("loader" if i == 0 else "")

func _on_cafe(i: int) -> void:
	var m: Array = CAFE_MENU[i]
	if money < m[1]:
		hud.chat("Недостаточно денег.", "ff6666")
		return
	money -= m[1]
	hunger = min(100.0, hunger + m[2])
	hud.chat("Вы съели: %s." % m[0], "99ff99")

func _on_hospital(_i: int) -> void:
	if health >= 99.0:
		hud.chat("Вы здоровы.", "cccccc")
	elif money < 200:
		hud.chat("Недостаточно денег.", "ff6666")
	else:
		money -= 200
		health = 100.0
		hud.chat("Вас вылечили.", "99ff99")

func _on_dealer(i: int) -> void:
	_buy_car(Car.MODELS.keys()[i])

func _buy_car(id: String) -> void:
	var md: Dictionary = Car.MODELS[id]
	if my_cars.size() >= 5:
		hud.chat("У вас уже 5 машин — это максимум.", "ff6666")
		return
	if money < md["price"]:
		hud.chat("Недостаточно денег. Нужно $%s." % hud._fmt(md["price"]), "ff6666")
		return
	money -= md["price"]
	var slot := dealer_center + Vector3(-15 + (my_cars.size() % 4) * 10, 0, 14)
	for c in cars:
		if c.global_position.distance_to(slot) < 3.0:
			slot += Vector3(0, 0, 6)
	_give_car(id, _random_color(), slot, PI)
	hud.notify("Покупка: %s" % md["name"])
	hud.chat("Поздравляем с покупкой «%s»! Машина стоит у автосалона." % md["name"], "99ff99")
	save_game()

func _set_job(j: String) -> void:
	if carrying:
		carrying = false
		player.set_carrying(false)
	job = j
	job_state = 0
	checkpoint.visible = false
	_clear_passenger()
	match j:
		"taxi":
			hud.chat("Вы устроились таксистом. Сядьте в свою машину и забирайте пассажиров.", "ffcc33")
			_new_taxi_order()
		"loader":
			hud.chat("Вы устроились грузчиком. Носите ящики со склада в грузовик.", "ffcc33")
			_set_checkpoint(warehouse_a(), 1.5)
		_:
			hud.chat("Вы уволились с работы.", "cccccc")

func _road_point(far_from: Vector3, min_dist: float) -> Vector3:
	for attempt in 40:
		var n := Vector2i(rng.randi_range(0, N), rng.randi_range(0, N))
		var ds := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var d: Vector2i = ds[rng.randi() % 4]
		var nn: Vector2i = n + d
		if nn.x < 0 or nn.x > N or nn.y < 0 or nn.y > N:
			continue
		var right := Vector3(-d.y, 0, d.x)
		var p := node_pos(n) + Vector3(d.x, 0, d.y) * B * 0.5 + right * 4.0
		if p.distance_to(far_from) >= min_dist:
			return p
	return node_pos(Vector2i(0, 0))

func _new_taxi_order() -> void:
	job_state = 0
	var p := _road_point(player.global_position, 80.0)
	_set_checkpoint(p, 3.0)
	_clear_passenger()
	passenger = Human.new()
	add_child(passenger)
	passenger.build(Human.random_config(rng))
	var right_dir := (p - _nearest_road_center(p))
	right_dir.y = 0
	passenger.global_position = p + right_dir.normalized() * 2.8 + Vector3(0, 0.12, 0)

func _nearest_road_center(p: Vector3) -> Vector3:
	var rx: float = round((p.x + HALF) / B) * B - HALF
	var rz: float = round((p.z + HALF) / B) * B - HALF
	if abs(p.x - rx) < abs(p.z - rz):
		return Vector3(rx, 0, p.z)
	return Vector3(p.x, 0, rz)

func _clear_passenger() -> void:
	if passenger and is_instance_valid(passenger):
		passenger.queue_free()
	passenger = null

func _update_job(_dt: float) -> void:
	match job:
		"taxi":
			if current_car == null:
				return
			var cp: Vector3 = current_car.global_position
			if Vector2(cp.x - job_target.x, cp.z - job_target.z).length() < 6.0 and abs(current_car.speed) < 4.0:
				if job_state == 0:
					_clear_passenger()
					job_state = 1
					job_origin = cp
					var dest := _road_point(cp, 150.0)
					_set_checkpoint(dest, 3.0)
					hud.chat("Пассажир сел. Отвезите его к красной метке.", "ffcc33")
				else:
					var pay := int(100 + job_origin.distance_to(cp) * 1.2)
					money += pay
					hud.notify("+ $%d" % pay)
					hud.chat("Поездка завершена. Вы заработали $%d." % pay, "99ff99")
					_new_taxi_order()
		"loader":
			if current_car != null:
				return
			var pp: Vector3 = player.global_position
			if not carrying and Vector2(pp.x - warehouse_a().x, pp.z - warehouse_a().z).length() < 1.8:
				carrying = true
				player.set_carrying(true)
				_set_checkpoint(warehouse_b(), 1.5)
			elif carrying and Vector2(pp.x - warehouse_b().x, pp.z - warehouse_b().z).length() < 2.0:
				carrying = false
				player.set_carrying(false)
				money += 45
				hud.notify("+ $45")
				_set_checkpoint(warehouse_a(), 1.5)

func open_menu() -> void:
	if not started:
		return
	if hud.dialog_open:
		hud.close_dialog()
		return
	var items := ["Мои машины", "Работа", "Помощь", "Сохранить игру"]
	if is_admin:
		items.append("★ Админ-панель")
	hud.show_dialog("Меню — " + nickname, items, _on_menu)

func _on_menu(i: int) -> void:
	if i == 0:
		_cars_menu()
	elif i == 1:
		var jn := {"": "безработный", "taxi": "таксист", "loader": "грузчик"}
		hud.show_dialog("Работа: " + jn[job], ["Уволиться", "Показать Центр занятости на карте"], _on_job_menu)
	elif i == 2:
		hud.show_message("Помощь", "Джойстик слева — движение. Проведите пальцем по экрану — поворот камеры.\nСЕСТЬ — сесть/выйти из машины. ДЕЙСТВ. — взаимодействие у жёлтых меток.\nЗарабатывайте на работах, покупайте машины в автосалоне, не забывайте есть в кафе.\nИгра сохраняется автоматически.")
	elif i == 3:
		save_game()
		hud.chat("Игра сохранена.", "99ff99")
	else:
		admin_panel()

func _on_job_menu(k: int) -> void:
	if k == 0:
		_set_job("")
	else:
		_set_checkpoint(places["jobcenter"]["pos"], 1.5)
		hud.chat("Центр занятости отмечен красной меткой.", "aaddff")

func _cars_menu() -> void:
	if my_cars.is_empty():
		hud.chat("У вас нет машин.", "ff6666")
		return
	var items := []
	for c in my_cars:
		items.append("«%s» — пригнать ко мне ($100)" % c.display_name())
	hud.show_dialog("Мои машины", items, _on_call_car)

func _on_call_car(i: int) -> void:
	var car = my_cars[i]
	if car == current_car:
		hud.chat("Вы уже в этой машине.", "cccccc")
		return
	if money < 100:
		hud.chat("Недостаточно денег.", "ff6666")
		return
	money -= 100
	var p: Vector3 = player.global_position
	var rc := _nearest_road_center(p)
	var off := p - rc
	off.y = 0
	var side := off.normalized() if off.length() > 0.1 else Vector3.RIGHT
	car.global_position = rc + side * 4.5
	car.speed = 0.0
	car.rotation.y = 0.0 if abs(side.x) > abs(side.z) else PI / 2
	hud.chat("Машина подана к ближайшей дороге.", "99ff99")

# ---------------- chat & admin ----------------
const TP_PLACES := {
	"площадь": ["Площадь (спавн)", "spawn"], "работа": ["Центр занятости", "jobcenter"], "кафе": ["Кафе", "cafe"],
	"больница": ["Больница", "hospital"], "автосалон": ["Автосалон", "dealer"], "склад": ["Склад", "warehouse"],
}

func on_chat(text: String) -> void:
	if not text.begins_with("/"):
		hud.chat("%s[0]: %s" % [nickname, text], "ffffff")
		return
	var parts := text.substr(1).split(" ", false)
	if parts.is_empty():
		return
	var cmd := parts[0].to_lower()
	var arg := " ".join(parts.slice(1)) if parts.size() > 1 else ""
	match cmd:
		"help":
			hud.chat("Команды: /help, /time, /alogin [пароль]. Админам: /ahelp", "aaddff")
			return
		"alogin":
			if arg == ADMIN_PASSWORD:
				is_admin = true
				hud.chat("[A] Вы вошли как администратор. Меню → ★ Админ-панель, или /ahelp", "ff5555")
				save_game()
			else:
				hud.chat("Неверный пароль.", "ff6666")
			return
	if cmd == "time" and (arg == "" or not is_admin):
		hud.chat("Сейчас %02d:%02d" % [int(game_minutes / 60.0) % 24, int(game_minutes) % 60], "aaddff")
		return
	if not is_admin:
		hud.chat("Неизвестная команда. /help", "ff6666")
		return
	match cmd:
		"ahelp":
			hud.chat("[A] /money N, /setmoney N, /tp место|x z, /map, /hp, /time H, /veh модель, /god, /admin", "ff8888")
			hud.chat("[A] места: " + ", ".join(TP_PLACES.keys()) + "; модели: " + ", ".join(Car.MODELS.keys()), "ff8888")
		"money":
			_admin_money(int(arg))
		"setmoney":
			money = max(0, int(arg))
			hud.chat("[A] Баланс установлен: $%s" % hud._fmt(money), "ff8888")
		"tp":
			var xy := arg.split(" ", false)
			if xy.size() == 2 and xy[0].is_valid_float():
				teleport(Vector3(float(xy[0]), 0, float(xy[1])))
			elif TP_PLACES.has(arg.to_lower()):
				_tp_place(TP_PLACES[arg.to_lower()][1])
			else:
				hud.chat("[A] Места: " + ", ".join(TP_PLACES.keys()), "ff8888")
		"map":
			hud.show_map("Нажмите на карту, чтобы телепортироваться", teleport)
		"hp":
			health = 100.0
			hunger = 100.0
			hud.chat("[A] Здоровье и сытость восстановлены.", "ff8888")
		"time":
			set_hour(int(arg))
		"veh":
			_admin_spawn_car(arg if Car.MODELS.has(arg) else "molniya")
		"god":
			god_mode = not god_mode
			hud.chat("[A] Режим бога: " + ("ВКЛ" if god_mode else "ВЫКЛ"), "ff8888")
		"admin":
			admin_panel()
		_:
			hud.chat("Неизвестная команда. /ahelp", "ff6666")

func admin_panel() -> void:
	if not is_admin:
		return
	hud.show_dialog("★ Админ-панель", [
		"Выдать $10 000", "Выдать $100 000", "Выдать $1 000 000", "Выдать свою сумму…",
		"Телепорт по карте", "Телепорт к месту…", "Время суток…", "Вылечить и накормить",
		"Создать машину…", "Режим бога: " + ("ВКЛ" if god_mode else "ВЫКЛ"), "Выйти из режима админа"], _on_admin)

func _on_admin(i: int) -> void:
	if i <= 2:
		_admin_money([10000, 100000, 1000000][i])
	elif i == 3:
		hud.show_input("Выдать деньги", "Сумма, например 250000", _admin_money_text)
	elif i == 4:
		hud.show_map("Нажмите на карту, чтобы телепортироваться", teleport)
	elif i == 5:
		var items := []
		for k in TP_PLACES:
			items.append(TP_PLACES[k][0])
		hud.show_dialog("Телепорт к месту", items, _admin_tp_pick)
	elif i == 6:
		hud.show_dialog("Время суток", ["Утро 07:00", "День 13:00", "Вечер 19:00", "Ночь 23:00"], _admin_time_pick)
	elif i == 7:
		health = 100.0
		hunger = 100.0
		hud.chat("[A] Здоровье и сытость восстановлены.", "ff8888")
	elif i == 8:
		var names := []
		for id in Car.MODELS.keys():
			names.append(Car.MODELS[id]["name"])
		hud.show_dialog("Создать машину", names, _admin_car_pick)
	elif i == 9:
		god_mode = not god_mode
		hud.chat("[A] Режим бога: " + ("ВКЛ" if god_mode else "ВЫКЛ"), "ff8888")
	else:
		is_admin = false
		god_mode = false
		hud.chat("Вы вышли из режима администратора.", "cccccc")
		save_game()

func _admin_money_text(t: String) -> void:
	_admin_money(int(t.replace(" ", "")))

func _admin_tp_pick(k: int) -> void:
	_tp_place(TP_PLACES[TP_PLACES.keys()[k]][1])

func _admin_time_pick(k: int) -> void:
	set_hour([7, 13, 19, 23][k])

func _admin_car_pick(k: int) -> void:
	_admin_spawn_car(Car.MODELS.keys()[k])

func set_hour(h: int) -> void:
	game_minutes = float(clamp(h, 0, 23)) * 60.0 + floor(game_minutes / 1440.0) * 1440.0
	hud.chat("[A] Время: %02d:00" % clamp(h, 0, 23), "ff8888")

func _admin_money(n: int) -> void:
	if n <= 0:
		hud.chat("[A] Неверная сумма.", "ff6666")
		return
	money += n
	hud.notify("+ $" + hud._fmt(n))
	hud.chat("[A] Выдано $%s. Баланс: $%s" % [hud._fmt(n), hud._fmt(money)], "ff8888")

func _tp_place(key: String) -> void:
	if key == "spawn":
		teleport(spawn_point)
	else:
		teleport(places[key]["pos"] + Vector3(0, 0, 2.5))

func _admin_spawn_car(id: String) -> void:
	if my_cars.size() >= 8:
		hud.chat("[A] Максимум 8 личных машин.", "ff6666")
		return
	var p: Vector3 = player.global_position if current_car == null else current_car.global_position
	var rc := _nearest_road_center(p)
	var off := p - rc
	off.y = 0
	var side := off.normalized() if off.length() > 0.1 else Vector3.RIGHT
	var car = _give_car(id, _random_color(), rc + side * 4.5, 0.0 if abs(side.x) > abs(side.z) else PI / 2)
	hud.chat("[A] Создана машина «%s» на ближайшей дороге." % car.display_name(), "ff8888")
	save_game()

func _spot_free(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	q.shape = cap
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
	q.collision_mask = 1 | 2
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func teleport(p: Vector3) -> void:
	p.x = clamp(p.x, -HALF - 50.0, HALF + 50.0)
	p.z = clamp(p.z, -HALF - 50.0, HALF + 50.0)
	if current_car:
		var rc := _nearest_road_center(p)
		var dirv := Vector3(0, 0, 1) if abs(rc.x - p.x) < 0.01 else Vector3(1, 0, 0)
		current_car.global_position = rc + dirv.cross(Vector3.UP) * 3.5
		current_car.rotation.y = atan2(-dirv.x, -dirv.z)
		current_car.speed = 0.0
	else:
		var tgt := Vector3(p.x, 0.15, p.z)
		if not _spot_free(tgt):
			var rc2 := _nearest_road_center(p)
			tgt = Vector3(rc2.x, 0.15, rc2.z)
		player.global_position = tgt
		player.velocity = Vector3.ZERO
	cam.global_position = (current_car.global_position if current_car else player.global_position)
	hud.chat("[A] Телепорт: %d, %d" % [int(p.x), int(p.z)], "ff8888")

# ---------------- save / load ----------------
func save_game() -> void:
	var cl := []
	for c in my_cars:
		cl.append({"id": c.model_id, "col": c.color.to_html(), "x": c.global_position.x, "z": c.global_position.z, "yaw": c.rotation.y})
	var pp: Vector3 = (current_car.global_position - current_car.global_transform.basis.x * 2.2) if current_car else player.global_position
	var data := {"nick": nickname, "money": money, "hunger": hunger, "health": health, "job": job, "time": game_minutes, "admin": is_admin, "px": pp.x, "pz": pp.z, "cars": cl}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func _load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	money = int(data.get("money", 5000))
	hunger = float(data.get("hunger", 100.0))
	health = max(30.0, float(data.get("health", 100.0)))
	game_minutes = float(data.get("time", 540.0))
	is_admin = bool(data.get("admin", false))
	player.global_position = Vector3(float(data.get("px", spawn_point.x)), 0.3, float(data.get("pz", spawn_point.z)))
	for c in data.get("cars", []):
		if typeof(c) == TYPE_DICTIONARY and Car.MODELS.has(c.get("id", "")):
			_give_car(c["id"], Color.html(c.get("col", "ffffff")), Vector3(float(c.get("x", 0)), 0, float(c.get("z", 0))), float(c.get("yaw", 0)))
	var j: String = data.get("job", "")
	if j != "":
		_set_job.call_deferred(j)
	return data

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if started:
			save_game()
