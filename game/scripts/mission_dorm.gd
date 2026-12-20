class_name MissionDorm
extends Node3D
## Stage 4, dormitory No.4. The students barricaded the entrance with what they could drag out (sofas,
## wardrobes, tables, stoves, chairs, mattresses, barbed wire) and left; Ildar stayed to cover them and sits
## by the door, bleeding. When Anton comes, Ildar tells him what happened, then the raid starts: a big crowd
## runs at the entrance from the front and a little from the side (the barricade is on the right), and Anton
## mows them down with the minigun on its tripod (Minigun). After the raid he says goodbye to Ildar, who dies.
## The director hands the route point to this node (route "mission": "dorm") and calls tick() every frame.
## The set is built with the map, before the navigation bake: build_set().
##
## Set frame: origin in the middle of the entrance front ("door"), -Z out of the door ("face"), +X to the right
## seen from the door. A point u metres out and v metres to the right is Vector3(v, 0, -u).

const TALK_R := 7.0             # Ildar starts talking when he is this close
const FAREWELL_R := 2.6
const NEAR_R := 90.0            # closer than this no stray grannies spawn
# the raid (how many: the route point's arena_kills)
const RAID_CAP := 36            # alive at once
const RAID_PACK := Vector2i(3, 6)
const RAID_WAVE := Vector2(0.9, 1.4)      # seconds between packs
const SPAWN_ANG := Vector2(-55.0, 20.0)   # degrees from the dormitory's front, + = left (the barricade is right)
const SPAWN_DIST := Vector2(48.0, 75.0)   # from the minigun
const WIRE_SLOW := 0.45         # grannies wade through the barbed wire this much slower
const WIRE_HALF := Vector2(1.5, 0.55)     # a coil: half length (along its local X), half width

const GUN_AT := Vector2(5.5, 1.0)        # u, v
const ILDAR_AT := Vector2(0.38, -4.2)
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

var director: Director
var state := St.APPROACH
var total := 115
var minigun: Minigun
var ildar: Node3D
var ildar_pos := Vector3.ZERO
var wire: Array = []            # [centre: Vector3, along: Vector3 (unit)] for each coil
var _kit: Dictionary
var _breath := 0.0
var _torso: Node3D
var _spawn_from := Vector3.ZERO
var _front := Vector3.FORWARD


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
	return {"root": root, "minigun": gun, "ildar": man, "wire": wire_list, "door": door, "face": f}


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
		pts.append(Vector3(cos(a) * r * 1.15, 0.0, sin(a) * r))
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
	mi.position = Vector3(0.04, 0.078, -0.22)   # over the paving and roads (AkademWorld.ROAD_Y, up to 0.07)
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


func _ready() -> void:
	name = "MissionDorm"


func wants_ambient() -> bool:
	return state == St.APPROACH and _dist_ildar() > NEAR_R


func _dist_ildar() -> float:
	var p := director.player.global_position
	return Vector2(p.x - ildar_pos.x, p.z - ildar_pos.z).length()


func tick(delta: float) -> void:
	_breathe(delta)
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
				Game.hud.set_prompt("[E] Встать за миниган" if minigun.can_use(p) else "")
			_wire_slow()
		St.FAREWELL_WALK:
			Game.hud.set_objective_sub("%d м" % int(d))
			if d < FAREWELL_R:
				_farewell()


func _start_talk() -> void:
	state = St.TALK
	director._marker.visible = false
	Game.hud.set_objective("Ильдар!")
	Game.hud.set_objective_sub("")
	Dialogue.play(self, ["anton_dorm_1", "ildar_1", "ildar_2", "ildar_3", "ildar_4", "ildar_5"], _start_raid)


func _start_raid() -> void:
	state = St.RAID
	director.start_arena(_spawn_from, total, {"cap": RAID_CAP, "pack": RAID_PACK, "wave": RAID_WAVE, "spawner": _spawn_one})
	Game.hud.flash_message("РЕЙД БАБОК!", 3.0)
	_show_gun_objective()


func _show_gun_objective() -> void:
	if minigun.user == director.player:
		Game.hud.set_objective("Отбей рейд бабок")
		Game.hud.set_objective_sub("")
	else:
		Game.hud.set_objective("Встань за миниган")
		Game.hud.set_objective_sub("[E] у минигана")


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
	for attempt in 6:
		var ang := deg_to_rad(lerpf(SPAWN_ANG.x, SPAWN_ANG.y, t) + randf_range(-6.0, 6.0) * (attempt + 1))
		var p := _spawn_from + _front.rotated(Vector3.UP, ang) * randf_range(SPAWN_DIST.x, SPAWN_DIST.y)
		if not director.map.in_town(p):
			t = randf()
			continue
		var s := director._snap_nav(p)
		if s == Vector3.INF:
			t = randf()
			continue
		var g := director.spawn_granny(s)
		g.arena = true
		var to := _spawn_from - s
		g.rotation.y = atan2(to.x, to.z) + PI
		return true
	return false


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
	minigun.dismount()
	for g in director.grannies:
		if is_instance_valid(g):
			g.slow = 1.0
	Game.hud.set_prompt("")
	Game.hud.flash_message("РЕЙД ОТБИТ!", 3.0)
	Game.hud.set_objective("Подойди к Ильдару")
	director._marker.visible = true
	director._marker.global_position = ildar_pos + Vector3(0, 40, 0)


func _farewell() -> void:
	state = St.FAREWELL
	director._marker.visible = false
	Game.hud.set_objective("Ильдар…")
	Game.hud.set_objective_sub("")
	Audio.stop_music()
	Dialogue.play(self, ["anton_dorm_2", "ildar_6", "ildar_7"], _ildar_dies)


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
	get_tree().create_timer(2.6).timeout.connect(func():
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
