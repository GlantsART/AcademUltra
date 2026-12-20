extends RefCounted
## X вправо, Y вниз, Z от зрителя. Начало координат на снегу под камерой.
## Единица длины — пиксель на глубине передней пары.
const HORIZON := 338.0
const CAMERA_HEIGHT := 425.0
const FOCAL := 1280.0
const GRAVITY := 2130.0
const ART_SIZE := Vector2(1672, 941)

static func scale_at(z: float) -> float:
	return FOCAL / (FOCAL + z)

static func project(p: Vector3) -> Vector2:
	return Vector2(836, HORIZON) + Vector2(p.x, p.y + CAMERA_HEIGHT) * scale_at(p.z)

static func unproject(pixel: Vector2, z: float) -> Vector3:
	var offset := (pixel - Vector2(836, HORIZON)) / scale_at(z)
	return Vector3(offset.x, offset.y - CAMERA_HEIGHT, z)

var parts := {}
var joints := {}
var pivot: Vector2
var pos: Vector3
var velocity := Vector3.ZERO
var alive := true
var flinch := 0.0
var turn := 0.0
var duration := 0.0
var elapsed := 0.0
var landed := false
var sleeping := false
var hull: PackedVector2Array
var bottom := 0.0
var pose := Transform2D.IDENTITY
var initial_scale := 1.0
var start_pose := Transform2D.IDENTITY
var collapse := false
var supporting_arm := ""
var arm_pose := Transform2D.IDENTITY

func setup(shapes: Dictionary, ground: float) -> void:
	for key in shapes:
		var coords: Array = shapes[key]
		joints[key] = Vector2(coords[0], coords[1])
		var outline := PackedVector2Array()
		for i in range(2, coords.size(), 2):
			outline.append(Vector2(coords[i], coords[i+1]))
		parts[key] = outline
	pivot = joints.torso
	initial_scale = (ground - HORIZON) / CAMERA_HEIGHT
	pos = unproject(pivot, FOCAL * (1.0 / initial_scale - 1.0))
	rebuild()

func rebuild() -> void:
	var points := PackedVector2Array()
	for key in parts:
		var outline: PackedVector2Array = parts[key]
		points.append_array(arm_pose * outline if key == supporting_arm else outline)
	hull = Geometry2D.convex_hull(points)
	_update_bounds()

func _update_bounds() -> void:
	bottom = 0
	for p in hull:
		bottom = maxf(bottom, (pose * (p - pivot)).y)

# Параллельная проекция по направлению света. В точке касания тень совпадает с силуэтом.
func shadow() -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in hull:
		var world := point(p)
		points.append(project(Vector3(world.x - world.y * 0.54, 0, world.z - world.y * 0.41)))
	return points

# После падения вес должен оказаться между двумя точками опоры.
# Выбираем нижнее ребро оболочки, проходящее под центром тела.
func _support_angle(angle: float) -> float:
	var lowest := -INF
	var correction := 0.0
	for i in hull.size() - 1:
		var a := (hull[i] - pivot).rotated(angle)
		var b := (hull[i+1] - pivot).rotated(angle)
		if a.x * b.x > 0 or is_equal_approx(a.x, b.x):
			continue
		var slope := (b.y - a.y) / (b.x - a.x)
		var intercept := a.y - slope * a.x
		if intercept > lowest:
			lowest = intercept
			correction = atan(slope)
	return angle - correction

func screen_transform() -> Transform2D:
	var result := pose
	var ratio := scale_at(pos.z) / initial_scale
	result = result.scaled(Vector2.ONE * ratio)
	result.origin = project(pos) - result.basis_xform(pivot)
	return result

func point(pixel: Vector2) -> Vector3:
	var local := (pose * (pixel - pivot)) / initial_scale
	return pos + Vector3(local.x, local.y, 0)

# Длинная ось оторванной части должна лечь вдоль поверхности снега.
func resting_angle() -> float:
	var best := INF
	var angle := 0.0
	for i in hull.size() - 1:
		var edge := hull[i+1] - hull[i]
		var normal := edge.orthogonal().normalized()
		var low := INF
		var high := -INF
		for p in hull:
			var d := normal.dot(p)
			low = minf(low, d)
			high = maxf(high, d)
		if high - low < best:
			best = high - low
			angle = wrapf(-edge.angle(), -PI/2, PI/2)
	return angle

func _fold_arm(k: float) -> void:
	if supporting_arm.is_empty():
		return
	var shoulder: Vector2 = joints[supporting_arm]
	var angle := 1.25 if supporting_arm == "arm_r" else -1.25
	arm_pose = Transform2D(angle * k, shoulder - shoulder.rotated(angle * k))
	rebuild()

func launch(impulse: Vector3, direction: float, falling := false) -> void:
	alive = false
	collapse = falling
	start_pose = pose
	velocity = impulse
	if collapse:
		# Нижняя рука подгибается под весом тела, иначе фигура повисает на кисти.
		var arm := "arm_r" if direction > 0 else "arm_l"
		if parts.has(arm):
			supporting_arm = arm
			_fold_arm(1)
		turn = _support_angle(direction * PI/2)
		_fold_arm(0)
		duration = 0.52
	else:
		turn = resting_angle() + direction * PI * (2 if impulse.y < -500 else 1)
		var height := maxf(0.0, -pos.y - 22.0)
		duration = (-impulse.y + sqrt(impulse.y ** 2 + 2.0 * GRAVITY * height)) / GRAVITY

func advance(dt: float) -> void:
	if sleeping:
		return
	if alive:
		# При потере выставленной вперёд ноги перенести вес на вторую.
		pos.y = move_toward(pos.y, -bottom / initial_scale, 510 * dt)
		if flinch > 0.0:
			flinch = maxf(0, flinch - dt * 5)
			var kick := sin(flinch * TAU) * flinch
			pose = Transform2D(0.085 * kick, Vector2(-11, 4) * kick)
		return
	elapsed += dt
	var t := minf(1.0, elapsed / duration)
	var k := smoothstep(0.0, 1.0, t) if collapse else t * (1.25 - 0.25 * t)
	# Ракурс лежащего тела укорачивает вертикальную проекцию.
	var tilt := (0.48 if collapse else 0.25) * k
	var rotation := lerpf(start_pose.get_rotation(), turn, k)
	pose = Transform2D(rotation, start_pose.origin * (1-k)).scaled(Vector2(1, 1 - tilt))
	if not supporting_arm.is_empty() and t < 1.0:
		_fold_arm(smoothstep(0.15, 0.86, t))
	else:
		_update_bounds()
	velocity.y += GRAVITY * dt
	pos += velocity * dt
	var floor_y := -bottom / initial_scale
	if pos.y >= floor_y:
		pos.y = floor_y
		if t < 1.0:
			velocity.y = 0.0
		elif not landed and velocity.y > 170:
			velocity *= Vector3(0.43, -0.17, 0.43)
			landed = true
		else:
			velocity = Vector3.ZERO
			sleeping = true
