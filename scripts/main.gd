extends Node3D

const U = preload("res://scripts/util.gd")
const Car = preload("res://scripts/car.gd")
const Player = preload("res://scripts/player.gd")
const Cam = preload("res://scripts/cam.gd")
const Hud = preload("res://scripts/hud.gd")
const Ped = preload("res://scripts/ped.gd")

const N := 6
const B := 70.0
const R := 14.0
const HALF := N * B / 2.0
const SAVE_PATH := "user://save.json"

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

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var lamp_mat: StandardMaterial3D
var rng := RandomNumberGenerator.new()

func node_pos(n: Vector2i) -> Vector3:
	return Vector3(-HALF + n.x * B, 0, -HALF + n.y * B)

func block_center(i: int, j: int) -> Vector3:
	return Vector3(-HALF + (i + 0.5) * B, 0, -HALF + (j + 0.5) * B)

func obstacles() -> Array:
	var arr := cars.duplicate()
	if current_car == null:
		arr.append(player)
	return arr

func get_move_input() -> Vector2:
	if not started or hud.dialog_open:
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
	if "--autotest" in OS.get_cmdline_user_args():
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
	sky_mat.sky_top_color = Color(0.3, 0.5, 0.8)
	sky_mat.sky_horizon_color = Color(0.62, 0.7, 0.8)
	sky_mat.ground_horizon_color = Color(0.6, 0.65, 0.7)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.75, 0.8)
	env.fog_density = 0.003
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	lamp_mat = U.glow(Color(1.0, 0.85, 0.5), 0.0)

func _update_daylight() -> void:
	var t := fmod(game_minutes, 1440.0) / 60.0
	var e := sin((t - 6.0) / 12.0 * PI)
	var ang := (t - 6.0) / 12.0 * PI
	sun.rotation = Vector3(-max(ang, 0.15) if e > 0 else -0.6, 0.6, 0)
	sun.light_energy = clamp(e * 1.4, 0.0, 0.85)
	sun.visible = e > 0.02
	var day: float = clamp(e * 2.0 + 0.2, 0.0, 1.0)
	sky_mat.energy_multiplier = lerp(0.06, 1.0, day)
	env.ambient_light_energy = lerp(0.12, 0.55, day)
	env.fog_light_color = Color(0.7, 0.75, 0.8) * lerp(0.1, 1.0, day)
	lamp_mat.emission_energy_multiplier = 3.0 if day < 0.35 else 0.0

# ---------------- city ----------------
func _window_mat(wall: Color) -> StandardMaterial3D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	img.fill(wall)
	for y in range(9, 25):
		for x in range(8, 24):
			img.set_pixel(x, y, Color(0.22, 0.28, 0.35))
	for x in range(6, 26):
		img.set_pixel(x, 25, wall.darkened(0.3))
		img.set_pixel(x, 26, wall.darkened(0.3))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
	m.roughness = 0.95
	return m

func _build_city() -> void:
	var world := Node3D.new()
	world.name = "City"
	add_child(world)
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
	grass.material_override = U.mat(Color(0.32, 0.42, 0.24))
	ground.add_child(grass)
	var asphalt := MeshInstance3D.new()
	var ap := PlaneMesh.new()
	ap.size = Vector2(N * B + R, N * B + R)
	asphalt.mesh = ap
	asphalt.position.y = 0.01
	asphalt.material_override = U.mat(Color(0.2, 0.2, 0.22))
	ground.add_child(asphalt)
	world.add_child(ground)
	# borders
	var lim := HALF + 60.0
	for s in [-1, 1]:
		_wall(world, Vector3(s * lim, 5, 0), Vector3(2, 10, lim * 2))
		_wall(world, Vector3(0, 5, s * lim), Vector3(lim * 2, 10, 2))

	var walls := []
	for c in [Color(0.78, 0.76, 0.72), Color(0.85, 0.82, 0.7), Color(0.7, 0.72, 0.75), Color(0.82, 0.68, 0.58), Color(0.65, 0.7, 0.68), Color(0.9, 0.88, 0.85)]:
		walls.append(_window_mat(c))
	var roof_mat := U.mat(Color(0.25, 0.25, 0.27))
	var slab_mat := U.mat(Color(0.42, 0.42, 0.41))
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(B - R, 0.06, B - R)

	var special := {
		Vector2i(2, 2): "square", Vector2i(3, 2): "jobcenter", Vector2i(2, 3): "cafe",
		Vector2i(3, 3): "hospital", Vector2i(4, 4): "dealer", Vector2i(1, 4): "warehouse",
	}
	for pk in [Vector2i(0, 1), Vector2i(5, 0), Vector2i(4, 1), Vector2i(1, 2), Vector2i(5, 3), Vector2i(0, 5), Vector2i(3, 5)]:
		parks[pk] = true
	parks[Vector2i(2, 2)] = true

	var tree_xf := []
	for i in N:
		for j in N:
			var c := block_center(i, j)
			var slab := MeshInstance3D.new()
			slab.mesh = slab_mesh
			slab.material_override = slab_mat
			slab.position = c + Vector3(0, 0.03, 0)
			world.add_child(slab)
			var key := Vector2i(i, j)
			if special.has(key):
				_build_special(world, special[key], c, walls, roof_mat, tree_xf)
			elif parks.has(key):
				var g := U.box(Vector3(B - R - 8, 0.05, B - R - 8), Color(0.3, 0.5, 0.25), c + Vector3(0, 0.07, 0), world)
				g.name = "park"
				for t in 14:
					tree_xf.append(c + Vector3(rng.randf_range(-22, 22), 0, rng.randf_range(-22, 22)))
			else:
				for lx in [-1, 1]:
					for lz in [-1, 1]:
						if rng.randf() < 0.12:
							for t in 3:
								tree_xf.append(c + Vector3(lx * 13 + rng.randf_range(-6, 6), 0, lz * 13 + rng.randf_range(-6, 6)))
							continue
						var w := float(rng.randi_range(5, 7) * 3)
						var d := float(rng.randi_range(4, 6) * 3)
						var floors: int = [5, 5, 9, 9, 12, 3, 5][rng.randi() % 7]
						var h := floors * 3.0
						var pos := c + Vector3(lx * 13.5, h / 2.0, lz * 13.5)
						U.static_box(world, Vector3(w, h, d), pos, walls[rng.randi() % walls.size()])
						U.box(Vector3(w + 0.4, 0.4, d + 0.4), Color.BLACK, Vector3(pos.x, h + 0.2, pos.z), world).material_override = roof_mat
			# sidewalk trees along the block edge
			for k in 4:
				var o := (B - R) / 2.0 - 1.0
				var along := rng.randf_range(-20, 20)
				var p: Vector3 = [Vector3(along, 0, -o), Vector3(along, 0, o), Vector3(-o, 0, along), Vector3(o, 0, along)][k]
				if not special.has(key):
					tree_xf.append(c + p)
	# trees outside city
	for t in 120:
		var a := rng.randf() * TAU
		var r := rng.randf_range(HALF + 18, HALF + 55)
		tree_xf.append(Vector3(cos(a) * r, 0, sin(a) * r))
	_make_trees(world, tree_xf)
	_make_road_marks(world)
	_make_lamps(world)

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
	places[key] = {"pos": pos, "title": title, "color": col}
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 0.1
	mi.mesh = cm
	mi.material_override = U.glow(col, 1.5)
	mi.position = pos + Vector3(0, 0.1, 0)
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

func _build_special(world: Node, kind: String, c: Vector3, walls: Array, roof_mat: Material, tree_xf: Array) -> void:
	var front := c + Vector3(0, 0, 25)
	match kind:
		"square":
			U.box(Vector3(B - R - 8, 0.05, B - R - 8), Color(0.5, 0.48, 0.46), c + Vector3(0, 0.07, 0), world)
			var f := StaticBody3D.new()
			f.position = c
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
			cm.bottom_radius = 5.0
			cm.height = 0.8
			base.mesh = cm
			base.material_override = U.mat(Color(0.6, 0.58, 0.55))
			base.position.y = 0.4
			f.add_child(base)
			var water := MeshInstance3D.new()
			var wm := CylinderMesh.new()
			wm.top_radius = 4.6
			wm.bottom_radius = 4.6
			wm.height = 0.1
			water.mesh = wm
			water.material_override = U.mat(Color(0.25, 0.5, 0.75), 0.1)
			water.position.y = 0.82
			f.add_child(water)
			var col := MeshInstance3D.new()
			var cm2 := CylinderMesh.new()
			cm2.top_radius = 0.4
			cm2.bottom_radius = 0.7
			cm2.height = 4.0
			col.mesh = cm2
			col.material_override = U.mat(Color(0.7, 0.68, 0.62))
			col.position.y = 2.0
			f.add_child(col)
			world.add_child(f)
			_sign(world, "ЗАРЕЧНЫЙ", c + Vector3(0, 5.2, 0), Color(1, 1, 1))
			for k in 10:
				var a := k / 10.0 * TAU
				tree_xf.append(c + Vector3(cos(a) * 20, 0, sin(a) * 20))
			spawn_point = c + Vector3(0, 0.2, 14)
		"jobcenter", "cafe", "hospital":
			var col: Color = {"jobcenter": Color(0.75, 0.78, 0.85), "cafe": Color(0.85, 0.65, 0.5), "hospital": Color(0.92, 0.92, 0.9)}[kind]
			var h: float = {"jobcenter": 12.0, "cafe": 6.0, "hospital": 15.0}[kind]
			var size := Vector3(40, h, 34)
			var pos := c + Vector3(0, h / 2.0, -3)
			U.static_box(world, size, pos, _window_mat(col))
			U.box(Vector3(41, 0.4, 35), Color.BLACK, Vector3(pos.x, h + 0.2, pos.z), world).material_override = roof_mat
			var title: String = {"jobcenter": "ЦЕНТР ЗАНЯТОСТИ", "cafe": "КАФЕ «ПЕЛЬМЕННАЯ»", "hospital": "БОЛЬНИЦА"}[kind]
			var sc: Color = {"jobcenter": Color(0.4, 0.8, 1), "cafe": Color(1, 0.6, 0.2), "hospital": Color(1, 0.3, 0.3)}[kind]
			_sign(world, title, Vector3(c.x, h - 2.0, c.z + 14.05), sc)
			U.box(Vector3(4, 3.2, 0.2), Color(0.3, 0.2, 0.12), Vector3(c.x, 1.6, c.z + 14.05), world)
			if kind == "hospital":
				hospital_point = front + Vector3(0, 0.2, -2)
				U.box(Vector3(3, 0.8, 0.1), Color.WHITE, Vector3(c.x + 8, h - 2, c.z + 14.1), world).material_override = U.glow(Color(1, 0.1, 0.1), 1.5)
				U.box(Vector3(0.8, 3, 0.1), Color.WHITE, Vector3(c.x + 8, h - 2, c.z + 14.1), world).material_override = U.glow(Color(1, 0.1, 0.1), 1.5)
			var names := {"jobcenter": "Центр занятости", "cafe": "Кафе", "hospital": "Больница"}
			var pc := {"jobcenter": Color(1, 0.85, 0.1), "cafe": Color(1, 0.5, 0.1), "hospital": Color(1, 0.2, 0.2)}
			_place(kind, names[kind], front + Vector3(0, 0, -6), pc[kind])
		"dealer":
			dealer_center = c
			var pos := c + Vector3(0, 4, -15)
			U.static_box(world, Vector3(40, 8, 20), pos, U.mat(Color(0.4, 0.6, 0.75), 0.1, 0.4))
			U.box(Vector3(41, 0.5, 21), Color.BLACK, Vector3(pos.x, 8.25, pos.z), world).material_override = roof_mat
			_sign(world, "АВТОСАЛОН", Vector3(c.x, 6.5, c.z - 4.9), Color(1, 1, 0.4))
			U.box(Vector3(B - R - 4, 0.05, 30), Color(0.3, 0.3, 0.32), c + Vector3(0, 0.07, 10), world)
			var ids := ["lastochka", "comfort", "biznes", "molniya"]
			var cols := [Color(0.8, 0.2, 0.2), Color(0.2, 0.3, 0.7), Color(0.1, 0.1, 0.1), Color(0.95, 0.75, 0.1)]
			for k in ids.size():
				var show := Car.new()
				show.setup(ids[k], cols[k])
				show.set_physics_process(false)
				add_child(show)
				show.global_position = c + Vector3(-15 + k * 10, 0, 0)
				show.rotation.y = PI * 0.85
			_place("dealer", "Автосалон", front + Vector3(0, 0, -2), Color(0.3, 1, 0.4))
		"warehouse":
			var pos := c + Vector3(0, 5, -14)
			U.static_box(world, Vector3(44, 10, 22), pos, U.mat(Color(0.5, 0.42, 0.35)))
			_sign(world, "СКЛАД", Vector3(c.x, 8, c.z - 2.9), Color(1, 0.9, 0.6))
			U.box(Vector3(B - R - 4, 0.05, 30), Color(0.38, 0.36, 0.33), c + Vector3(0, 0.07, 12), world)
			for k in 6:
				U.box(Vector3(0.9, 0.9, 0.9), Color(0.6, 0.45, 0.25), c + Vector3(6 + (k % 3) * 1.0, 0.45 + float(k / 3) * 0.9, 0), world)
			# truck
			var truck := Node3D.new()
			truck.position = c + Vector3(-12, 0, 20)
			world.add_child(truck)
			U.static_box(truck, Vector3(2.6, 3.2, 7), Vector3(0, 2.0, 0), U.mat(Color(0.85, 0.85, 0.85)))
			U.static_box(truck, Vector3(2.5, 2.4, 2.2), Vector3(0, 1.6, 4.8), U.mat(Color(0.2, 0.4, 0.7)))
			places["wh_a"] = {"pos": c + Vector3(7, 0, 2.5), "title": "", "color": Color(0.8, 0.6, 0.3)}
			places["wh_b"] = {"pos": c + Vector3(-12, 0, 15.5), "title": "", "color": Color(0.8, 0.6, 0.3)}
			places.erase("wh_a")
			places.erase("wh_b")
			job_origin = c
			_place("warehouse", "Склад (грузчик)", c + Vector3(0, 0, 25), Color(0.8, 0.6, 0.3))

func warehouse_a() -> Vector3:
	return block_center(1, 4) + Vector3(7, 0, 2.5)

func warehouse_b() -> Vector3:
	return block_center(1, 4) + Vector3(-12, 0, 15.5)

func _make_trees(world: Node, xf: Array) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.15
	trunk.bottom_radius = 0.22
	trunk.height = 2.4
	trunk.radial_segments = 6
	trunk.material = U.mat(Color(0.35, 0.25, 0.15))
	var crown := SphereMesh.new()
	crown.radius = 1.6
	crown.height = 3.2
	crown.radial_segments = 8
	crown.rings = 4
	crown.material = U.mat(Color(0.2, 0.42, 0.18))
	for pair in [[trunk, 1.2], [crown, 3.4]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		mm.instance_count = xf.size()
		for i in xf.size():
			var s := 0.8 + fmod(float(i) * 0.37, 0.5)
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), xf[i] + Vector3(0, pair[1] * s, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		world.add_child(mmi)

func _make_road_marks(world: Node) -> void:
	var xf := []
	for k in N + 1:
		var line := -HALF + k * B
		var t := -HALF
		while t < HALF:
			var rel := fposmod(t + HALF, B)
			if rel > R / 2.0 + 1.0 and rel < B - R / 2.0 - 3.0:
				xf.append(Transform3D(Basis(), Vector3(line, 0.03, t + 1.5)))
				xf.append(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(t + 1.5, 0.03, line)))
			t += 6.0
	var dash := BoxMesh.new()
	dash.size = Vector3(0.25, 0.02, 3.0)
	dash.material = U.mat(Color(0.9, 0.9, 0.85))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dash
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	world.add_child(mmi)

func _make_lamps(world: Node) -> void:
	var xf := []
	var o := (B - R) / 2.0 - 0.6
	for i in N:
		for j in N:
			var c := block_center(i, j)
			for a in [-17.0, 17.0]:
				xf.append(c + Vector3(a, 0, o))
				xf.append(c + Vector3(a, 0, -o))
				xf.append(c + Vector3(o, 0, a))
				xf.append(c + Vector3(-o, 0, a))
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.1
	pole.height = 6.0
	pole.radial_segments = 6
	pole.material = U.mat(Color(0.25, 0.25, 0.25))
	var head := BoxMesh.new()
	head.size = Vector3(0.5, 0.2, 0.5)
	head.material = lamp_mat
	for pair in [[pole, 3.0], [head, 6.0]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		mm.instance_count = xf.size()
		for i in xf.size():
			mm.set_instance_transform(i, Transform3D(Basis(), xf[i] + Vector3(0, pair[1], 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(mmi)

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
		p.setup(self, block_center(i, j), rng.randf() < 0.5)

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
	hunger = max(0.0, hunger - dt * 0.08)
	if hunger <= 0.0:
		health = max(0.0, health - dt * 0.6)
	if health <= 0.0:
		_die()
	if Input.is_action_just_pressed("enter") and not hud.dialog_open:
		_toggle_car()
	_update_places()
	_update_job(dt)
	if passenger and is_instance_valid(passenger):
		passenger.rotation.y += 0.0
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
	var h := U.make_human(Color(0.6, 0.2, 0.5), Color(0.2, 0.2, 0.25))
	passenger = h["root"]
	add_child(passenger)
	var right_dir := (p - _nearest_road_center(p))
	right_dir.y = 0
	passenger.global_position = p + right_dir.normalized() * 2.5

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
	hud.show_dialog("Меню — " + nickname, ["Мои машины", "Работа", "Помощь", "Сохранить игру"], _on_menu)

func _on_menu(i: int) -> void:
	if i == 0:
		_cars_menu()
	elif i == 1:
		var jn := {"": "безработный", "taxi": "таксист", "loader": "грузчик"}
		hud.show_dialog("Работа: " + jn[job], ["Уволиться", "Показать Центр занятости на карте"], _on_job_menu)
	elif i == 2:
		hud.show_message("Помощь", "Джойстик слева — движение. Проведите пальцем по экрану — поворот камеры.\nСЕСТЬ — сесть/выйти из машины. ДЕЙСТВ. — взаимодействие у жёлтых меток.\nЗарабатывайте на работах, покупайте машины в автосалоне, не забывайте есть в кафе.\nИгра сохраняется автоматически.")
	else:
		save_game()
		hud.chat("Игра сохранена.", "99ff99")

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

# ---------------- save / load ----------------
func save_game() -> void:
	var cl := []
	for c in my_cars:
		cl.append({"id": c.model_id, "col": c.color.to_html(), "x": c.global_position.x, "z": c.global_position.z, "yaw": c.rotation.y})
	var pp: Vector3 = (current_car.global_position - current_car.global_transform.basis.x * 2.2) if current_car else player.global_position
	var data := {"nick": nickname, "money": money, "hunger": hunger, "health": health, "job": job, "time": game_minutes, "px": pp.x, "pz": pp.z, "cars": cl}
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
