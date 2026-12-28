class_name AkademKit
extends RefCounted
## Low-poly pieces for the Akademgorodok map, built in code (flat colours as vertex colours, one surface
## per mesh so thousands of them can go into MultiMeshes). Also bakes the game's Blender models
## (res://assets/models/*.glb) into the same one-surface form.
## Local axes of every piece: +Z points away from the wall it sits on (or "forward"), Y up, origin on the ground.

static var _cache := {}
static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
	return _mat


static func c(hex: String) -> Color:
	return Color.html(hex)


## Collects flat-shaded triangles with colours; winding is fixed from the intended outward normal.
class Builder:
	var st := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func tri(a: Vector3, b: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
		# Godot front faces wind clockwise seen from the front: their cross product points inwards
		if (b - a).cross(d - a).dot(n) > 0.0:
			var t := b
			b = d
			d = t
		for p in [a, b, d]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p)
		count += 1

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
		tri(a, b, cc, n, col)
		tri(a, cc, d, n, col)

	func box(centre: Vector3, size: Vector3, col: Color, xf := Transform3D.IDENTITY, skip_bottom := true) -> void:
		var h := size * 0.5
		var axes := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
		for n: Vector3 in axes:
			if skip_bottom and n == Vector3.DOWN:
				continue
			var u := Vector3.UP if absf(n.y) < 0.5 else Vector3.RIGHT
			var r := n.cross(u)
			var cc := centre + n * h.abs() * n.abs()
			var uu := u * (h * u.abs()).length()
			var rr := r * (h * r.abs()).length()
			var wn := (xf.basis * n).normalized()
			quad(xf * (cc - rr - uu), xf * (cc + rr - uu), xf * (cc + rr + uu), xf * (cc - rr + uu), wn, col)

	## Packed snow at a porch lip, on the front and both sides: a granny running along the facade cannot
	## lift her capsule over a bare edge. The same slope is used for walking up to the door.
	func porch_ramp(half_width: float, front: float, height: float, col: Color, back := 0.0) -> void:
		var run := 2.0 * height
		var a := Vector3(-half_width, height, front)
		var d := Vector3(half_width, height, front)
		var slope := Vector3(0, -height, run)
		quad(a, d, d + slope, a + slope, Vector3(0, 2, 1).normalized(), col)
		for side: float in [-1.0, 1.0]:
			var lip := Vector3(side * half_width, height, front)
			var rear := Vector3(side * half_width, height, back)
			var out := Vector3(side * run, -height, 0)
			quad(rear, lip, lip + out, rear + out, Vector3(side, 2, 0).normalized(), col)
			tri(lip, lip + slope, lip + out, Vector3(side, 2, 1).normalized(), col)

	## Prism / cone around Y. r_top = 0 makes a cone.
	func cyl(centre: Vector3, r_bot: float, r_top: float, h: float, seg: int, col: Color, cap := true, xf := Transform3D.IDENTITY) -> void:
		var y0 := centre.y
		var y1 := centre.y + h
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var p0 := Vector3(centre.x, y0, centre.z) + d0 * r_bot
			var p1 := Vector3(centre.x, y0, centre.z) + d1 * r_bot
			var q0 := Vector3(centre.x, y1, centre.z) + d0 * r_top
			var q1 := Vector3(centre.x, y1, centre.z) + d1 * r_top
			var mid := (d0 + d1).normalized()
			var slope := (r_bot - r_top) / maxf(h, 0.001)
			var n := (mid + Vector3.UP * slope).normalized()
			if r_top <= 0.001:
				tri(xf * p0, xf * p1, xf * q0, (xf.basis * n).normalized(), col)
			else:
				quad(xf * p0, xf * p1, xf * q1, xf * q0, (xf.basis * n).normalized(), col)
				if cap:
					tri(xf * Vector3(centre.x, y1, centre.z), xf * q0, xf * q1, (xf.basis * Vector3.UP).normalized(), col)

	## Low-poly blob (octahedron-ish sphere) for tree crowns.
	func blob(centre: Vector3, r: Vector3, col: Color, seg := 6) -> void:
		var rings := [-1.0, -0.35, 0.35, 1.0]
		for k in rings.size() - 1:
			var ya: float = rings[k]
			var yb: float = rings[k + 1]
			var ra := sqrt(maxf(0.0, 1.0 - ya * ya)) if absf(ya) < 1.0 else 0.0
			var rb := sqrt(maxf(0.0, 1.0 - yb * yb)) if absf(yb) < 1.0 else 0.0
			for i in seg:
				var a0 := TAU * (i + 0.5 * k) / seg
				var a1 := TAU * (i + 1 + 0.5 * k) / seg
				var pa0 := centre + Vector3(cos(a0) * ra * r.x, ya * r.y, sin(a0) * ra * r.z)
				var pa1 := centre + Vector3(cos(a1) * ra * r.x, ya * r.y, sin(a1) * ra * r.z)
				var pb0 := centre + Vector3(cos(a0) * rb * r.x, yb * r.y, sin(a0) * rb * r.z)
				var pb1 := centre + Vector3(cos(a1) * rb * r.x, yb * r.y, sin(a1) * rb * r.z)
				var n := ((pa0 + pa1 + pb0 + pb1) * 0.25 - centre).normalized()
				if ra < 0.001:
					tri(pa0, pb1, pb0, n, col)
				elif rb < 0.001:
					tri(pa0, pa1, pb0, n, col)
				else:
					quad(pa0, pa1, pb1, pb0, n, col)

	func commit() -> ArrayMesh:
		# Keep the winding and every hard colour/normal seam, reuse identical vertices.
		st.index()
		var m := st.commit()
		if m.get_surface_count() > 0:
			m.surface_set_material(0, AkademKit.material())
		return m


# ---------------------------------------------------------------- kit pieces

static func mesh(name: String) -> ArrayMesh:
	if _cache.has(name):
		return _cache[name]
	var b := Builder.new()
	var concrete := c("#C9C6BE")
	var snow := c("#F4F7FC")
	var dark := c("#2E3236")
	var glass := c("#4D6272")
	match name:
		"entrance_0", "entrance_0b":
			var door := c("#5A4232") if name == "entrance_0" else c("#3F5B4C")
			b.box(Vector3(0, 0.1, 0.8), Vector3(2.1, 0.2, 1.6), concrete.darkened(0.1))
			b.porch_ramp(1.05, 1.6, 0.2, snow)
			b.box(Vector3(0, 0.25, 0.5), Vector3(1.8, 0.1, 1.0), concrete.darkened(0.05))
			b.porch_ramp(0.9, 1.0, 0.3, snow)
			b.box(Vector3(0, 1.4, 0.02), Vector3(1.45, 2.3, 0.04), concrete.lightened(0.1))
			b.box(Vector3(0, 1.35, 0.06), Vector3(1.1, 2.1, 0.06), door)
			b.box(Vector3(0.38, 1.3, 0.1), Vector3(0.12, 0.05, 0.04), c("#C8C8C8"))
			b.box(Vector3(0, 2.72, 0.72), Vector3(2.4, 0.13, 1.45), concrete, Transform3D.IDENTITY, false)
			b.box(Vector3(0, 2.81, 0.72), Vector3(2.3, 0.06, 1.35), snow)
			b.box(Vector3(0, 2.56, 0.1), Vector3(0.28, 0.14, 0.12), c("#F2E6B0"))
			b.box(Vector3(-0.85, 1.45, 0.06), Vector3(0.22, 0.32, 0.05), c("#3B4048"))  # intercom / notice board
		"entrance_1":
			b.box(Vector3(0, 0.15, 1.0), Vector3(4.4, 0.3, 2.0), concrete.darkened(0.08))
			b.porch_ramp(2.2, 2.0, 0.3, snow)
			b.box(Vector3(0, 1.45, 0.04), Vector3(3.0, 2.7, 0.08), dark)
			b.box(Vector3(-0.7, 1.4, 0.09), Vector3(1.25, 2.4, 0.03), glass)
			b.box(Vector3(0.7, 1.4, 0.09), Vector3(1.25, 2.4, 0.03), glass)
			b.box(Vector3(0, 3.12, 1.15), Vector3(4.8, 0.2, 2.3), concrete.lightened(0.1), Transform3D.IDENTITY, false)
			b.box(Vector3(0, 3.24, 1.15), Vector3(4.7, 0.06, 2.2), snow)
			for x in [-2.2, 2.2]:
				b.box(Vector3(x, 1.5, 2.1), Vector3(0.22, 3.0, 0.22), concrete)
		"entrance_2":
			b.box(Vector3(0, 1.25, 0.05), Vector3(2.0, 2.5, 0.1), dark)
			b.box(Vector3(0, 1.2, 0.11), Vector3(1.7, 2.25, 0.03), c("#7C8E98"))
			b.box(Vector3(0, 2.7, 0.5), Vector3(2.6, 0.12, 1.0), c("#5C6066"), Transform3D.IDENTITY, false)
			b.box(Vector3(0, 2.79, 0.5), Vector3(2.5, 0.05, 0.9), snow)
		"entrance_3":
			# NSU new building: glass vestibule under a gold-green glass pyramid
			var g := c("#2F4250")
			b.box(Vector3(0, 0.15, 6.0), Vector3(11.0, 0.3, 2.2), concrete)
			b.porch_ramp(5.5, 7.1, 0.3, snow, 4.9)
			b.box(Vector3(0, 2.0, 2.5), Vector3(8.0, 4.0, 5.0), g)
			for x in [-4.0, -2.0, 0.0, 2.0, 4.0]:
				b.box(Vector3(x, 2.0, 5.02), Vector3(0.12, 4.0, 0.06), c("#B9C0C4"))
			b.box(Vector3(0, 4.05, 2.5), Vector3(8.3, 0.12, 5.3), c("#B9C0C4"))
			var apex := Vector3(0, 7.0, 2.5)
			var pc := [Vector3(-4.4, 4.1, -0.2), Vector3(4.4, 4.1, -0.2), Vector3(4.4, 4.1, 5.2), Vector3(-4.4, 4.1, 5.2)]
			var gold := c("#B7B45C")
			for i in 4:
				var p0: Vector3 = pc[i]
				var p1: Vector3 = pc[(i + 1) % 4]
				var n := (p1 - p0).cross(apex - p0).normalized()
				if n.y < 0:
					n = -n
				b.tri(p0, p1, apex, n, gold)
			b.box(Vector3(0, 1.4, 5.06), Vector3(2.6, 2.6, 0.06), c("#1D2A33"))
		"entrance_4":
			# NSU main building: dark canopy on posts across the entrance (sign text is a separate label)
			b.box(Vector3(0, 0.18, 2.2), Vector3(11.5, 0.36, 4.4), concrete.darkened(0.05))
			b.porch_ramp(5.75, 4.4, 0.36, snow)
			b.box(Vector3(0, 1.5, 0.05), Vector3(6.0, 3.0, 0.1), dark)
			for x in [-2.2, -0.75, 0.75, 2.2]:
				b.box(Vector3(x, 1.45, 0.11), Vector3(1.3, 2.7, 0.03), glass)
			b.box(Vector3(0, 3.55, 1.65), Vector3(12.0, 0.62, 3.3), c("#2A2E33"), Transform3D.IDENTITY, false)
			b.box(Vector3(0, 3.9, 1.65), Vector3(11.9, 0.08, 3.2), snow)
			for x in [-5.6, 5.6]:
				b.box(Vector3(x, 1.65, 3.05), Vector3(0.28, 3.3, 0.28), c("#2A2E33"))
		"entrance_5":
			# Dorm annex: glazed double door and a light canopy; the nameplate is a separate sign.
			b.box(Vector3(0, 0.04, 0.28), Vector3(2.46, 0.08, 0.56), concrete)
			b.box(Vector3(0, 1.28, 0.025), Vector3(2.4, 2.4, 0.06), dark)
			for x in [-0.57, 0.57]:
				b.box(Vector3(x, 1.36, 0.062), Vector3(1.03, 1.98, 0.018), glass)
				b.box(Vector3(x, 0.27, 0.062), Vector3(1.03, 0.19, 0.018), dark.lightened(0.1))
			for x in [-0.18, 0.18]:
				b.box(Vector3(x, 1.11, 0.09), Vector3(0.035, 0.23, 0.06), concrete)
			b.box(Vector3(0, 2.83, 1.0), Vector3(3.1, 0.16, 2.0), dark, Transform3D.IDENTITY, false)
			b.box(Vector3(0, 2.94, 1.0), Vector3(3.02, 0.04, 1.92), snow)
		"balcony_0":
			b.box(Vector3(0, -0.07, 0.5), Vector3(2.7, 0.14, 1.0), concrete, Transform3D.IDENTITY, false)
			b.box(Vector3(0, 0.5, 0.97), Vector3(2.7, 1.0, 0.06), c("#E5E2DA"))
			for x in [-1.32, 1.32]:
				b.box(Vector3(x, 0.5, 0.5), Vector3(0.06, 1.0, 1.0), c("#E5E2DA"))
			b.box(Vector3(0, 0.02, 0.5), Vector3(2.55, 0.04, 0.88), snow)
		"balcony_1", "balcony_2":
			var fr := c("#F2F2EE") if name == "balcony_1" else c("#7A5A3E")
			var low := c("#DAD8D2") if name == "balcony_1" else c("#8E6A4A")
			b.box(Vector3(0, -0.07, 0.5), Vector3(2.7, 0.14, 1.0), concrete, Transform3D.IDENTITY, false)
			b.box(Vector3(0, 0.45, 0.97), Vector3(2.7, 0.9, 0.06), low)
			for x in [-1.32, 1.32]:
				b.box(Vector3(x, 0.45, 0.5), Vector3(0.06, 0.9, 1.0), low)
			b.box(Vector3(0, 1.45, 0.97), Vector3(2.62, 1.1, 0.03), glass.lightened(0.15))
			for x in [-1.32, 1.32]:
				b.box(Vector3(x, 1.45, 0.5), Vector3(0.03, 1.1, 0.95), glass.lightened(0.15))
			for x in [-1.33, -0.44, 0.44, 1.33]:
				b.box(Vector3(x, 1.45, 0.99), Vector3(0.07, 1.1, 0.07), fr)
			b.box(Vector3(0, 0.92, 0.99), Vector3(2.74, 0.07, 0.08), fr)
			b.box(Vector3(0, 2.05, 0.52), Vector3(2.8, 0.1, 1.1), fr.darkened(0.1), Transform3D.IDENTITY, false)
			b.box(Vector3(0, 2.12, 0.52), Vector3(2.7, 0.05, 1.0), snow)
		"balcony_3":
			var mt := c("#41464B")
			b.box(Vector3(0, -0.07, 0.5), Vector3(2.7, 0.14, 1.0), concrete, Transform3D.IDENTITY, false)
			b.box(Vector3(0, 1.0, 0.97), Vector3(2.7, 0.05, 0.05), mt, Transform3D.IDENTITY, false)
			b.box(Vector3(0, 0.12, 0.97), Vector3(2.7, 0.04, 0.04), mt, Transform3D.IDENTITY, false)
			for i in 15:
				b.box(Vector3(-1.3 + i * 2.6 / 14.0, 0.55, 0.97), Vector3(0.03, 0.9, 0.03), mt)
			for x in [-1.32, 1.32]:
				b.box(Vector3(x, 1.0, 0.5), Vector3(0.05, 0.05, 1.0), mt)
				b.box(Vector3(x, 0.55, 0.5), Vector3(0.03, 0.9, 0.03), mt)
			b.box(Vector3(0, 0.02, 0.5), Vector3(2.55, 0.04, 0.88), snow)
		"roof_0":
			b.box(Vector3(0, 0.6, 0), Vector3(1.5, 1.2, 1.1), c("#9C9890"))
			b.box(Vector3(0, 1.23, 0), Vector3(1.6, 0.07, 1.2), snow)
		"roof_1":
			b.box(Vector3(0, 0.15, 0), Vector3(0.4, 0.3, 0.4), c("#8C8C88"))
			b.box(Vector3(0, 1.7, 0), Vector3(0.06, 3.4, 0.06), c("#5A5E62"))
			b.box(Vector3(0, 2.7, 0), Vector3(1.5, 0.04, 0.04), c("#5A5E62"))
			b.box(Vector3(0, 3.1, 0), Vector3(1.1, 0.04, 0.04), c("#5A5E62"))
			for z in [-0.3, 0.3]:
				b.box(Vector3(0, 2.7, z), Vector3(0.04, 0.04, 0.5), c("#5A5E62"))
		"roof_2":
			b.box(Vector3(0, 1.3, 0), Vector3(3.2, 2.6, 3.6), c("#CFCBC3"))
			b.box(Vector3(0, 2.64, 0), Vector3(3.3, 0.08, 3.7), snow)
		"lamp_mushroom":
			# the round "mushroom" lamps of Akademgorodok walkways (see Дом учёных photos)
			b.cyl(Vector3(0, 0, 0), 0.2, 0.17, 0.35, 8, c("#5A5E62"))
			b.cyl(Vector3(0, 0.35, 0), 0.075, 0.06, 3.75, 6, c("#4A4E53"))
			b.cyl(Vector3(0, 4.05, 0), 0.32, 0.6, 0.12, 12, c("#F3EED8"))
			b.cyl(Vector3(0, 4.17, 0), 0.6, 0.12, 0.22, 12, c("#4F5458"))
			b.cyl(Vector3(0, 4.3, 0), 0.5, 0.1, 0.14, 12, snow)
		"sign_crossing":
			b.cyl(Vector3(0, 0, 0), 0.035, 0.035, 2.75, 6, c("#9A9EA2"))
			b.box(Vector3(0, 2.4, 0.05), Vector3(0.62, 0.62, 0.04), c("#1D5FB8"))
			b.box(Vector3(0, 2.4, 0.0), Vector3(0.64, 0.64, 0.03), c("#A0A4A8"))
			b.tri(Vector3(-0.25, 2.18, 0.08), Vector3(0.25, 2.18, 0.08), Vector3(0, 2.62, 0.08), Vector3.BACK, c("#FFFFFF"))
			b.box(Vector3(0, 2.33, 0.085), Vector3(0.05, 0.16, 0.01), c("#111111"))
			b.box(Vector3(0, 2.44, 0.085), Vector3(0.06, 0.06, 0.01), c("#111111"))
			b.box(Vector3(0, 2.15, 0.085), Vector3(0.36, 0.04, 0.01), c("#FFFFFF"))
		"sign_bus":
			b.cyl(Vector3(0, 0, 0), 0.04, 0.04, 3.0, 6, c("#9A9EA2"))
			b.box(Vector3(0, 2.6, 0.04), Vector3(0.6, 0.6, 0.04), c("#1D5FB8"))
			b.box(Vector3(0, 2.6, 0.065), Vector3(0.4, 0.22, 0.01), c("#FFFFFF"))
			b.box(Vector3(0, 2.6, 0.0), Vector3(0.62, 0.62, 0.03), c("#A0A4A8"))
		"road_fence":
			var fc := c("#24282C")
			b.box(Vector3(-1.25, 0.55, 0), Vector3(0.06, 1.1, 0.06), fc)
			b.box(Vector3(0, 1.02, 0), Vector3(2.5, 0.05, 0.05), fc)
			b.box(Vector3(0, 0.18, 0), Vector3(2.5, 0.05, 0.05), fc)
			for i in 9:
				b.box(Vector3(-1.0 + i * 0.25, 0.6, 0), Vector3(0.025, 0.84, 0.025), fc)
		"container_fence":
			var cf := c("#6E7C74")
			b.box(Vector3(0, 0.75, 0), Vector3(6.2, 1.5, 0.08), cf)
			for x in [-3.1, 3.1]:
				b.box(Vector3(x, 0.75, 0.9), Vector3(0.08, 1.5, 1.8), cf)
		"flag":
			b.cyl(Vector3(0, 0, 0), 0.06, 0.05, 6.0, 6, c("#D0D2D4"))
			b.box(Vector3(0.95, 5.55, 0), Vector3(1.8, 0.4, 0.03), c("#FFFFFF"))
			b.box(Vector3(0.95, 5.15, 0), Vector3(1.8, 0.4, 0.03), c("#1C3FA8"))
			b.box(Vector3(0.95, 4.75, 0), Vector3(1.8, 0.4, 0.03), c("#D42A2A"))
		"far_pine":
			b.cyl(Vector3.ZERO, 0.35, 0.2, 13.0, 5, c("#8A5A3A"), false)
			b.cyl(Vector3(0, 11.0, 0), 3.0, 0.0, 9.5, 6, c("#2F5240"))
			b.cyl(Vector3(0, 17.2, 0), 1.3, 0.0, 3.3, 6, c("#E8EEF4"))
		"far_spruce":
			b.cyl(Vector3.ZERO, 0.25, 0.2, 1.2, 5, c("#6E4A32"), false)
			b.cyl(Vector3(0, 0.8, 0), 2.6, 0.0, 8.8, 7, c("#2B4A3A"))
			b.cyl(Vector3(0, 6.6, 0), 1.0, 0.0, 3.0, 7, c("#E8EEF4"))
		"far_birch":
			b.cyl(Vector3.ZERO, 0.2, 0.12, 7.0, 5, c("#ECEBE6"), false)
			b.blob(Vector3(0, 7.2, 0), Vector3(2.4, 2.9, 2.4), c("#8E8077"))
		_:
			push_warning("AkademKit: unknown piece " + name)
			b.box(Vector3(0, 0.5, 0), Vector3.ONE, Color.MAGENTA)
	var m := b.commit()
	_cache[name] = m
	return m


## A game model (.glb) merged into one surface with its material colours as vertex colours.
static func baked(model: String) -> ArrayMesh:
	var key := "glb:" + model
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for part in Models.mesh_parts(model):
		var src: Mesh = part[0]
		var xf: Transform3D = part[1]
		var nb := xf.basis.inverse().transposed()
		for s in src.get_surface_count():
			var arrays := src.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] else PackedVector3Array()
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array()
			var col := Color(0.8, 0.8, 0.8)
			var mat := src.surface_get_material(s)
			if mat is BaseMaterial3D:
				var sm := mat as BaseMaterial3D
				col = sm.albedo_color
				if sm.emission_enabled:
					col = col.lerp(sm.emission, 0.5)
			var order := idx if idx.size() > 0 else PackedInt32Array(range(verts.size()))
			for i in order:
				st.set_color(col)
				if norms.size() > i:
					st.set_normal((nb * norms[i]).normalized())
				st.add_vertex(xf * verts[i])
				any = true
	if not any:
		return mesh("missing")
	# These opaque meshes are instanced thousands of times. In the shadow pass
	# only positions matter: weld across colour/normal seams too. Use the original
	# triangle stream, before uploading, with no simplification or GPU readback.
	var depth := SurfaceTool.new()
	depth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in st.commit_to_arrays()[Mesh.ARRAY_VERTEX]:
		depth.add_vertex(p)
	depth.index()
	st.index()
	var m := st.commit()
	m.shadow_mesh = depth.commit()
	if m.get_surface_count() > 0:
		m.surface_set_material(0, material())
	_cache[key] = m
	return m
