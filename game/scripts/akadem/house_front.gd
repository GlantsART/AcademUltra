extends RefCounted
## Морской, 23. Local -Z faces the avenue. The hall, club wing and cantilever come from OSM.
static func build(world: AkademWorld, door: Vector3, plaza: Vector3) -> void:
	var frame := Transform3D(Basis.looking_at(plaza - door), door)
	var b := AkademKit.Builder.new()
	var stone := Color("e6dfcd")
	var frame_col := Color("35332e")
	var snow := Color("f6f8ff")
	var gold := Color("dbaf6e")
	# Full-height foyer glazing behind the overhang. Brass handles on paired entrance doors.
	for i in range(-8, 16):
		var x := (i + 0.5) * 1.2
		var entry := i >= -3 and i < 3
		var glass := Color("395163") if i % 3 else Color("476273")
		b.box(Vector3(x, 2.15, -0.07), Vector3(1.21, 3.9, 0.14), glass)
		b.box(Vector3(x - 0.6, 2.15, -0.19), Vector3(0.09, 3.9, 0.14), frame_col)
		if entry:
			b.box(Vector3(x, 1.7, -0.17), Vector3(1.12, 2.5, 0.08), Color("624336"))
			b.box(Vector3(x, 1.9, -0.22), Vector3(0.91, 1.85, 0.04), Color("29404b"))
			b.box(Vector3(x + (0.35 if i % 2 else -0.35), 1.62, -0.29), Vector3(0.055, 0.54, 0.1), gold)
		if i >= 6:
			b.box(Vector3(x, 8.3, -0.09), Vector3(0.58, 7.7, 0.18), glass)
			b.box(Vector3(x - 0.58, 8.35, -0.22), Vector3(0.43, 8.55, 0.44), stone)
	for y in [0.45, 2.97, 4.0]:
		b.box(Vector3(4.8, y, -0.18), Vector3(28.8, 0.1, 0.18), frame_col)
	# Snow lip, dark reveals, gridded windows of the raised gallery and a solid sign band.
	for i in 12:
		b.box(Vector3(-26.45 + i * 1.66, 5.46, -5.01), Vector3(1.55, 2.14, 0.12), Color("455e74"))
	for y in [4.13, 6.69]:
		b.box(Vector3(-10.25, y, -5.0), Vector3(34.45, 0.14, 0.26), frame_col)
	b.box(Vector3(-10.25, 6.85, -5.0), Vector3(34.55, 0.16, 0.42), snow)
	for x: float in [-26.0, -20.5, -15.0, -9.5, -4.0, 4.0]:
		var at := Vector3(x, 2.05, -4.14)
		b.box(at, Vector3(0.44, 4.1, 0.46), Color("272928"))
		b.box(Vector3(x, 0.2, -4.14), Vector3(0.64, 0.4, 0.66), stone.darkened(0.25))
		world._box_faces(frame, AABB(at - Vector3(0.24, 2.05, 0.24), Vector3(0.48, 4.1, 0.48)))
	for i in 4:
		var depth := 6.7 - i * 0.45
		var h := 0.12 * (i + 1)
		b.box(Vector3(0, h * 0.5, -depth * 0.5), Vector3(13, h, depth), stone.darkened(0.09 * (3 - i)))
	# A single inclined collision surface lets actors walk smoothly over the stair nosings.
	var ramp := frame * Transform3D(Basis(Vector3.RIGHT, -atan(0.48 / 1.8)), Vector3(0, 0.24, -5.8))
	world._box_faces(ramp, AABB(Vector3(-6.5, -0.5, -0.94), Vector3(13, 0.5, 1.88)))
	world._box_faces(frame, AABB(Vector3(-6.5, 0, -4.9), Vector3(13, 0.48, 4.9)))
	# Snow drifts (under 35°) on both sides of the flight and platform: a granny crossing them under the
	# gallery cannot lift her capsule over a bare side up to 0.48 m high.
	var drift := AkademKit.Builder.new()
	for side: float in [-1.0, 1.0]:
		var lip := Vector3(side * 6.5, 0.48, -4.9)
		var toe := Vector3(side * 6.5, 0, -6.7)
		var rear := Vector3(side * 6.5, 0.48, 0)
		var out := Vector3(side * 0.75, -0.48, 0)
		drift.quad(rear, lip, lip + out, rear + out, Vector3(side * 0.48, 0.75, 0).normalized(), snow)
		var n := (toe - lip).cross(out).normalized()
		drift.tri(lip, toe, lip + out, n if n.y > 0 else -n, snow)
	var banks := drift.commit()
	world._col_faces.append_array(frame * banks.get_faces())
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.transform = frame
	mi.name = "HouseFront"
	world.details_root.add_child(mi)
	var snowbank := MeshInstance3D.new()
	snowbank.mesh = banks
	snowbank.name = "Drifts"
	mi.add_child(snowbank)
