extends Node2D
## New Year decorations of the menu poster (stage coordinates 1672x941): behind the grannies or in front of them.
## Static shapes are drawn once; only the bulbs and twinkles redraw (25 times a second).
const Palette := preload("res://scripts/menu_palette.gd")

## Night snow: lit, half-shade, shadow, deep.
const MOON := Color("c9d4ff")
const SNOW_MID := Color("8fa0e0")
const SNOW_SHADE := Color("7f8fd0")
const SNOW_DARK := Color("5a68b4")
const SNOW_DEEP := Color("9fb0ec")
const SNOW := Color("f2faff")
const CAP_SHADE := Color("a9c8f0")
const SHADOW_SNOW := Color(0.04, 0.06, 0.25, 0.5)
const MOON_SHADE := Color("7687d0")
const SNOW_EDGE := Color("e4ecff")
const HAT_LIT := Color("263460")
const CARROT_SHADE := Color("c2612a")
## Light direction of the scene (x right, y down, z to the viewer).
const LIGHT := Vector3(-0.45, -0.6, 0.66)
## The snowman is 10% smaller than the first sketch, standing on SNOWMAN_BASE.
const SNOWMAN_K := 0.9
const SNOWMAN_BASE := Vector2(1250, 938)
## Spruce greens: deep shadow, shade, cold moonlight (left), warm light from the entrance (right).
const TREE_A := Color("0b2328")
const TREE_B := Color("143d42")
const TREE_C := Color("2a6266")
const TREE_D := Color("3a5a4e")
const TREE_SHADOW := Color(0.02, 0.07, 0.09, 0.75)
const WIRE := Color("0f1830")
const SOCKET := Color("1a2236")
const BROWN := Color("3b2a22")
const CARROT := Color("ff9a3c")
## Wire sag as a share of the span.
const SAG := 0.085
const BULB_LEFT := [Vector2(-2, 3), Vector2(0, 3), Vector2(0, 12.6), Vector2(-2.4, 12.6), Vector2(-4.3, 9), Vector2(-3.8, 5.2)]
const BULB_RIGHT := [Vector2(0, 3), Vector2(2, 3), Vector2(3.8, 5.2), Vector2(4.3, 9), Vector2(2.4, 12.6), Vector2(0, 12.6)]
const BULB_SHINE := [Vector2(-2.6, 6), Vector2(-1.2, 4.8), Vector2(-1.2, 8.8)]
const SOCKET_BOX := [Vector2(-2.4, 0.4), Vector2(2.4, 0.4), Vector2(2.4, 3.4), Vector2(-2.4, 3.4)]
const DIAMOND := [Vector2(0, -1.7), Vector2(1.7, 0), Vector2(0, 1.7), Vector2(-1.7, 0)]
const OCTAGON := [Vector2(-1, -1), Vector2(0, -1.4), Vector2(1, -1), Vector2(1.4, 0), Vector2(1, 1), Vector2(0, 1.4), Vector2(-1, 1), Vector2(-1.4, 0)]

## Garlands on the wall of the building: [points, bulb size].
const GARLANDS := [
	[[Vector2(470, 206), Vector2(736, 198), Vector2(986, 214), Vector2(1246, 176), Vector2(1530, 150)], 1.2],
	[[Vector2(722, 240), Vector2(756, 246), Vector2(790, 249), Vector2(824, 251), Vector2(858, 252),
		Vector2(892, 251), Vector2(926, 249), Vector2(960, 246), Vector2(990, 240)], 0.95],
]
## Top edges of the title letters on the poster: x0, x1, y (measured on menu.png).
const CAPS := [[405, 439, 23], [473, 498, 23], [523, 551, 23], [580, 613, 23], [666, 719, 23],
	[737, 797, 23], [806, 833, 23], [871, 901, 23], [943, 969, 23], [1004, 1031, 23],
	[1048, 1099, 23], [1116, 1141, 23], [1177, 1248, 23], [1260, 1303, 22], [1350, 1382, 23]]
## Where the spruce stands (its foot) and how much smaller it is there: at the back of the yard, clear of the entrance.
const TREE_AT := Vector2(1166.0, 434.0)
const TREE_SCALE := 0.82
## The wreath hangs on the wall of the porch, left of the door.
const WREATH := Vector2(768.0, 298.0)
## Spruce as drawn, before it is put in its place: centre x, base y, star, and tiers as [apex y, bottom edge y, bottom half width].
const TREE_X := 992.0
const TREE_BASE := 452.0
const STAR := Vector2(992.0, 212.0)
const TIERS := [[222.0, 270.0, 22.0], [250.0, 320.0, 34.0], [292.0, 364.0, 44.0],
	[332.0, 404.0, 52.0], [370.0, 432.0, 58.0], [404.0, 452.0, 60.0]]

var front: bool
var clock := 0.0
var red: Color = Palette.BULBS[0]
var gold: Color = Palette.BULBS[1]
var blue: Color = Palette.BULBS[3]
var ink: Color = Palette.INK
var _tick := 0.0
var _animated: Array[Layer] = []
var _twinkles: Array = []
static var _glow: GradientTexture2D


## Coloured polygons collected into one triangle list: one draw call instead of one for every polygon.
class Batch extends RefCounted:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func add(polygon: PackedVector2Array, color: Color, convex := false) -> void:
		var first := points.size()
		if convex:
			for k in range(1, polygon.size() - 1):
				indices.append_array([first, first + k, first + k + 1])
		else:
			for i in Geometry2D.triangulate_polygon(polygon):
				indices.append(first + i)
		points.append_array(polygon)
		for i in polygon.size():
			colors.append(color)

	func draw(canvas: CanvasItem) -> void:
		if not indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, colors)


## One drawing node: static shapes, plus an optional painter that runs every redraw.
class Layer extends Node2D:
	var shapes: Array = []   # [points, color]
	var lines: Array = []    # [points, color, width]
	var painter := Callable()
	var clock := 0.0

	func _draw() -> void:
		var batch := Batch.new()
		for shape in shapes:
			batch.add(shape[0], shape[1])
		batch.draw(self)
		for line in lines:
			draw_polyline(line[0], line[1], line[2])
		if painter.is_valid():
			painter.call(self, clock)


func _init(in_front := false) -> void:
	front = in_front


func _ready() -> void:
	if front:
		set_process(false)
		_front_layer()
	else:
		_back_layers()


## Stands still under the settings and the credits.
func set_overlay(open: bool) -> void:
	set_process(not open and not front)


func _process(delta: float) -> void:
	clock += delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0 / 25.0
	for layer in _animated:
		layer.clock = clock
		layer.queue_redraw()


# ---- garlands (static helpers, used by the panels too) ----

static func glow_texture() -> Texture2D:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_offset(0, 0.0)
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.4, Color(1, 1, 1, 0.35))
		_glow = GradientTexture2D.new()
		_glow.width = 64
		_glow.height = 64
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.gradient = gradient
	return _glow


## A wire with glowing bulbs along `points`, for any _draw.
static func garland(canvas: CanvasItem, points: PackedVector2Array, time: float, size := 1.0) -> void:
	wire(canvas, points, size)
	bulbs(canvas, points, time, size)


## The wire only: a sagging line through `points`.
static func wire(canvas: CanvasItem, points: PackedVector2Array, size := 1.0) -> void:
	canvas.draw_polyline(_wire_path(points), WIRE, 1.8 * size)


## The bulbs only, lit with a slow wave along the garland.
static func bulbs(canvas: CanvasItem, points: PackedVector2Array, time: float, size := 1.0) -> void:
	var tex := glow_texture()
	var spots := _bulb_points(_wire_path(points), 38.0 * size)
	var glass := Batch.new()
	for i in spots.size():
		var p: Vector2 = spots[i]
		var c: Color = Palette.BULBS[i % Palette.BULBS.size()]
		var lit := 0.45 + 0.55 * (0.5 + 0.5 * sin(time * 2.0 - i * 0.6))
		var mid := p + Vector2(0, 7.0) * size
		canvas.draw_texture_rect(tex, _square(mid, 70.0 * size), false, Color(c.r, c.g, c.b, 0.07 * lit))
		canvas.draw_texture_rect(tex, _square(mid, 24.0 * size), false, Color(c.r, c.g, c.b, 0.6 * lit))
		glass.add(_at(p, SOCKET_BOX, size), SOCKET, true)
		glass.add(_at(p, BULB_LEFT, size), _tint(c, lit * 0.5), true)
		glass.add(_at(p, BULB_RIGHT, size), _tint(c, lit), true)
		glass.add(_at(p, BULB_SHINE, size), Color(1, 1, 1, 0.5 * lit), true)
	glass.draw(canvas)


## Dense polyline of the wire through the anchor points: smooth between the hooks, each span sags.
static func _wire_path(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var last := points.size() - 1
	for i in last:
		var p0 := points[maxi(i - 1, 0)]
		var p1 := points[i]
		var p2 := points[i + 1]
		var p3 := points[mini(i + 2, last)]
		var span := p1.distance_to(p2)
		var n := maxi(3, int(span / 6.0))
		for k in n:
			var t := float(k) / n
			# Catmull-Rom through the anchors, then a sag with zero slope at each hook
			var base := 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)
			var s := sin(PI * t)
			out.append(base + Vector2(0, span * SAG * s * s))
	out.append(points[last])
	return out


## Points every `step` px of arc length along `line`, starting half a step in.
static func _bulb_points(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var next := step * 0.5
	var walked := 0.0
	for i in line.size() - 1:
		var span := line[i].distance_to(line[i + 1])
		while next <= walked + span:
			out.append(line[i].lerp(line[i + 1], (next - walked) / span))
			next += step
		walked += span
	return out


static func _at(origin: Vector2, pts: Array, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v: Vector2 in pts:
		out.append(origin + v * s)
	return out


static func _square(centre: Vector2, r: float) -> Rect2:
	return Rect2(centre - Vector2.ONE * r, Vector2.ONE * 2.0 * r)


static func _tint(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


static func _ellipse(centre: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 16:
		var a := TAU * k / 16.0
		out.append(centre + Vector2(cos(a) * rx, sin(a) * ry))
	return out


# ---- layers ----

func _layer(painter := Callable()) -> Layer:
	var layer := Layer.new()
	layer.painter = painter
	if painter.is_valid():
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		layer.material = add
		_animated.append(layer)
	add_child(layer)
	return layer


func _back_layers() -> void:
	var wall := _layer()
	for g in GARLANDS:
		wall.lines.append([_wire_path(PackedVector2Array(g[0])), WIRE, 1.8 * g[1]])
	wall.queue_redraw()
	_layer(_paint_wall)
	var wreath := _layer()
	_wreath(wreath)
	wreath.queue_redraw()
	var tree := _layer()
	_spruce(tree)
	tree.queue_redraw()
	_twinkles = _tree_points(9, 26)
	for layer: Layer in [tree, _layer(_paint_tree)]:
		layer.scale = Vector2.ONE * TREE_SCALE
		layer.position = TREE_AT - Vector2(TREE_X, TREE_BASE) * TREE_SCALE
	tree.modulate = Color(0.86, 0.89, 1.0)   # the night air in between


func _front_layer() -> void:
	var layer := _layer()
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for cap in CAPS:
		_cap(layer, rng, cap[0], cap[1], cap[2])
	_drift(layer)
	_snowman(layer)
	_gifts(layer)
	layer.queue_redraw()


func _paint_wall(canvas: CanvasItem, t: float) -> void:
	for g in GARLANDS:
		bulbs(canvas, PackedVector2Array(g[0]), t, g[1])


func _paint_tree(canvas: CanvasItem, t: float) -> void:
	var tex := glow_texture()
	var pulse := 0.8 + 0.2 * sin(t * 1.6)
	canvas.draw_texture_rect(tex, _square(STAR, 40.0), false, Color(gold.r, gold.g, gold.b, 0.5 * pulse))
	var sparks := Batch.new()
	for i in _twinkles.size():
		var p: Vector2 = _twinkles[i][0]
		var c: Color = Palette.BULBS[_twinkles[i][1]]
		var blink := 0.5 + 0.5 * sin(t * (1.1 + 0.3 * i) + i * 2.3)
		canvas.draw_texture_rect(tex, _square(p, 8.0), false, Color(c.r, c.g, c.b, 0.6 * blink))
		sparks.add(_at(p, DIAMOND, 0.8 + 0.4 * blink), c.lerp(Color.WHITE, 0.3 * blink), true)
	sparks.draw(canvas)


# ---- title caps and icicles (front) ----

## One solid cap of snow on a letter top: a soft top, a shaded lower edge, a few drooping lobes.
func _cap(layer: Layer, rng: RandomNumberGenerator, a: float, b: float, y: float) -> void:
	var n := maxi(3, int((b - a) / 6.0))
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var prev := 4.5
	for i in n + 1:
		var t := float(i) / n
		var h := lerpf(prev, rng.randf_range(5.5, 10.5), 0.35)
		prev = h
		var taper := clampf(minf(t, 1.0 - t) * 7.0, 0.45, 1.0)
		var x := lerpf(a, b, t)
		top.append(Vector2(x, y - h * taper))
		bottom.append(Vector2(x, y + 2.5))
	var poly := top.duplicate()
	for i in range(n, -1, -1):
		poly.append(bottom[i])
	layer.shapes.append([poly, SNOW])
	# shaded lower edge
	var edge := PackedVector2Array()
	for i in n + 1:
		edge.append(Vector2(bottom[i].x, y + 0.6))
	for i in range(n, -1, -1):
		edge.append(bottom[i])
	layer.shapes.append([edge, CAP_SHADE])
	# drooping lobes
	for k in 2:
		var i := rng.randi_range(maxi(1, n / 6), n - maxi(1, n / 6))
		var x := top[i].x
		var w := rng.randf_range(2.5, 4.0)
		var d := rng.randf_range(3.0, 6.0)
		layer.shapes.append([PackedVector2Array([Vector2(x - w, y + 1.5), Vector2(x + w, y + 1.5),
			Vector2(x + w * 0.7, y + 2.5 + d), Vector2(x, y + 3.5 + d), Vector2(x - w * 0.7, y + 2.5 + d)]), SNOW])
	if b - a > 24 and rng.randf() < 0.35:
		var x := (a + 4.0) if rng.randf() < 0.5 else (b - 4.0)
		_icicle(layer, Vector2(x, y + 2.0), rng.randf_range(5.0, 9.0))


func _icicle(layer: Layer, at: Vector2, length: float) -> void:
	var tip := at + Vector2(0.3, length)
	layer.shapes.append([PackedVector2Array([at + Vector2(-1.5, 0), at + Vector2(0.2, 0), tip]), SNOW])
	layer.shapes.append([PackedVector2Array([at + Vector2(0.2, 0), at + Vector2(1.5, 0), tip]), CAP_SHADE])


# ---- snowman and gifts (front) ----

## Snowman point at the reduced scale, standing on SNOWMAN_BASE.
func _sm(p: Vector2) -> Vector2:
	return SNOWMAN_BASE + (p - SNOWMAN_BASE) * SNOWMAN_K


## Tone of a facet by its normal: lit from the upper left.
func _facet_tone(n: Vector3) -> Color:
	var d := n.normalized().dot(LIGHT.normalized())
	if d > 0.55:
		return MOON
	if d > 0.1:
		return SNOW_DEEP
	if d > -0.3:
		return MOON_SHADE
	return SNOW_DARK


## A faceted snow ball: a lit front cap and a ring of facets, each shaded by its normal.
func _snow_ball(layer: Layer, c: Vector2, r: float) -> void:
	var core := c + Vector2(-0.3, -0.35) * r * 0.25
	var ring := 8
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	for k in ring:
		var a := TAU * k / ring
		var dir := Vector2(cos(a), sin(a))
		inner.append(core + dir * r * 0.42)
		outer.append(c + dir * r)
	var cap := Vector3((core.x - c.x) / r, (core.y - c.y) / r, 1.0)
	layer.shapes.append([inner, _facet_tone(cap)])
	for k in ring:
		var k1 := (k + 1) % ring
		var mid := (inner[k] + inner[k1] + outer[k] + outer[k1]) * 0.25
		var xy := (mid - c) / r
		var z := sqrt(maxf(0.0, 1.0 - xy.length_squared()))
		layer.shapes.append([PackedVector2Array([inner[k], inner[k1], outer[k1], outer[k]]), _facet_tone(Vector3(xy.x, xy.y, z + 0.05))])
	# thin cold edge on the lit side, as a sliver so it stays under the next shapes
	var edge := PackedVector2Array()
	var back := PackedVector2Array()
	for k in 7:
		var a := deg_to_rad(190.0 + 12.0 * k)
		var dir := Vector2(cos(a), sin(a))
		edge.append(c + dir * r * 0.99)
		back.append(c + dir * r * 0.92)
	for k in range(6, -1, -1):
		edge.append(back[k])
	layer.shapes.append([edge, SNOW_EDGE])


## Shadow of the ball above, cast on the ball below it.
func _ball_shadow(layer: Layer, upper: Vector2, r: float) -> void:
	layer.shapes.append([_ellipse(Vector2(upper.x + 4.0, upper.y + r * 0.72), r * 0.92, r * 0.26), Color(SNOW_DARK.r, SNOW_DARK.g, SNOW_DARK.b, 0.6)])


## A thin twig: tapered from `a` to `b`.
func _twig(layer: Layer, a: Vector2, b: Vector2, w0: float, w1: float) -> void:
	var perp := (b - a).normalized().orthogonal()
	layer.shapes.append([PackedVector2Array([a + perp * w0, b + perp * w1, b - perp * w1, a - perp * w0]), BROWN])


func _snowman(layer: Layer) -> void:
	var k := SNOWMAN_K
	var bot := _sm(Vector2(1246, 890))
	var mid := _sm(Vector2(1248, 836))
	var head := _sm(Vector2(1250, 793))
	var rb := 44.0 * k
	var rm := 32.0 * k
	var rh := 23.0 * k
	# arms: thin twigs with two small branches
	_twig(layer, _sm(Vector2(1222, 842)), _sm(Vector2(1186, 822)), 2.0 * k, 0.6)
	_twig(layer, _sm(Vector2(1276, 840)), _sm(Vector2(1314, 816)), 2.0 * k, 0.6)
	layer.lines.append([_smp([Vector2(1200, 832), Vector2(1194, 818), Vector2(1186, 814)]), BROWN, 1.0])
	layer.lines.append([_smp([Vector2(1300, 828), Vector2(1306, 812), Vector2(1314, 810)]), BROWN, 1.0])
	# bottom ball, then the middle one shading it, then the head shading the middle one
	_snow_ball(layer, bot, rb)
	_ball_shadow(layer, mid, rm)
	_snow_ball(layer, mid, rm)
	# scarf: its shadow on the body, the scarf and the tail
	layer.shapes.append([_smp([Vector2(1222, 815), Vector2(1274, 815), Vector2(1276, 823), Vector2(1220, 823)]), Color(SNOW_DARK.r, SNOW_DARK.g, SNOW_DARK.b, 0.55)])
	layer.shapes.append([_smp([Vector2(1222, 812), Vector2(1274, 812), Vector2(1276, 820), Vector2(1220, 820)]), red.darkened(0.25)])
	layer.shapes.append([_smp([Vector2(1266, 818), Vector2(1280, 818), Vector2(1292, 846), Vector2(1276, 840)]), red.darkened(0.45)])
	_ball_shadow(layer, head, rh)
	_snow_ball(layer, head, rh)
	# hat: two faces of the crown, the brim with a snow strip
	layer.shapes.append([_smp([Vector2(1236, 774), Vector2(1238, 752), Vector2(1246, 747), Vector2(1250, 749), Vector2(1250, 774)]), HAT_LIT])
	layer.shapes.append([_smp([Vector2(1250, 749), Vector2(1256, 747), Vector2(1263, 752), Vector2(1265, 774), Vector2(1250, 774)]), ink])
	layer.shapes.append([_smp([Vector2(1226, 776), Vector2(1276, 776), Vector2(1274, 771), Vector2(1228, 771)]), ink])
	layer.shapes.append([_smp([Vector2(1228, 771), Vector2(1274, 771), Vector2(1276, 769), Vector2(1230, 768.5)]), MOON])
	layer.shapes.append([_smp([Vector2(1236, 767), Vector2(1265, 767), Vector2(1265, 771), Vector2(1236, 771)]), red.darkened(0.2)])
	# eyes, carrot in two faces, buttons
	layer.shapes.append([_at(_sm(Vector2(1244, 792)), OCTAGON, 2.2 * k), ink])
	layer.shapes.append([_at(_sm(Vector2(1257, 792)), OCTAGON, 2.2 * k), ink])
	layer.shapes.append([_smp([Vector2(1250, 795), Vector2(1264, 798), Vector2(1250, 797.5)]), CARROT])
	layer.shapes.append([_smp([Vector2(1250, 797.5), Vector2(1264, 798), Vector2(1250, 800)]), CARROT_SHADE])
	layer.shapes.append([_at(_sm(Vector2(1250, 844)), OCTAGON, 1.8 * k), ink])
	layer.shapes.append([_at(_sm(Vector2(1250, 858)), OCTAGON, 1.8 * k), ink])


## Points through the snowman mapping, as a polygon or a line.
func _smp(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(_sm(p))
	return out


## A ragged low-poly drift at the bottom edge, running off the poster, in the tone of the yard snow.
func _drift(layer: Layer) -> void:
	var rim := [Vector2(1150, 960), Vector2(1158, 936), Vector2(1172, 926), Vector2(1190, 932), Vector2(1204, 918),
		Vector2(1226, 912), Vector2(1244, 916), Vector2(1262, 906), Vector2(1286, 912), Vector2(1300, 922),
		Vector2(1318, 918), Vector2(1336, 930), Vector2(1346, 942), Vector2(1356, 960)]
	var centre := Vector2(1250, 958)
	for k in range(rim.size() - 1):
		var p: Vector2 = rim[k]
		var q: Vector2 = rim[k + 1]
		var dy := q.y - p.y
		var col := SNOW_MID
		if dy < -3.0:
			col = MOON if (p.x + q.x) * 0.5 < 1250.0 else SNOW_DEEP
		elif dy > 3.0:
			col = MOON_SHADE
		layer.shapes.append([PackedVector2Array([centre, p, q]), col])
	# a thin lit crest along the drift top
	var crest := PackedVector2Array()
	var under := PackedVector2Array()
	for k in range(1, rim.size() - 1):
		crest.append(rim[k] + Vector2(0, -1.6))
		under.append(rim[k])
	for k in range(under.size() - 1, -1, -1):
		crest.append(under[k])
	layer.shapes.append([crest, SNOW_EDGE])


func _gifts(layer: Layer) -> void:
	_box(layer, 1204, 892, 58, 42, Color("8a1f2e"), gold)
	_box(layer, 1268, 906, 40, 28, Color("24508f"), MOON)


func _box(layer: Layer, x: float, y: float, w: float, h: float, col: Color, ribbon: Color) -> void:
	var d := 7.0
	layer.shapes.append([PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w + d, y - d), Vector2(x + d, y - d)]), _tint(col, 1.25)])
	layer.shapes.append([PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), _tint(col, 0.9)])
	layer.shapes.append([PackedVector2Array([Vector2(x + w, y), Vector2(x + w + d, y - d), Vector2(x + w + d, y + h - d), Vector2(x + w, y + h)]), _tint(col, 0.55)])
	# snow lying on the lid
	layer.shapes.append([PackedVector2Array([Vector2(x + d, y - d), Vector2(x + w + d, y - d), Vector2(x + w + d - 1.5, y - d + 2.5),
		Vector2(x + w * 0.55, y - d + 3.2), Vector2(x + d + 1.5, y - d + 2.2)]), MOON])
	var rx := x + w * 0.44
	var rw := w * 0.12
	layer.shapes.append([PackedVector2Array([Vector2(rx, y), Vector2(rx + rw, y), Vector2(rx + rw, y + h), Vector2(rx, y + h)]), ribbon])
	layer.shapes.append([PackedVector2Array([Vector2(rx, y), Vector2(rx + rw, y), Vector2(rx + rw + d, y - d), Vector2(rx + d, y - d)]), ribbon])
	var cx := x + w * 0.5 + 2.0
	var cy := y - d
	layer.shapes.append([PackedVector2Array([Vector2(cx, cy), Vector2(cx - 11, cy - 8), Vector2(cx - 13, cy - 1), Vector2(cx - 4, cy + 1)]), ribbon])
	layer.shapes.append([PackedVector2Array([Vector2(cx, cy), Vector2(cx + 11, cy - 8), Vector2(cx + 13, cy - 1), Vector2(cx + 4, cy + 1)]), _tint(ribbon, 0.7)])


# ---- spruce and wreath (back) ----

func _spruce(layer: Layer) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	layer.shapes.append([_ellipse(Vector2(TREE_X + 14, TREE_BASE + 5), 96.0, 13.0), SHADOW_SNOW])
	# bottom tier first: each tier above covers the tops of the tiers below
	for i in range(TIERS.size() - 1, -1, -1):
		_tier(layer, TIERS[i], rng)
	# snow drift at the foot
	var base := Vector2(TREE_X, TREE_BASE)
	layer.shapes.append([_at(base, [Vector2(-86, 4), Vector2(-70, -4), Vector2(-40, -9), Vector2(-6, -7),
		Vector2(28, -11), Vector2(62, -5), Vector2(84, 3), Vector2(60, 9), Vector2(0, 11), Vector2(-54, 10)], 1.0), SNOW_SHADE])
	layer.shapes.append([_at(base, [Vector2(-70, -4), Vector2(-40, -9), Vector2(-6, -7), Vector2(28, -11),
		Vector2(62, -5), Vector2(40, 0), Vector2(-20, 1)], 1.0), SNOW_DEEP])
	# star on top
	var star := PackedVector2Array()
	for k in 10:
		var rad := 10.0 if k % 2 == 0 else 4.2
		var a := -PI * 0.5 + TAU * k / 10.0
		star.append(STAR + Vector2(cos(a), sin(a)) * rad)
	layer.shapes.append([star, gold])
	for s in _tree_points(5, 16):
		_bauble(layer, s[0], Palette.BULBS[s[1]])


## One tier: a ragged skirt with 6-8 teeth; faceted from a point inside it.
func _tier(layer: Layer, tier: Array, rng: RandomNumberGenerator) -> void:
	var top: float = tier[0]
	var bottom: float = tier[1]
	var hw: float = tier[2]
	var apex := Vector2(TREE_X, top)
	var n := rng.randi_range(6, 8)
	var edge := PackedVector2Array()
	for k in n:
		var t := float(k) / (n - 1)
		var inner := k > 0 and k < n - 1
		var x := TREE_X - hw + 2.0 * hw * t
		var y := bottom - 2.0
		if inner:
			x += rng.randf_range(-2.5, 2.5)
			y = bottom + (rng.randf_range(3.0, 10.0) if k % 2 == 1 else rng.randf_range(-4.0, 0.0))
		edge.append(Vector2(x, y))
	# the tier's shadow on the tier below
	var shade := PackedVector2Array()
	for k in n:
		shade.append(edge[k])
	for k in range(n - 1, -1, -1):
		shade.append(edge[k] + Vector2(0, 7.0))
	layer.shapes.append([shade, TREE_SHADOW])
	# facets: fan from a point inside the tier
	var outline := PackedVector2Array([apex])
	outline.append_array(edge)
	var centre := Vector2(TREE_X, lerpf(top, bottom, 0.45))
	for k in outline.size():
		var p := outline[k]
		var q := outline[(k + 1) % outline.size()]
		var mid := (p.x + q.x) * 0.5
		var col: Color
		if mid < TREE_X:
			col = TREE_C if k % 2 == 0 else TREE_B
		else:
			col = TREE_D if k % 3 == 0 else TREE_A
		layer.shapes.append([PackedVector2Array([centre, p, q]), col])
	# snow caught on some teeth
	for k in n:
		if k > 0 and k < n - 1 and k % 2 == 1 and rng.randf() < 0.75:
			_lump(layer, edge[k], rng.randf_range(0.45, 0.8))


## A lump of snow on a tooth tip: lit top, shaded underside.
func _lump(layer: Layer, p: Vector2, s: float) -> void:
	layer.shapes.append([_at(p, [Vector2(-5, -1), Vector2(-3, -6), Vector2(1, -8), Vector2(5, -4),
		Vector2(4, 0), Vector2(0, 1.5), Vector2(-3, 0.5)], s), MOON])
	layer.shapes.append([_at(p, [Vector2(-5, -1), Vector2(-3, 0.5), Vector2(0, 1.5), Vector2(4, 0),
		Vector2(2, 2.5), Vector2(-3, 2)], s), SNOW_SHADE])


func _bauble(layer: Layer, c: Vector2, col: Color) -> void:
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		var shade := 0.55 if cos((a0 + a1) * 0.5) < 0.0 else 1.0
		layer.shapes.append([PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * 3.6, c + Vector2(cos(a1), sin(a1)) * 3.6]), _tint(col, shade)])
	layer.shapes.append([_at(c, [Vector2(-1.9, -0.6), Vector2(-0.7, -1.8), Vector2(0.2, -0.8)], 1.0), MOON])


## Random spots spread over all tiers as [position, palette index].
func _tree_points(rng_seed: int, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var out: Array = []
	for i in count:
		var tier: Array = TIERS[i % TIERS.size()]
		var top: float = tier[0]
		var bottom: float = tier[1]
		var y := lerpf(top + 10.0, bottom - 8.0, rng.randf())
		var hw: float = float(tier[2]) * (y - top) / (bottom - top)
		var x := TREE_X + rng.randf_range(-0.75, 0.75) * hw
		out.append([Vector2(x, y), i % Palette.BULBS.size()])
	return out


func _wreath(layer: Layer) -> void:
	var c := WREATH
	var s := 0.78
	var n := 24
	# its shadow on the wall, so that it hangs on it
	for k in n:
		var a := TAU * k / n
		var b := TAU * (k + 1) / n
		var o := c + Vector2(3.0, 4.0)
		layer.shapes.append([PackedVector2Array([o + Vector2(cos(a), sin(a)) * 27.0 * s, o + Vector2(cos(b), sin(b)) * 27.0 * s,
			o + Vector2(cos(b), sin(b)) * 16.0 * s, o + Vector2(cos(a), sin(a)) * 16.0 * s]), Color(0.02, 0.03, 0.09, 0.45)])
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var am := (a0 + a1) * 0.5
		var lit := 0.5 - 0.5 * sin(am)
		var col := TREE_A.lerp(TREE_C, lit * 0.8)
		if k % 2 == 0:
			col = col.darkened(0.12)
		layer.shapes.append([PackedVector2Array([c + Vector2(cos(a0), sin(a0)) * 26.0 * s, c + Vector2(cos(a1), sin(a1)) * 26.0 * s,
			c + Vector2(cos(a1), sin(a1)) * 17.0 * s, c + Vector2(cos(a0), sin(a0)) * 17.0 * s]), col])
		if sin(am) < -0.5:
			layer.shapes.append([PackedVector2Array([c + Vector2(cos(a0), sin(a0)) * 26.0 * s, c + Vector2(cos(a1), sin(a1)) * 26.0 * s,
				c + Vector2(cos(a1), sin(a1)) * 23.0 * s, c + Vector2(cos(a0), sin(a0)) * 23.0 * s]), SNOW_DEEP])
	for a in [2.2, 2.7, 3.6]:
		layer.shapes.append([_at(c + Vector2(cos(a), sin(a)) * 16.5 * s, OCTAGON, 1.7), red])
	# red bow at the bottom right
	var k_ := c + Vector2(cos(0.6), sin(0.6)) * 16.5 * s
	layer.shapes.append([_at(k_, [Vector2(-1, 0), Vector2(-13, -8), Vector2(-15, 4), Vector2(-4, 5)], s), red])
	layer.shapes.append([_at(k_, [Vector2(1, 0), Vector2(12, -9), Vector2(15, 3), Vector2(4, 5)], s), _tint(red, 0.7)])
	layer.shapes.append([_at(k_, [Vector2(-2, 4), Vector2(-7, 17), Vector2(-2, 16)], s), _tint(red, 0.6)])
	layer.shapes.append([_at(k_, [Vector2(2, 4), Vector2(9, 18), Vector2(3, 16)], s), _tint(red, 0.5)])
