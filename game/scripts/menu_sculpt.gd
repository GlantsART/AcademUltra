extends RefCounted
## Моделирование в системе координат иллюстрации. Первые две координаты задают
## проекцию на постер, третья — глубину в сторону камеры в масштабе ближней фигуры.
const Body := preload("res://scripts/menu_body.gd")
const ART := preload("res://assets/ui/menu.png")
const UNIT := 0.0041
const FOCAL := 1360.0
const CAMERA := Vector3(0,425*UNIT,0)
const CENTER := Vector2(1200,338)
const SIZE := Vector2(1672,941)

var parts := {}
var origin: Vector2
var ratio: float
var paint := ShaderMaterial.new()
var surface: SurfaceTool
var hulls: Array[PackedVector3Array] = []
var points := PackedVector3Array()
var key: String
var joint: Vector3
var region_start: int

func _init() -> void:
	paint.shader = preload("res://scripts/menu_model.gdshader")
	paint.set_shader_parameter("poster", ART)
	paint.set_shader_parameter("regions", preload("res://assets/ui/menu_uv.svg"))

func world(p: Vector3) -> Vector3:
	var xy := origin + Vector2(p.x,p.y) * ratio - CENTER
	var distance := FOCAL / ratio + 108 - p.z
	return CAMERA + Vector3(xy.x / FOCAL, -xy.y / FOCAL, -1) * distance * UNIT

func begin(id: String, at: Vector3) -> void:
	key = id
	joint = world(at)
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(paint)
	# Красный канал menu_uv.svg кодирует 6 частей на фигуру (шаг 12).
	var index := ["torso","head","arm_l","arm_r","leg_l","leg_r"].find(id)
	surface.set_uv2(Vector2((region_start+index+1)*12.0/255.0,0))

func collider() -> void:
	if not points.is_empty():
		hulls.append(points)
		points = PackedVector3Array()

func finish() -> void:
	collider()
	var body := Body.new()
	body.build(key, joint, surface.commit(), hulls)
	hulls.clear()
	parts[key] = body

func _triangle(a: Vector3, b: Vector3, c: Vector3, center: Vector3, tone: Color, ink: float) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.is_zero_approx():
		return
	if normal.dot(a-center) < 0:
		normal = -normal
	var front := normal.dot((CAMERA - a).normalized())
	tone.a = smoothstep(0.05,0.44,front) * ink
	surface.set_color(tone)
	surface.set_normal(normal)
	for p in [a,b,c]:
		var v: Vector3 = p - CAMERA
		surface.set_uv((CENTER + Vector2(v.x,-v.y)*FOCAL/(-v.z)) / SIZE)
		surface.add_vertex(p)

# Сечения [x,y,z,полуширина,полуглубина]. Для конечностей кольца идут поперёк оси кости.
func loft(rows: Array, hex: String, sides := 12, ink := 1.0, along := false, solid := true) -> void:
	var color := Color(hex).srgb_to_linear()
	var previous := PackedVector3Array()
	var last_center := Vector3.ZERO
	var path := PackedVector3Array()
	for row in rows:
		path.append(Vector3(row[0],row[1],row[2]))
	for j in path.size():
		var row: Array = rows[j]
		var lateral := Vector3.RIGHT
		var depth := Vector3.BACK
		if along:
			var axis := (path[mini(j+1,path.size()-1)] - path[maxi(0,j-1)]).normalized()
			lateral = Vector3(axis.y,-axis.x,0).normalized()
			if lateral.is_zero_approx():
				lateral = Vector3.RIGHT
			depth = lateral.cross(axis).normalized()
		var ring := PackedVector3Array()
		var center := world(path[j])
		for i in sides:
			var angle := TAU * i / sides
			var radial := lateral * cos(angle) * float(row[3]) + depth * sin(angle) * float(row[-1])
			ring.append(world(path[j] + radial))
		if solid:
			points.append_array(ring)
		for i in sides:
			var k := (i+1) % sides
			if j > 0:
				var mid := last_center.lerp(center,0.5)
				_triangle(previous[i],ring[i],ring[k],mid,color,ink)
				_triangle(previous[i],ring[k],previous[k],mid,color,ink)
			if j == 0 or j == path.size()-1:
				var inner := world(path[1] if j == 0 else path[j-1])
				_triangle(ring[i],ring[k],center,inner,color,ink)
		previous = ring
		last_center = center

func oval(p: Vector3, radius: Vector3, hex: String, ink := 1.0, solid := false, sides := 10) -> void:
	var rows := []
	for i in 6:
		var a := (i/5.0 - 0.5)*3.0
		rows.append([p.x, p.y+sin(a)*radius.y, p.z, cos(a)*radius.x, cos(a)*radius.z])
	loft(rows,hex,sides,ink,false,solid)

func tube(a: Vector3, b: Vector3, r: float, hex: String, ink := 0.0, solid := false) -> void:
	loft([[a.x,a.y,a.z,r],[b.x,b.y,b.z,r]],hex,8,ink,true,solid)
