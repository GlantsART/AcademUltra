class_name Breakables
extends Node3D
## Мелкая уличная мебель, которую Нива сбивает: ограждения у переходов, заборчики площадок,
## дорожные знаки и невысокие фонари-«грибы». Большие фонари и деревья остаются стенами.
##
## Пока стоят, это экземпляры MultiMesh и по коробке-коллайдеру на каждый в общем статическом
## теле участка. Пешеход и бабки упираются в них как раньше (слои те же), а машина их не касается
## (исключение столкновений) и сама находит их запросом по слою LAYER_BREAKABLE на шаг вперёд.
## Сбитый предмет прячется из MultiMesh и становится RigidBody3D: отлетает от бампера с учётом
## скорости и массы, кувыркается (удар ниже центра масс опрокидывает верх на машину) и падает.

const CHUNK := 120.0
const MAX_DEBRIS := 90          # больше — самые старые обломки убираем
const HIT_HEIGHT := 0.5         # высота бампера над землёй (м): ниже центра масс — предмет опрокидывается
const CAR_BOTTOM := 0.1         # нижняя грань области поиска у машины (локально, над землёй)
const LOOKAHEAD := 1.6          # на сколько шагов физики вперёд машина «видит» предмет

## Масса (кг), форма обломка (коробки в координатах меша: центр, размер; пусто — по габаритам меша),
## звук удара. Тонкие стойки стоят на коробке 0.3×0.3 у основания, как было в общей коллизии.
const KINDS := {
	"kit:road_fence": {"mass": 26.0, "sound": "car_crash", "db": -9.0},
	"fence_section": {"mass": 20.0, "sound": "car_crash", "db": -11.0},
	"kit:sign_crossing": {"mass": 14.0, "sound": "car_hit", "db": -4.0, "thin": true,
		"boxes": [[Vector3(0, 1.375, 0), Vector3(0.08, 2.75, 0.08)], [Vector3(0, 2.4, 0.04), Vector3(0.64, 0.64, 0.06)]]},
	"sign_bus": {"mass": 16.0, "sound": "car_hit", "db": -4.0, "thin": true,
		"boxes": [[Vector3(0, 1.5, 0), Vector3(0.09, 3.0, 0.09)], [Vector3(0, 2.6, 0.04), Vector3(0.62, 0.62, 0.06)]]},
	"kit:lamp_mushroom": {"mass": 55.0, "sound": "car_crash", "db": -5.0, "thin": true,
		"boxes": [[Vector3(0, 0.175, 0), Vector3(0.4, 0.35, 0.4)], [Vector3(0, 2.2, 0), Vector3(0.15, 3.75, 0.15)],
			[Vector3(0, 4.2, 0), Vector3(1.0, 0.35, 1.0)]]},
}

static var _phys_mat: PhysicsMaterial
static var current: Breakables     # карта, что сейчас в игре (одна)

var details_root: Node3D          # сюда кладём MultiMesh (их же опускает финальный взрыв)
var _items: Array[Dictionary] = []
var _bodies := {}                 # [участок, твёрдый] -> StaticBody3D
var _debris: Array[RigidBody3D] = []
var _query: PhysicsShapeQueryParameters3D
var _query_box: BoxShape3D


func _init() -> void:
	add_to_group("breakables")


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Добавить предметы одного вида. solid — пешеходы и бабки в них упираются (и навигация их обходит);
## иначе их видит только машина. xfs могут быть с масштабом (заборчики растянуты по длине пролёта).
func add(kind: String, mesh: Mesh, xfs: Array, solid: bool, vis_end: float) -> void:
	if xfs.is_empty() or mesh == null:
		return
	var def: Dictionary = KINDS[kind]
	var aabb := mesh.get_aabb()
	var stand: AABB
	if def.get("thin", false):
		stand = AABB(Vector3(-0.15, 0, -0.15), Vector3(0.3, minf(aabb.size.y, 4.0), 0.3))
	else:
		stand = _thick(aabb, 0.12)
	var groups := {}
	for xf: Transform3D in xfs:
		var k := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
		if not groups.has(k):
			groups[k] = []
		groups[k].append(xf)
	for k: Vector2i in groups:
		var arr: Array = groups[k]
		var centre := Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = arr.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.name = kind.trim_prefix("kit:")
		mmi.multimesh = mm
		mmi.position = centre
		mmi.visibility_range_end = vis_end
		details_root.add_child(mmi)
		var body := _body(k, solid)
		for i in arr.size():
			var xf: Transform3D = arr[i]
			var local := xf
			local.origin -= centre
			mm.set_instance_transform(i, local)
			var scale := xf.basis.get_scale()
			var rot := xf.basis.orthonormalized()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = (stand.size * scale).abs()
			cs.shape = box
			cs.transform = Transform3D(rot, xf * stand.get_center())
			cs.set_meta("item", _items.size())
			body.add_child(cs)
			_items.append({"kind": kind, "mesh": mesh, "xf": xf, "mm": mm, "i": i, "centre": centre, "cs": cs})


func _body(k: Vector2i, solid: bool) -> StaticBody3D:
	var key := [k, solid]
	if _bodies.has(key):
		return _bodies[key]
	var b := StaticBody3D.new()
	b.name = "Standing_%d_%d%s" % [k.x, k.y, "" if solid else "_car"]
	b.collision_layer = (Game.LAYER_WORLD | Game.LAYER_NAV if solid else 0) | Game.LAYER_BREAKABLE
	b.add_to_group("breakable_static")
	add_child(b)
	_bodies[key] = b
	return b


static func _thick(box: AABB, min_size: float) -> AABB:
	var s := box.size
	var c := box.get_center()
	s = Vector3(maxf(s.x, min_size), maxf(s.y, min_size), maxf(s.z, min_size))
	return AABB(c - s * 0.5, s)


## Машина не врезается в стоящие предметы как в стену: её коллайдер их игнорирует, сбивает smash().
static func ignore_by(car: PhysicsBody3D) -> void:
	for b in car.get_tree().get_nodes_in_group("breakable_static"):
		car.add_collision_exception_with(b as PhysicsBody3D)


## Каждый шаг физики, пока машина едет: всё, что кузов (с запасом на путь до следующего шага)
## задевает, сбивается. Возвращает суммарный импульс, переданный обломкам (машина теряет его).
static func smash(car: GetawayCar, delta: float) -> Vector3:
	var total := Vector3.ZERO
	var v := car.linear_velocity
	if v.length_squared() < 0.25:
		return total
	var self_ := current
	if self_ == null:
		return total
	if self_._query == null:
		self_._query_box = BoxShape3D.new()
		self_._query = PhysicsShapeQueryParameters3D.new()
		self_._query.shape = self_._query_box
		self_._query.collision_mask = Game.LAYER_BREAKABLE
		self_._query.collide_with_areas = false
	var b := car.global_basis
	var ahead := Vector3(v.dot(b.x), 0.0, v.dot(b.z)) * delta * LOOKAHEAD
	var half := car.body_half()
	var centre := car.body_center()
	var top := centre.y + half.y
	var size := Vector3(half.x * 2.0 + absf(ahead.x) + 0.1, top - CAR_BOTTOM, half.z * 2.0 + absf(ahead.z) + 0.1)
	var local := Vector3(centre.x + ahead.x * 0.5, (top + CAR_BOTTOM) * 0.5, centre.z + ahead.z * 0.5)
	self_._query_box.size = size
	self_._query.transform = Transform3D(b, car.global_transform * local)
	self_._query.exclude = [car.get_rid()]
	var hits := car.get_world_3d().direct_space_state.intersect_shape(self_._query, 16)
	for h in hits:
		var body := h.collider as CollisionObject3D
		if body == null or not body.is_in_group("breakable_static"):
			continue
		var owner_id := body.shape_find_owner(int(h.shape))
		var cs := body.shape_owner_get_owner(owner_id) as CollisionShape3D
		if cs == null or not cs.has_meta("item"):
			continue
		total += self_._break(int(cs.get_meta("item")), car)
	return total


func _break(id: int, car: GetawayCar) -> Vector3:
	var it: Dictionary = _items[id]
	if it.has("down"):
		return Vector3.ZERO
	it["down"] = true
	var def: Dictionary = KINDS[it.kind]
	var xf: Transform3D = it.xf
	# спрятать стоящий экземпляр и убрать его коллайдер
	(it.mm as MultiMesh).set_instance_transform(int(it.i), Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -200, 0)))
	var cs := it.cs as CollisionShape3D
	cs.disabled = true
	cs.queue_free()

	var scale := xf.basis.get_scale()
	var rb := RigidBody3D.new()
	rb.name = "Knocked"
	rb.collision_layer = Game.LAYER_DEBRIS
	rb.collision_mask = Game.LAYER_WORLD | Game.LAYER_DEBRIS | Game.LAYER_VEHICLE | Game.LAYER_BREAKABLE
	rb.mass = float(def.mass)
	rb.continuous_cd = true
	rb.angular_damp = 0.3
	rb.linear_damp = 0.05
	if _phys_mat == null:
		_phys_mat = PhysicsMaterial.new()
		_phys_mat.friction = 0.7
		_phys_mat.bounce = 0.2
	rb.physics_material_override = _phys_mat
	var mi := MeshInstance3D.new()
	mi.mesh = it.mesh
	mi.transform = Transform3D(Basis.from_scale(scale), Vector3.ZERO)
	rb.add_child(mi)
	var boxes: Array = def.get("boxes", [])
	if boxes.is_empty():
		var a := _thick((it.mesh as Mesh).get_aabb(), 0.08)
		boxes = [[a.get_center(), a.size]]
	for bx: Array in boxes:
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = ((bx[1] as Vector3) * scale).abs()
		shape.shape = bs
		shape.position = (bx[0] as Vector3) * scale
		rb.add_child(shape)
	add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)

	# Скорость предмета: машина в тысячу с лишним кило отбрасывает лёгкую вещь чуть быстрее себя
	# (упругий отскок от бампера), немного вверх и в сторону от середины капота.
	var v := car.linear_velocity
	var v_flat := Vector3(v.x, 0.0, v.z)
	var speed := v_flat.length()
	var dir := v_flat / maxf(speed, 0.001)
	var side := dir.cross(Vector3.UP)
	var off := (xf.origin - car.global_position).dot(side)   # где предмет относительно середины машины
	var light := clampf(1.0 - rb.mass / 120.0, 0.3, 1.0)
	var lin := v_flat * randf_range(1.05, 1.15 + 0.3 * light)
	lin += side * (signf(off) * randf_range(0.08, 0.22) * speed)
	lin += Vector3.UP * minf(randf_range(0.6, 1.6) + speed * randf_range(0.1, 0.2) * light, 7.0)
	rb.linear_velocity = lin
	# Удар ниже центра масс: низ уходит вперёд, верх заваливается назад, на капот, и через крышу.
	var com_h := 0.0
	for bx: Array in boxes:
		com_h += (bx[0] as Vector3).y * scale.y
	com_h /= boxes.size()
	var tip := clampf(speed * (com_h - HIT_HEIGHT) * 0.4, 0.0, 8.0)
	var tumble := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * minf(1.0 + speed * 0.12, 4.0)
	rb.angular_velocity = dir.cross(Vector3.UP) * tip + tumble

	_debris.append(rb)
	while _debris.size() > MAX_DEBRIS:
		var old: RigidBody3D = _debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()

	var at := xf * Vector3(0, minf(HIT_HEIGHT, (it.mesh as Mesh).get_aabb().end.y), 0)
	var loud := clampf(speed / 15.0, 0.25, 1.0)
	Audio.play_at(String(def.sound), at, float(def.db) + linear_to_db(loud), 0.12)
	if speed > 6.0:
		Effects.sparks(at, -dir)
	Effects.snow_puff(xf.origin + Vector3.UP * 0.1, Vector3.UP)
	return lin * rb.mass
