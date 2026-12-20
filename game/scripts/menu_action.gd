extends Node2D
## Интерактивная часть постера. Вся геометрия задана до масштабирования stage.
const Shapes := preload("res://scripts/menu_shapes.gd")
const Body := preload("res://scripts/menu_body.gd")
const ART := preload("res://assets/ui/menu.png")
const BLOOD := Color("bb0819")
const POOL := Color("720f25")
const SHADOW := Color(0.025, 0.04, 0.18, 0.48)

class Drop:
	var pos: Vector3
	var speed: Vector3
	var size: float
	var ice := false

var bodies: Array[Body] = []
var drops: Array[Drop] = []
var stains: Array[Drop] = []
var spurts: Array[Dictionary] = []
var gun := _outline(Shapes.GUN)
var rail := _outline(Shapes.RAIL)
var shooter := _outline(Shapes.SHOOTER)
var flash := 0.0
var snow: Array[Vector2] = []
var snowfall := Node2D.new()
var moving := false

func _outline(coords: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	return points

func _ready() -> void:
	for entry in [[Shapes.GREEN,642], [Shapes.RED,763], [Shapes.BLUE,759]]:
		var body := Body.new()
		body.setup(entry[0], entry[1])
		bodies.append(body)
	for i in 110:
		snow.append(Vector2(randf_range(450,1670),randf_range(140,941)))
	add_child(snowfall)
	snowfall.draw.connect(_snow)

func click(p: Vector2) -> void:
	if Geometry2D.is_point_in_polygon(p, gun):
		var targets := bodies.filter(func(b: Body): return b.alive)
		if not targets.is_empty():
			_blast(targets.pick_random())
		return
	for i in range(bodies.size()-1, -1, -1):
		var body := bodies[i]
		if not body.alive:
			continue
		var local := body.screen_transform().affine_inverse() * p
		var keys := body.parts.keys()
		keys.reverse()
		for key in keys:
			if Geometry2D.is_point_in_polygon(local, body.parts[key]):
				_hit(body, "arm_r" if key == "bag" else key)
				return

func _hit(body: Body, part: String) -> void:
	moving = true
	if part == "torso":
		body.flinch = 1
		Audio.play(Audio.pick("hit_flesh", 3), -6)
		return
	var head := part == "head"
	Audio.play("head_pop" if head else "limb_rip", -5)
	_detach(body, part, false)
	body.rebuild()
	_spurt(body, part, 2.2 if head else 0.45)
	if head or not (body.parts.has("leg_l") or body.parts.has("leg_r")):
		var side := -1.0 if body.pivot.x > 1400 else 1.0
		body.launch(Vector3(side * 86, 0, 100), side, true)
		Audio.play(Audio.pick("granny_death", 2), -9)
	else:
		body.flinch = 1

func _blast(body: Body) -> void:
	moving = true
	body.alive = false
	Audio.play("shotgun_shot", -5)
	Audio.play(Audio.pick("gore_splat", 3), -4)
	flash = 0.13
	for i in 72:
		_spray(body.pos, Vector3(randf_range(-460,560),randf_range(-730,160),randf_range(-200,460)))
	for part in body.parts.keys():
		if part != "bag":
			_detach(body, part, true)
	bodies.erase(body)

func _detach(body: Body, part: String, blast: bool) -> void:
	var piece := Body.new()
	piece.initial_scale = body.initial_scale
	piece.pose = body.pose
	piece.pose.origin = Vector2.ZERO
	piece.parts[part] = body.parts[part]
	if part == "torso":
		piece.joints = body.joints
	body.parts.erase(part)
	if part == "arm_r" and body.parts.has("bag"):
		piece.parts.bag = body.parts.bag
		body.parts.erase("bag")
	var bounds := Rect2(body.joints[part], Vector2.ZERO)
	for outline in piece.parts.values():
		for p in outline:
			bounds = bounds.expand(p)
	piece.pivot = bounds.get_center()
	piece.pos = body.point(piece.pivot)
	piece.rebuild()
	var side := -1.0 if part.ends_with("_l") else 1.0
	var v := Vector3(185 * side, -270, 35)
	if part == "head":
		v = Vector3(-145, -520, 115)
	if blast:
		match part:
			"head": v = Vector3(185, -780, 320)
			"torso": v = Vector3(55, -360, 520)
			"arm_l", "arm_r": v = Vector3(345 * side, -550, 250)
			_: v = Vector3(215 * side, -445, -80 if side < 0 else 115)
	v += Vector3(randf_range(-28,28), randf_range(-32,32), randf_range(-35,35))
	# У правого края направляем выброс в глубину двора.
	if bounds.end.x > 1500 and v.x > 0:
		v.z += 365
	piece.launch(v, side)
	bodies.append(piece)
	if part != "torso":
		piece.joints[part] = body.joints[part]
		_spurt(piece, part, 0.20)

func _spurt(body: Body, part: String, seconds: float) -> void:
	spurts.append({"body":body, "part":part, "time":seconds, "next":0.0})

func _spray(pos: Vector3, speed: Vector3, ice := false) -> void:
	var d := Drop.new()
	d.pos = pos
	d.speed = speed
	d.size = randf_range(1.7,5.4)
	d.ice = ice
	drops.append(d)

func _blood(dt: float) -> void:
	for i in range(spurts.size()-1, -1, -1):
		var jet := spurts[i]
		var body: Body = jet.body
		if not bodies.has(body):
			spurts.remove_at(i)
			continue
		var fountain: bool = jet.part == "head" and body.parts.has("torso")
		jet.next -= dt
		jet.time -= dt
		while jet.next <= 0:
			var dir: Vector2 = Vector2.UP if fountain else (body.joints[jet.part] - body.pivot).normalized()
			var speed := randf_range(125,275)
			if fountain:
				speed = (740 + 105 * sin(jet.time * 19)) * minf(jet.time,1.0)
			var axis := body.pose.basis_xform(dir).normalized()
			if fountain:
				axis = axis.lerp(Vector2.UP, 0.52).normalized()
			var v := (axis * speed).rotated(randf_range(-0.25,0.25))
			_spray(body.point(body.joints[jet.part]), Vector3(v.x,v.y,randf_range(-120,140)) + body.velocity * 0.4)
			jet.next += 0.009 if fountain else 0.032
		if jet.time <= 0:
			spurts.remove_at(i)
	for i in range(drops.size()-1, -1, -1):
		var d := drops[i]
		d.speed.y += Body.GRAVITY * dt
		d.pos += d.speed * dt
		if d.pos.y >= 0:
			d.pos.y = 0
			if not d.ice:
				stains.append(d)
			drops.remove_at(i)

func _process(delta: float) -> void:
	for i in snow.size():
		var p := snow[i] + Vector2(-16,38+i%5*18)*delta
		snow[i] = Vector2(wrapf(p.x,450,1672),wrapf(p.y,140,941))
	snowfall.queue_redraw()
	if not moving:
		return
	flash = maxf(0, flash - delta)
	var left := minf(delta, 0.1)
	while left > 0:
		var dt := minf(left, 1.0/120)
		for b in bodies:
			var flying := not b.alive and not b.landed and not b.sleeping
			b.advance(dt)
			if flying and (b.landed or b.sleeping):
				for i in (18 if b.collapse else 7):
					_spray(Vector3(b.pos.x,0,b.pos.z), Vector3(randf_range(-360,360),
						randf_range(-390,-100),randf_range(-280,120)), true)
		_blood(dt)
		left -= dt
	bodies.sort_custom(func(a: Body, b: Body): return a.pos.z > b.pos.z)
	moving = flash > 0 or not drops.is_empty() or not spurts.is_empty() or bodies.any(
		func(b: Body): return b.flinch > 0 or (not b.alive and not b.sleeping))
	queue_redraw()

func _texture(outline: PackedVector2Array) -> void:
	var uv := PackedVector2Array()
	for p in outline:
		uv.append(p / Body.ART_SIZE)
	draw_polygon(outline, PackedColorArray([Color.WHITE]), uv, ART)

func _snow() -> void:
	for i in snow.size():
		snowfall.draw_circle(snow[i],1+i%3,Color(0.83,0.9,1,0.45))

func _snow_chunk(p: Vector2, r: float) -> void:
	var top := p + Vector2(-0.6,-1) * r
	var right := p + Vector2(1,0.4) * r
	var left := p + Vector2(-1,0.3) * r
	draw_colored_polygon(PackedVector2Array([top,p+Vector2(0.55,-0.8)*r,right,left]),Color("b9bee4"))
	draw_colored_polygon(PackedVector2Array([left,right,p+Vector2(0,0.92)*r]),Color("747eb2"))

func _wound(center: Vector2, radius: float) -> void:
	var rim := PackedVector2Array()
	for i in 11:
		rim.append(center + Vector2.from_angle(i * TAU/11) * radius * (1.13 if i%2 else 0.76))
	draw_colored_polygon(rim, POOL)
	draw_colored_polygon(PackedVector2Array([rim[6],rim[7],rim[8],rim[9],center]), BLOOD)

func _draw() -> void:
	for b in bodies:
		var shade := b.shadow()
		draw_colored_polygon(shade, SHADOW)
		draw_polyline(shade, Color(0.04,0.07,0.27,0.24), 7 * Body.scale_at(b.pos.z), true)
		if b.alive:
			var foot := Body.project(Vector3(b.pos.x,0,b.pos.z))
			var rng := RandomNumberGenerator.new()
			rng.seed = int(b.pivot.x)
			var scale_factor := Body.scale_at(b.pos.z)
			for i in 26:
				var offset := Vector2(rng.randf_range(-164,126),-pow(rng.randf(),2)*110)
				_snow_chunk(foot + offset*scale_factor, rng.randf_range(2,11)*scale_factor)
	for d in stains:
		draw_set_transform(Body.project(d.pos), -0.12, Vector2(1,0.36))
		draw_circle(Vector2.ZERO, d.size * Body.scale_at(d.pos.z) * 2.45, POOL)
	for b in bodies:
		draw_set_transform_matrix(b.screen_transform())
		if b.parts.has("torso"):
			# Подкладка за ногами и срез воротника там, где на постере была голова.
			var hem: Vector2 = b.joints.leg_l
			var other: Vector2 = b.joints.leg_r
			draw_colored_polygon(PackedVector2Array([hem+Vector2(-28,2), hem+Vector2(0,-20),
				other+Vector2(12,-23), other, other+Vector2(-44,6), hem+Vector2(-6,27)]), Color("181425"))
			var neck: Vector2 = b.joints.head
			draw_colored_polygon(PackedVector2Array([neck+Vector2(-35,-29),neck+Vector2(29,-26),
				neck+Vector2(18,7),neck+Vector2(-21,7)]), Color("36121c"))
		if b.parts.has("bag"):
			draw_polyline(PackedVector2Array([Vector2(1558,568), Vector2(1586,493),
				Vector2(1596,496), Vector2(1641,545)]), Color("593113"), 4,true)
		for key in b.parts:
			if key == b.supporting_arm:
				draw_set_transform_matrix(b.screen_transform() * b.arm_pose)
				_texture(b.parts[key])
				draw_set_transform_matrix(b.screen_transform())
			else:
				_texture(b.parts[key])
		for key in b.joints:
			if key != "torso" and key != "bag" and (not b.parts.has(key) or not b.parts.has("torso")):
				var neck: bool = key == "head"
				_wound(b.joints[key], (16 if b.parts.has("torso") else 8) if neck else 7)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for d in drops:
		var p := Body.project(d.pos)
		var radius := d.size * Body.scale_at(d.pos.z)
		if d.ice:
			_snow_chunk(p,radius*1.6)
			continue
		draw_line(p, p - Vector2(d.speed.x,d.speed.y) * 0.020 * Body.scale_at(d.pos.z),
			BLOOD, radius*1.5, true)
		draw_circle(p, radius, BLOOD)
	_texture(rail)
	_texture(shooter)
	if flash > 0:
		for i in 4:
			draw_circle(Vector2(867,472), (50+i*38)*flash*8, Color(1,0.69,0.22,flash))
