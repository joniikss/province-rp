extends RefCounted

static var _mat_cache := {}

static func mat(c: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [c.to_html(), rough, metal]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_mat_cache[key] = m
	return m

static func glow(c: Color, energy: float = 1.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

static func box(size: Vector3, c: Color, pos: Vector3 = Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat(c)
	mi.position = pos
	if parent:
		parent.add_child(mi)
	return mi

static func static_box(parent: Node, size: Vector3, pos: Vector3, material: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	sb.add_child(mi)
	parent.add_child(sb)
	return sb

static func make_human(shirt: Color, pants: Color, skin: Color = Color(0.92, 0.75, 0.6)) -> Dictionary:
	var root := Node3D.new()
	var legs := []
	var arms := []
	box(Vector3(0.5, 0.7, 0.3), shirt, Vector3(0, 1.25, 0), root)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.34
	head.mesh = sm
	head.material_override = mat(skin)
	head.position = Vector3(0, 1.78, 0)
	root.add_child(head)
	box(Vector3(0.36, 0.1, 0.36), Color(0.15, 0.1, 0.07), Vector3(0, 1.93, 0.02), root)
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(0.13 * side, 0.9, 0)
		root.add_child(leg)
		box(Vector3(0.2, 0.9, 0.24), pants, Vector3(0, -0.45, 0), leg)
		legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(0.33 * side, 1.55, 0)
		root.add_child(arm)
		box(Vector3(0.14, 0.62, 0.16), shirt, Vector3(0, -0.3, 0), arm)
		box(Vector3(0.12, 0.12, 0.12), skin, Vector3(0, -0.66, 0), arm)
		arms.append(arm)
	return {"root": root, "legs": legs, "arms": arms}

static func animate_human(h: Dictionary, phase: float, amount: float) -> void:
	var s := sin(phase) * 0.7 * amount
	h["legs"][0].rotation.x = s
	h["legs"][1].rotation.x = -s
	h["arms"][0].rotation.x = -s
	h["arms"][1].rotation.x = s

static func circle_tex(radius: int, fill: Color, border: Color) -> ImageTexture:
	var d := radius * 2
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	for y in d:
		for x in d:
			var r := Vector2(x - radius + 0.5, y - radius + 0.5).length()
			if r <= radius - 4:
				img.set_pixel(x, y, fill)
			elif r <= radius:
				img.set_pixel(x, y, border)
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)
