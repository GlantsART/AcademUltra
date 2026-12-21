class_name BarSet
extends RefCounted
## Stage 5, the Co.Mein bar in the cellar of улица Ильича, 21. Outside: a grey corrugated porch with a snowy
## lean-to roof, the white glass door with posters, a teal triangle on the porch, the tall corrugated box with
## the big yellow upside-down triangle and the white round cup logo, stone cladding, a spruce, snow. Below: the
## stairs down, the entrance platform with a small descent ("небольшой спуск"), the long bar (wood top, pink
## neon edge, graffiti front, white stools, shelves of bottles, the glowing fridge, yellow ring lamps over it)
## on a strip of white hexagon tiles, a long sofa with yellow-and-pink tables under the pop-art mural, the coat
## hangers, the pink second room with long tables, laptops, striped pendants, the orange triangulated wall, the
## cyan neon sign and a little fir tree, and the corridor to the two WCs and the washbasin.
## Built with the map, before the navigation bake: the grannies' paths go through the door and down the stairs.
##
## Bar frame: origin on the street at the left end of the tower's free wall (route point "corner"), +X along that
## wall ("along"), +Z out of the wall into the street, Y up. Rect2s below are in (x, z) of this frame. The porch,
## the stairs and their landing are built in it; the rooms below in their own frame (hall_xf), turned a quarter so
## that they run in under the tower from the landing: its +X goes in (-Z here), its -Z to the left (-X here).

const VIS_IN := 1 << 9        # visual layer of the cellar: the sun does not light it (it is under the ground)
const F := -3.0               # cellar floor
const V := -2.6               # entrance platform and the landing at the foot of the stairs
const SLAB := -0.35           # underside of the street slab over the cellar
const GRID := -0.5            # the white metal grid ceiling
const CUT := Rect2(-7.6, -29.8, 14.8, 32.3)  # the solid ground gives way to the slab over the cellar here
const HOLE := Rect2(0.7, 0.1, 4.3, 2.2)      # the stairwell, open from the porch down
const PORCH := Rect2(0.6, 0.0, 6.2, 2.4)
const DOOR_Z := Vector2(1.0, 2.25)           # the doorway in the porch's right side (x = PORCH.end.x), facing +X
const DOOR_H := 2.15
const SIGN_X := 5.8                          # the white CO.MEIN sign on the porch front
const BOX_D := 0.9                           # depth of the yellow triangle's box right of the porch (the door is past it)
const STAIR_STEPS := 15
const CIDER_AT := Vector3(9.0, F + 1.15, -1.45)     # (rooms' frame)
const DRINK_AT := Vector3(8.95, F, -2.35)    # where he stands to drink (rooms' frame)
const SCOOTER_AT := Vector3(8.4, 0.0, 3.2)
const HALL_CENTER := Vector3(8.0, F, -4.0)   # (rooms' frame)

const C_FLOOR := Color("4b4e52")
const C_WALL := Color("8f9497")
const C_WALL_LOW := Color("6f7477")
const C_TEAL := Color("1f9a96")
const C_TEAL_D := Color("17706e")
const C_SLAB := Color("26282b")
const C_GRID := Color("efefec")
const C_CORR := Color("8b9095")
const C_RIB := Color("767b80")
const C_SNOW := Color("f4f7fc")
const C_YELLOW := Color("f2c21b")
const C_PLY := Color("e2bb5e")
const C_PINK := Color("e0407a")
const C_MAGENTA := Color("b5306c")
const C_WOOD := Color("98683d")
const C_SOFA := Color("344a4c")
const C_WHITE := Color("eeeeea")
const C_CHROME := Color("c3c8cc")
const C_DARK := Color("2a2d31")

const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float energy = 2.2;
void fragment() {
	vec3 c = COLOR.rgb;
	c = mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	ALBEDO = c * energy;
}
"""

var kit := {}
var root: Node3D
var cellar: Node3D                     # the rooms, in hall_xf
var _par: Node3D                       # where lights, labels and textured quads go (root, then cellar)
var xf: Transform3D
var sb := AkademKit.Builder.new()      # the stairs and the landing (bar frame, the cellar's visual layer)
var inb := AkademKit.Builder.new()     # the cellar (its own visual layer)
var outb := AkademKit.Builder.new()    # the porch and the street
var glow := AkademKit.Builder.new()    # neon, lamps, fairy lights, the fridge (the cellar)
var glow_out := AkademKit.Builder.new()
var body: StaticBody3D                 # walls, floors, the bar, tables, sofa: solid for all, navigation too
var props_body: StaticBody3D           # chairs and stools: the player bumps into them, grannies run through
var ceil_body: StaticBody3D            # the cellar ceiling and the porch roof: not for the navigation
var _rnd := RandomNumberGenerator.new()
var _mats := {}


static func build_set(world: AkademWorld, wp: Dictionary) -> Dictionary:
	var s := BarSet.new()
	s._build(world, wp)
	return s.kit


## The rooms' frame in the bar frame: a quarter turn, the hall's entrance platform behind the landing.
static func hall_xf() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.2, 0.0, -0.8))


## Is p in the cellar (below the street, within the cut)? kit: the set's.
static func in_cellar(k: Dictionary, p: Vector3) -> bool:
	if p.y > -0.3:
		return false
	var l: Vector3 = (k["inv"] as Transform3D) * p
	return CUT.has_point(Vector2(l.x, l.z))


func _build(world: AkademWorld, wp: Dictionary) -> void:
	_rnd.seed = 2112
	var corner := MapBuilder.v3(wp["corner"])
	var along := MapBuilder.v3(wp.get("along", [1, 0])).normalized()
	var out := Vector3(-along.z, 0.0, along.x)
	xf = Transform3D(Basis(along, Vector3.UP, out), corner)
	root = Node3D.new()
	root.name = "BarSet"
	world.add_child(root)
	root.transform = xf
	_par = root
	_new_bodies("Bar")

	world.cut_ground(xf, CUT, HOLE, SLAB)
	_porch()
	_street()
	_stairs()
	_entry_nav()
	_entry_lights()
	_labels_out()
	_commit(sb, AkademKit.material(), "StairsMesh", true)
	_commit(outb, AkademKit.material(), "PorchMesh", false)
	_commit(glow_out, _glow_mat(1.6), "PorchGlow", false)
	_sun_block()
	_probe()
	var door := _door()
	# the rooms, turned in under the tower
	cellar = Node3D.new()
	cellar.name = "Cellar"
	root.add_child(cellar)
	cellar.transform = hall_xf()
	_par = cellar
	_new_bodies("Cellar")
	_hall()
	_bar()
	_lounge()
	_hangers()
	_room2()
	_corridor()
	_ceiling()
	_lights()
	_commit(inb, AkademKit.material(), "CellarMesh", true)
	_commit(glow, _glow_mat(2.4), "CellarGlow", true)
	_textures()
	_labels()
	var cider := _cider(true)
	var empty := _cider(false)
	empty.visible = false
	_par = root
	var hx := xf * hall_xf()
	var door_mid := (DOOR_Z.x + DOOR_Z.y) * 0.5
	var scooter := Scooter.new()
	scooter.name = "Scooter"
	root.add_child(scooter)
	scooter.position = SCOOTER_AT
	scooter.rotation.y = PI - 0.35   # front (-Z) towards the street, a little turned
	kit = {"root": root, "xf": xf, "inv": xf.affine_inverse(), "door": door, "cider": cider, "cider_empty": empty, "scooter": scooter,
		"door_out": xf * Vector3(PORCH.end.x + 1.0, 0.0, door_mid),
		"door_in": xf * Vector3(PORCH.end.x - 0.8, 0.0, door_mid),
		"door_dir": along,   # out of the doorway
		"cider_pos": hx * CIDER_AT, "drink_at": hx * DRINK_AT, "center": hx * HALL_CENTER,
		"out": out, "along": along}


func _body(n: String, layers: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = n
	b.collision_layer = layers
	b.collision_mask = 0
	_par.add_child(b)
	return b


## Walls and floors (solid, navigation too), furniture (grannies run through), ceilings (not for the navigation),
## under the current parent.
func _new_bodies(prefix: String) -> void:
	body = _body(prefix + "Collision", Game.LAYER_WORLD | Game.LAYER_NAV)
	props_body = _body(prefix + "Furniture", Game.LAYER_PROP)
	ceil_body = _body(prefix + "Ceiling", Game.LAYER_WORLD)
	ceil_body.set_meta("no_nav", true)


# ------------------------------------------------------------------ helpers

static func _bx(b: AkademKit.Builder, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, bottom := false) -> void:
	b.box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0)),
		col, Transform3D.IDENTITY, not bottom)


static func _shape(owner: StaticBody3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0))
	cs.shape = sh
	cs.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	owner.add_child(cs)


func _solid(b: AkademKit.Builder, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, owner: StaticBody3D = null) -> void:
	_bx(b, x0, x1, y0, y1, z0, z1, col)
	_shape(owner if owner else body, x0, x1, y0, y1, z0, z1)


## A flat rectangle on a wall or floor: `n` is the side it faces (one of the axes), c its centre, size (w, h)
## across it (for a wall facing ±X: w along Z; facing ±Z: w along X; facing ±Y: w along X, h along Z).
static func _panel(b: AkademKit.Builder, c: Vector3, n: Vector3, w: float, h: float, col: Color) -> void:
	var u: Vector3
	var v: Vector3
	if absf(n.x) > 0.5:
		u = Vector3(0, 0, w * 0.5)
		v = Vector3(0, h * 0.5, 0)
	elif absf(n.z) > 0.5:
		u = Vector3(w * 0.5, 0, 0)
		v = Vector3(0, h * 0.5, 0)
	else:
		u = Vector3(w * 0.5, 0, 0)
		v = Vector3(0, 0, h * 0.5)
	b.quad(c - u - v, c + u - v, c + u + v, c - u + v, n, col)


## A flat polygon on a wall facing n (points in that plane).
static func _poly(b: AkademKit.Builder, pts: Array, n: Vector3, col: Color) -> void:
	for i in range(1, pts.size() - 1):
		b.tri(pts[0], pts[i], pts[i + 1], n, col)


## A box along a slope: from a to b (centre line of its top face), width w across (Z), thickness t below.
func _slope_box(bld: AkademKit.Builder, a: Vector3, b: Vector3, w: float, t: float, col: Color, owner: StaticBody3D) -> void:
	var d := b - a
	var along := d.normalized()
	var up := (Vector3.UP - along * along.y).normalized()   # perpendicular to the slope, upwards
	var basis := Basis(along, up, along.cross(up).normalized())
	var c := (a + b) * 0.5 - up * t * 0.5
	var size := Vector3(d.length(), t, w)
	if bld:
		bld.box(Vector3.ZERO, size, col, Transform3D(basis, c), false)
	if owner:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.transform = Transform3D(basis, c)
		owner.add_child(cs)


func _commit(b: AkademKit.Builder, mat: Material, n: String, inside: bool) -> MeshInstance3D:
	if b.count == 0:
		return null
	var mesh := b.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	if inside:
		mi.layers = VIS_IN
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_par.add_child(mi)
	return mi


static func _glow_mat(energy: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GLOW_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("energy", energy)
	return m


# ------------------------------------------------------------------ outside: the porch and the street

## A side wall of the lean-to porch: a slab from x0 to x1, its top falling from 3.0 at the tower to 2.6 in front;
## only the part from za to zb, from y0 up.
func _side_wall(x0: float, x1: float, col: Color, za := 0.0, zb := PORCH.end.y, y0 := 0.0) -> void:
	var top := func(z: float) -> float: return 3.0 - 0.4 * z / PORCH.end.y
	for x: float in [x0, x1]:
		var n := Vector3(-1, 0, 0) if x == x0 else Vector3(1, 0, 0)
		var pts := [Vector3(x, y0, za), Vector3(x, y0, zb), Vector3(x, top.call(zb), zb), Vector3(x, top.call(za), za)]
		var outside := is_equal_approx(x, PORCH.position.x) or is_equal_approx(x, PORCH.end.x)
		_poly(outb, pts, n, col if outside else Color("a4a8ab"))
	if is_equal_approx(zb, PORCH.end.y):
		_panel(outb, Vector3((x0 + x1) * 0.5, (y0 + 2.6) * 0.5, PORCH.end.y), Vector3.BACK, x1 - x0, 2.6 - y0, col)
	_shape(body if y0 < 0.01 else ceil_body, x0, x1, y0, 2.8, za, zb)


## Vertical ribs of the corrugated sheet on a face (facing n), from a to b along the face, height y0..y1.
func _ribs(a: Vector3, b: Vector3, y0: float, y1: float, n: Vector3, step := 0.22) -> void:
	var d := b - a
	var count := int(d.length() / step)
	for i in count:
		var p := a + d * ((i + 0.5) / count) + n * 0.015
		var half := Vector3(0.025, 0, 0.025) - n.abs() * 0.01
		_bx(outb, p.x - half.x, p.x + half.x, y0, y1, p.z - half.z, p.z + half.z, C_RIB)


func _porch() -> void:
	var front := PORCH.end.y
	var x0 := PORCH.position.x
	var x1 := PORCH.end.x
	# the back wall against the tower (inside the porch), the side walls (the doorway in the right one), the front
	_solid(outb, x0, x1, 0.0, 3.0, 0.0, 0.1, Color("a4a8ab"))
	_side_wall(x0, x0 + 0.1, C_CORR)
	_side_wall(x1 - 0.1, x1, C_CORR, 0.0, DOOR_Z.x)
	_side_wall(x1 - 0.1, x1, C_CORR, DOOR_Z.y, front - 0.1)
	_side_wall(x1 - 0.1, x1, C_CORR, DOOR_Z.x, DOOR_Z.y, DOOR_H)
	_solid(outb, x0, x1, 0.0, 2.6, front - 0.1, front, C_CORR)
	_ribs(Vector3(x0, 0, front), Vector3(x1, 0, front), 0.0, 2.6, Vector3.BACK)
	_ribs(Vector3(x0, 0, 0.1), Vector3(x0, 0, front), 0.0, 2.6, Vector3.LEFT)
	_ribs(Vector3(x1, 0, BOX_D), Vector3(x1, 0, DOOR_Z.x - 0.06), 0.0, 2.6, Vector3.RIGHT)
	_ribs(Vector3(x1, 0, DOOR_Z.y + 0.06), Vector3(x1, 0, front), 0.0, 2.6, Vector3.RIGHT)
	_ribs(Vector3(x1, 0, DOOR_Z.x), Vector3(x1, 0, DOOR_Z.y), DOOR_H + 0.1, 2.6, Vector3.RIGHT)
	# door frame
	for z: float in [DOOR_Z.x, DOOR_Z.y]:
		_bx(outb, x1 - 0.12, x1 + 0.04, 0.0, DOOR_H + 0.05, z - 0.05, z + 0.05, C_WHITE)
	_bx(outb, x1 - 0.12, x1 + 0.04, DOOR_H, DOOR_H + 0.08, DOOR_Z.x - 0.05, DOOR_Z.y + 0.05, C_WHITE)
	# the lean-to roof with snow on it
	_slope_box(outb, Vector3((x0 + x1) * 0.5, 3.08, -0.05), Vector3((x0 + x1) * 0.5, 2.68, front + 0.22), x1 - x0 + 0.3, 0.1,
		Color("6f7479"), ceil_body)
	_slope_box(outb, Vector3((x0 + x1) * 0.5, 3.24, -0.02), Vector3((x0 + x1) * 0.5, 2.83, front + 0.18), x1 - x0 + 0.2, 0.16,
		C_SNOW, null)
	_bx(outb, x0 - 0.1, x1 + 0.1, 2.56, 2.7, front + 0.12, front + 0.26, Color("5f6469"))   # gutter edge
	# inside: tiles on the top landing, a lamp, a handrail along the stairs
	_bx(outb, HOLE.end.x, x1 - 0.1, 0.0, 0.012, 0.1, front - 0.1, Color("9a958e"))
	_bx(outb, x0 + 0.1, x1 - 0.1, 2.55, 2.6, 0.1, front - 0.1, Color("b9bcbe"), true)   # inner ceiling
	_bx(glow_out, 3.4, 4.0, 2.5, 2.55, 1.0, 1.4, Color("fff3d6"))
	# the teal triangle on the left of the front, the sign over the door
	_poly(outb, [Vector3(x0 + 0.02, 2.55, front + 0.045), Vector3(x0 + 2.3, 2.55, front + 0.045), Vector3(x0 + 0.02, 0.35, front + 0.045)],
		Vector3.BACK, C_TEAL)
	_poly(outb, [Vector3(x0 + 0.02, 2.55, front + 0.05), Vector3(x0 + 1.0, 2.55, front + 0.05), Vector3(x0 + 0.02, 1.6, front + 0.05)],
		Vector3.BACK, C_TEAL_D)
	_bx(outb, SIGN_X - 0.75, SIGN_X + 0.75, 2.2, 2.55, front + 0.04, front + 0.08, C_WHITE)
	# the tall corrugated box on the right with the yellow triangle and the white cup logo
	var bx0 := x1
	var bx1 := x1 + 1.6
	var bh := 3.75   # under the tower's Co.Mein sign, which hangs above the porch
	_solid(outb, bx0, bx1, 0.0, bh, 0.0, BOX_D, C_CORR)
	_ribs(Vector3(bx0, 0, BOX_D), Vector3(bx1, 0, BOX_D), 0.0, bh, Vector3.BACK)
	_ribs(Vector3(bx1, 0, 0.0), Vector3(bx1, 0, BOX_D), 0.0, bh, Vector3.RIGHT)
	_bx(outb, bx0 - 0.05, bx1 + 0.05, bh, bh + 0.15, -0.02, BOX_D + 0.05, C_SNOW)
	var tz := BOX_D + 0.07
	var tri := [Vector3(6.0, 3.65, tz), Vector3(8.6, 3.65, tz), Vector3(7.95, 0.6, tz)]
	_poly(outb, tri, Vector3.BACK, C_YELLOW)
	var mid: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
	for i in 3:   # its thickness
		var a: Vector3 = tri[i]
		var b: Vector3 = tri[(i + 1) % 3]
		var n := (b - a).cross(Vector3.BACK).normalized()
		if n.dot((a + b) * 0.5 - mid) < 0.0:
			n = -n
		outb.quad(a, b, b - Vector3(0, 0, 0.08), a - Vector3(0, 0, 0.08), n, C_YELLOW.darkened(0.15))
	_bx(outb, 6.0, 8.6, 3.65, 3.73, tz - 0.08, tz + 0.03, C_SNOW)
	var lc := Vector3(7.55, 2.7, tz + 0.015)
	for i in 20:   # the white disc
		var a0 := TAU * i / 20.0
		var a1 := TAU * (i + 1) / 20.0
		outb.tri(lc, lc + Vector3(cos(a0), sin(a0), 0) * 0.55, lc + Vector3(cos(a1), sin(a1), 0) * 0.55, Vector3.BACK, Color.WHITE)
	var cup := Vector3(7.5, 2.7, tz + 0.025)   # a cup outline in the disc
	_bx(outb, cup.x - 0.2, cup.x + 0.16, cup.y - 0.24, cup.y - 0.18, cup.z, cup.z + 0.01, C_YELLOW)
	_bx(outb, cup.x - 0.2, cup.x - 0.14, cup.y - 0.24, cup.y + 0.18, cup.z, cup.z + 0.01, C_YELLOW)
	_bx(outb, cup.x + 0.1, cup.x + 0.16, cup.y - 0.24, cup.y + 0.18, cup.z, cup.z + 0.01, C_YELLOW)
	_bx(outb, cup.x + 0.16, cup.x + 0.3, cup.y - 0.06, cup.y + 0.1, cup.z, cup.z + 0.01, C_YELLOW)
	for k in 3:   # steam
		_bx(outb, cup.x - 0.12 + k * 0.1, cup.x - 0.09 + k * 0.1, cup.y + 0.24, cup.y + 0.38, cup.z, cup.z + 0.01, C_YELLOW)


func _street() -> void:
	# grey stone cladding at the foot of the tower on both sides of the porch
	for span: Vector2 in [Vector2(-4.5, PORCH.position.x), Vector2(PORCH.end.x + 1.6, 8.62)]:   # the end wall: -4.6 .. 8.67
		for r in 3:
			var x := span.x - (0.15 if r % 2 else 0.0)
			while x < span.y - 0.04:
				var x0 := maxf(x, span.x)
				var w := minf(_rnd.randf_range(0.25, 0.5), span.y - x0)
				var g := _rnd.randf_range(-0.06, 0.06)
				_bx(outb, x0, x0 + w - 0.02, r * 0.3, r * 0.3 + 0.28, 0.0, 0.05 + _rnd.randf() * 0.02,
					Color(0.48 + g, 0.49 + g, 0.5 + g))
				x = x0 + w
	# snow along the porch and in drifts by the walls
	_bx(outb, PORCH.position.x - 0.3, PORCH.end.x - 0.4, 0.0, 0.14, PORCH.end.y, PORCH.end.y + 0.35, C_SNOW)
	outb.blob(Vector3(-0.5, 0.0, 1.6), Vector3(0.9, 0.35, 1.2), C_SNOW, 7)
	outb.blob(Vector3(0.9, 0.0, 2.9), Vector3(0.6, 0.22, 0.4), C_SNOW, 6)
	# a chalkboard on legs by the road
	var ab := Vector3(4.0, 0.0, 3.35)
	for s: float in [-1.0, 1.0]:
		_slope_box(outb, ab + Vector3(0, 1.0, 0), ab + Vector3(0, 0.0, s * 0.32), 0.62, 0.03, Color("3a2c22"), null)
	# a bin
	outb.cyl(Vector3(0.25, 0.0, 2.95), 0.24, 0.27, 0.85, 8, Color("3d4347"))
	outb.cyl(Vector3(0.25, 0.85, 2.95), 0.29, 0.29, 0.05, 8, Color("2c3134"))
	outb.blob(Vector3(0.25, 0.9, 2.95), Vector3(0.26, 0.07, 0.26), C_SNOW, 6)
	_shape(body, 0.0, 0.5, 0.0, 0.9, 2.7, 3.2)
	if Models.exists("spruce"):
		var tree := Models.instance("spruce")
		root.add_child(tree)
		tree.position = Vector3(-1.5, 0.0, 3.2)
		tree.scale = Vector3.ONE * 0.85
		_shape(body, -1.75, -1.25, 0.0, 2.0, 2.95, 3.45)


# ------------------------------------------------------------------ the stairs

func _stairs() -> void:
	var rise := (0.0 - V) / STAIR_STEPS
	var run := (HOLE.end.x - 1.0) / STAIR_STEPS
	for i in STAIR_STEPS:
		var xa := 1.0 + i * run
		var top := V + (i + 1) * rise
		_bx(sb, xa, xa + run, top - rise - 0.02, top, HOLE.position.y, HOLE.end.y, Color("55585c") if i % 2 else Color("5c5f63"))
		_bx(sb, xa, xa + 0.04, top - 0.01, top + 0.004, HOLE.position.y, HOLE.end.y, Color("c9a227"))   # nosing
	# the walking surface: a ramp through the nosings, then flat to the slab edge
	_slope_box(null, Vector3(1.0 - run, V, (HOLE.position.y + HOLE.end.y) * 0.5), Vector3(HOLE.end.x - run, 0.0, (HOLE.position.y + HOLE.end.y) * 0.5),
		HOLE.size.y, 0.4, Color.WHITE, body)
	# flat from exactly where the ramp reaches the floor: an edge sticking up over the ramp stops him like a wall
	_shape(body, HOLE.end.x - run, HOLE.end.x, -0.4, 0.0, HOLE.position.y, HOLE.end.y)
	# the landing at the foot and its walls; the stairwell walls up to the street
	_solid(sb, -0.6, 1.2, V - 0.4, V, 0.0, HOLE.end.y, Color("55585c"))
	_solid(sb, -0.8, -0.6, V - 0.5, 0.0, 0.0, HOLE.end.y + 0.2, C_WALL)
	_solid(sb, -0.8, HOLE.end.x, V - 0.5, 0.0, HOLE.end.y, HOLE.end.y + 0.2, Color("8a8e91"))
	_solid(sb, 1.2, HOLE.end.x, V - 0.5, 0.0, 0.0, 0.1, C_WALL)   # under the tower's wall; the hall opens behind the landing
	_bx(sb, -0.6, HOLE.position.x, SLAB - 0.01, SLAB, 0.0, HOLE.end.y, C_SLAB, true)
	# handrail on the front wall, following the stairs
	var hz := HOLE.end.y - 0.06
	_slope_box(sb, Vector3(0.9, V + 0.95, hz), Vector3(HOLE.end.x, 0.95, hz), 0.05, 0.05, C_CHROME, null)
	# posters going down
	for i in 3:
		var x := 1.6 + i * 1.2
		var y := V + (x - 1.0) / (HOLE.end.x - 1.0) * (0.0 - V) + 1.25
		_panel(sb, Vector3(x, y, HOLE.position.y + 0.006), Vector3.BACK, 0.5, 0.5, [C_PINK, C_YELLOW, C_TEAL][i])


## The grannies' way in. The baked mesh cannot get through the 1.4 m door or the landing's 1.8 m opening (0.5 m
## cells, a 0.5 m agent radius, a frame at an angle to the cells): a hand-made strip goes from the doorway over
## the porch floor and down the stairs to the landing, and two links join it to the street and to the hall.
## Polygons are clockwise seen from above, like the baked ones; shared edges share vertex indices.
func _entry_nav() -> void:
	var run := (HOLE.end.x - 1.0) / STAIR_STEPS
	var xs := HOLE.end.x - run        # the top of the stairs' walking ramp
	var xl := 1.0 - run               # its foot, on the landing
	var z0 := HOLE.position.y + 0.45
	var z1 := HOLE.end.y - 0.45
	var xd := PORCH.end.x - 0.35      # the porch's floor, up to the doorway
	var nm := NavigationMesh.new()
	nm.cell_size = 0.5                # as the map's: the server warns about a mismatch
	nm.cell_height = 0.25
	nm.vertices = PackedVector3Array([
		Vector3(-0.15, V, z0), Vector3(xl, V, z0), Vector3(xl, V, z1), Vector3(-0.15, V, z1),   # 0-3 landing
		Vector3(xs, 0.0, z0), Vector3(xs, 0.0, z1),                                             # 4-5 stairs' top
		Vector3(xd, 0.0, z0), Vector3(xd, 0.0, z1)])                                            # 6-7 porch
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nm.add_polygon(PackedInt32Array([1, 4, 5, 2]))
	nm.add_polygon(PackedInt32Array([4, 6, 7, 5]))
	var region := NavigationRegion3D.new()
	region.name = "EntryNav"
	region.navigation_mesh = nm
	root.add_child(region)
	var door_mid := (DOOR_Z.x + DOOR_Z.y) * 0.5
	for ends: Array in [[Vector3(PORCH.end.x + 2.0, 0.0, door_mid), Vector3(PORCH.end.x - 0.6, 0.0, door_mid)],   # street - porch
			[Vector3(0.3, V, 1.0), Vector3(0.3, V, -0.9)]]:                                        # landing - hall
		var link := NavigationLink3D.new()
		link.bidirectional = true
		link.start_position = ends[0]
		link.end_position = ends[1]
		region.add_child(link)


# ------------------------------------------------------------------ the hall (left room)

func _hall() -> void:
	# floor, the platform at the entrance with its two steps down, the walls
	_solid(inb, -0.6, 15.6, F - 0.4, F, -7.6, 0.0, C_FLOOR)
	_bx(inb, -0.6, 2.4, F, V, -2.2, 0.0, Color("5a5d61"))
	_bx(inb, -0.6, 2.75, F, V - 0.2, -2.55, 0.0, Color("515458"))
	_bx(inb, 0.0, 1.8, V, V + 0.008, -1.9, -0.3, Color("3f6f6e"))   # a teal mat on the platform
	_bx(inb, -0.6, 2.4, V - 0.015, V - 0.01, -2.205, -2.17, Color("c9a227"))
	_bx(inb, -0.6, 2.75, V - 0.215, V - 0.21, -2.555, -2.52, Color("c9a227"))
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([
		Vector3(-0.6, V, -2.2), Vector3(2.4, V, -2.2), Vector3(2.4, V, 0.0), Vector3(-0.6, V, 0.0),
		Vector3(-0.6, F, -2.9), Vector3(3.1, F, -2.9), Vector3(3.1, F, 0.0),
		Vector3(-0.6, F - 0.1, -2.9), Vector3(3.1, F - 0.1, -2.9), Vector3(3.1, F - 0.1, 0.0), Vector3(-0.6, F - 0.1, 0.0)])
	var hcs := CollisionShape3D.new()
	hcs.shape = hull
	body.add_child(hcs)
	_solid(inb, -0.8, 15.6, F, SLAB, -7.8, -7.6, C_WALL)          # inner wall (the mural)
	_solid(inb, -0.8, 15.6, F, 0.0, 0.0, 0.1, C_WALL)              # the right wall (behind the bar)
	# the left wall, the front under the tower's wall: open from the landing onto the entrance platform
	_solid(inb, -0.8, -0.6, F - 0.4, 0.0, -7.8, -1.8, C_WALL)
	_solid(inb, -0.8, -0.6, SLAB, 0.0, -1.8, 0.0, C_WALL)
	_solid(inb, -0.8, -0.6, F - 0.4, V, -1.8, 0.0, C_WALL)
	_solid(inb, 15.4, 15.6, F, SLAB, -8.6, -4.8, C_WALL)
	_solid(inb, 15.4, 15.6, F, SLAB, -2.6, 5.8, C_WALL)
	_solid(inb, 15.4, 15.6, F + 2.2, SLAB, -4.8, -2.6, C_WALL)    # over the arch to the pink room
	_bx(inb, 15.35, 15.65, F + 2.15, F + 2.22, -4.85, -2.55, C_TEAL)
	# a darker band low on the walls
	_panel(inb, Vector3(-0.59, F + 0.45, -4.9), Vector3.RIGHT, 5.4, 0.9, C_WALL_LOW)
	_panel(inb, Vector3(7.5, F + 0.45, -7.59), Vector3.BACK, 16.0, 0.9, C_WALL_LOW)
	# teal geometric shapes on the grey walls
	var n := Vector3.RIGHT
	_poly(inb, [Vector3(-0.585, F + 2.45, -7.5), Vector3(-0.585, F + 2.45, -5.4), Vector3(-0.585, F + 1.0, -7.5)], n, C_TEAL)
	var m := Vector3.BACK
	_poly(inb, [Vector3(13.0, F + 2.45, -7.585), Vector3(15.4, F + 2.45, -7.585), Vector3(15.4, F + 0.95, -7.585)], m, C_TEAL)
	_poly(inb, [Vector3(13.6, F + 0.95, -7.58), Vector3(15.0, F + 0.95, -7.58), Vector3(14.3, F + 1.9, -7.58)], m, C_TEAL_D)
	_poly(inb, [Vector3(15.39, F + 2.45, -7.4), Vector3(15.39, F + 2.45, -5.2), Vector3(15.39, F + 1.1, -7.4)], Vector3.LEFT, C_TEAL)
	# the hexagon strip along the bar is a textured quad (_textures); a dark edge where it meets the concrete
	_bx(inb, 3.0, 15.4, F, F + 0.006, -4.24, -4.2, Color("2b2d30"))


# ------------------------------------------------------------------ the bar

func _bar() -> void:
	var x0 := 3.6
	var x1 := 14.6
	var top := F + 1.1
	# the counter: body, wood top, the pink neon edge, a footrest
	_solid(inb, x0, x1, F, top, -1.75, -1.1, Color("34383c"))
	_bx(inb, x0 - 0.08, x1 + 0.08, top, top + 0.05, -1.86, -1.0, C_WOOD)
	_bx(glow, x0 - 0.05, x1 + 0.05, top - 0.04, top - 0.01, -1.79, -1.765, Color("ff3fa0"))
	_bx(glow, x0 - 0.075, x0 - 0.05, F + 0.05, top - 0.01, -1.77, -1.1, Color("ff3fa0"))
	_bx(inb, x0, x1, F + 0.22, F + 0.26, -1.92, -1.88, C_CHROME)
	for k in 6:
		var fx := x0 + 0.3 + k * (x1 - x0 - 0.6) / 5.0
		_bx(inb, fx - 0.015, fx + 0.015, F, F + 0.24, -1.91, -1.77, C_CHROME)
	# the back bar: a low cabinet, shelves of bottles, the menu board, the glowing fridge
	_solid(inb, x0, 12.5, F, F + 0.9, -0.45, 0.0, Color("2d4c4e"))
	_bx(inb, x0, 12.5, F + 0.9, F + 0.94, -0.5, 0.0, C_WOOD)
	for span: Vector2 in [Vector2(x0, 7.0), Vector2(10.0, 12.4)]:
		for s in 3:
			var y := F + 1.3 + s * 0.42
			_bx(inb, span.x, span.y, y - 0.03, y, -0.28, 0.0, C_WOOD.darkened(0.1))
			var bx := span.x + 0.08
			while bx < span.y - 0.08:
				_bottle(Vector3(bx, y, -0.14))
				bx += _rnd.randf_range(0.11, 0.17)
	_bx(inb, 7.15, 9.85, F + 1.18, F + 2.32, -0.04, 0.0, Color("6b4a2e"))   # the menu board frame (texture on it)
	# the fridge with drinks
	_solid(inb, 12.6, 14.4, F, F + 2.05, -0.62, 0.0, Color("dfe3e6"))
	_bx(glow, 12.7, 14.3, F + 0.15, F + 1.9, -0.64, -0.63, Color("bfe8ff"))
	_bx(inb, 12.6, 12.7, F, F + 2.05, -0.8, -0.62, Color("dfe3e6"))
	_bx(inb, 14.3, 14.4, F, F + 2.05, -0.8, -0.62, Color("dfe3e6"))
	_bx(inb, 12.7, 14.3, F, F + 0.15, -0.8, -0.62, Color("dfe3e6"))
	_shape(body, 12.6, 14.4, F, F + 2.05, -0.8, -0.62)
	for s in 4:
		var y := F + 0.3 + s * 0.42
		_bx(inb, 12.7, 14.3, y - 0.015, y, -0.78, -0.64, Color("9aa4aa"))
		var fx := 12.8
		while fx < 14.2:
			var col: Color = [Color("e8a93a"), Color("3a8f4a"), Color("d9343f"), Color("f2e8c9"), Color("2f6fb8")][_rnd.randi() % 5]
			inb.cyl(Vector3(fx, y, -0.71), 0.035, 0.035, 0.24, 6, col)
			fx += 0.1
	_bx(inb, 12.6, 14.4, F + 2.05, F + 2.15, -0.82, 0.0, Color("e8475f"))
	# on the counter: taps, an espresso machine, the till, glasses, a bottle of cider by the glass
	for k in 4:
		var tx := 5.6 + k * 0.22
		_bx(inb, tx - 0.02, tx + 0.02, top + 0.05, top + 0.42, -1.25, -1.21, C_CHROME)
		_bx(inb, tx - 0.025, tx + 0.025, top + 0.42, top + 0.6, -1.26, -1.2, [C_PINK, C_YELLOW, C_TEAL, C_WHITE][k])
	_bx(inb, 5.45, 6.45, top + 0.38, top + 0.42, -1.27, -1.19, C_CHROME)
	_bx(inb, 11.6, 12.3, top + 0.05, top + 0.5, -1.4, -1.05, C_CHROME)
	_bx(inb, 11.65, 12.25, top + 0.5, top + 0.55, -1.38, -1.07, Color("e8475f"))
	_bx(inb, 4.0, 4.4, top + 0.05, top + 0.25, -1.4, -1.15, C_DARK)
	_bx(inb, 4.05, 4.35, top + 0.25, top + 0.38, -1.32, -1.28, Color("3a4248"))
	_bx(glow, 4.08, 4.32, top + 0.27, top + 0.36, -1.335, -1.33, Color("6fd0ff"))
	for k in 7:
		var gx := 10.0 + k * 0.13
		inb.cyl(Vector3(gx, top + 0.05, -1.2), 0.035, 0.04, 0.13, 6, Color("d6e2e5"))
	inb.cyl(Vector3(CIDER_AT.x + 0.22, top + 0.05, CIDER_AT.z + 0.05), 0.04, 0.04, 0.2, 7, Color("2f6b3a"))
	inb.cyl(Vector3(CIDER_AT.x + 0.22, top + 0.25, CIDER_AT.z + 0.05), 0.04, 0.015, 0.06, 7, Color("2f6b3a"))
	inb.cyl(Vector3(CIDER_AT.x + 0.22, top + 0.31, CIDER_AT.z + 0.05), 0.016, 0.016, 0.04, 6, C_YELLOW)
	_bx(inb, CIDER_AT.x - 0.07, CIDER_AT.x + 0.07, top + 0.05, top + 0.056, CIDER_AT.z - 0.07, CIDER_AT.z + 0.07, Color("f2f0ea"))
	# white stools along the counter; none in front of the cider (he stands there)
	var sx := x0 + 0.5
	while sx < x1 - 0.2:
		if absf(sx - CIDER_AT.x) > 0.55:
			_stool(Vector3(sx, F, -2.25))
		sx += 0.92
	# the "CO.MEIN CAFÉ" vertical sign on the wall at the end of the bar
	_bx(inb, 15.28, 15.4, F + 0.35, F + 2.35, -0.95, -0.45, C_DARK)
	_bx(glow, 15.26, 15.28, F + 0.38, F + 2.32, -0.93, -0.47, Color("e8e6dc"))
	# fairy lights over the back bar
	_garland(Vector3(x0, F + 2.4, -0.06), Vector3(x1 + 0.6, F + 2.4, -0.06), 0.18, [Color("5f7bff"), Color("b05cff"), Color("4fd6ff")])


func _bottle(p: Vector3) -> void:
	var cols := [Color("2f6b3a"), Color("6b3a1f"), Color("c9d3d6"), Color("b07a2a"), Color("1f4f2a"), Color("7a1f2a"), Color("2a4f7a")]
	var col: Color = cols[_rnd.randi() % cols.size()]
	var h := _rnd.randf_range(0.18, 0.26)
	var r := _rnd.randf_range(0.03, 0.04)
	inb.cyl(p, r, r, h, 6, col)
	inb.cyl(p + Vector3(0, h, 0), r, 0.012, 0.06, 6, col)
	inb.cyl(p + Vector3(0, h + 0.06, 0), 0.013, 0.013, 0.04, 5, col.lightened(0.3))


func _stool(p: Vector3) -> void:
	inb.cyl(p, 0.2, 0.2, 0.025, 10, C_WHITE)
	inb.cyl(p + Vector3(0, 0.025, 0), 0.03, 0.03, 0.7, 6, C_CHROME)
	inb.cyl(p + Vector3(0, 0.3, 0), 0.17, 0.17, 0.02, 10, C_CHROME)
	inb.cyl(p + Vector3(0, 0.72, 0), 0.19, 0.2, 0.06, 10, C_WHITE)
	_shape(props_body, p.x - 0.2, p.x + 0.2, p.y, p.y + 0.78, p.z - 0.2, p.z + 0.2)


## Fairy lights: little glowing beads sagging between a and b.
func _garland(a: Vector3, b: Vector3, sag: float, cols: Array) -> void:
	var n := int(a.distance_to(b) / 0.22)
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var c: Color = cols[i % cols.size()]
		_bx(glow, p.x - 0.018, p.x + 0.018, p.y - 0.018, p.y + 0.018, p.z - 0.018, p.z + 0.018, c)


# ------------------------------------------------------------------ sofa, tables, chairs

func _lounge() -> void:
	# the long sofa along the inner wall, cushions on it
	_solid(inb, 0.4, 14.8, F, F + 0.45, -7.6, -6.95, C_SOFA)
	_bx(inb, 0.4, 14.8, F + 0.45, F + 1.05, -7.6, -7.38, C_SOFA.darkened(0.1))
	_bx(inb, 0.45, 14.75, F + 0.42, F + 0.5, -7.38, -6.97, C_SOFA.lightened(0.08))
	var cx := 0.8
	var k := 0
	while cx < 14.4:
		var col: Color = [Color("c9a43a"), Color("d9577f"), Color("2e9c98"), Color("e6e3dc")][k % 4]
		var w := _rnd.randf_range(0.38, 0.5)
		_bx(inb, cx, cx + w, F + 0.5, F + 0.92, -7.37, -7.22, col)
		cx += w + _rnd.randf_range(0.5, 1.3)
		k += 1
	# yellow plywood tables on pink angular frames, plastic chairs
	var chair_cols := [C_WHITE, Color("9aa0a4"), Color("3f7fc8"), C_WHITE, Color("3f7fc8"), Color("9aa0a4")]
	for i in 5:
		var tx := 2.2 + i * 2.7
		_table(Vector3(tx, F, -6.35), 1.25, 0.7, Vector3.RIGHT)
		_chair(Vector3(tx - 0.33, F, -5.55), _rnd.randf_range(-0.15, 0.15), chair_cols[i])
		_chair(Vector3(tx + 0.33, F, -5.55), _rnd.randf_range(-0.3, 0.3), chair_cols[(i + 3) % 6])
		# mugs and a napkin holder on it
		inb.cyl(Vector3(tx - 0.3, F + 0.78, -6.3), 0.04, 0.04, 0.1, 6, C_WHITE)
		_bx(inb, tx + 0.15, tx + 0.27, F + 0.78, F + 0.9, -6.42, -6.32, C_CHROME)
	# a round high table by the platform
	inb.cyl(Vector3(1.0, F, -3.9), 0.25, 0.25, 0.03, 10, C_DARK)
	inb.cyl(Vector3(1.0, F + 0.03, -3.9), 0.04, 0.04, 1.0, 6, C_PINK)
	inb.cyl(Vector3(1.0, F + 1.03, -3.9), 0.4, 0.4, 0.04, 12, C_PLY)
	_shape(body, 0.6, 1.4, F, F + 1.07, -4.3, -3.5)
	_stool(Vector3(1.0, F, -4.6))


## A table: plywood top w x d (w along `along`), pink A-frames at its ends.
func _table(p: Vector3, w: float, d: float, along: Vector3) -> void:
	var top := 0.75
	var ax := along.x != 0.0
	var hw := w * 0.5
	var hd := d * 0.5
	var sx := hw if ax else hd
	var sz := hd if ax else hw
	_bx(inb, p.x - sx, p.x + sx, p.y + top - 0.035, p.y + top, p.z - sz, p.z + sz, C_PLY)
	_bx(inb, p.x - sx + 0.01, p.x + sx - 0.01, p.y + top - 0.045, p.y + top - 0.035, p.z - sz + 0.01, p.z + sz - 0.01, C_PLY.darkened(0.25))
	for s: float in [-1.0, 1.0]:
		var e := (hw - 0.12) * s
		var c := p + (Vector3(e, 0, 0) if ax else Vector3(0, 0, e))
		var across := Vector3(0, 0, 1) if ax else Vector3(1, 0, 0)
		for q: float in [-1.0, 1.0]:
			var foot := c + across * q * (hd - 0.04)
			var head := c + across * q * 0.08 + Vector3(0, top - 0.045, 0)
			_strut(foot, head, 0.03, C_PINK)
		_strut(c + across * (hd - 0.06) + Vector3(0, 0.25, 0), c - across * (hd - 0.06) + Vector3(0, 0.25, 0), 0.025, C_PINK)
	_shape(body, p.x - sx, p.x + sx, p.y, p.y + top, p.z - sz, p.z + sz)


## A thin square rod from a to b.
func _strut(a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(x, y, x.cross(y))
	inb.box(Vector3.ZERO, Vector3(t, d.length(), t), col, Transform3D(basis, (a + b) * 0.5), false)


## A plastic chair at p facing yaw (0 = facing -Z).
func _chair(p: Vector3, yaw: float, col: Color) -> void:
	var t := Transform3D(Basis(Vector3.UP, yaw), p)
	inb.box(Vector3(0, 0.44, 0), Vector3(0.44, 0.04, 0.42), col, t, false)
	inb.box(Vector3(0, 0.7, 0.16), Vector3(0.44, 0.48, 0.04), col, t * Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3.ZERO), false)
	for lx: float in [-0.19, 0.19]:
		for lz: float in [-0.18, 0.18]:
			inb.box(Vector3(lx, 0.21, lz), Vector3(0.035, 0.42, 0.035), col.darkened(0.1), t, false)
	var c := t * Vector3(0, 0, 0.02)
	_shape(props_body, c.x - 0.24, c.x + 0.24, p.y, p.y + 0.95, c.z - 0.24, c.z + 0.24)


# ------------------------------------------------------------------ coat hangers on the left wall

func _hangers() -> void:
	var x := -0.6
	_bx(inb, x, x + 0.06, F + 1.72, F + 1.8, -6.9, -2.9, C_WOOD)
	_bx(inb, x, x + 0.03, F + 1.95, F + 1.99, -6.9, -2.9, C_WOOD.darkened(0.2))   # hat shelf
	_bx(inb, x, x + 0.3, F + 1.99, F + 2.02, -6.9, -2.9, C_WOOD)
	var z := -6.7
	var cols := [Color("23324f"), Color("7b2330"), Color("6b6a45"), Color("1e1f22"), Color("4e6b7a"), Color("8a5a2b"), Color("2c4a35")]
	var i := 0
	while z < -3.1:
		_bx(inb, x + 0.05, x + 0.13, F + 1.62, F + 1.72, z - 0.015, z + 0.015, C_CHROME)
		if _rnd.randf() < 0.75:
			var col: Color = cols[i % cols.size()]
			var lean := _rnd.randf_range(-0.08, 0.08)
			var t := Transform3D(Basis(Vector3.RIGHT, lean), Vector3(x + 0.2, F + 1.15, z))
			inb.box(Vector3.ZERO, Vector3(0.22, 0.95, 0.42), col, t, false)
			inb.box(Vector3(0, 0.44, 0), Vector3(0.16, 0.1, 0.3), col.darkened(0.2), t, false)
			if _rnd.randf() < 0.4:   # a scarf
				inb.box(Vector3(0.12, 0.2, 0.05), Vector3(0.03, 0.6, 0.1), [C_YELLOW, C_PINK, C_TEAL][i % 3], t, false)
		z += _rnd.randf_range(0.45, 0.62)
		i += 1
	# a hat and a forgotten bag on the shelf, a shoe rack below
	inb.cyl(Vector3(x + 0.15, F + 2.02, -5.6), 0.13, 0.1, 0.12, 8, Color("2a2a2e"))
	_bx(inb, x + 0.02, x + 0.28, F + 2.02, F + 2.2, -4.4, -4.0, Color("8c3b5c"))
	_bx(inb, x, x + 0.35, F, F + 0.3, -6.6, -3.4, C_WOOD.darkened(0.25))
	_shape(body, x, x + 0.4, F, F + 2.0, -6.9, -2.9)


# ------------------------------------------------------------------ the pink room

func _room2() -> void:
	var x0 := 15.6
	var x1 := 28.6
	var z0 := -8.4
	var z1 := 1.4
	_solid(inb, x0, x1, F - 0.4, F, z0, z1, Color("3d3438"))
	_solid(inb, 15.4, 28.8, F, SLAB, -8.6, z0, C_MAGENTA)
	_solid(inb, x1, 28.8, F, SLAB, -8.6, 1.6, C_MAGENTA)
	_solid(inb, 17.6, 28.8, F, SLAB, z1, 1.6, C_MAGENTA)
	# the room side of the dividing wall is pink, the arch has a pink frame
	_panel(inb, Vector3(15.61, (F + SLAB) * 0.5, -6.6), Vector3.RIGHT, 3.6, SLAB - F, Color("d9558f"))
	_panel(inb, Vector3(15.61, (F + SLAB) * 0.5, -0.6), Vector3.RIGHT, 4.0, SLAB - F, Color("d9558f"))
	_panel(inb, Vector3(15.61, (F + 2.2 + SLAB) * 0.5, -3.7), Vector3.RIGHT, 2.2, SLAB - F - 2.2, Color("d9558f"))
	# pink accent stripe along the walls
	_panel(inb, Vector3(22.1, F + 0.95, z0 + 0.01), Vector3.BACK, 13.0, 0.08, Color("ff7fb5"))
	_panel(inb, Vector3(23.1, F + 0.95, z1 - 0.01), Vector3.FORWARD, 11.0, 0.08, Color("ff7fb5"))
	# the orange triangulated far wall
	var oranges := [Color("f28c28"), Color("e9762a"), Color("f6a040"), Color("d9651f"), Color("f4b25a")]
	var cols := 8
	var rows := 3
	var zw := (z1 - z0) / cols
	var yh := (SLAB - F) / rows
	for r in rows:
		for c in cols:
			var za := z0 + c * zw
			var ya := F + r * yh
			var p00 := Vector3(x1 - 0.01, ya, za)
			var p10 := Vector3(x1 - 0.01, ya, za + zw)
			var p01 := Vector3(x1 - 0.01, ya + yh, za)
			var p11 := Vector3(x1 - 0.01, ya + yh, za + zw)
			var mid := Vector3(x1 - 0.12 - _rnd.randf() * 0.1, ya + yh * 0.5, za + zw * 0.5)
			var quads := [[p00, p10], [p10, p11], [p11, p01], [p01, p00]]
			for qi in 4:
				var a: Vector3 = quads[qi][0]
				var b: Vector3 = quads[qi][1]
				var n := (b - a).cross(mid - a).normalized()
				if n.x > 0.0:
					n = -n
				inb.tri(a, b, mid, n, oranges[(r * 7 + c * 3 + qi) % oranges.size()])
	# two long tables with chairs on both sides, laptops and mugs
	for tz: float in [-6.2, -2.0]:
		_table(Vector3(22.0, F, tz), 7.6, 0.85, Vector3.RIGHT)
		for i in 7:
			var cx := 18.9 + i * 1.05
			_chair(Vector3(cx, F, tz - 0.75), PI + _rnd.randf_range(-0.2, 0.2), [C_WHITE, Color("3f7fc8"), Color("e6e3dc")][i % 3])
			_chair(Vector3(cx + 0.3, F, tz + 0.75), _rnd.randf_range(-0.2, 0.2), [Color("9aa0a4"), C_WHITE, Color("3f7fc8")][i % 3])
			if i % 2 == 0:
				_laptop(Vector3(cx, F + 0.75, tz - 0.12), i % 4 == 0)
			else:
				inb.cyl(Vector3(cx + 0.1, F + 0.75, tz + 0.15), 0.04, 0.04, 0.1, 6, [C_PINK, C_YELLOW, C_WHITE][i % 3])
	# bean bags in the far corner
	inb.blob(Vector3(27.5, F + 0.3, 0.4), Vector3(0.55, 0.32, 0.55), Color("e05a97"), 7)
	inb.blob(Vector3(26.5, F + 0.28, 0.7), Vector3(0.5, 0.3, 0.5), C_YELLOW, 7)
	_shape(props_body, 26.0, 28.1, F, F + 0.6, -0.2, 1.2)
	# the little fir tree in the corner by the corridor, with ornaments and a star
	var tp := Vector3(18.5, F, 0.6)
	_bx(inb, tp.x - 0.22, tp.x + 0.22, F, F + 0.3, tp.z - 0.22, tp.z + 0.22, Color("8c3b2e"))
	for t in 4:
		inb.cyl(tp + Vector3(0, 0.3 + t * 0.32, 0), 0.62 - t * 0.13, 0.05, 0.6 - t * 0.06, 8, Color("1f5a33").lightened(t * 0.04))
	_bx(glow, tp.x - 0.06, tp.x + 0.06, F + 1.55, F + 1.7, tp.z - 0.06, tp.z + 0.06, Color("ffd34d"))
	for k in 14:
		var a := _rnd.randf() * TAU
		var h := _rnd.randf_range(0.4, 1.3)
		var rr := (0.62 - (h - 0.3) * 0.42) * 0.9
		var p := tp + Vector3(cos(a) * rr, h, sin(a) * rr)
		var c: Color = [Color("ff4d6d"), Color("4fd6ff"), Color("ffd34d"), Color("b05cff")][k % 4]
		_bx(glow, p.x - 0.03, p.x + 0.03, p.y - 0.03, p.y + 0.03, p.z - 0.03, p.z + 0.03, c)
	_shape(body, tp.x - 0.4, tp.x + 0.4, F, F + 1.6, tp.z - 0.4, tp.z + 0.4)
	# garlands along the pink walls
	_garland(Vector3(16.0, F + 2.35, z0 + 0.06), Vector3(28.3, F + 2.35, z0 + 0.06), 0.2, [Color("ff5fb0"), Color("5f7bff")])
	_garland(Vector3(18.0, F + 2.35, z1 - 0.06), Vector3(28.3, F + 2.35, z1 - 0.06), 0.2, [Color("b05cff"), Color("4fd6ff")])
	# the neon sign's backplate
	_bx(inb, 20.4, 24.6, F + 1.45, F + 2.2, z0, z0 + 0.03, Color("1d1a22"))


func _laptop(p: Vector3, open_glow: bool) -> void:
	_bx(inb, p.x - 0.17, p.x + 0.17, p.y, p.y + 0.02, p.z - 0.12, p.z + 0.12, Color("b9bec3"))
	var t := Transform3D(Basis(Vector3.RIGHT, -0.25), p + Vector3(0, 0.0, 0.12))
	inb.box(Vector3(0, 0.12, 0.0), Vector3(0.34, 0.23, 0.015), Color("aeb3b8"), t, false)
	if open_glow:
		glow.box(Vector3(0, 0.12, -0.01), Vector3(0.3, 0.19, 0.004), Color("7fb8ff"), t, false)
	else:
		inb.box(Vector3(0, 0.12, -0.01), Vector3(0.3, 0.19, 0.004), Color("1c2330"), t, false)


# ------------------------------------------------------------------ the corridor to the WCs

func _corridor() -> void:
	var x0 := 15.6
	var x1 := 17.6
	var z0 := 1.4
	var z1 := 5.6
	_solid(inb, x0, x1, F - 0.4, F, z0, z1, Color("6b6f72"))
	_solid(inb, x1, x1 + 0.2, F, SLAB, 1.6, 5.8, Color("dadcd8"))
	_solid(inb, 15.4, x1 + 0.2, F, SLAB, z1, z1 + 0.2, Color("dadcd8"))
	_panel(inb, Vector3(x0 + 0.01, (F + SLAB) * 0.5, 3.5), Vector3.RIGHT, 4.2, SLAB - F, Color("dadcd8"))
	_panel(inb, Vector3(x0 + 0.012, F + 1.3, 3.5), Vector3.RIGHT, 4.2, 0.06, C_TEAL)
	_panel(inb, Vector3(x1 - 0.012, F + 1.3, 3.5), Vector3.LEFT, 4.2, 0.06, C_TEAL)
	_bx(inb, x0, x1, GRID - 0.02, GRID, z0, z1, Color("e8e8e4"), true)
	_bx(inb, 15.4, x1 + 0.2, SLAB - 0.01, SLAB, z0, z1 + 0.2, C_SLAB, true)   # the street's ground has no underside
	# two WC doors on the left wall
	for dz: float in [2.6, 4.3]:
		_bx(inb, x0, x0 + 0.06, F, F + 2.05, dz - 0.45, dz + 0.45, Color("e6e6e2"))
		_bx(inb, x0 + 0.06, x0 + 0.09, F + 0.02, F + 2.0, dz - 0.4, dz + 0.4, C_TEAL_D)
		_bx(inb, x0 + 0.09, x0 + 0.14, F + 1.0, F + 1.04, dz + 0.22, dz + 0.34, C_CHROME)
		_bx(inb, x0 + 0.09, x0 + 0.1, F + 1.6, F + 1.85, dz - 0.12, dz + 0.12, C_WHITE)
	# the washbasin with a mirror at the end
	_solid(inb, x0 + 0.4, x1 - 0.4, F, F + 0.85, z1 - 0.5, z1, Color("3d4347"))
	_bx(inb, x0 + 0.45, x1 - 0.45, F + 0.85, F + 0.9, z1 - 0.52, z1, Color("f2f2ee"))
	_bx(inb, x0 + 0.75, x1 - 0.75, F + 0.86, F + 0.9, z1 - 0.42, z1 - 0.12, Color("cfd6d9"))
	_bx(inb, (x0 + x1) * 0.5 - 0.02, (x0 + x1) * 0.5 + 0.02, F + 0.9, F + 1.1, z1 - 0.08, z1 - 0.04, C_CHROME)
	_bx(inb, (x0 + x1) * 0.5 - 0.02, (x0 + x1) * 0.5 + 0.02, F + 1.06, F + 1.1, z1 - 0.2, z1 - 0.04, C_CHROME)
	_bx(inb, x0 + 0.5, x1 - 0.5, F + 1.15, F + 2.0, z1 - 0.03, z1, Color("c6d2d8"))
	_bx(inb, x1 - 0.32, x1 - 0.02, F + 1.2, F + 1.55, z1 - 0.6, z1 - 0.45, C_WHITE)


# ------------------------------------------------------------------ ceiling: dark slab, white grid, pipes, red cups

func _ceiling() -> void:
	for r: Rect2 in [Rect2(-0.6, -7.6, 16.2, 7.6), Rect2(15.6, -8.4, 13.0, 9.8)]:
		_bx(inb, r.position.x, r.end.x, SLAB - 0.01, SLAB, r.position.y, r.end.y, C_SLAB, true)
		var x := r.position.x + 0.3
		while x < r.end.x:
			_bx(inb, x - 0.02, x + 0.02, GRID, GRID + 0.06, r.position.y, r.end.y, C_GRID, true)
			x += 0.6
		var z := r.position.y + 0.3
		while z < r.end.y:
			_bx(inb, r.position.x, r.end.x, GRID, GRID + 0.06, z - 0.02, z + 0.02, C_GRID, true)
			z += 0.6
		_shape(ceil_body, r.position.x, r.end.x, GRID, SLAB, r.position.y, r.end.y)
	# pipes above the grid and red cups hanging from it
	for pz: float in [-1.1, -4.9, -6.8]:
		inb.box(Vector3(7.5, GRID + 0.1, pz), Vector3(16.0, 0.09, 0.09), Color("c8ccd0"), Transform3D.IDENTITY, false)
	for px: float in [19.0, 25.0]:
		inb.box(Vector3(px, GRID + 0.1, -3.5), Vector3(0.11, 0.11, 9.8), Color("c8ccd0"), Transform3D.IDENTITY, false)
	for k in 26:
		var p := Vector3(_rnd.randf_range(0.5, 15.0) if k < 16 else _rnd.randf_range(16.5, 28.0), GRID,
			_rnd.randf_range(-7.0, -2.8) if k < 16 else _rnd.randf_range(-7.8, 0.8))
		var drop := _rnd.randf_range(0.08, 0.3)
		_bx(inb, p.x - 0.004, p.x + 0.004, GRID - drop, GRID, p.z - 0.004, p.z + 0.004, Color("444444"))
		inb.cyl(p - Vector3(0, drop + 0.11, 0), 0.04, 0.055, 0.11, 7, Color("d7262e"))


# ------------------------------------------------------------------ lamps and lights

func _lights() -> void:
	# yellow stacked-ring pendants over the bar
	for lx: float in [5.0, 7.6, 10.2, 12.8]:
		_ring_lamp(Vector3(lx, F + 1.95, -1.45))
		_omni(Vector3(lx, F + 1.75, -1.55), Color(1.0, 0.8, 0.52), 1.5, 4.6)
	# over the tables
	for lx: float in [2.2, 7.6, 13.0]:
		_ring_lamp(Vector3(lx, F + 1.9, -6.3))
		_omni(Vector3(lx, F + 1.7, -6.0), Color(1.0, 0.82, 0.58), 1.25, 4.4)
	_omni(Vector3(0.6, F + 2.0, -1.2), Color(0.85, 0.85, 1.0), 0.9, 4.0)     # the entrance platform
	_omni(Vector3(13.4, F + 1.0, -1.2), Color(0.7, 0.88, 1.0), 0.6, 2.6)     # the fridge's cold light
	# pink striped pendants in the pink room
	for p: Vector3 in [Vector3(19.0, 0, -6.2), Vector3(22.5, 0, -6.2), Vector3(26.0, 0, -6.2),
			Vector3(19.0, 0, -2.0), Vector3(22.5, 0, -2.0), Vector3(26.0, 0, -2.0)]:
		_stripe_lamp(Vector3(p.x, F + 1.85, p.z))
	for p: Vector3 in [Vector3(19.5, 0, -4.1), Vector3(25.5, 0, -4.1)]:
		_omni(Vector3(p.x, F + 1.7, p.z), Color(1.0, 0.62, 0.82), 1.6, 6.5)
	_omni(Vector3(22.5, F + 1.8, -7.6), Color(0.4, 0.95, 1.0), 0.9, 3.5)     # the cyan neon
	_omni(Vector3(16.6, F + 1.9, 3.5), Color(1.0, 0.97, 0.92), 0.9, 4.0)     # the corridor
	_bx(glow, 16.4, 16.8, GRID - 0.03, GRID - 0.01, 3.0, 4.0, Color("fff6e6"))


## The landing's and the porch's lights (bar frame).
func _entry_lights() -> void:
	_omni(Vector3(0.3, V + 1.9, 1.2), Color(1.0, 0.9, 0.75), 0.8, 3.5)       # the landing
	_omni(Vector3(3.6, 2.2, 1.2), Color(1.0, 0.92, 0.8), 0.9, 5.0, false)    # the porch


func _ring_lamp(p: Vector3) -> void:
	_bx(inb, p.x - 0.006, p.x + 0.006, p.y + 0.28, GRID, p.z - 0.006, p.z + 0.006, Color("222222"))
	for i in 4:
		var r := 0.24 - i * 0.045
		inb.cyl(p + Vector3(0, i * 0.07, 0), r, r, 0.05, 12, C_YELLOW, false)
	glow.cyl(p + Vector3(0, -0.02, 0), 0.1, 0.1, 0.03, 10, Color("fff0c0"))


func _stripe_lamp(p: Vector3) -> void:
	_bx(inb, p.x - 0.006, p.x + 0.006, p.y + 0.35, GRID, p.z - 0.006, p.z + 0.006, Color("222222"))
	for i in 5:
		inb.cyl(p + Vector3(0, i * 0.07, 0), 0.22 - i * 0.025, 0.2 - i * 0.025, 0.07, 10, Color("f06fa6") if i % 2 == 0 else C_WHITE, i == 4)
	glow.cyl(p + Vector3(0, -0.02, 0), 0.12, 0.12, 0.03, 10, Color("ffd6e8"))


func _omni(p: Vector3, col: Color, energy: float, rng: float, cellar := true) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.6
	l.light_specular = 0.4
	l.position = p
	l.distance_fade_enabled = true
	l.distance_fade_begin = 45.0
	l.distance_fade_length = 10.0
	if not cellar:
		l.light_energy = energy * 0.8
	_par.add_child(l)


# ------------------------------------------------------------------ textures and text

func _tex_mat(file: String, alpha := false) -> StandardMaterial3D:
	if _mats.has(file):
		return _mats[file]
	var m := StandardMaterial3D.new()
	var path := "res://assets/textures/bar/" + file
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	else:
		m.albedo_color = Color(0.8, 0.6, 0.7)
	m.roughness = 0.85
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	_mats[file] = m
	return m


## A textured rectangle facing n (an axis), centre c, w x h, with the texture's region uv (x, y, w, h).
func _tex_quad(file: String, c: Vector3, n: Vector3, w: float, h: float, uv := Rect2(0, 0, 1, 1), inside := true,
		alpha := false, tile := Vector2.ONE) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u: Vector3
	var v := Vector3(0, h * 0.5, 0)
	if absf(n.x) > 0.5:
		u = Vector3(0, 0, -w * 0.5 * signf(n.x))
	elif absf(n.z) > 0.5:
		u = Vector3(w * 0.5 * signf(n.z), 0, 0)
	else:
		u = Vector3(w * 0.5, 0, 0)
		v = Vector3(0, 0, -h * 0.5)
	var corners := [c - u - v, c + u - v, c + u + v, c - u + v]
	var uvs := [Vector2(uv.position.x, uv.end.y) * tile, uv.end * tile, Vector2(uv.end.x, uv.position.y) * tile, uv.position * tile]
	for k: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n)
		st.set_uv(uvs[k])
		st.add_vertex(corners[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _tex_mat(file, alpha)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if inside:
		mi.layers = VIS_IN
	_par.add_child(mi)
	return mi


func _textures() -> void:
	var wall := -7.595
	_tex_quad("mural.png", Vector3(3.7, F + 1.73, wall), Vector3.BACK, 5.6, 1.4)
	_tex_quad("pizza.png", Vector3(7.6, F + 1.72, wall + 0.005), Vector3.BACK, 1.15, 1.15, Rect2(0, 0, 1, 1), true, true)
	_tex_quad("collage.png", Vector3(9.55, F + 1.7, wall), Vector3.BACK, 1.4, 1.4)
	_tex_quad("collage.png", Vector3(11.0, F + 1.8, wall), Vector3.BACK, 1.1, 1.1, Rect2(0.2, 0.3, 0.6, 0.6))
	_tex_quad("posters.png", Vector3(12.2, F + 1.55, wall), Vector3.BACK, 0.62, 0.62, Rect2(0.0, 0.0, 0.25, 0.5))
	_tex_quad("posters.png", Vector3(12.2, F + 2.15, wall), Vector3.BACK, 0.45, 0.45, Rect2(0.5, 0.0, 0.25, 0.5))
	# graffiti on the bar front, hexagon tiles in front of it, the menu board behind it
	_tex_quad("graffiti.png", Vector3(9.1, F + 0.6, -1.755), Vector3.FORWARD, 11.0, 1.05, Rect2(0, 0, 1, 1), true, false, Vector2(1.3, 1.0))
	_tex_quad("hex.png", Vector3(9.2, F + 0.004, -2.975), Vector3.UP, 12.4, 2.45, Rect2(0, 0, 1, 1), true, false, Vector2(12.4 / 0.62, 2.45 / 0.54))
	_tex_quad("menu.png", Vector3(8.5, F + 1.75, -0.045), Vector3.FORWARD, 2.6, 1.0)
	# posters in the pink room, on the platform wall, on the door side of the porch inside
	_tex_quad("posters.png", Vector3(19.0, F + 1.6, 1.39), Vector3.FORWARD, 0.8, 0.8, Rect2(0.25, 0.0, 0.25, 0.5))
	_tex_quad("posters.png", Vector3(20.2, F + 1.6, 1.39), Vector3.FORWARD, 0.8, 0.8, Rect2(0.75, 0.0, 0.25, 0.5))
	_tex_quad("posters.png", Vector3(21.4, F + 1.6, 1.39), Vector3.FORWARD, 0.8, 0.8, Rect2(0.0, 0.5, 0.25, 0.5))
	_tex_quad("posters.png", Vector3(26.4, F + 1.6, 1.39), Vector3.FORWARD, 0.8, 0.8, Rect2(0.75, 0.5, 0.25, 0.5))
	_tex_quad("posters.png", Vector3(17.0, F + 1.6, -8.39), Vector3.BACK, 0.8, 0.8, Rect2(0.25, 0.5, 0.25, 0.5))
	_tex_quad("posters.png", Vector3(-0.59, F + 1.75, -2.55), Vector3.RIGHT, 0.6, 0.6, Rect2(0.5, 0.5, 0.25, 0.5))
	_tex_quad("pizza.png", Vector3(28.33, F + 1.7, -3.5), Vector3.LEFT, 1.3, 1.3, Rect2(0, 0, 1, 1), true, true)


func _label(text: String, pos: Vector3, yaw: float, size: int, col: Color, inside := true, outline := 0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	if inside:
		l.layers = VIS_IN
	_par.add_child(l)
	return l


## Outside (bar frame): the sign on the porch front and posters under it, the chalkboard.
func _labels_out() -> void:
	_label("CO.MEIN", Vector3(SIGN_X, 2.375, PORCH.end.y + 0.085), 0.0, 64, Color(0.08, 0.08, 0.1), false)
	var board := _label("СИДР\nПИЦЦА\nКОФЕ\n↓ Co.Mein", Vector3(4.0, 0.58, 3.35 + 0.185), 0.0, 34, Color(0.95, 0.95, 0.9), false)
	board.rotation.x = -0.32
	var f := PORCH.end.y + 0.006
	_tex_quad("posters.png", Vector3(SIGN_X - 0.45, 1.5, f), Vector3.BACK, 0.62, 0.62, Rect2(0.0, 0.0, 0.25, 0.5), false)
	_tex_quad("posters.png", Vector3(SIGN_X + 0.35, 1.42, f), Vector3.BACK, 0.55, 0.55, Rect2(0.5, 0.5, 0.25, 0.5), false)
	_tex_quad("posters.png", Vector3(SIGN_X - 0.05, 0.7, f), Vector3.BACK, 0.45, 0.45, Rect2(0.75, 0.0, 0.25, 0.5), false)


func _labels() -> void:
	# the cyan neon in the pink room, the vertical sign at the end of the bar
	_label("CO.MEIN", Vector3(22.5, F + 1.82, -8.36), 0.0, 120, Color(0.5, 2.6, 3.0), true, 0)
	var v := _label("C\nO\n.\nM\nE\nI\nN\n \nC\nA\nF\nÉ", Vector3(15.25, F + 1.35, -0.7), -PI * 0.5, 40, Color(0.06, 0.06, 0.07), true)
	v.line_spacing = -14.0
	# WC signs
	for dz: float in [2.6, 4.3]:
		_label("WC", Vector3(15.705, F + 1.73, dz), PI * 0.5, 44, Color(0.12, 0.12, 0.14), true)


# ------------------------------------------------------------------ the sun, the ambient light, the snow

## The ground plane does not cast shadows, so the sun would light the grannies down here: a box over the cellar
## that only casts a shadow (its top under the street, so the street itself is not shadowed).
func _sun_block() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "SunBlock"
	var bm := BoxMesh.new()
	bm.size = Vector3(CUT.size.x, 0.25, CUT.size.y)
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	mi.position = Vector3(CUT.get_center().x, -0.27, CUT.get_center().y)
	root.add_child(mi)
	var sun := Game.main.get_node_or_null("Sun") as DirectionalLight3D if Game.main else null
	if sun:
		sun.light_cull_mask &= ~VIS_IN


## Inside, the ambient light is the bar's own (dim and warm), not the bright winter sky's.
func _probe() -> void:
	var p := ReflectionProbe.new()
	p.name = "CellarProbe"
	p.position = Vector3(CUT.get_center().x, (F + SLAB) * 0.5, CUT.get_center().y)
	p.size = Vector3(CUT.size.x + 0.4, SLAB - F + 0.5, CUT.size.y + 0.4)
	p.interior = true
	p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p.ambient_color = Color(0.42, 0.36, 0.42)
	p.ambient_color_energy = 0.55
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.cull_mask = VIS_IN
	p.intensity = 0.5
	p.blend_distance = 0.4
	p.max_distance = 30.0
	root.add_child(p)


# ------------------------------------------------------------------ the door and the glass of cider

## The white glass door on its hinge (left side, opens out into the street). The kit gets the hinge node; its
## collider is solid for the player and the grannies but not part of the navigation (the paths go through).
func _door() -> Node3D:
	# the frame: its +Z out of the porch's right side (+X here), its -X along the doorway towards the street
	var base := Node3D.new()
	base.name = "DoorFrame"
	root.add_child(base)
	base.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(PORCH.end.x - 0.05, 0.0, DOOR_Z.x + 0.02))
	var hinge := Node3D.new()
	hinge.name = "DoorHinge"
	base.add_child(hinge)
	var w := -(DOOR_Z.y - DOOR_Z.x - 0.04)   # the leaf reaches to -X from the hinge by the yellow box
	var b := AkademKit.Builder.new()
	var frame := C_WHITE
	_bx(b, 0.0, -0.09, 0.0, DOOR_H - 0.02, -0.03, 0.03, frame)
	_bx(b, w + 0.09, w, 0.0, DOOR_H - 0.02, -0.03, 0.03, frame)
	_bx(b, -0.09, w + 0.09, 0.0, 0.22, -0.03, 0.03, frame)
	_bx(b, -0.09, w + 0.09, DOOR_H - 0.12, DOOR_H - 0.02, -0.03, 0.03, frame)
	_bx(b, -0.09, w + 0.09, 1.0, 1.06, -0.03, 0.03, frame)
	_bx(b, -0.09, w + 0.09, 0.22, DOOR_H - 0.12, -0.005, 0.005, Color("aec4cf"))   # glass
	_bx(b, w + 0.22, w + 0.18, 0.8, 1.4, 0.03, 0.07, C_CHROME)                     # handle bar, outside
	_bx(b, w + 0.22, w + 0.18, 0.8, 1.4, -0.07, -0.03, C_CHROME)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	hinge.add_child(mi)
	for i in 2:   # posters on the glass, outside
		var q := _tex_quad("posters.png", Vector3(-0.85 + i * 0.5, 1.55 - i * 0.05, 0.008), Vector3.BACK, 0.45, 0.45,
			Rect2(0.5 * i, 0.5 * i, 0.25, 0.5), false)
		q.reparent(hinge, false)
	var q2 := _tex_quad("posters.png", Vector3(-0.6, 0.6, 0.008), Vector3.BACK, 0.42, 0.42, Rect2(0.75, 0.0, 0.25, 0.5), false)
	q2.reparent(hinge, false)
	var db := StaticBody3D.new()
	db.name = "DoorBody"
	db.collision_layer = Game.LAYER_WORLD
	db.collision_mask = 0
	db.set_meta("no_nav", true)
	_shape(db, w, 0.0, 0.0, DOOR_H, -0.05, 0.05)
	hinge.add_child(db)
	return hinge


## The glass of cider on the counter (its own mesh: it is drunk), full or empty (put back afterwards).
func _cider(full: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Cider" if full else "CiderEmpty"
	mi.mesh = cider_mesh(full)
	mi.layers = VIS_IN
	mi.position = CIDER_AT + Vector3(0, 0.006, 0)
	_par.add_child(mi)
	return mi


static func cider_mesh(full: bool) -> ArrayMesh:
	var b := AkademKit.Builder.new()
	var r := 0.042
	var glass := Color("dfe8ea")
	b.cyl(Vector3(0, 0, 0), r * 0.85, r, 0.012, 10, glass)
	if full:
		b.cyl(Vector3(0, 0.012, 0), r * 0.82, r * 0.95, 0.12, 10, Color("e8a93a"))
		b.cyl(Vector3(0, 0.132, 0), r * 0.95, r, 0.025, 10, Color("f6f0dc"))
	else:
		b.cyl(Vector3(0, 0.012, 0), r * 0.82, r * 0.84, 0.012, 10, Color("e8a93a"))
		b.cyl(Vector3(0, 0.024, 0), r * 0.84, r, 0.133, 10, Color("c9d6d9"), false)
	b.cyl(Vector3(0, 0.157, 0), r, r * 1.02, 0.008, 10, glass, false)
	return b.commit()

