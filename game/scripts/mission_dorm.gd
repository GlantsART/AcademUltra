class_name MissionDorm
extends Node3D
## Stage 4, dormitory No.4. The students barricaded the entrance with what they could drag out (sofas,
## wardrobes, tables, stoves, chairs, mattresses, barbed wire) and left; Ildar stayed to cover them and sits
## by the door, bleeding. When Anton comes, Ildar tells him what happened, then the raid starts. First a PAZ bus
## drives down the street in front and stops short of the dormitory, in full view of the minigun, and the first
## grannies run out of its doors (no crowd granny appears behind it, where it would hide her); then a big crowd runs at the entrance from the front and a little from the side (the barricade
## is on the right), and Anton
## mows them down with the minigun on its tripod (Minigun). A legless granny crawling low through the blood and
## the bodies is hard to see and below the minigun's lowest aim: once she is close, Ildar raises his pistol and
## finishes her off from where he lies. After the raid Anton says goodbye to Ildar, who dies.
## The director hands the route point to this node (route "mission": "dorm") and calls tick() every frame.
## The set is built with the map, before the navigation bake: build_set().
##
## Set frame: origin in the middle of the entrance front ("door"), -Z out of the door ("face"), +X to the right
## seen from the door. A point u metres out and v metres to the right is Vector3(v, 0, -u).

const TALK_R := 7.0             # Ildar starts talking when he is this close
const FAREWELL_R := 2.6
const NEAR_R := 90.0            # closer than this no stray grannies spawn
# the raid (how many: the route point's arena_kills)
const RAID_CAP := 33            # alive at once
const RAID_PACK := Vector2i(3, 6)
const RAID_WAVE := Vector2(0.9, 1.4)      # seconds between packs
const SPAWN_ANG := Vector2(-55.0, 20.0)   # degrees from the dormitory's front, + = left (the barricade is right)
const SPAWN_DIST := Vector2(48.0, 75.0)   # from the minigun
const STUCK_SECONDS := 6.0
const WIRE_SLOW := 0.45         # grannies wade through the barbed wire this much slower
const WIRE_HALF := Vector2(1.5, 0.55)     # a coil: half length (along its local X), half width
# the bus with the first grannies (its path: the route point's "bus", from -> stop)
const BUS_GRANNIES := 10
const BUS_SPEED := 24.0         # m/s down the street (~85 km/h)...
const BUS_BRAKE := 14.0         # ... then it stands on the brakes this far from the stop (about 2 g)
const BUS_SKID := 15.0          # degrees the skid turns it at the stop: the door side round towards the minigun
const BUS_DIVE := 5.0           # degrees the body dives forward on its springs while braking
const BUS_ROLL := 2.5           # degrees it leans over in the skid
const BUS_SHADOW := 5.5         # half width (m) of the strip behind the bus, seen from the minigun, kept free of spawns
const BUS_EXIT_GAP := 0.3       # seconds between two grannies jumping out (two doors, in turn)
const BUS_LULL := 1.5           # after the bus is empty, this long before the crowd starts coming
# its passenger doors in the model (right side, +X; front -Z): where a granny jumps out
const BUS_DOORS := [Vector3(1.9, 0.0, -2.7), Vector3(1.9, 0.0, 2.8)]
# Ildar's pistol: he shoots the crawlers (no legs left) that got this close to the minigun or to him
const CRAWL_R := 11.0
const PISTOL_AIM := 0.35        # seconds from raising the arm to the shot
const PISTOL_CD := Vector2(0.7, 1.1)      # seconds between shots
const PISTOL_DOWN := 1.4        # with nobody to shoot for this long he lets the arm drop again
# his left arm in the model: shoulder (the arm's pivot) and the hand lying on the snow
const ARM_L_SHOULDER := Vector3(-0.205, 0.62, 0.21)
const ARM_L_HAND := Vector3(-0.37, 0.04, -0.09)

const GUN_AT := Vector2(5.5, 1.0)        # u, v
const ILDAR_AT := Vector2(0.42, 2.3)     # left of the handrails, between the pilasters at v 1.52 and 4.18 (the minigun is at v 1.0)
# [model, u, v, yaw (deg, 0 = facing out of the door, + = turned left), lift, tilt x (deg), tilt z (deg)]
const FORTS := [
	# the wall on the right, from the dormitory forward; the first sofa closes the gap at the corner of the
	# annex (its side wall turns back at v = 8.2)
	["fort_sofa", 0.25, 8.85, 0.0, 0.0, 0.0, 0.0],
	["fort_wardrobe", 1.0, 9.7, 90.0, 0.0, 0.0, 0.0],
	["fort_sofa", 2.6, 9.9, 92.0, 0.0, 0.0, 0.0],
	["fort_chair", 2.3, 9.75, 125.0, 0.47, 0.0, 0.0],
	["fort_table", 4.4, 10.0, -90.0, 0.31, -90.0, 0.0],
	["fort_stove", 5.55, 9.8, 95.0, 0.0, 0.0, 0.0],
	["fort_chair", 5.55, 9.8, 30.0, 0.88, 0.0, 0.0],
	["fort_sofa", 7.1, 10.0, 88.0, 0.0, 0.0, 0.0],
	["fort_chair", 7.4, 9.9, -60.0, 0.47, 0.0, 0.0],
	["fort_wardrobe", 9.0, 10.1, 90.0, 0.0, 0.0, 0.0],
	["fort_mattress", 10.5, 10.15, -90.0, 0.4, -80.0, 0.0],
	["fort_table", 12.3, 10.3, -90.0, 0.31, -90.0, 0.0],
	["fort_chair", 12.9, 9.3, 40.0, 0.22, 0.0, 90.0],
	["fort_sofa", 14.1, 10.4, 93.0, 0.0, 0.0, 0.0],
	["fort_stove", 15.6, 10.3, 80.0, 0.0, 0.0, 0.0],
	["fort_wardrobe", 16.6, 10.5, 90.0, 0.0, 0.0, 0.0],
	["fort_chair", 16.6, 10.5, 160.0, 1.94, 0.0, 0.0],
	# low barricade in front, from the right wall to the middle; the left of the front stays open
	["fort_stove", 9.95, 9.4, 0.0, 0.0, 0.0, 0.0],
	["fort_sofa", 10.2, 8.05, 180.0, 0.0, 0.0, 0.0],
	["fort_table", 10.4, 6.15, 0.0, 0.31, -90.0, 0.0],
	["fort_mattress", 10.3, 4.6, 0.0, 0.4, -78.0, 0.0],
	["fort_chair", 10.3, 3.25, 15.0, 0.0, 0.0, 0.0],
	["fort_chair", 10.1, 2.6, -35.0, 0.0, 0.0, 0.0],
	["fort_chair", 10.25, 2.95, 70.0, 0.45, 0.0, 0.0],
	# a mattress the snow got to, a fallen chair
	["fort_mattress", 3.3, 6.6, 20.0, 0.0, 0.0, 0.0],
	["fort_chair", 7.8, 4.2, -110.0, 0.22, 0.0, 90.0],
]
# Invisible walls for the grannies' navigation only (Game.LAYER_NAV: no bullet, player or granny hits them):
# the furniture has gaps, and a table on its side is low enough for the navmesh to step over but not for a
# granny. [u0, v0, u1, v1]: the corner of the annex, the right wall, the front barricade.
const NAV_WALLS := [[-0.4, 8.3, 1.0, 9.6], [1.0, 9.8, 17.1, 10.5], [9.9, 9.6, 10.3, 2.2]]
# barbed wire: [u, v of the first coil, count, step along u, step along v, yaw (deg)] — two rows across the
# front, one along the outside of the right wall
const WIRE_ROWS := [[21.0, -6.4, 7, 0.0, 2.8, 0.0], [29.0, -1.2, 5, 0.0, 2.8, 0.0], [1.6, 11.7, 6, 2.9, 0.0, 90.0]]

enum St { APPROACH, TALK, RAID, FAREWELL_WALK, FAREWELL, DONE }
enum Bus { NONE, DRIVE, UNLOAD, EMPTY }

var director: Director
var state := St.APPROACH
var total := 115
var minigun: Minigun
var ildar: Node3D
var ildar_pos := Vector3.ZERO
var wire: Array = []            # [centre: Vector3, along: Vector3 (unit)] for each coil
var _kit: Dictionary
var _check_t := 0.0
var _best_distance := {}
var _last_progress := {}
var _breath := 0.0
var _torso: Node3D
var _spawn_from := Vector3.ZERO
var _front := Vector3.FORWARD
var _arm: Node3D                # his left arm, with the pistol in the hand
var _arm_rest: Basis            # its global basis lying on the snow
var _muzzle: Node3D
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _flash_t := 0.0
var _aim: Granny                # the crawler he is aiming at
var _aim_t := 0.0
var _shot_cd := 0.0
var _idle_t := 0.0
var _raise := 0.0               # 0 = arm on the snow, 1 = aimed
var _aim_dir := Vector3.ZERO    # where the arm points when raised
var bus: Node3D                 # the PAZ (null if the route point has no "bus")
var bus_state := Bus.NONE
var bus_grannies: Array = []    # the ones that came in it
var _bus_from := Vector3.ZERO
var _bus_stop := Vector3.ZERO
var _bus_bodies: Array = []     # its colliders: navigation only until it stops, then solid
var _bus_t := 0.0
var _engine: AudioStreamPlayer3D
var _skid_snd: AudioStreamPlayer3D
var _bus_body: Node3D           # the PAZ's body (the wheels stay put when it dives on its springs)
var _body_rest: Transform3D
var _bus_yaw0 := 0.0            # heading along the street
var _bus_len := 0.0
var _bus_s := 0.0               # metres driven
var _braking := false
var _yaw := 0.0                 # skid angle (rad) and its rate: a spring that overshoots and settles
var _yaw_v := 0.0
var _pitch := 0.0               # body dive (rad) and its rate
var _pitch_v := 0.0
var _spray: Array[CPUParticles3D] = []


static func _at(u: float, v: float, y := 0.0) -> Vector3:
	return Vector3(v, y, -u)


static func build_set(parent: Node3D, wp: Dictionary) -> Dictionary:
	var door := MapBuilder.v3(wp["door"])
	var f := MapBuilder.v3(wp.get("face", [0, -1])).normalized()
	var root := Node3D.new()
	root.name = "DormSet"
	parent.add_child(root)
	root.transform = Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), door)
	for it: Array in FORTS:
		var m := Models.instance(String(it[0]))
		root.add_child(m)
		m.position = _at(float(it[1]), float(it[2]), float(it[4]))
		m.rotation = Vector3(deg_to_rad(float(it[5])), deg_to_rad(float(it[3])), deg_to_rad(float(it[6])))
		Models.ensure_box_collision(m)
	var walls := StaticBody3D.new()
	walls.name = "NavWalls"
	walls.collision_layer = Game.LAYER_NAV
	walls.collision_mask = 0
	root.add_child(walls)
	for w: Array in NAV_WALLS:
		var a := _at(float(w[0]), float(w[1]))
		var b := _at(float(w[2]), float(w[3]))
		var d := b - a
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(d.length() + 0.4, 1.2, 0.6)
		cs.shape = bx
		cs.position = (a + b) * 0.5 + Vector3(0, 0.6, 0)
		cs.rotation.y = atan2(-d.z, d.x)
		walls.add_child(cs)
	var wire_list: Array = []
	var k := 0
	for row: Array in WIRE_ROWS:
		for i in int(row[2]):
			var m := Models.instance("fort_wire")
			root.add_child(m)
			var wobble := sin(k * 1.7) * 0.25
			m.position = _at(float(row[0]) + i * float(row[3]) + (wobble if float(row[3]) == 0.0 else 0.0),
				float(row[1]) + i * float(row[4]) + (wobble if float(row[4]) == 0.0 else 0.0))
			m.rotation.y = deg_to_rad(float(row[5]) + sin(k * 2.3) * 6.0)
			k += 1
			wire_list.append([m.global_position, m.global_basis.x.normalized()])
	var gun := Minigun.new()
	gun.name = "Minigun"
	root.add_child(gun)
	gun.position = _at(GUN_AT.x, GUN_AT.y)
	var man := Models.instance("ildar")
	root.add_child(man)
	man.position = _at(ILDAR_AT.x, ILDAR_AT.y)
	_add_blood_pool(man)
	# he is solid: the grannies run round him, not through him
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.0, 1.0)
	cs.shape = box
	cs.position = Vector3(0, 0.5, -0.2)
	body.add_child(cs)
	man.add_child(body)
	body.set_meta("soak", "ildar")   # Piss, the achievement
	var kit := {"root": root, "minigun": gun, "ildar": man, "wire": wire_list, "door": door, "face": f}
	if wp.has("bus"):
		_build_bus(parent, wp["bus"], kit)
	return kit


## The bus stands hidden at its stop while the navigation is baked, so the grannies' paths go round it; its
## colliders are on the navigation layer only (nothing hits them) until it has driven up and stopped there.
static func _build_bus(parent: Node3D, path: Array, kit: Dictionary) -> void:
	var from := MapBuilder.v3(path[0])
	var stop := MapBuilder.v3(path[1])
	var dir := (stop - from).normalized()
	var b := Models.instance("car_paz_a")
	b.name = "RaidBus"
	parent.add_child(b)
	# model front (-Z) along the street, turned by the skid it ends in
	b.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z) + deg_to_rad(BUS_SKID)), stop)
	Models.ensure_box_collision(b, Game.LAYER_NAV)
	var bodies := b.find_children("*", "CollisionObject3D", true, false)
	for c: CollisionObject3D in bodies:
		c.collision_layer = Game.LAYER_NAV
		c.collision_mask = 0
	b.visible = false
	kit["bus"] = b
	kit["bus_from"] = from
	kit["bus_stop"] = stop
	kit["bus_bodies"] = bodies


## A glossy dark pool under him (a mesh of its own: pooled decals get reused elsewhere).
static func _add_blood_pool(man: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var n := 30
	var pts: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n
		var r := 0.78 + 0.14 * sin(a * 3.0 + 0.7) + 0.05 * sin(a * 7.0 + 2.1)
		pts.append(Vector3(cos(a) * r * 0.8, 0.0, sin(a) * r))   # narrower across: clears the pilaster at v 1.52
	for i in n:
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(pts[(i + 1) % n])
		st.add_vertex(pts[i])
	var mi := MeshInstance3D.new()
	mi.name = "BloodPool"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38, 0.015, 0.025)
	mat.roughness = 0.25
	mat.metallic_specular = 0.8
	mat.emission_enabled = true   # stays red in the blue shade of the building
	mat.emission = Color(0.5, 0.01, 0.02)
	mat.emission_energy_multiplier = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.04, 0.078, -0.52)   # over the paving and roads (AkademWorld.ROAD_Y, up to 0.07), 0.5 m off the wall
	man.add_child(mi)
	var drop := mi.duplicate() as MeshInstance3D   # a smaller one where he crawled to the wall
	drop.scale = Vector3(0.35, 1.0, 0.3)
	drop.position = Vector3(0.62, 0.076, -0.55)
	man.add_child(drop)


func setup(d: Director, wp: Dictionary, kit: Dictionary) -> void:
	director = d
	_kit = kit
	minigun = kit["minigun"]
	ildar = kit["ildar"]
	_torso = Models.find_prefix(ildar, "Torso")
	ildar_pos = ildar.global_position
	wire = kit["wire"]
	total = int(wp.get("arena_kills", total))
	_spawn_from = minigun.global_position
	_front = kit["face"]
	if kit.has("bus"):
		bus = kit["bus"]
		_bus_from = kit["bus_from"]
		_bus_stop = kit["bus_stop"]
		_bus_bodies = kit["bus_bodies"]
	_arm = Models.find_prefix(ildar, "Arm_L")
	if _arm:
		_arm_rest = _arm.global_basis
		_add_pistol()


func _ready() -> void:
	name = "MissionDorm"


## A Makarov in his limp left hand, barrel along the forearm; a muzzle flash and its light at the barrel.
func _add_pistol() -> void:
	var down := ARM_L_HAND - ARM_L_SHOULDER   # the arm's own frame: identity at rest, origin at the shoulder
	var gun := Node3D.new()
	gun.name = "Pistol"
	_arm.add_child(gun)
	gun.transform = Transform3D(Basis.looking_at(down.normalized(), Vector3.RIGHT), down + down.normalized() * 0.02)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.09, 0.09, 0.1)
	mat.metallic = 0.6
	mat.roughness = 0.4
	for b: Array in [[Vector3(0, 0.012, -0.07), Vector3(0.03, 0.035, 0.16)], [Vector3(0, -0.035, -0.015), Vector3(0.028, 0.075, 0.035)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[1]
		bm.material = mat
		mi.mesh = bm
		mi.position = b[0]
		gun.add_child(mi)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.015, -0.16)
	gun.add_child(_muzzle)
	_flash = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.3, 0.3)
	var fm := ShaderMaterial.new()
	fm.shader = Weapons.FLASH_SHADER
	qm.material = fm
	_flash.mesh = qm
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_muzzle.add_child(_flash)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.75, 0.4)
	_flash_light.omni_range = 6.0
	_flash_light.light_energy = 0.0
	_muzzle.add_child(_flash_light)


func wants_ambient() -> bool:
	return state == St.APPROACH and _dist_ildar() > NEAR_R


func _dist_ildar() -> float:
	var p := director.player.global_position
	return Vector2(p.x - ildar_pos.x, p.z - ildar_pos.z).length()


func tick(delta: float) -> void:
	_breathe(delta)
	_bus_motion(delta)
	_pistol_pose(delta)
	var d := _dist_ildar()
	match state:
		St.APPROACH:
			Game.hud.set_objective_sub("%d м" % int(d))
			if d < TALK_R:
				_start_talk()
		St.RAID:
			var p := director.player
			if minigun.user == p:
				Game.hud.set_prompt("")
			else:
				Game.hud.set_prompt("[{interact}] Встать за миниган" if minigun.can_use(p) else "")
			_wire_slow()
			_pistol(delta)
			_bus_unload(delta)
			_check_t -= delta
			if _check_t <= 0.0:
				_check_t = 1.0
				_return_strays()
		St.FAREWELL_WALK:
			Game.hud.set_objective_sub("%d м" % int(d))
			if d < FAREWELL_R:
				_farewell()


func _start_talk() -> void:
	director.reach_mission()
	state = St.TALK
	director._marker.visible = false
	Game.hud.set_objective("Ильдар!")
	Game.hud.set_objective_sub("")
	Audio.music_mute()
	Dialogue.play(self, ["anton_dorm_1", "ildar_1", "ildar_2", "ildar_3", "ildar_4", "anton_dorm_no", "ildar_5"], _start_raid)


func _start_raid() -> void:
	state = St.RAID
	Audio.music_unmute()
	var opts := {"cap": RAID_CAP, "pack": RAID_PACK, "wave": RAID_WAVE, "spawner": _spawn_one}
	if bus:
		opts["first"] = 0
		opts["hold"] = INF   # the crowd waits for the bus to be empty
	director.start_arena(_spawn_from, total, opts)
	if bus:
		_bus_drive()
	Game.hud.flash_message("РЕЙД БАБОК!", 3.0)
	_show_gun_objective()


func _show_gun_objective() -> void:
	if minigun.user == director.player:
		Game.hud.set_objective("Отбей рейд бабок")
		Game.hud.set_objective_sub("")
	else:
		Game.hud.set_objective("Встань за миниган")
		Game.hud.set_objective_sub("[{interact}] у минигана")


## E: take the minigun, or leave it.
func interact() -> bool:
	var p := director.player
	if minigun.user == p:
		minigun.dismount()
		_show_gun_objective()
		return true
	if state == St.RAID and minigun.can_use(p):
		minigun.mount(p)
		Game.hud.set_prompt("")
		_show_gun_objective()
		return true
	return false


## One granny of the raid: far out in front, more from the front-right than the left (the left is the wall
## of the other block), all the pack from about the same direction.
func _spawn_one(base: float) -> bool:
	var t := fposmod(base, TAU) / TAU
	var p0 := director.player.global_position   # he may have left the minigun and walked out to them
	for attempt in 12:
		var ang := deg_to_rad(lerpf(SPAWN_ANG.x, SPAWN_ANG.y, t) + randf_range(-6.0, 6.0) * (attempt + 1))
		var p := _spawn_from + _front.rotated(Vector3.UP, ang) * randf_range(SPAWN_DIST.x, SPAWN_DIST.y)
		if not director.map.in_town(p):
			t = randf()
			continue
		var s := director._snap_nav(p)
		if s == Vector3.INF or behind_bus(s) or not _clear_spawn(s) or s.distance_to(p0) < 16.0 or not director.fair_spot(s):
			t = randf()
			continue
		var g := director.spawn_granny(s, director.pick_variant())
		g.arena = true
		g.can_jump = false   # the unseen navigation walls, the barricade and the minigun keep her balance
		var to := _spawn_from - s
		g.rotation.y = atan2(to.x, to.z) + PI
		return true
	return false


## The bus comes tearing down the street, stands on the brakes short of the dormitory and skids to a halt,
## turning its door side to the minigun, the body diving on its springs and snow spraying from the wheels.
func _bus_drive() -> void:
	bus_state = Bus.DRIVE
	bus.visible = true
	var dir := (_bus_stop - _bus_from) * Vector3(1, 0, 1)
	_bus_len = dir.length()
	_bus_yaw0 = atan2(-dir.x, -dir.z)
	_bus_s = 0.0
	_bus_body = Models.find_prefix(bus, "Body")
	if _bus_body:
		_body_rest = _bus_body.transform
	_engine = _bus_sound("car_engine_loop", 4.0, 1.15)   # flat out
	_engine.position = Vector3(0, 1.0, -2.5)
	_skid_snd = _bus_sound("slide_snow_loop", 8.0, 0.7)
	_skid_snd.stop()
	for z in [-2.2, 2.2]:   # front and rear axle
		_spray.append(_make_spray(z))
	_place_bus()


func _bus_sound(sound: String, db: float, pitch: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.bus = "Effects"
	a.stream = Audio.get_stream(sound, true)
	a.unit_size = 12.0
	a.max_distance = 160.0
	a.volume_db = db
	a.pitch_scale = pitch
	bus.add_child(a)
	a.play()
	return a


## Snow thrown up by the locked wheels of one axle; the flakes stay in the world as the bus slides on.
func _make_spray(z: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 280
	p.lifetime = 1.6
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(1.5, 0.1, 0.5)
	p.direction = Vector3(0, 1, 0.6)
	p.spread = 55.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -7.0, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 2.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var m := SphereMesh.new()
	m.radius = 0.3
	m.height = 0.6
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	mat.roughness = 1.0
	m.material = mat
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bus.add_child(p)
	p.position = Vector3(0, 0.15, z)
	return p


## Every frame while it drives and until its springs settle after the stop.
func _bus_motion(delta: float) -> void:
	if bus == null or bus_state == Bus.NONE:
		return
	var settled := not _braking and absf(_pitch) < 0.0005 and absf(_pitch_v) < 0.002 \
		and absf(_yaw - deg_to_rad(BUS_SKID)) < 0.0005 and absf(_yaw_v) < 0.002
	if bus_state != Bus.DRIVE and settled:
		return
	if bus_state == Bus.DRIVE:
		var left := _bus_len - _bus_s
		# full speed, then a constant hard deceleration that ends exactly at the stop: v = V * sqrt(left / brake)
		var v := BUS_SPEED * sqrt(clampf(left / BUS_BRAKE, 0.0, 1.0))
		if left <= BUS_BRAKE and not _braking:
			_start_braking()
		_bus_s = minf(_bus_len, _bus_s + maxf(v, 1.5) * delta)
		_engine.pitch_scale = lerpf(0.6, 1.15, v / BUS_SPEED)
		if _braking:
			_skid_snd.volume_db = lerpf(-8.0, 8.0, v / BUS_SPEED)
		if _bus_len - _bus_s < 0.02:
			_bus_arrived()
	# the skid and the springs: driven while braking, they overshoot and settle when it stops
	var skid_to := deg_to_rad(BUS_SKID) if _braking or bus_state != Bus.DRIVE else 0.0
	_yaw_v += (45.0 * (skid_to - _yaw) - 7.0 * _yaw_v) * delta
	_yaw += _yaw_v * delta
	var dive_to := -deg_to_rad(BUS_DIVE) if _braking else 0.0
	_pitch_v += (140.0 * (dive_to - _pitch) - 6.0 * _pitch_v) * delta
	_pitch += _pitch_v * delta
	_place_bus()


func _start_braking() -> void:
	_braking = true
	_skid_snd.play()
	_skid_snd.volume_db = 8.0
	for p in _spray:
		p.emitting = true
	Audio.play_at("slam_snow", bus.global_position, 6.0, 0.0)


func _place_bus() -> void:
	var dir := (_bus_stop - _bus_from).normalized()
	bus.global_transform = Transform3D(Basis(Vector3.UP, _bus_yaw0 + _yaw), _bus_from + dir * _bus_s)
	if _bus_body:
		var r := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _pitch * BUS_ROLL / BUS_DIVE)   # leans with the dive
		var pivot := Vector3(0, 0.6, 0)   # about the axles: the nose dips, the tail lifts
		_bus_body.transform = _body_rest * Transform3D(r, pivot - r * pivot)


func _bus_arrived() -> void:
	_braking = false
	for p in _spray:
		p.emitting = false
	if _skid_snd:
		var tw := _skid_snd.create_tween()
		tw.tween_property(_skid_snd, "volume_db", -40.0, 0.35)
		tw.tween_callback(_skid_snd.stop)
	if state != St.RAID:
		bus_state = Bus.EMPTY
		return
	director.player.add_trauma(0.15)
	for c: CollisionObject3D in _bus_bodies:
		c.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	Audio.play_at("car_door", bus.global_position + Vector3.UP, 4.0, 0.0)
	Audio.play_at(Audio.pick("granny_cackle", 2), bus.global_position + Vector3.UP, 4.0)
	bus_state = Bus.UNLOAD
	_bus_t = 0.3


## The grannies jump out of the doors one after another; when the bus is empty the crowd starts coming.
func _bus_unload(delta: float) -> void:
	if bus_state != Bus.UNLOAD:
		return
	_bus_t -= delta
	if _bus_t > 0.0:
		return
	_bus_t = BUS_EXIT_GAP
	var riders := Game.crowd(BUS_GRANNIES)
	if bus_grannies.size() < riders and director.arena_budget > 0:
		var p: Vector3 = bus.global_transform * (BUS_DOORS[bus_grannies.size() % BUS_DOORS.size()] as Vector3)
		var s := director._snap_nav(p)
		var g := director.spawn_arena_granny(s if s != Vector3.INF and s.distance_to(p) < 3.0 else p)
		g.can_jump = false
		var out := bus.global_basis.x
		g.rotation.y = atan2(out.x, out.z) + PI
		bus_grannies.append(g)
	if bus_grannies.size() >= riders or director.arena_budget <= 0:
		bus_state = Bus.EMPTY
		director.arena_hold = BUS_LULL
		if _engine:
			var tw := _engine.create_tween()
			tw.tween_property(_engine, "volume_db", -30.0, 2.0)
			tw.tween_callback(_engine.stop)


## Seen from the minigun, the point is hidden by the bus at its stop.
func behind_bus(p: Vector3) -> bool:
	if bus == null:
		return false
	var to_bus := (_bus_stop - _spawn_from) * Vector3(1, 0, 1)
	var to_p := (p - _spawn_from) * Vector3(1, 0, 1)
	if to_p.length() < to_bus.length() - 3.0:
		return false
	return absf(to_bus.signed_angle_to(to_p, Vector3.UP)) < atan2(BUS_SHADOW, to_bus.length())


## Navmesh points can still overlap street furniture, tree trunks or the parked bus.
func _clear_spawn(spot: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = Granny.body_capsule()
	query.transform.origin = spot + Vector3.UP * Granny.BODY_HEIGHT * 0.5
	query.collision_mask = Game.LAYER_WORLD | Game.LAYER_VEHICLE
	if not space.intersect_shape(query, 1).is_empty():
		return false
	var floor_ray := PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN, Game.LAYER_WORLD)
	return not space.intersect_ray(floor_ray).is_empty()


func _in_fire_lane(point: Vector3) -> bool:
	var eye := _spawn_from + Vector3.UP * Player.EYE_HEIGHT
	var offset := point - eye
	var flat := Vector3(offset.x, 0, offset.z)
	if absf(_front.signed_angle_to(flat, Vector3.UP)) > Minigun.YAW_LIMIT:
		return false
	var pitch := atan2(offset.y, flat.length() + Minigun.SEAT_BACK)
	if pitch < Minigun.PITCH_MIN or pitch > Minigun.PITCH_MAX:
		return false
	var ray := PhysicsRayQueryParameters3D.create(eye, point, Game.LAYER_WORLD, [minigun._body.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _return_strays() -> void:
	for g: Granny in director._living:
		if not g.arena:
			continue
		var distance := _flat(g.global_position, _spawn_from)
		var id := g.spawn_order
		if g.global_position.y > -2.0:
			if distance < float(_best_distance.get(id, INF)) - 1.0:
				_best_distance[id] = distance
				_last_progress[id] = director.elapsed
				continue
			if director.elapsed - _last_progress[id] < STUCK_SECONDS:
				continue
			if _in_fire_lane(_aim_point(g)) or (not minigun.user and director._visible_from_player(g.global_position)):
				continue
		# Bring one survivor at a time back through the open side of the barricades.
		for attempt in 12:
			var dir := _front.rotated(Vector3.UP, randf_range(-0.2, 0.35))
			var spot := director._snap_nav(_spawn_from + dir * randf_range(19.0, 30.0))
			if spot == Vector3.INF or spot.distance_to(director.player.global_position) < 16.0 or not director.fair_spot(spot):
				continue
			if not _clear_spawn(spot) or not _in_fire_lane(spot + Vector3.UP * 0.65):
				continue
			g.resume_at(spot)
			_best_distance.erase(id)
			_last_progress.erase(id)
			return


func _wire_slow() -> void:
	for g in director.grannies:
		if is_instance_valid(g) and g.is_alive():
			g.slow = WIRE_SLOW if in_wire(g.global_position) else 1.0


func in_wire(p: Vector3) -> bool:
	for w: Array in wire:
		var d: Vector3 = p - w[0]
		var along: float = d.dot(w[1])
		var across := Vector2(d.x, d.z).length_squared() - along * along
		if absf(along) < WIRE_HALF.x and across < WIRE_HALF.y * WIRE_HALF.y:
			return true
	return false


## The director's arena is over: the raid is dead.
func arena_cleared() -> void:
	state = St.FAREWELL_WALK
	_aim = null
	_idle_t = PISTOL_DOWN
	minigun.dismount()
	for g in director.grannies:
		if is_instance_valid(g):
			g.slow = 1.0
	Game.hud.set_prompt("")
	Achievements.unlock(&"dorm")
	Game.hud.flash_message("РЕЙД ОТБИТ!", 3.0)
	Game.hud.set_objective("Подойди к Ильдару")
	director._marker.visible = true
	director._marker.global_position = ildar_pos + Vector3(0, 40, 0)


func _farewell() -> void:
	state = St.FAREWELL
	director._marker.visible = false
	Game.hud.set_objective("Ильдар…")
	Game.hud.set_objective_sub("")
	Audio.music_mute()
	Dialogue.play(self, ["anton_dorm_2", "ildar_6", "ildar_7"], _ildar_dies)


## Ildar picks the nearest crawler close by that he can see, raises the pistol and shoots her in the head.
func _pistol(delta: float) -> void:
	if _arm == null:
		return
	_shot_cd -= delta
	if _aim != null and (not is_instance_valid(_aim) or not _aim.is_alive()):
		_aim = null
	if _aim == null:
		_aim = _pick_crawler()
		_aim_t = 0.0
	if _aim == null:
		_idle_t += delta
		return
	_idle_t = 0.0
	_aim_t += delta
	if _aim_t >= PISTOL_AIM and _shot_cd <= 0.0 and _raise > 0.9:
		_shoot(_aim)


func _pick_crawler() -> Granny:
	var best: Granny = null
	var best_d := INF
	var space := director.map.get_world_3d().direct_space_state
	var skip: Array[RID] = [minigun._body.get_rid()]
	for b in ildar.find_children("*", "StaticBody3D", true, false):
		skip.append((b as StaticBody3D).get_rid())
	for g in director.grannies:
		if not is_instance_valid(g) or not g.is_alive() or g.legs_left() > 0:
			continue
		var d := minf(_flat(g.global_position, minigun.global_position), _flat(g.global_position, ildar_pos))
		if d > CRAWL_R or d >= best_d:
			continue
		# from his shoulder, not the hand on the snow: the ground would hide everyone;
		# 0.3 m higher so the ray clears the porch edge
		var q := PhysicsRayQueryParameters3D.create(_arm.global_position + Vector3.UP * 0.3, _aim_point(g), Game.LAYER_WORLD, skip)
		if not space.intersect_ray(q).is_empty():
			continue   # behind the barricade
		best = g
		best_d = d
	return best


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _aim_point(g: Granny) -> Vector3:
	var part: Node3D = g.parts.get("Head", g.parts.get("Torso", null))
	return part.global_position if part else g.global_position + Vector3.UP * 0.3


func _shoot(g: Granny) -> void:
	_shot_cd = randf_range(PISTOL_CD.x, PISTOL_CD.y)
	var from := _muzzle.global_position
	var to := _aim_point(g)
	var dir := (to - from).normalized()
	Audio.play_at("pistol_shot", from, 2.0, 0.06)
	Effects.tracer(from, to)
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	_flash_light.light_energy = 3.0
	_flash_t = 0.05
	g.take_hit("Head" if g.parts.has("Head") else "Torso", 200.0, dir, to)


## The arm rises to the target (or to where the last one was) and sinks back to the snow when he is done.
func _pistol_pose(delta: float) -> void:
	if _arm == null or state == St.DONE:
		return
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false
			_flash_light.light_energy = 0.0
	var up := _aim != null and is_instance_valid(_aim) or _idle_t < PISTOL_DOWN and _raise > 0.0
	_raise = move_toward(_raise, 1.0 if up else 0.0, delta * (4.0 if up else 1.2))
	var rest_dir := _arm_rest * (ARM_L_HAND - ARM_L_SHOULDER).normalized()
	if _aim != null and is_instance_valid(_aim):
		var want := (_aim_point(_aim) - _arm.global_position).normalized()
		_aim_dir = _aim_dir.slerp(want, minf(1.0, delta * 8.0)) if _aim_dir != Vector3.ZERO else want
	if _aim_dir == Vector3.ZERO:
		return
	var dir := rest_dir.slerp(_aim_dir, _raise)
	_arm.global_basis = Basis(Quaternion(rest_dir, dir)) * _arm_rest


## The last breath: the head drops, the body sags against the wall, the hand slides off the wound.
func _ildar_dies() -> void:
	state = St.DONE
	var torso := _torso
	if torso:
		torso.scale = Vector3.ONE
	var head := Models.find_prefix(ildar, "Head")
	var arm_r := Models.find_prefix(ildar, "Arm_R")
	var arm_l := Models.find_prefix(ildar, "Arm_L")
	if torso:
		for part in [head, arm_r, arm_l]:
			if part and part.get_parent() != torso:
				part.reparent(torso, true)
	var tw := ildar.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if torso:
		tw.tween_property(torso, "rotation", torso.rotation + Vector3(-0.12, 0.1, 0.32), 1.8)
	if head:
		tw.tween_property(head, "rotation", head.rotation + Vector3(-0.6, 0.15, 0.3), 1.2).set_delay(0.3)
	if arm_r:
		tw.tween_property(arm_r, "rotation", arm_r.rotation + Vector3(0.45, 0.0, 0.25), 1.4).set_delay(0.5)
	get_tree().create_timer(2.6, false).timeout.connect(func():
		if is_instance_valid(self):
			Dialogue.play(self, ["anton_dorm_3"], _done))


func _done() -> void:
	Audio.play_music("music_combat_loop", true, -11.0)
	director.finish_mission()


## He breathes, shallow and fast, until he dies.
func _breathe(delta: float) -> void:
	if state == St.DONE:
		return
	_breath += delta * 2.4
	if _torso:
		_torso.scale = Vector3(1.0, 1.0 + 0.012 * sin(_breath), 1.0 + 0.02 * sin(_breath))
