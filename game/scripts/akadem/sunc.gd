extends Node3D
## СУНЦ НГУ, учебный корпус (Пирогова, 4). Built instead of the closed OSM shell in both scenes.

const OSM := "w1023545310"
const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const Facade := preload("res://scripts/akadem/sunc_facade.gd")
const Structure := preload("res://scripts/akadem/sunc_structure.gd")
const Square := preload("res://scripts/akadem/sunc_square.gd")
const Classes := preload("res://scripts/akadem/sunc_classes.gd")
const Hall := preload("res://scripts/akadem/sunc_hall.gd")
var bounds: Rect2
## Every room: level (0..4), id ("3.20" or a name), numbered, side (the door is at x = 3.86 * side), xf (its frame here).
var rooms: Array[Dictionary] = []
var doors_open: MeshInstance3D
var doors_shut: MeshInstance3D
var class_locks: StaticBody3D
var _north_inv := Kit.NORTH.inverse()


## The outline of the whole building: build_akadem.py cuts it into two blocks of different height.
static func outline(buildings: Array) -> PackedVector2Array:
	var whole := PackedVector2Array()
	for b: Dictionary in buildings:
		if b.get("osm") != OSM:
			continue
		var piece := PackedVector2Array()
		for p: Array in b.v:
			piece.append(Vector2(p[0], p[1]))
		whole = piece if whole.is_empty() else Geometry2D.merge_polygons(whole, piece)[0]
	# the cut leaves points in the middle of straight walls
	var out := PackedVector2Array()
	for i in whole.size():
		var near := Geometry2D.get_closest_point_to_segment(whole[i], whole[i - 1], whole[(i + 1) % whole.size()])
		if near.distance_to(whole[i]) > 0.03:
			out.append(whole[i])
	return out


func build(outline: PackedVector2Array) -> void:
	name = "Sunc"
	# The longest edge is the courtyard elevation. Anchor the model to it even if the
	# OSM ring starts at a different corner after a new export.
	var start := Vector2.ZERO
	var along := Vector2.ZERO
	bounds = Rect2(outline[0], Vector2.ZERO)
	for i in outline.size():
		bounds = bounds.expand(outline[i])
		var edge := outline[(i + 1) % outline.size()] - outline[i]
		if edge.length_squared() > along.length_squared():
			start = outline[i] if edge.y > 0 else outline[i] + edge
			along = edge if edge.y > 0 else -edge
	var z := Vector3(along.x, 0, along.y).normalized()
	var x := Vector3.UP.cross(z)
	transform = Transform3D(Basis(x, Vector3.UP, z), Vector3(start.x, 0, start.y) - x * Kit.HALF)
	set_meta("sink", 28.0)
	set_meta("debris", true)
	var kit := Kit.new(self)
	Facade.new().build(kit)
	Structure.new().build(kit)
	Square.new().build(kit)
	Classes.new().build(kit)
	Hall.new().build(kit)
	kit.finish()


## The classroom doors of the third and the fourth floor (Classes.SHUT_LEVELS). They stand open unless Order67 shuts them.
func shut_classes(on: bool) -> void:
	doors_open.visible = not on
	doors_shut.visible = on
	class_locks.collision_layer = Game.LAYER_WORLD if on else 0


## Exclude the roof terraces. Also used with a small margin to drop generic map decorations.
func contains(point: Vector3, pad := 0.0) -> bool:
	if not bounds.grow(pad + 0.05).has_point(Vector2(point.x, point.z)):
		return false
	var p := to_local(point)
	if p.y < -0.15 or p.y >= Kit.GROUND + 5 * Kit.RISE + pad:
		return false
	if absf(p.x) <= Kit.HALF + pad and p.z >= -pad and p.z <= Kit.END + pad:
		return p.z < Kit.STEP + pad or p.y < Kit.GROUND + 4 * Kit.RISE + pad
	var n := _north_inv * p
	return n.x >= -pad and n.x <= Kit.NORTH_W + pad and n.z >= -pad and n.z <= Kit.NORTH_D + pad


func keypoint() -> Dictionary:
	var start := to_global(Vector3(37.0, 0, Kit.DOOR_Z + 2.1))
	var door := to_global(Vector3(Kit.HALF, 0, Kit.DOOR_Z))
	return {"id": "sunc", "name": "СУНЦ НГУ • Пирогова, 4", "p": [start.x, start.z],
		"look": [door.x, door.z], "beacon": [door.x, door.z]}
