extends RefCounted
## What the street is covered with at a point, for the sound of the steps. Roads, footways and squares are only
## drawn (the ground is one collision box), so they are looked up here by their outlines. The parking lots and the
## rinks exist only on the ground picture: it is kept small and read by colour.

const NguSquare := preload("res://scripts/akadem/ngu_square.gd")
const SuncSquare := preload("res://scripts/akadem/sunc_square.gd")

const SNOW := &"snow"
const ASPHALT := &"asphalt"
const STONE := &"stone"
const ICE := &"ice"

const CELL := 16.0
const RAISED := 0.18      # m: higher than any road, he stands on a step or a porch
const ROOF := 2.2         # m: and from here on roofs and canopies, they lie under snow
const PICTURE_MIP := 2    # the picture is 0.5 m a pixel, this level 2 m
const PAVED := ["footway", "pedestrian", "cycleway", "steps"]   # forest paths and tracks are trodden snow

var _strips := {}         # cell (Vector2i) -> [[from, to, half width, kind], ...]
var _areas: Array = []    # [bounds, polygon, kind]
var _picture: Image
var _rect: Rect2


func _init(world: AkademWorld) -> void:
	_rect = world.ground_rect()
	_read_picture(world)
	var near := MapBuilder._rect_of(world.boundary).grow(AkademWorld.FOREST_BAND)
	for r: Dictionary in world.data.get("roads", []):
		var cls := String(r.get("cls", "footway"))
		var car := cls in AkademWorld.CAR_ROADS
		if car or cls in PAVED:
			_add_strip(AkademWorld._pts(r.get("pts", [])), float(r.get("w", 2.0)) * 0.5, ASPHALT if car else STONE, near)
	for patch: Array in world.data.get("junctions", []):
		_add_area(Geometry2D.convex_hull(AkademWorld._pts(patch[1])), ASPHALT)
	_add_area(NguSquare._outline(NguSquare.PLAZA), STONE)
	if world.sunc:
		for r: Rect2 in SuncSquare.PAVING:
			var poly := PackedVector2Array()
			for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
				var p: Vector3 = world.sunc.global_transform * Vector3(c.x, 0.0, c.y)
				poly.append(Vector2(p.x, p.z))
			_add_area(poly, STONE)


## The kind of ground under feet at `p`, outdoors.
func at(p: Vector3) -> StringName:
	if p.y > ROOF:
		return SNOW
	if p.y > RAISED:
		return STONE
	var q := Vector2(p.x, p.z)
	var found := SNOW
	for s: Array in _strips.get(_cell(q), []):
		if s[3] == found or Geometry2D.get_closest_point_to_segment(q, s[0], s[1]).distance_squared_to(q) > s[2] * s[2]:
			continue
		if s[3] == ASPHALT:
			return ASPHALT   # the roads are drawn over the footways
		found = s[3]
	for a: Array in _areas:
		if (a[0] as Rect2).has_point(q) and Geometry2D.is_point_in_polygon(q, a[1]):
			return a[2]
	return found if found != SNOW else _painted(q)


static func _cell(q: Vector2) -> Vector2i:
	return Vector2i((q / CELL).floor())


func _add_strip(pts: PackedVector2Array, half: float, kind: StringName, near: Rect2) -> void:
	for i in pts.size() - 1:
		var strip := [pts[i], pts[i + 1], half, kind]
		var n := ceili(pts[i].distance_to(pts[i + 1]) / CELL)
		var seen := {}
		for k in n:
			var box := Rect2(pts[i].lerp(pts[i + 1], float(k) / n), Vector2.ZERO)
			box = box.expand(pts[i].lerp(pts[i + 1], float(k + 1) / n)).grow(half)
			if not near.intersects(box):
				continue
			var lo := _cell(box.position)
			var hi := _cell(box.end)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					seen[Vector2i(x, y)] = true
		for c: Vector2i in seen:
			if not _strips.has(c):
				_strips[c] = []
			_strips[c].append(strip)


func _add_area(poly: PackedVector2Array, kind: StringName) -> void:
	if poly.size() > 2:
		_areas.append([MapBuilder._rect_of(poly), poly, kind])


## One small level of the ground texture. It is compressed in blocks for the video card: only this level is unpacked.
func _read_picture(world: AkademWorld) -> void:
	var path := String((world.data.get("ground", {}) as Dictionary).get("texture", ""))
	var tex := load(path) as Texture2D if ResourceLoader.exists(path) else null
	var img := tex.get_image() if tex else null
	if img == null or img.is_empty():
		return
	if img.is_compressed() and img.get_mipmap_count() > PICTURE_MIP:
		var from := img.get_mipmap_offset(PICTURE_MIP)
		var bytes := img.get_data().slice(from, img.get_mipmap_offset(PICTURE_MIP + 1))
		img = Image.create_from_data(img.get_width() >> PICTURE_MIP, img.get_height() >> PICTURE_MIP, false, img.get_format(), bytes)
	if img == null or (img.is_compressed() and img.decompress() != OK):
		return
	_picture = img


## By the palette of build_akadem.py (GROUND): parking and paved lots are dark grey, the slabs before the landmarks
## a warm dark grey, the rinks blue; all the rest is snow.
func _painted(q: Vector2) -> StringName:
	if _picture == null or not _rect.has_point(q):
		return SNOW
	var uv := (q - _rect.position) / _rect.size
	var c := _picture.get_pixel(int(uv.x * (_picture.get_width() - 1)), int(uv.y * (_picture.get_height() - 1)))
	var blue := c.b - c.r
	if blue > 0.108 and c.g > c.r and c.b > c.g:
		return ICE
	if c.g < 0.845 and blue > -0.045 and blue < 0.065 and absf(c.g - c.r) < 0.03:
		return STONE if blue < 0.012 else ASPHALT
	return SNOW
