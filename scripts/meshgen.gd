extends RefCounted
## Procedural smooth meshes: lofted superellipse rings (bodies, limbs, heads)
## and rounded-profile extrusions along Z (car bodies).

static func _ring_point(th: float, hw: float, hd: float, n: float, zoff: float) -> Vector3:
	var s := sin(th)
	var c := cos(th)
	var x := hw * signf(s) * pow(abs(s), 2.0 / n)
	var z := hd * signf(c) * pow(abs(c), 2.0 / n) + zoff
	return Vector3(x, 0, z)

## rings: Array of [y, half_width(x), half_depth(z), z_offset(optional)]
## Front of the shape is -Z (u = 0.5 on the texture).
static func loft(rings: Array, seg: int = 16, n: float = 2.0, cap_a: bool = true, cap_b: bool = true, t0: float = 0.0, t1: float = TAU) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ys := []
	for r in rings:
		ys.append(float(r[0]))
	var ymin: float = ys.min()
	var ymax: float = ys.max()
	var span: float = max(0.0001, ymax - ymin)
	var up: bool = float(rings[-1][0]) > float(rings[0][0])
	var cols := seg + 1
	var idx := 0
	for r in rings:
		var zo: float = r[3] if r.size() > 3 else 0.0
		for i in cols:
			var th := t0 + (t1 - t0) * float(i) / seg
			var p := _ring_point(th, r[1], r[2], n, zo)
			p.y = r[0]
			st.set_uv(Vector2(float(i) / seg, (ymax - float(r[0])) / span))
			st.add_vertex(p)
			idx += 1
	for k in rings.size() - 1:
		for i in seg:
			var a := k * cols + i
			var b := a + 1
			var c := a + cols
			var d := c + 1
			if up:
				st.add_index(a); st.add_index(c); st.add_index(b)
				st.add_index(b); st.add_index(c); st.add_index(d)
			else:
				st.add_index(a); st.add_index(b); st.add_index(c)
				st.add_index(b); st.add_index(d); st.add_index(c)
	# caps
	for which in [0, 1]:
		if (which == 0 and not cap_a) or (which == 1 and not cap_b):
			continue
		var r: Array = rings[0] if which == 0 else rings[-1]
		var base := 0 if which == 0 else (rings.size() - 1) * cols
		var zo2: float = r[3] if r.size() > 3 else 0.0
		st.set_uv(Vector2(0.5, 0.0 if which == 1 else 1.0))
		st.add_vertex(Vector3(0, r[0], zo2))
		var center := idx
		idx += 1
		var top_cap: bool = (which == 1) == up
		for i in seg:
			if top_cap:
				st.add_index(center); st.add_index(base + i); st.add_index(base + i + 1)
			else:
				st.add_index(center); st.add_index(base + i + 1); st.add_index(base + i)
	st.generate_normals()
	return st.commit()

## Profile extruded along Z. rings: [z, half_w_bottom, half_w_top, y_bottom, y_top, radius]
static func _profile(hwb: float, hwt: float, yb: float, yt: float, rad: float, per: int) -> Array:
	var pts := []
	var r: float = min(rad, (yt - yb) * 0.45)
	r = min(r, hwt * 0.9)
	# corners: bottom-right, top-right, top-left, bottom-left (counterclockwise seen from front)
	var corners := [
		[Vector2(hwb - r, yb + r), -PI / 2.0],
		[Vector2(hwt - r, yt - r), 0.0],
		[Vector2(-hwt + r, yt - r), PI / 2.0],
		[Vector2(-hwb + r, yb + r), PI],
	]
	for c in corners:
		for j in per + 1:
			var a: float = c[1] + (PI / 2.0) * float(j) / per
			pts.append(c[0] + Vector2(cos(a), sin(a)) * r)
	return pts

static func extrude_z(rings: Array, per: int = 3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profiles := []
	for r in rings:
		profiles.append(_profile(r[1], r[2], r[3], r[4], r[5], per))
	var cnt: int = profiles[0].size()
	var cols := cnt + 1
	var zmin: float = rings[0][0]
	var zmax: float = rings[-1][0]
	for k in rings.size():
		var pr: Array = profiles[k]
		for i in cols:
			var p: Vector2 = pr[i % cnt]
			st.set_uv(Vector2(float(i) / cnt, (float(rings[k][0]) - zmin) / max(0.001, zmax - zmin)))
			st.add_vertex(Vector3(p.x, p.y, rings[k][0]))
	for k in rings.size() - 1:
		for i in cnt:
			var a := k * cols + i
			var b := a + 1
			var c := a + cols
			var d := c + 1
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	var idx := rings.size() * cols
	for which in [0, 1]:
		var k := 0 if which == 0 else rings.size() - 1
		var r: Array = rings[k]
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0, (float(r[3]) + float(r[4])) / 2.0, r[0]))
		var center := idx
		idx += 1
		for i in cnt:
			if which == 0:
				st.add_index(center); st.add_index(k * cols + i); st.add_index(k * cols + i + 1)
			else:
				st.add_index(center); st.add_index(k * cols + i + 1); st.add_index(k * cols + i)
	st.generate_normals()
	return st.commit()

static func merge(meshes: Array, xforms: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in meshes.size():
		st.append_from(meshes[i], 0, xforms[i])
	return st.commit()
