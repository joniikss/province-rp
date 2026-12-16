extends Node3D
## GTA:SA-style procedural human: smooth lofted body parts, joints, face, hair, clothes, walk/run animation.

const MG = preload("res://scripts/meshgen.gd")

static var _meshes := {}
static var _faces := {}
static var _mats := {}

const HIP_Y := 0.9

var hips: Node3D
var chest: Node3D
var head: Node3D
var legs := []   # [{hip, knee}]
var arms := []   # [{sh, el}]
var phase := 0.0
var amt := 0.0
var t := 0.0
var carrying := false
var sitting := false

const SKINS := [Color(0.93, 0.78, 0.66), Color(0.87, 0.7, 0.57), Color(0.76, 0.58, 0.44), Color(0.55, 0.38, 0.27), Color(0.96, 0.84, 0.74)]
const HAIRS := [Color(0.08, 0.06, 0.05), Color(0.25, 0.16, 0.09), Color(0.45, 0.3, 0.15), Color(0.75, 0.6, 0.35), Color(0.5, 0.5, 0.5)]

static func random_config(rng: RandomNumberGenerator) -> Dictionary:
	var female := rng.randf() < 0.4
	var shirts := [Color(0.75, 0.12, 0.12), Color(0.15, 0.25, 0.55), Color(0.92, 0.92, 0.9), Color(0.12, 0.12, 0.14), Color(0.3, 0.45, 0.3), Color(0.55, 0.35, 0.6), Color(0.85, 0.65, 0.2), Color(0.45, 0.45, 0.48)]
	var pants := [Color(0.18, 0.24, 0.4), Color(0.12, 0.12, 0.14), Color(0.35, 0.3, 0.25), Color(0.25, 0.3, 0.45)]
	var styles := ["long", "bun"] if female else ["short", "buzz", "cap", "short", "bald"]
	return {
		"female": female,
		"skin": SKINS[rng.randi() % SKINS.size()],
		"shirt": shirts[rng.randi() % shirts.size()],
		"pants": pants[rng.randi() % pants.size()],
		"shoes": [Color(0.95, 0.95, 0.95), Color(0.1, 0.1, 0.1), Color(0.35, 0.22, 0.12)][rng.randi() % 3],
		"hair": styles[rng.randi() % styles.size()],
		"hair_color": HAIRS[rng.randi() % HAIRS.size()],
		"long_sleeves": rng.randf() < 0.5,
		"build": rng.randf_range(0.93, 1.08),
	}

# ---------------- shared meshes ----------------
static func _mesh(key: String) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var m: ArrayMesh
	match key:
		"pelvis_m":
			m = MG.loft([[-0.09, 0.15, 0.1], [-0.04, 0.17, 0.11], [0.04, 0.175, 0.112], [0.1, 0.168, 0.108]], 18, 2.4)
		"pelvis_f":
			m = MG.loft([[-0.09, 0.16, 0.1], [-0.04, 0.18, 0.115], [0.04, 0.178, 0.115], [0.1, 0.155, 0.1]], 18, 2.3)
		"torso_m":
			m = MG.loft([[0.015, 0.182, 0.12], [0.06, 0.172, 0.112], [0.16, 0.16, 0.103], [0.26, 0.165, 0.108], [0.36, 0.182, 0.115], [0.44, 0.196, 0.115], [0.48, 0.199, 0.112], [0.51, 0.195, 0.106], [0.535, 0.183, 0.098], [0.555, 0.16, 0.088], [0.572, 0.125, 0.075], [0.585, 0.085, 0.064], [0.592, 0.06, 0.058]], 22, 2.3)
		"torso_f":
			m = MG.loft([[0.015, 0.185, 0.122], [0.06, 0.158, 0.103], [0.15, 0.135, 0.092], [0.25, 0.14, 0.1], [0.33, 0.155, 0.125, -0.012], [0.41, 0.16, 0.115], [0.47, 0.166, 0.1], [0.505, 0.162, 0.092], [0.53, 0.148, 0.085], [0.55, 0.12, 0.074], [0.565, 0.085, 0.062], [0.575, 0.058, 0.054]], 22, 2.2)
		"neck":
			m = MG.loft([[0.0, 0.056, 0.058], [0.13, 0.05, 0.052]], 12, 2.0, false, false)
		"head":
			m = MG.loft([[0.0, 0.045, 0.045, -0.005], [0.02, 0.062, 0.072, -0.012], [0.06, 0.078, 0.094, -0.016], [0.1, 0.086, 0.101, -0.01], [0.14, 0.09, 0.104, 0.0], [0.18, 0.088, 0.1, 0.006], [0.21, 0.078, 0.088, 0.01], [0.235, 0.052, 0.062, 0.012], [0.25, 0.012, 0.014, 0.012]], 20, 2.2)
		"nose":
			m = MG.loft([[0.0, 0.016, 0.02], [0.02, 0.014, 0.018], [0.05, 0.007, 0.01]], 8, 2.0)
		"ear":
			m = MG.loft([[0.0, 0.008, 0.02], [0.03, 0.01, 0.024], [0.06, 0.006, 0.014]], 8, 2.0)
		"thigh":
			m = MG.loft([[0.04, 0.084, 0.088], [-0.06, 0.088, 0.092], [-0.2, 0.076, 0.08], [-0.37, 0.056, 0.06], [-0.45, 0.05, 0.054]], 14, 2.0)
		"shin":
			m = MG.loft([[0.03, 0.052, 0.056], [-0.1, 0.056, 0.064, 0.012], [-0.28, 0.043, 0.046], [-0.43, 0.036, 0.04]], 14, 2.0)
		"uparm":
			m = MG.loft([[0.04, 0.056, 0.058], [-0.05, 0.057, 0.057], [-0.16, 0.05, 0.05], [-0.28, 0.041, 0.043], [-0.31, 0.038, 0.04]], 12, 2.0)
		"forearm":
			m = MG.loft([[0.02, 0.04, 0.042], [-0.07, 0.045, 0.044], [-0.21, 0.032, 0.028], [-0.26, 0.029, 0.024]], 12, 2.0)
		"hand":
			m = MG.loft([[0.01, 0.017, 0.03], [-0.04, 0.02, 0.04], [-0.1, 0.017, 0.038], [-0.15, 0.013, 0.026], [-0.175, 0.004, 0.008]], 10, 2.6)
		"shoe":
			var s := MG.loft([[-0.075, 0.045, 0.045], [-0.04, 0.052, 0.052], [0.05, 0.05, 0.042], [0.13, 0.044, 0.034], [0.175, 0.026, 0.022]], 14, 3.0)
			m = MG.merge([s], [Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)])
		"hair_short", "hair_buzz", "hair_long", "hair_bun", "hair_cap":
			m = _hair_mesh(key)
	_meshes[key] = m
	return m

static func _shell(scale: float, from_y: float, t0: float = 0.0, t1: float = TAU, extra_drop: float = 0.0) -> Array:
	var src := [[0.06, 0.078, 0.094, -0.016], [0.1, 0.086, 0.101, -0.01], [0.14, 0.09, 0.104, 0.0], [0.18, 0.088, 0.1, 0.006], [0.21, 0.078, 0.088, 0.01], [0.235, 0.052, 0.062, 0.012], [0.255, 0.015, 0.018, 0.012]]
	var rings := []
	if extra_drop > 0.0:
		rings.append([from_y - extra_drop, 0.1 * scale, 0.11 * scale, 0.02])
	for r in src:
		if r[0] >= from_y:
			rings.append([r[0], r[1] * scale, r[2] * scale, r[3]])
	return rings

static func _hair_mesh(key: String) -> ArrayMesh:
	var parts := []
	var xf := []
	match key:
		"hair_short":
			parts.append(MG.loft(_shell(1.08, 0.17), 20, 2.2, true, true))
			parts.append(MG.loft(_shell(1.07, 0.06), 20, 2.2, false, false, -1.7, 1.7))
		"hair_buzz":
			parts.append(MG.loft(_shell(1.035, 0.165), 20, 2.2))
			parts.append(MG.loft(_shell(1.03, 0.07), 20, 2.2, false, false, -1.6, 1.6))
		"hair_cap":
			parts.append(MG.loft(_shell(1.1, 0.165), 20, 2.2))
			var visor := MG.loft([[-0.005, 0.085, 0.07], [0.005, 0.085, 0.07]], 16, 3.0)
			parts.append(visor)
			xf.append(Transform3D.IDENTITY)
			xf.append(Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.172, -0.115)))
			return MG.merge(parts, xf)
		"hair_long":
			parts.append(MG.loft(_shell(1.09, 0.15), 20, 2.2))
			parts.append(MG.loft([[-0.14, 0.11, 0.09, 0.04], [-0.02, 0.1, 0.1, 0.02], [0.08, 0.098, 0.11, 0.0], [0.16, 0.1, 0.112, 0.006]], 20, 2.2, true, false, -1.9, 1.9))
		"hair_bun":
			parts.append(MG.loft(_shell(1.07, 0.15), 20, 2.2))
			parts.append(MG.loft(_shell(1.06, 0.06), 20, 2.2, false, false, -1.7, 1.7))
			parts.append(MG.loft([[0.0, 0.04, 0.04], [0.04, 0.05, 0.05], [0.08, 0.03, 0.03]], 12, 2.0))
			xf.append(Transform3D.IDENTITY)
			xf.append(Transform3D.IDENTITY)
			xf.append(Transform3D(Basis(Vector3.RIGHT, 0.9), Vector3(0, 0.2, 0.08)))
			return MG.merge(parts, xf)
	for p in parts:
		xf.append(Transform3D.IDENTITY)
	return MG.merge(parts, xf)

# ---------------- materials ----------------
static func _mat(c: Color, rough: float = 0.75) -> StandardMaterial3D:
	var key := c.to_html() + str(rough)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	_mats[key] = m
	return m

static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color, soft: float = 0.0) -> void:
	for y in range(int(cy - ry - 2), int(cy + ry + 3)):
		for x in range(int(cx - rx - 2), int(cx + rx + 3)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := pow((x - cx) / rx, 2) + pow((y - cy) / ry, 2)
			if d <= 1.0:
				var a := 1.0
				if soft > 0.0:
					a = clamp((1.0 - d) / soft, 0.0, 1.0)
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(col, a * col.a))

static func face_material(skin: Color, female: bool) -> StandardMaterial3D:
	var key := skin.to_html() + str(female)
	if _faces.has(key):
		return _faces[key]
	var W := 512
	var H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(skin)
	var cx := W * 0.5
	var ex := W * 0.052
	var ey := H * 0.5
	# cheek / jaw shading
	_ellipse(img, cx, H * 0.86, W * 0.07, H * 0.12, Color(skin.darkened(0.08), 0.5), 0.8)
	for s in [-1, 1]:
		_ellipse(img, cx + s * W * 0.075, H * 0.64, W * 0.03, H * 0.08, Color(skin.darkened(0.06) if not female else Color(0.9, 0.55, 0.5), 0.35), 1.0)
		# eye socket shadow
		_ellipse(img, cx + s * ex, ey - 2, W * 0.024, H * 0.055, Color(skin.darkened(0.18), 0.6), 0.7)
		# eye white
		_ellipse(img, cx + s * ex, ey, W * 0.017, H * 0.03, Color(0.95, 0.95, 0.93))
		# iris + pupil
		_ellipse(img, cx + s * ex, ey + 1, W * 0.0085, H * 0.027, Color(0.3, 0.22, 0.12))
		_ellipse(img, cx + s * ex, ey + 1, W * 0.0045, H * 0.014, Color(0.03, 0.03, 0.03))
		# eyelid line
		for x in range(int(cx + s * ex - W * 0.018), int(cx + s * ex + W * 0.018)):
			img.set_pixel(x, int(ey - H * 0.03), Color(0.15, 0.1, 0.08))
			if female:
				img.set_pixel(x, int(ey - H * 0.03) - 1, Color(0.05, 0.05, 0.05))
		# eyebrows
		var bt := 2.0 if female else 3.5
		for x in range(int(cx + s * ex - W * 0.024), int(cx + s * ex + W * 0.022)):
			var k: float = (x - (cx + s * ex)) / (W * 0.024)
			var by: float = ey - H * 0.085 + k * k * H * 0.02 * (1 if s > 0 else 1)
			for d in int(bt):
				img.set_pixel(x, int(by) + d, Color(0.18, 0.12, 0.08))
	# nose shadow
	_ellipse(img, cx, H * 0.66, W * 0.014, H * 0.025, Color(skin.darkened(0.2), 0.5), 0.8)
	# lips
	var lip := Color(0.72, 0.38, 0.35) if female else skin.darkened(0.22).lerp(Color(0.6, 0.35, 0.3), 0.4)
	_ellipse(img, cx, H * 0.775, W * 0.03, H * 0.022, lip)
	for x in range(int(cx - W * 0.03), int(cx + W * 0.03)):
		img.set_pixel(x, int(H * 0.775), lip.darkened(0.4))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.65
	_faces[key] = m
	return m

# ---------------- build ----------------
func _part(parent: Node3D, key: String, mat: Material, pos: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(key)
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func build(cfg: Dictionary) -> void:
	var female: bool = cfg.get("female", false)
	var skin: Color = cfg.get("skin", SKINS[0])
	var shirt := _mat(cfg.get("shirt", Color.WHITE), 0.85)
	var pants := _mat(cfg.get("pants", Color(0.2, 0.25, 0.4)), 0.9)
	var shoes := _mat(cfg.get("shoes", Color.WHITE), 0.5)
	var skin_m := _mat(skin, 0.65)
	var long_sl: bool = cfg.get("long_sleeves", false)
	var b: float = cfg.get("build", 1.0)
	scale = Vector3(b, 1.0, b) * (0.95 if female else 1.0)

	hips = Node3D.new()
	hips.position.y = HIP_Y
	add_child(hips)
	_part(hips, "pelvis_f" if female else "pelvis_m", pants)
	chest = Node3D.new()
	chest.position.y = 0.06
	hips.add_child(chest)
	_part(chest, "torso_f" if female else "torso_m", shirt, Vector3(0, -0.06, 0))
	_part(chest, "neck", skin_m, Vector3(0, 0.49, 0.005))
	head = Node3D.new()
	head.position = Vector3(0, 0.6, 0.0)
	chest.add_child(head)
	_part(head, "head", face_material(skin, female))
	_part(head, "nose", skin_m, Vector3(0, 0.085, -0.098), Vector3(1, 1, 1)).rotation.x = -1.35
	for s in [-1, 1]:
		var ear := _part(head, "ear", skin_m, Vector3(s * 0.088, 0.09, 0.0))
		ear.rotation.y = s * 0.2
	var hs: String = cfg.get("hair", "short")
	if hs != "bald":
		var hc: Color = cfg.get("hair_color", HAIRS[0])
		var hmat := _mat(hc, 0.9)
		if hs == "cap":
			hmat = _mat(cfg.get("cap_color", Color(0.1, 0.1, 0.12)), 0.8)
		_part(head, "hair_" + hs, hmat)
	var sh_x := 0.165 if female else 0.195
	for s in [-1, 1]:
		var sh := Node3D.new()
		sh.position = Vector3(s * sh_x, 0.44, 0.0)
		chest.add_child(sh)
		_part(sh, "uparm", shirt if true else skin_m)
		var el := Node3D.new()
		el.position.y = -0.29
		sh.add_child(el)
		_part(el, "forearm", shirt if long_sl else skin_m)
		var wr := Node3D.new()
		wr.position.y = -0.25
		el.add_child(wr)
		_part(wr, "hand", skin_m)
		arms.append({"sh": sh, "el": el, "side": s})
	for s in [-1, 1]:
		var hip := Node3D.new()
		hip.position = Vector3(s * 0.092, 0.0, 0.0)
		hips.add_child(hip)
		_part(hip, "thigh", pants)
		var kn := Node3D.new()
		kn.position.y = -0.43
		hip.add_child(kn)
		_part(kn, "shin", pants)
		var an := Node3D.new()
		an.position.y = -0.41
		kn.add_child(an)
		_part(an, "shoe", shoes, Vector3(0, -0.035, -0.035))
		legs.append({"hip": hip, "kn": kn, "an": an})

## spd: horizontal speed in m/s
func animate(dt: float, spd: float) -> void:
	t += dt
	var target: float = clamp(spd / 4.0, 0.0, 1.0)
	amt = lerp(amt, target, clamp(8.0 * dt, 0.0, 1.0))
	var run: float = clamp((spd - 5.0) / 3.0, 0.0, 1.0)
	phase += dt * (spd * 2.1 + (1.0 if spd > 0.3 else 0.0))
	var A: float = amt * lerp(0.5, 0.85, run)
	var s := sin(phase)
	for i in 2:
		var ph: float = phase + PI * i
		var leg: Dictionary = legs[i]
		leg["hip"].rotation.x = sin(ph) * A - run * 0.15
		leg["kn"].rotation.x = -(0.05 + A * lerp(1.1, 1.9, run) * max(0.0, cos(ph)))
		leg["an"].rotation.x = 0.15 * A * sin(ph - 0.6)
	for arm in arms:
		var side: int = arm["side"]
		var sgn := 1.0 if side > 0 else -1.0
		if carrying:
			arm["sh"].rotation = Vector3(1.25, 0, -sgn * 0.12)
			arm["el"].rotation.x = 0.5
		elif sitting:
			arm["sh"].rotation = Vector3(0.9, 0, 0)
			arm["el"].rotation.x = 0.4
		else:
			var a_ph: float = phase + (PI if side > 0 else 0.0)
			arm["sh"].rotation = Vector3(sin(a_ph) * A * 0.85, 0, sgn * (0.07 + 0.03 * sin(t * 1.3)))
			arm["el"].rotation.x = 0.15 + amt * lerp(0.25, 1.3, run)
	hips.position.y = HIP_Y - amt * 0.02 + abs(cos(phase)) * 0.035 * amt - run * 0.04
	hips.rotation.y = s * 0.08 * amt
	chest.rotation = Vector3(-0.22 * run - 0.03 * amt, -s * 0.16 * amt, 0)
	chest.scale = Vector3.ONE * (1.0 + 0.008 * sin(t * 2.2) * (1.0 - amt))
	head.rotation.x = 0.2 * run
