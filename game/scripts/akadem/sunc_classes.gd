extends RefCounted
## Numbering and subjects from sesc.nsu.ru/sveden/objects/. The room order and
## dimensions are an approximation: a clear central corridor joins the two wings.

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const Rooms := preload("res://scripts/akadem/sunc_rooms.gd")
const Structure := preload("res://scripts/akadem/sunc_structure.gd")
const CAP := Kit.CEIL
const N_BAY := 7.70
const S_BAY := 8.10
const ROOM_X := 6.42
const ORDER := [
	# Four pairs on the long wing, starting by the entrance.
	[2, 3, 4, 5, 14, 15, 16, 17],
	[2, 3, 4, 5, 6, 7, 8, 9],
	[8, 9, 10, 11, 12, 13, 14, 18],
	[18, 19, 22, 23, 25, 26, 12, 13],
]
const NORTH := [
	# Five rooms on the outer row, four on the inner row with a break for the foyer.
	[18, 20, 21, "Учебный отдел", "Учительская", "Гардероб", "Приёмная", "Администрация", "Переговорная"],
	[10, "Математика", "Физика", "Химия", "Биология", "Учительская", "Семинары", "Методический кабинет", "Переговорная"],
	[19, 20, 21, 22, 23, 24, 25, 26, 27],
	[1, 2, 3, 4, 5, 6, 7, 10, 11],
	[1, 3, 6, 7, 9, 12, 14, 15, "Препараторская"],
]
const NAMES := {
	"class": "Аудитория", "study": "Самоподготовка", "office": "Учебный отдел",
	"lecture": "Лекционная", "computer": "Информатика", "engineering": "Конструирование",
	"chemistry": "Химия", "biology": "Биология", "physics": "Физика",
}
const BOARDS := {
	"class": ["sin² α + cos² α = 1", "f(x) = x² − 2x + 1", "a² + b² = c²", "aₙ = a₁ + (n − 1)d"],
	"study": ["x² + px + q = 0", "S = πr²", "1 + 2 + … + n = n(n+1) / 2"],
	"computer": ["for i in range(10):\n    print(i ** 2)", "def square(x):\n    return x * x"],
	"physics": ["T = 2π √(l / g)", "I = U / R", "1 / F = 1 / d + 1 / f", "F = ma"],
	"chemistry": ["2H₂ + O₂ → 2H₂O", "CaCO₃ → CaO + CO₂", "NaOH + HCl → NaCl + H₂O"],
	"biology": ["Клетка  •  Ткань  •  Орган", "Генетика\nАА    Аа    аа"],
	"engineering": ["Инженерное конструирование\n3D-моделирование"],
	"lecture": ["ФМШ   •   Открытая лекция", "Математический анализ\nПредел функции"],
}
## The third and the fourth floor: their classrooms can be shut (Sunc.shut_classes, Order67).
const SHUT_LEVELS := [2, 3]
var k: Kit
var _furnishings := {}
var _open := AkademKit.Builder.new()    # the leaves of those floors, standing open...
var _shut := AkademKit.Builder.new()    # ...and closed
var _locks := StaticBody3D.new()


func build(kit: Kit) -> void:
	k = kit
	_locks.name = "ClassDoors"
	_locks.collision_layer = 0
	_locks.collision_mask = 0
	for level in 5:
		var y := Kit.GROUND + Kit.RISE * level
		if level < 4:
			for i in 8:
				var side := 1 if i % 2 == 0 else -1
				var f := Kit.at(Vector3(-side * ROOM_X, y, Kit.STEP + 0.07 + floori(i / 2.0) * S_BAY))
				_room(f, level, ORDER[level][i], side, S_BAY, i)
				if i < 2:
					k.sheet(f * Kit.at(Vector3(3.86, 0, -0.146), PI), 7.72, CAP, Kit.Finish.BRICK)
		var n := Kit.NORTH.translated_local(Vector3.UP * y)
		for i in 9:
			var outside := i < 5
			var bay := i if outside else (0 if i == 5 else i - 4)
			var f := n * Kit.at(Vector3(0.455 + bay * N_BAY, 0, 4.20 if outside else 16.48), PI / 2)
			_room(f, level, NORTH[level][i], -1 if outside else 1, N_BAY, i + 8)
		# End walls along the opening between wings. The hall runs through bay 1.
		k.solid(k.inside, Vector3(8.085, CAP / 2, 16.48), Vector3(0.14, CAP, 7.77), Kit.WHITE, n)
		for span: Vector2 in [Vector2(0.385, 8.15), Vector2(15.715, 22.12)]:
			var w := span.y - span.x
			k.solid(k.inside, Vector3(span.x + w / 2, CAP / 2, 20.36), Vector3(w, CAP, 0.14), Kit.WHITE, n)
			k.sheet(n.translated_local(Vector3(span.x, 0, 20.437)), w, CAP, Kit.Finish.BRICK)
	k.root.doors_open = k.instance("DoorsOpen", _open.commit(), Transform3D.IDENTITY, 105)
	k.root.doors_shut = k.instance("DoorsShut", _shut.commit(), Transform3D.IDENTITY, 105)
	k.root.doors_shut.visible = false
	k.root.class_locks = _locks
	k.root.add_child(_locks)


static func _kind(id: String) -> String:
	match id:
		"1.2", "1.3", "5.6": return "lecture"
		"1.14", "1.15", "1.16", "1.17", "1.18", "3.20", "3.23", "3.27": return "computer"
		"1.20": return "engineering"
		"1.4", "1.5", "2.2", "2.9", "3.11", "3.12", "3.21", "3.22", "4.10", "4.11", "Семинары", "Переговорная": return "study"
		"4.18", "4.19", "4.22", "4.23": return "chemistry"
		"4.25", "4.26": return "biology"
		"5.1", "5.3", "5.7", "5.9", "5.12", "5.14", "5.15": return "physics"
		"Гардероб": return "coats"
		_: return "class" if id.contains(".") else "office"


func _room(f: Transform3D, level: int, number: Variant, side: int, bay: float, index: int) -> void:
	var numbered := number is int
	var id := "%d.%d" % [level + 1, number] if numbered else str(number)
	var kind := _kind(id)
	k.root.rooms.append({"level": level, "id": id, "numbered": numbered, "side": side, "xf": f})
	var name := str(NAMES.get(kind, id)) if numbered else id
	if id == "5.14":
		name = "Электричество"
	elif id == "5.15":
		name = "Оптика"
	var title := id + "   " + name if numbered else name
	k.solid(k.inside, Vector3(0, CAP / 2, -0.07), Vector3(7.73, CAP, 0.14), Kit.WHITE, f)
	_partition(f, side, bay, title, level, index % 3 == 0 or kind in ["lecture", "office"])
	if kind == "coats":
		_cloakroom(f)
	else:
		if not _furnishings.has(kind):
			_furnishings[kind] = Rooms.make(kind)
		var room: Dictionary = _furnishings[kind]
		k.instance("Desks", room.mesh, f, 32, false)
		for box: AABB in room.blocks:
			k.shape(box.get_center(), box.size, f)
		var text := "СУНЦ НГУ\n" + name
		if BOARDS.has(kind):
			var lines: Array = BOARDS[kind]
			text = lines[(index + level) % lines.size()]
			if kind == "physics" and id in ["5.14", "5.15"]:
				text = lines[1 if id == "5.14" else 2]
		var ink := Color("1f5074") if kind in ["office", "computer", "chemistry", "engineering"] else Color("e3e9de")
		k.label(f.translated_local(Vector3(0, 1.67, 0.132)), text, 3.62, 0.79 if text.contains("\n") else 0.47, ink, 15)
	# A pale linoleum floor and three ribbons of ceiling light.
	var tint := Color("bbcbbf") if index % 2 == 0 else Color("d2cec4")
	if kind in ["physics", "chemistry", "biology"]:
		tint = Color("9fa8ad")
	k.inside.box(Vector3(0, 0.009, (bay - 0.14) / 2), Vector3(7.62, 0.016, bay - 0.14), tint, f)
	for x: float in [-2.36, 0, 2.36]:
		k.glow.box(Vector3(x, CAP - 0.068, 3.83), Vector3(0.095, 0.064, 5.84), Kit.WHITE, f, false)
	k.light(f * Vector3(0, 2.92, 3.94), 3.1, 5.8)


func _partition(f: Transform3D, side: int, bay: float, title: String, level: int, glazed: bool) -> void:
	var x := 3.86 * side
	const A := 0.39
	const B := 2.77
	const H := 2.53
	var w := bay - B - 0.07
	var color: Color = Structure.COLORS[level]
	k.solid(k.inside, Vector3(x, CAP / 2, (A - 0.07) / 2), Vector3(0.14, CAP, A + 0.07), Kit.WHITE, f)
	k.solid(k.inside, Vector3(x, (CAP + H) / 2, (A + B) / 2), Vector3(0.14, CAP - H, B - A), Kit.WHITE, f, false)
	k.shape(Vector3(x, CAP / 2, B + w / 2), Vector3(0.14, CAP, w), f)
	if glazed:
		k.inside.box(Vector3(x, 0.475, B + w / 2), Vector3(0.14, 0.95, w), Kit.WHITE, f)
		k.inside.box(Vector3(x, (CAP + H) / 2, B + w / 2), Vector3(0.14, CAP - H, w), Kit.WHITE, f, false)
		var glass := f * Kit.at(Vector3(x, 0.95, B), -PI / 2)
		k.pane(glass, w, H - 0.95, -1)
		for i in 4:
			k.inside.box(Vector3(x, (H + 0.95) / 2, B + w * i / 3.0), Vector3(0.1, H - 0.95, 0.055), Kit.FRAME, f)
		for y: float in [0.95, H]:
			k.inside.box(Vector3(x, y, B + w / 2), Vector3(0.16, 0.055, w), Kit.FRAME, f, false)
	else:
		k.inside.box(Vector3(x, CAP / 2, B + w / 2), Vector3(0.14, CAP, w), Kit.WHITE, f)
	k.inside.box(Vector3(x, 0.07, B + w / 2), Vector3(0.18, 0.14, w), Kit.STEEL, f)
	for z: float in [A, B]:
		k.inside.box(Vector3(x, H / 2, z), Vector3(0.195, H, 0.095), Kit.FRAME, f)
	k.inside.box(Vector3(x, H, (A + B) / 2), Vector3(0.195, 0.09, B - A + 0.1), Kit.FRAME, f, false)
	# The open oak leaf is hinged on the board side, clear of the teacher's desk.
	var leaf := _open if level in SHUT_LEVELS else k.inside
	k.solid(leaf, Vector3(x - side * 0.61, 1.24, A + 0.05), Vector3(1.14, 2.46, 0.058), Kit.WOOD, f)
	leaf.box(Vector3(x - side * 1.01, 1.04, A + 0.05), Vector3(0.21, 0.045, 0.19), Kit.STEEL, f)
	if level in SHUT_LEVELS:
		# closed: a pair of leaves. Outside the navigation bake, like the glass ones of the entrance.
		var half := (B - A) / 2
		for s: float in [-1, 1]:
			var z := (A + B) / 2 + s * half / 2
			_shut.box(Vector3(x, H / 2, z), Vector3(0.07, H, half), Kit.WOOD.lightened(0.05 * s), f)
			for face: float in [-1, 1]:
				_shut.box(Vector3(x + face * 0.055, 1.05, z - s * (half / 2 - 0.14)), Vector3(0.05, 0.36, 0.045), Kit.STEEL, f)
				_shut.box(Vector3(x + face * 0.038, 0.14, z), Vector3(0.01, 0.22, half - 0.12), Kit.STEEL, f)
		# a strip over the joint, on both sides
		_shut.box(Vector3(x, H / 2, (A + B) / 2), Vector3(0.088, H, 0.05), Kit.WOOD.darkened(0.3), f)
		var box := BoxShape3D.new()
		box.size = Vector3(0.12, H, B - A)
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.transform = f * Transform3D(Basis.IDENTITY, Vector3(x, H / 2, (A + B) / 2))
		_locks.add_child(cs)
	k.inside.box(Vector3(x, 2.88, (A + B) / 2), Vector3(0.20, 0.48, B - A), color, f)
	k.label(f * Kit.at(Vector3(x + side * 0.11, 2.88, (A + B) / 2), side * PI / 2), title, B - A - 0.12, 0.38, Color.WHITE, 17)


func _cloakroom(f: Transform3D) -> void:
	k.solid(k.inside, Vector3(0, 0.51, 2.85), Vector3(4.65, 1.02, 0.69), Kit.WOOD, f)
	k.inside.box(Vector3(0, 1.06, 2.85), Vector3(4.85, 0.08, 0.82), Kit.FRAME, f)
	for i in 4:
		var x := i * 1.66 - 2.49
		k.shape(Vector3(x, 0.94, 5.81), Vector3(0.67, 1.88, 2.78), f)
		for z: float in [4.42, 7.2]:
			k.inside.box(Vector3(x, 0.94, z), Vector3(0.054, 1.88, 0.054), Kit.STEEL, f)
		k.inside.box(Vector3(x, 1.88, 5.81), Vector3(0.054, 0.054, 2.84), Kit.STEEL, f)
		for j in 10:
			k.inside.box(Vector3(x, 1.29, 4.57 + 0.24 * j), Vector3(0.53, 1.17, 0.19),
				[Kit.STEEL, Color("293445"), Kit.FRAME, Color("723942")][(i + 3 * j) % 4], f)
