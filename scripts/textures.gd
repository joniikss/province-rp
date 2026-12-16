extends RefCounted
## Procedural textures for the city (generated once at startup).

static func _noise(seed_v: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n

static func _finish(img: Image, normal_strength: float = 0.0) -> Array:
	var normal: ImageTexture = null
	if normal_strength > 0.0:
		var nimg := img.duplicate() as Image
		nimg.convert(Image.FORMAT_RGBA8)
		nimg.bump_map_to_normal_map(normal_strength)
		nimg.generate_mipmaps()
		normal = ImageTexture.create_from_image(nimg)
	img.generate_mipmaps()
	return [ImageTexture.create_from_image(img), normal]

static func material(tex: Array, world_scale: float, rough: float = 0.9, normal_scale: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex[0]
	if tex[1]:
		m.normal_enabled = true
		m.normal_texture = tex[1]
		m.normal_scale = normal_scale
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / world_scale
	m.roughness = rough
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func asphalt() -> Array:
	var S := 512
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var n := _noise(11, 0.02, 5)
	var g := _noise(12, 0.35, 1)
	for y in S:
		for x in S:
			var v := 0.2 + n.get_noise_2d(x, y) * 0.035 + g.get_noise_2d(x, y) * 0.03
			if g.get_noise_2d(x * 1.7, y * 1.3) > 0.62:
				v += 0.06
			img.set_pixel(x, y, Color(v, v, v * 1.03))
	return _finish(img, 2.0)

static func sidewalk() -> Array:
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var n := _noise(21, 0.05, 3)
	var tile := 64
	for y in S:
		for x in S:
			var base := 0.52 + n.get_noise_2d(x, y) * 0.04
			var tx := int(x / tile) + int(y / tile) * 7
			base += (tx % 3) * 0.012
			if x % tile < 2 or y % tile < 2:
				base = 0.33
			img.set_pixel(x, y, Color(base, base * 0.99, base * 0.96))
	return _finish(img, 3.0)

static func grass() -> Array:
	var S := 512
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var n := _noise(31, 0.012, 4)
	var d := _noise(32, 0.4, 1)
	for y in S:
		for x in S:
			var a := n.get_noise_2d(x, y)
			var b := d.get_noise_2d(x, y)
			var c := Color(0.22, 0.36, 0.14).lerp(Color(0.34, 0.42, 0.18), a * 0.5 + 0.5)
			c = c.lerp(Color(0.16, 0.28, 0.1), clamp(b, 0.0, 1.0) * 0.6)
			if a < -0.45:
				c = c.lerp(Color(0.4, 0.33, 0.22), 0.5)
			img.set_pixel(x, y, c)
	return _finish(img, 1.5)

static func concrete(c: Color, seed_v: int = 41) -> Array:
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var n := _noise(seed_v, 0.03, 4)
	for y in S:
		for x in S:
			var v := n.get_noise_2d(x, y) * 0.06
			img.set_pixel(x, y, Color(c.r + v, c.g + v, c.b + v))
	return _finish(img, 1.5)

## Facade: 4x4 window cells (each cell = 3m x 3m) -> texture covers 12m.
## kind: "panel", "brick", "stucco". Returns [albedo, normal, emission]
static func facade(kind: String, wall: Color, seed_v: int) -> Array:
	var C := 96
	var S := C * 4
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var emi := Image.create(S, S, false, Image.FORMAT_RGB8)
	emi.fill(Color.BLACK)
	var n := _noise(seed_v, 0.04, 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for y in S:
		for x in S:
			var c := wall
			var v := n.get_noise_2d(x, y) * 0.05
			if kind == "brick":
				var row := int(y / 6)
				var off := 0 if row % 2 == 0 else 7
				var bx := (x + off) % 14
				var shade := float((int((x + off) / 14) * 31 + row * 17) % 7) / 7.0
				c = wall.lerp(wall.darkened(0.25), shade * 0.6)
				if y % 6 == 0 or bx == 0:
					c = Color(0.68, 0.65, 0.6)
			elif kind == "panel":
				if x % C == 0 or y % C == 0 or (x % C == C / 2 and y % C > C * 0.75):
					c = wall.darkened(0.25)
			img.set_pixel(x, y, Color(c.r + v, c.g + v, c.b + v))
	# windows
	var glass := [Color(0.16, 0.2, 0.26), Color(0.2, 0.24, 0.3), Color(0.12, 0.15, 0.2)]
	var curtains := [Color(0.75, 0.68, 0.55), Color(0.55, 0.15, 0.12), Color(0.85, 0.85, 0.8), Color(0.35, 0.45, 0.6)]
	for cy in 4:
		for cx in 4:
			var x0 := cx * C + int(C * 0.24)
			var x1 := cx * C + int(C * 0.76)
			var y0 := cy * C + int(C * 0.22)
			var y1 := cy * C + int(C * 0.72)
			var frame := Color(0.92, 0.92, 0.9) if kind != "brick" else Color(0.85, 0.85, 0.82)
			var gl: Color = glass[rng.randi() % glass.size()]
			var has_curtain := rng.randf() < 0.5
			var cur: Color = curtains[rng.randi() % curtains.size()]
			var lit := rng.randf() < 0.35
			var lit_c := Color(1.0, 0.78, 0.45).lerp(Color(0.8, 0.85, 1.0), rng.randf() * 0.4)
			for y in range(y0 - 3, y1 + 6):
				for x in range(x0 - 3, x1 + 3):
					var p: Color
					if y >= y1 + 1:
						p = Color(0.7, 0.7, 0.68)  # sill
						if x < x0 - 2 or x > x1 + 2:
							continue
					elif x < x0 or x >= x1 or y < y0 or y >= y1 or x == (x0 + x1) / 2:
						p = frame
					else:
						var refl := float(y - y0) / float(y1 - y0)
						p = gl.lerp(Color(0.45, 0.55, 0.65), (1.0 - refl) * 0.35)
						if has_curtain and (x - x0 < 8 or x1 - x < 8):
							p = cur
						if lit:
							emi.set_pixel(x, y, lit_c * (0.7 if has_curtain and (x - x0 < 8 or x1 - x < 8) else 1.0))
					img.set_pixel(x, y, p)
	var base := _finish(img, 2.5)
	emi.generate_mipmaps()
	base.append(ImageTexture.create_from_image(emi))
	return base

static func facade_material(tex: Array) -> StandardMaterial3D:
	var m := material(tex, 12.0, 0.85, 0.6)
	m.emission_enabled = true
	m.emission_texture = tex[2]
	m.emission = Color.WHITE
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission_energy_multiplier = 0.0
	return m

static func birch_bark() -> Array:
	var img := Image.create(64, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	img.fill(Color(0.9, 0.9, 0.86))
	for k in 40:
		var x := rng.randi_range(0, 63)
		var y := rng.randi_range(0, 127)
		var w := rng.randi_range(3, 12)
		for i in w:
			img.set_pixel((x + i) % 64, y, Color(0.1, 0.1, 0.1))
			if rng.randf() < 0.6:
				img.set_pixel((x + i) % 64, (y + 1) % 128, Color(0.2, 0.2, 0.2))
	return _finish(img, 1.0)

static func leaves(base: Color, seed_v: int) -> Array:
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var n := _noise(seed_v, 0.08, 3)
	var d := _noise(seed_v + 1, 0.3, 1)
	for y in S:
		for x in S:
			var a := n.get_noise_2d(x, y) * 0.5 + 0.5
			var b := d.get_noise_2d(x, y)
			var c := base.darkened(0.35).lerp(base.lightened(0.15), a)
			if b > 0.3:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	return _finish(img, 4.0)
