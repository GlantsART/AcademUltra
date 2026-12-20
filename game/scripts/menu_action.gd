extends Node2D
## Отдельный трёхмерный мир в координатах постера, без зависимости от игровой камеры.
const Shapes := preload("res://scripts/menu_shapes.gd")
const Body := preload("res://scripts/menu_body.gd")
const Batch := preload("res://scripts/menu_batch.gd")
const GrannyModel := preload("res://scripts/menu_granny.gd")
const ART := preload("res://assets/ui/menu.png")
const VIEW := Vector2i(1200,1210)
const OFFSET := GrannyModel.CENTER - Vector2(VIEW)/2
const SHADOW := Color(0.025,0.04,0.18,0.44)

class Figure:
	var parts: Dictionary
	var flinch := 0.0
	var drop := 0.0
	var side: float
	var seed: int

class Jet:
	var part: Body
	var local: Vector3
	var axis: Vector3
	var time: float
	var interval := 0.0
	var fountain: bool

class Drop:
	var pos: Vector3
	var speed: Vector3
	var radius: float
	var ice: bool

var figures: Array[Figure] = []
var bodies: Array[Body] = []
var jets: Array[Jet] = []
var drops: Array[Drop] = []
var stains := Batch.new(Color("720f25"),1024)
var blood := Batch.new(Color("bb0819"),512)
var trails := Batch.new(Color("bb0819"),512,false)
var ice := Batch.new(Color("b9bee4"),256)
var flakes := Batch.new(Color(0.83,0.9,1,0.45),110)
var gun := _outline(Shapes.GUN)
var flash := 0.0
var snow: Array[Vector2] = []
var view := SubViewport.new()
var world := Node3D.new()
var camera := Camera3D.new()
var foreground := Node2D.new()
var kicked_snow := Node2D.new()
var moving := true

func _outline(coords: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	return points

func _ready() -> void:
	view.size = VIEW
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	view.add_child(world)
	camera.position = GrannyModel.CAMERA
	camera.fov = rad_to_deg(2*atan(VIEW.y*0.5/GrannyModel.FOCAL))
	world.add_child(camera)
	var sprite := Sprite2D.new()
	add_child(kicked_snow)
	kicked_snow.draw.connect(_draw_kicked_snow)
	add_child(stains)
	sprite.texture = view.get_texture()
	sprite.centered = false
	sprite.position = OFFSET
	add_child(sprite)
	var floor_body := StaticBody3D.new()
	var ground := CollisionShape3D.new()
	ground.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(ground)
	world.add_child(floor_body)
	for variant in [GrannyModel.GREEN,GrannyModel.RED,GrannyModel.BLUE]:
		_add_granny(variant)
	add_child(trails)
	add_child(blood)
	add_child(ice)
	add_child(foreground)
	add_child(flakes)
	foreground.draw.connect(_foreground)
	for i in 110:
		snow.append(Vector2(randf_range(450,1670),randf_range(140,941)))

func _add_granny(variant: int) -> void:
	var figure := Figure.new()
	figure.seed = 42 + variant
	figure.parts = GrannyModel.new().make(variant)
	figure.side = -1 if variant == GrannyModel.BLUE else 1
	figures.append(figure)
	var floor_y: float = figure.parts.leg_l.lowest_point()
	for b: Body in figure.parts.values():
		b.position.y -= floor_y
		b.home = b.transform
		world.add_child(b)
		bodies.append(b)

func set_overlay(open: bool) -> void:
	set_process(not open)
	set_physics_process(not open)
	PhysicsServer3D.space_set_active(view.find_world_3d().space,not open)

func click(p: Vector2) -> void:
	if figures.is_empty():
		return
	if Geometry2D.is_point_in_polygon(p, gun):
		_blast(figures.pick_random())
		return
	# Луч по треугольникам видимой модели, независимо от формы коллайдера.
	var direction := camera.project_ray_normal(p - OFFSET)
	var nearest := INF
	var target: Figure
	var part: Body
	for f in figures:
		for b: Body in f.parts.values():
			var d := b.hit_distance(camera.position, direction)
			if d < nearest:
				nearest = d
				target = f
				part = b
	if target:
		_hit(target,part)

func _hit(f: Figure, b: Body) -> void:
	moving = true
	Audio.play("sword_slash",-3,0.075)
	if b.part == "torso":
		f.flinch = 1
		return
	var head := b.part == "head"
	var torso: Body = f.parts.torso
	var wound := b.transform * b.joint
	var axis := Vector3.UP if head else (b.position-torso.position).normalized()
	var socket := torso.transform * torso.joint if head else wound
	_spray(torso,socket,axis,2.2 if head else 0.45,head)
	_spray(b,wound,-axis,0.19)
	f.parts.erase(b.part)
	var side := -1 if b.part.ends_with("_l") else 1
	var v := Vector3(side*0.93,1.25,randf_range(-0.45,0.3))
	if head:
		v = Vector3(-0.78,2.35,0.63)
	elif b.position.x > 1.2 and side > 0:
		v = Vector3(0.28,1.4,-1.7)
	b.launch(v, Vector3(-5.3,side*5,side*6.5))
	if head or not (f.parts.has("leg_l") or f.parts.has("leg_r")):
		_collapse(f)
	else:
		f.flinch = 1

func _collapse(f: Figure) -> void:
	figures.erase(f)
	kicked_snow.queue_redraw()
	var torso: Body = f.parts.torso
	for b: Body in f.parts.values():
		if b != torso:
			var pin := ConeTwistJoint3D.new()
			pin.position = b.transform * b.joint
			pin.basis = Basis(Quaternion(Vector3.RIGHT,(b.position-pin.position).normalized()))
			pin.swing_span = 0.48 if b.part == "head" else 1.05
			pin.twist_span = 0.50
			world.add_child(pin)
			pin.node_a = pin.get_path_to(torso)
			pin.node_b = pin.get_path_to(b)
		b.launch(Vector3(f.side*0.34,0,-0.87),Vector3(-3.5,0.6,-1.5*f.side))

func _blast(f: Figure) -> void:
	moving = true
	figures.erase(f)
	kicked_snow.queue_redraw()
	Audio.play("shotgun_shot",-5)
	flash = 0.13
	for i in 74:
		_drop(f.parts.torso.position,Vector3(randf_range(-2,2.5),randf_range(-1,3.6),randf_range(-2,1)))
	for b: Body in f.parts.values():
		var side := -1 if b.part.ends_with("_l") else 1
		var speed: Vector3
		match b.part:
			"head": speed = Vector3(0.74,3.15,-1.24)
			"torso": speed = Vector3(0.38,1.45,-2.35)
			"arm_l","arm_r": speed = Vector3(side*1.61,2.35,-1.18)
			_: speed = Vector3(side*1.08,1.9,0.38)
		if b.position.x > 1.25 and speed.x > 0:
			speed.x *= 0.35
			speed.z -= 1.3
		b.launch(speed + Vector3(randf_range(-0.15,0.15),0,randf_range(-0.37,0.37)),
			Vector3(randf_range(-10,-5),side*6,side*8))
		_spray(b,b.transform*b.joint,Vector3.UP,0.21)

func _spray(b: Body, point: Vector3, axis: Vector3, time: float, fountain := false) -> void:
	var jet := Jet.new()
	jet.part = b
	jet.local = b.transform.affine_inverse() * point
	jet.axis = b.basis.inverse() * axis
	jet.time = time
	jet.fountain = fountain
	jets.append(jet)
	var stump := MeshInstance3D.new()
	var cut := SphereMesh.new()
	cut.radial_segments = 9
	cut.rings = 3
	cut.radius = 0.067 if b.part.begins_with("leg") else 0.055
	if b.part == "torso" and not fountain:
		cut.radius = 0.036
	cut.height = cut.radius * (0.74 if b.part.begins_with("leg") else 1.52)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("7b1125")
	cut.material = material
	stump.mesh = cut
	stump.position = jet.local
	b.add_child(stump)
	var inner := MeshInstance3D.new()
	var core := cut.duplicate() as SphereMesh
	var red := material.duplicate() as StandardMaterial3D
	red.albedo_color = Color("b81827")
	core.material = red
	core.radius *= 0.58
	core.height *= 1.18
	inner.mesh = core
	stump.add_child(inner)

func _drop(pos: Vector3, speed: Vector3, ice := false) -> void:
	var d := Drop.new()
	d.pos = pos
	d.speed = speed
	d.ice = ice
	d.radius = randf_range(0.007,0.022)
	drops.append(d)

func _particles(dt: float) -> void:
	for jet in jets:
		jet.interval -= dt
		jet.time -= dt
		while jet.interval <= 0:
			var axis := jet.part.basis * jet.axis
			var speed := randf_range(0.6,1.2)
			if jet.fountain:
				axis = axis.lerp(Vector3.UP,0.6).normalized()
				speed = (3.3+0.53*sin(jet.time*19)) * clampf(jet.time,0,1)
			var jitter := Vector3(randf_range(-0.6,0.6),randf_range(-0.4,0.4),randf_range(-0.65,0.65))
			_drop(jet.part.transform * jet.local, axis*speed+jitter+jet.part.linear_velocity*0.4)
			jet.interval += 0.009 if jet.fountain else 0.032
	jets = jets.filter(func(j: Jet): return j.time > 0)
	for i in range(drops.size()-1,-1,-1):
		var d := drops[i]
		d.speed.y -= 9.8*dt
		d.pos += d.speed*dt
		if d.pos.y <= 0:
			d.pos.y = 0
			if not d.ice:
				var r := d.radius*GrannyModel.FOCAL/(-d.pos.z)*2.45
				stains.put(_screen(d.pos),Vector2(r,r*0.36),-0.12)
			drops.remove_at(i)
	stains.flush()
	blood.count = 0
	trails.count = 0
	ice.count = 0
	for d in drops:
		var p := _screen(d.pos)
		var r := d.radius*GrannyModel.FOCAL/(-d.pos.z)
		if d.ice:
			ice.put(p,Vector2.ONE*r*1.5)
		else:
			var tail := _screen(d.pos-d.speed*0.019)-p
			trails.put(p+tail*0.5,Vector2(tail.length()*0.5,r*0.75),tail.angle())
			blood.put(p,Vector2.ONE*r)
	blood.flush()
	trails.flush()
	ice.flush()

func _physics_process(dt: float) -> void:
	if not moving:
		return
	moving = false
	for f in figures:
		if f.flinch > 0:
			kicked_snow.queue_redraw()
		var leg: Body = f.parts.get("leg_l",f.parts.get("leg_r"))
		var target := leg.lowest_point() + f.drop if f.flinch==0 else f.drop
		f.drop = move_toward(f.drop,target,dt*2.1)
		f.flinch = maxf(0,f.flinch-5*dt)
		var kick := sin(f.flinch*TAU)*f.flinch
		var pivot: Vector3 = f.parts.torso.home.origin
		var lean := Basis(Vector3.FORWARD,0.08*kick)
		for b: Body in f.parts.values():
			b.transform = Transform3D(lean,pivot-lean*pivot+Vector3(-0.04*kick,-f.drop,0))*b.home
		moving = moving or f.flinch > 0 or absf(target-f.drop)>0.001
	for b in bodies:
		if b.released and not b.sleeping:
			moving = true
			# Сначала дать пересекающимся у сустава деталям разойтись.
			b.flight_time += dt
			if b.flight_time > 0.27 and b.collision_layer == 2:
				b.collision_layer = 4
				b.collision_mask = 5
			if not b.touched and b.lowest_point() < 0.015:
				b.touched = true
				for i in 10:
					_drop(Vector3(b.position.x,0,b.position.z),Vector3(randf_range(-1.3,1.3),
						randf_range(0.45,1.6),randf_range(-0.6,0.9)),true)
	if not jets.is_empty() or not drops.is_empty():
		_particles(dt)
	moving = moving or not jets.is_empty() or not drops.is_empty()
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _process(dt: float) -> void:
	if flash > 0:
		flash = maxf(0,flash-dt)
		foreground.queue_redraw()
	flakes.count = 0
	for i in snow.size():
		var p := snow[i] + Vector2(-16,38+i%5*18)*dt
		snow[i] = Vector2(wrapf(p.x,450,1672),wrapf(p.y,140,941))
		flakes.put(snow[i],Vector2.ONE*(1+i%3))
	flakes.flush()

func _screen(p: Vector3) -> Vector2:
	var v := p - GrannyModel.CAMERA
	return GrannyModel.CENTER + Vector2(v.x,-v.y)*GrannyModel.FOCAL/(-v.z)

func _draw() -> void:
	draw_set_transform(OFFSET)
	for b in bodies:
		var hull := b.shadow(camera)
		if hull.size()>3:
			draw_colored_polygon(hull,SHADOW)
	draw_set_transform(Vector2.ZERO)

func _draw_kicked_snow() -> void:
	for f in figures:
		var foot: Body = f.parts.get("leg_l",f.parts.get("leg_r"))
		var ground := _screen(Vector3(foot.position.x,0,foot.position.z))
		var ratio := -GrannyModel.UNIT*GrannyModel.FOCAL / foot.position.z
		var rng := RandomNumberGenerator.new()
		rng.seed = f.seed
		for i in 24:
			var shift := Vector2(rng.randf_range(-104,188),10-pow(rng.randf(),2)*111)
			var p := ground+shift*ratio
			var r := rng.randf_range(2,10)*ratio
			var left := p+Vector2(-1,0)*r
			var right := p+Vector2(0.95,0.35)*r
			kicked_snow.draw_colored_polygon(PackedVector2Array([left,p+Vector2(-0.4,-1)*r,
				p+Vector2(0.54,-0.64)*r,right]),Color("abb3de"))
			kicked_snow.draw_colored_polygon(PackedVector2Array([left,right,p+Vector2(0,0.81)*r]),Color("7884b8"))

func _foreground() -> void:
	for coords in [Shapes.RAIL, Shapes.SHOOTER]:
		var outline := _outline(coords)
		var uv := PackedVector2Array()
		for p in outline:
			uv.append(p / GrannyModel.SIZE)
		foreground.draw_polygon(outline,PackedColorArray([Color.WHITE]),uv,ART)
	if flash>0:
		for i in 4:
			foreground.draw_circle(Vector2(867,472),(50+i*38)*flash*8,Color(1,0.69,0.22,flash))
