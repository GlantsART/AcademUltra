class_name TreeSway
extends Node
## Дерево, в которое врезалась машина, раскачивается: ствол стоит, крона уходит от удара и несколько
## раз возвращается с затуханием, с веток сыплется снег. Деревья — экземпляры MultiMesh, поэтому
## качается сам экземпляр (поворот вокруг основания), пока колебания не утихнут.

const CELL := 100.0           # участок MultiMesh деревьев (как в AkademWorld._build_trees)
const TRUNK_REACH := 1.3      # точка удара не дальше этого от оси ствола (м)
const DAMP := 0.8             # затухание (с⁻¹): за 4–5 с почти успокаивается
const LIFE := 6.0
const TOP_SWING := 2.2        # отклонение верхушки при сильном ударе (м)
const MAX_ANGLE := 0.16       # предел наклона (рад) — у невысоких деревьев

static var current: TreeSway

var _cells := {}              # участок -> [[MultiMeshInstance3D, высота меша], ...]
var _active := {}             # "id:индекс" -> состояние качания


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func add(mmi: MultiMeshInstance3D, height: float) -> void:
	if mmi == null:
		return
	var k := Vector2i(floori(mmi.position.x / CELL), floori(mmi.position.z / CELL))
	if not _cells.has(k):
		_cells[k] = []
	_cells[k].append([mmi, height])


## Удар в ствол около point; push — куда толкнули (горизонтально), strength 0..1.
func hit(point: Vector3, push: Vector3, strength: float) -> void:
	var best_mmi: MultiMeshInstance3D = null
	var best_i := -1
	var best_d := TRUNK_REACH
	var best_h := 0.0
	var cx := floori(point.x / CELL)
	var cz := floori(point.z / CELL)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var rect := Rect2((cx + dx) * CELL, (cz + dz) * CELL, CELL, CELL).grow(TRUNK_REACH)
			if not rect.has_point(Vector2(point.x, point.z)):
				continue
			for entry: Array in _cells.get(Vector2i(cx + dx, cz + dz), []):
				var mmi := entry[0] as MultiMeshInstance3D
				var mm := mmi.multimesh
				var local := point - mmi.position
				for i in mm.instance_count:
					var o := mm.get_instance_transform(i).origin
					var d := Vector2(o.x - local.x, o.z - local.z).length()
					if d < best_d:
						best_d = d
						best_mmi = mmi
						best_i = i
						best_h = float(entry[1])
	if best_mmi == null:
		return
	var key := "%d:%d" % [best_mmi.get_instance_id(), best_i]
	var mm := best_mmi.multimesh
	var base: Transform3D = _active[key].base if _active.has(key) else mm.get_instance_transform(best_i)
	var height := best_h * base.basis.get_scale().y
	var dir := Vector3(push.x, 0.0, push.z).normalized()
	if dir == Vector3.ZERO:
		return
	var amp := strength * clampf(TOP_SWING / maxf(height, 1.0), 0.02, MAX_ANGLE)
	if _active.has(key):   # уже качается: сильнее не становится от каждого касания, но новый удар добавляет
		var old: Dictionary = _active[key]
		amp = maxf(amp, float(old.amp) * exp(-DAMP * float(old.t)))
	_active[key] = {"mm": mm, "i": best_i, "base": base, "axis": Vector3.UP.cross(dir).normalized(), "amp": amp,
		"w": TAU * clampf(7.0 / maxf(height, 1.0), 0.45, 1.2), "t": 0.0}
	# снег с веток: чем сильнее удар, тем больше
	var top := best_mmi.position + base.origin
	for n in int(round(1.0 + strength * 4.0)):
		var r := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * height * 0.15
		Effects.snow_puff(top + Vector3.UP * height * randf_range(0.5, 0.9) + r, Vector3.DOWN)
	Audio.play_at("car_crash", point, linear_to_db(clampf(strength, 0.15, 1.0)) - 2.0, 0.1)


func _process(delta: float) -> void:
	if _active.is_empty():
		return
	for key: String in _active.keys():
		var s: Dictionary = _active[key]
		s.t = float(s.t) + delta
		var mm := s.mm as MultiMesh
		if not is_instance_valid(mm):
			_active.erase(key)
			continue
		var base: Transform3D = s.base
		if float(s.t) > LIFE:
			mm.set_instance_transform(int(s.i), base)
			_active.erase(key)
			continue
		var angle := float(s.amp) * exp(-DAMP * float(s.t)) * sin(float(s.w) * float(s.t))
		mm.set_instance_transform(int(s.i), Transform3D(Basis(s.axis as Vector3, angle) * base.basis, base.origin))
