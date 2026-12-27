class_name Granny
extends CharacterBody3D
## Insane granny. Body parts are separate nodes: shooting a limb tears it off,
## a headshot pops the head, torso hits make her flinch and eventually kill her.

enum S { CHASE, WINDUP, LEAP, RECOVER, DYING, DEAD, AMBUSH, WANDER, STAGGER, BLIND }

signal limb_shot(part: String)

const PARTS := ["Head", "Torso", "Arm_L", "Arm_R", "Leg_L", "Leg_R"]
const LIMB_HP := 30.0
const TORSO_HP := 100.0
const LEAP_RANGE := 6.5
const LEAP_SPEED := 15.0
const AGGRO_RADIUS := 26.0
const KILL_RADIUS := 1.05
const BODY_HEIGHT := 1.5     # высота капсулы (origin бабки — на земле, центр капсулы на половине высоты)
const BODY_RADIUS := 0.32     # capsule radius (also used by the director to keep spawns out of houses)
const SEP_RADIUS := 1.9
const ABYSS := -12.0           # below the map (the bar's cellar is at -3): nobody comes back from there
const FALL_LIMIT := 8.0       # s: a body that has found no ground by then stops falling
const GIB_DAMAGE := 160.0     # one blast this strong on the torso bursts her apart
const HEAVY_HP := 714.0       # 21 hits at 34, just over two full shotgun blasts
# sitting on a bench: the body (capsule) stands in front of the seat, the model is moved back and down
const SIT_DROP := 0.37
const SIT_BACK := 0.55
const SIT_LEG := 1.05         # leg swing (rad) that puts the feet forward on the ground
const SIT_ARM := 0.55
const RUN_OUT := 1.3          # hurrying out from behind a house onto his way

static var _capsule: CapsuleShape3D
static var _hit_geometry := {}  # variant -> part -> local box and immutable shape

var crowd: Director
var crowd_cell: Vector2i
var spawn_order: int
var variant := 1
var state := S.CHASE
## Set by the director before add_child.
var arena := false            # part of an arena wave: never gives up the chase
var raider := false
var raid_lane_offset := 0.0    # spreads raiders across the open square before the doorway
var steroid := false
var _duck := 0.0
var aggro_radius := AGGRO_RADIUS # a wandering granny notices the player this close
var leash := 55.0             # a chasing granny gives up when the player is this far
var wake_delay := -1.0        # >0: a wandering granny starts the chase after this many seconds
var entry := Vector3.INF      # where she came into the world: one that falls through it comes in again
var home := Vector3.INF       # where a wandering granny loiters
var seated := false           # sits on a bench (her body stands in front of it) until the player comes close
var standing := false         # stands still where she is (the grannies' meeting) until the chase starts
var goal_override := Vector3.INF   # a story goal she runs at instead of the player (the exam ticket on the altar)
var slow := 1.0               # speed factor set by the director (wading through barbed wire)
var standoff := 0.0          # at the wreck: close to grabbing distance, then keep the arms in reach
var wreck_target := false    # a rage target at the wreck: never despawned as a stray
var on_avenue := false       # the incoming crowd can be shouldered aside at speed
var avenue_entry_time := 0.0 # > 0: still running out to goal_override on his way
# her pounce: range, how far ahead of a moving target she aims (s), speed and lift (pounce() makes it longer)
var leap_range := LEAP_RANGE
var leap_lead := 0.25
var leap_speed := LEAP_SPEED
var leap_up := 5.5
var windup_time := 0.32       # the crouch before the leap: the player's warning
var leap_reach := KILL_RADIUS + 0.35   # how close the flying granny must pass to take him
var blinded := false          # persists through STAGGER and RECOVER
var speed := 5.6
var pace := Game.granny_pace()   # difficulty: a factor on her running speed
var torso_hp := TORSO_HP
var limb_hp := {"Arm_L": LIMB_HP, "Arm_R": LIMB_HP, "Leg_L": LIMB_HP, "Leg_R": LIMB_HP}
var lost := {}           # part name -> true
var model: Node3D
var prepared_rig: Rig
var parts: Dictionary[String, Node3D] = {}
var rest: Dictionary[String, Transform3D] = {}  # local
var hitboxes := {}       # name -> Area3D
var boxes := {}          # name -> AABB of the part's own meshes (local)
var target: Player

var _phase := randf() * TAU
var _state_t := 0.0
var _flinch := 0.0
var _flinch_dir := 1.0
var _path := PackedVector3Array()
var _path_i := 0
var interceptor := false      # a roadside granny for the scooter: runs across at where he will be (pounce)
var _icpt_clear := false
var _icpt_t := 0.0
var _detour := false      # close to the player but stuck on a wall: following a fresh nav path round it
var _repath_t := randf() * 0.5
var _stuck_t := 0.0         # >0: no way made for half a second: a short sidestep (see _check_progress)
var _side := Vector3.ZERO   # that sidestep's direction
var _side_sign := 1.0 if randf() < 0.5 else -1.0
var _side_tries := 0
var _prog_pos := Vector3.INF
var _prog_t := 0.0
var _leap_cd := randf_range(0.5, 1.5)
var _scream_t := randf_range(1.0, 5.0)
var _twitch := Vector3.ZERO
var _twitch_t := 0.0
var _speed_before_standoff := 0.0
var _hop := 0.0
var _hp_scale := 1.0
var _dead_t := 0.0
# each granny runs her own way: flank side, zigzag and speed bursts
var _seed := randf() * TAU
var _flank := randf_range(-1.0, 1.0)
var _flank_t := randf_range(1.5, 4.0)
var _weave_f := randf_range(1.3, 2.8)
var _weave_a := randf_range(0.3, 0.75)
var _burst := 1.0
var _burst_t := randf_range(0.5, 2.5)
var _wander_goal := Vector3.INF
var _wander_t := 0.0
var _blind_dir := Vector3.FORWARD
var _blind_turn := 1.0


func setup(v: int, player: Player) -> void:
	variant = v
	target = player


func _notification(what: int) -> void:
	# Local notifications are synchronous. The next body in the same physics tick must
	# see this one's new position, even after a teleport across a cell boundary.
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and crowd != null:
		crowd.track_position(self)


# A fresh, off-tree model and its six targets. No Granny (and therefore
# no random behaviour, size or speed) is created until the actual spawn.
class Rig:
	var model: Node3D
	var parts: Dictionary[String, Node3D] = {}
	var hitboxes: Dictionary[String, Area3D] = {}

	func dispose() -> void:
		model.free()
		for area in hitboxes.values():
			area.free()


static func prepare_rig(v: int) -> Rig:
	var rig := Rig.new()
	rig.model = Models.instance("granny_%d" % v)
	for p: String in PARTS:
		var n := Models.find(rig.model, p)
		if n == null:
			n = Models.find_prefix(rig.model, p)
		if n:
			rig.parts[p] = n
			rig.hitboxes[p] = _new_hitbox(p)
	return rig


static func body_capsule() -> CapsuleShape3D:
	if _capsule == null:
		_capsule = CapsuleShape3D.new()
		_capsule.radius = BODY_RADIUS
		_capsule.height = BODY_HEIGHT
	return _capsule


func _ready() -> void:
	collision_layer = Game.LAYER_ENEMY
	collision_mask = Game.LAYER_WORLD | Game.LAYER_VEHICLE
	floor_snap_length = 0.5
	var cs := CollisionShape3D.new()
	cs.shape = body_capsule()
	cs.position.y = BODY_HEIGHT * 0.5
	add_child(cs)

	if prepared_rig == null:
		prepared_rig = prepare_rig(variant)
	model = prepared_rig.model
	parts = prepared_rig.parts
	hitboxes = prepared_rig.hitboxes
	prepared_rig = null
	add_child(model)
	model.scale = Vector3.ONE * randf_range(0.93, 1.07)
	speed = randf_range(5.0, 6.3)
	# head and arms ride on the torso so bending the torso moves them
	if parts.has("Torso"):
		for p in ["Head", "Arm_L", "Arm_R"]:
			if parts.has(p) and parts[p].get_parent() != parts["Torso"]:
				parts[p].reparent(parts["Torso"], true)
	# Compute each variant's original bounds only after reparenting. The
	# imported torso includes immediate child meshes in its padded hitbox.
	if not _hit_geometry.has(variant):
		_hit_geometry[variant] = {}
	for p in parts:
		rest[p] = parts[p].transform
		_attach_hitbox(p)


func _part_box(node: Node3D) -> AABB:
	# Include immediate mesh children, just as in the original animated hierarchy.
	var own := AABB()
	var first := true
	for c in node.get_children():
		if c is MeshInstance3D:
			var b: AABB = (c as MeshInstance3D).transform * Models.bounds((c as MeshInstance3D).mesh)
			own = b if first else own.merge(b)
			first = false
	if node is MeshInstance3D:
		var b2: AABB = Models.bounds((node as MeshInstance3D).mesh)
		own = b2 if first else own.merge(b2)
		first = false
	return Models.local_aabb(node) if first else own


func join_raid(big: bool) -> void:
	arena = true
	raider = true
	# Give the player time to read a jump through the crowd.
	leap_range = 4.5
	windup_time = 0.52
	_flank = 0.0
	_flank_t = INF
	_weave_a = randf_range(0.18, 0.32)
	steroid = big
	if big:
		model.scale *= 2.0  # hit areas are children of the animated parts
		speed = randf_range(7.15, 7.75)
		torso_hp = HEAVY_HP
		var cs := get_child(0) as CollisionShape3D
		var shape := CapsuleShape3D.new()
		shape.radius = BODY_RADIUS * 2.0
		# The shoulders have to fit below the shop lintel even during a jump.
		shape.height = 2.32
		cs.shape = shape
		cs.position.y = shape.height * 0.5


static func _new_hitbox(p: String) -> Area3D:
	var a := Area3D.new()
	a.name = "Hit_" + p
	a.collision_layer = Game.LAYER_HITBOX
	a.collision_mask = 0
	a.monitoring = false
	a.monitorable = false  # queried by rays and shapes, never by Area3D overlaps
	a.set_meta("part", p)
	a.add_child(CollisionShape3D.new())
	return a


func _attach_hitbox(p: String) -> void:
	# Random size and animation apply to ancestors, not to the part's local mesh.
	var geometry: Dictionary = _hit_geometry[variant]
	var a: Area3D = hitboxes[p]
	if not geometry.has(p):
		var box := _part_box(parts[p])
		if box.size == Vector3.ZERO:
			hitboxes.erase(p)
			a.free()
			return
		var shape := BoxShape3D.new()
		var pad := 1.25 if p == "Head" else 1.1
		shape.size = (box.size * pad).max(Vector3.ONE * 0.12)
		geometry[p] = [box, shape]
	var own: AABB = geometry[p][0]
	boxes[p] = own
	a.set_meta("granny", self)
	var cs := a.get_child(0) as CollisionShape3D
	cs.shape = geometry[p][1]
	cs.position = own.get_center()
	parts[p].add_child(a)


## A precision target at the wreck. The normal padded box includes the rest
## position of the arms. Use a private shape so they can be picked off when prone.
func face_off(distance: float) -> void:
	wreck_target = true
	_speed_before_standoff = speed
	standoff = distance
	leap_range = 0
	speed = randf_range(2.2, 3.0)
	_flank = 0
	_flank_t = INF
	_weave_a = 0.16
	var torso := parts.Torso as MeshInstance3D
	if torso:
		var bounds := Models.bounds(torso.mesh)
		var shape := BoxShape3D.new()
		shape.size = bounds.size
		var cs := hitboxes.Torso.get_child(0) as CollisionShape3D
		cs.shape = shape
		cs.position = bounds.get_center()
		boxes.Torso = bounds


func legs_left() -> int:
	return int(not lost.has("Leg_L")) + int(not lost.has("Leg_R"))


func is_alive() -> bool:
	return state != S.DYING and state != S.DEAD


## Test in torso space so the upper 35% follows her scale, lean and flinches.
func above_chest(part: String, point: Vector3) -> bool:
	if part == "Head":
		return true
	if part != "Torso" or not parts.has(part) or not boxes.has(part):
		return false
	var box: AABB = boxes[part]
	var local := (parts[part] as Node3D).to_local(point)
	return local.y >= box.position.y + box.size.y * 0.65


func blind() -> void:
	if blinded or not is_alive():
		return
	blinded = true
	seated = false
	wake_delay = -1.0
	home = global_position
	_blind_dir = -global_basis.z
	_wander_t = 0.0
	state = S.BLIND
	_state_t = 0.0
	velocity = Vector3.UP * minf(velocity.y, 0.0)
	var prop := Models.find(model, "Weapon")
	if prop:
		prop.visible = false
	_scream_t = randf_range(4.0, 8.0)
	Audio.play_at(Audio.pick("granny_blind", 3), global_position)


# ------------------------------------------------------------------ damage

func take_hit(part: String, damage: float, dir: Vector3, point: Vector3) -> void:
	if not is_alive() or lost.has(part):
		return
	Audio.play_at(Audio.pick("hit_flesh", 3), point, -2.0)
	Effects.blood_burst(point, dir + Vector3.UP * 0.3, 24)
	if state == S.WANDER:
		if raider and standing and crowd and crowd.raid:
			crowd.alert_store_guards()
		else:
			start_chase(true)
	if steroid:
		# Count every pellet once, including hits to the head and limbs. Do
		# not let the ordinary headshot or torso gib threshold bypass armour.
		torso_hp -= damage
		if torso_hp <= 0:
			shatter(dir, point)
		else:
			_flinch = minf(0.5, _flinch + damage / 180.0)
		return
	if part == "Torso" and damage >= GIB_DAMAGE:
		shatter(dir, point, clampf(damage / 18.0, 8.0, 18.0))
		return
	match part:
		"Head":
			_detach("Head", dir * 7.0 + Vector3.UP * 6.0)
			Audio.play_at("head_pop", point, 2.0)
			if parts.has("Torso"):
				Effects.blood_spurt(parts["Torso"], _neck_local(), Vector3.UP, 3.0)
			_die(dir, true)
		"Torso":
			torso_hp -= damage
			_flinch = clampf(_flinch + damage / 60.0, 0.0, 1.0)
			_flinch_dir = 1.0 if dir.dot(global_basis.z) > 0.0 else -1.0
			_state_t = minf(_state_t, 0.0)
			velocity *= 0.3
			if torso_hp <= 0.0:
				Effects.blood_burst(point, dir, 60, true)
				_die(dir, false)
			else:
				Audio.play_at(_cry(), global_position, -4.0, 0.15)
		_:
			limb_hp[part] = limb_hp.get(part, LIMB_HP) - damage
			if limb_hp[part] <= 0.0:
				_detach(part, dir * 6.0 + Vector3.UP * 4.0)
				Audio.play_at("limb_rip", point, 0.0)
				var stump_parent: Node3D = parts["Torso"] if part.begins_with("Arm") and parts.has("Torso") else model
				var stump_pos: Vector3 = rest[part].origin if part.begins_with("Leg") else (parts["Torso"].transform.affine_inverse() * rest[part]).origin if parts.has("Torso") else rest[part].origin
				Effects.blood_spurt(stump_parent, stump_pos, Vector3.DOWN if part.begins_with("Leg") else Vector3(sign(stump_pos.x), -0.3, 0), 2.5)
				if legs_left() == 0:
					speed = 1.6
				elif part.begins_with("Leg"):
					speed *= 0.62
				Audio.play_at(_cry(), global_position, 0.0, 0.2)
				limb_shot.emit(part)


func shatter(dir: Vector3, point: Vector3, force := 9.0) -> void:
	if not is_alive():
		return
	Audio.play_at(Audio.pick("gore_splat", 3), point, 2.0)
	Effects.blood_burst(point, dir + Vector3.UP * 0.4, 80, true)
	var push := dir.normalized() * force
	# Separate the children first so the torso's debris shape excludes them.
	for part in ["Head", "Arm_L", "Arm_R", "Leg_L", "Leg_R", "Torso"]:
		_detach(part, push * randf_range(0.6, 1.1) + Vector3(randf_range(-2.5, 2.5), randf_range(3.0, 7.0), randf_range(-2.5, 2.5)))
	_die(dir, true)


func _cry() -> String:
	return Audio.pick("granny_blind", 3) if blinded else Audio.pick("granny_scream", 4)


func _neck_local() -> Vector3:
	if rest.has("Head") and parts.has("Torso"):
		return (rest["Head"] as Transform3D).origin
	return Vector3(0, 0.6, 0)


func _detach(part: String, impulse: Vector3, spurt := true) -> void:
	if not parts.has(part) or lost.has(part):
		return
	lost[part] = true
	var node: Node3D = parts[part]
	if hitboxes.has(part):
		hitboxes[part].queue_free()
		hitboxes.erase(part)
	# The torso may still carry animated children. Its bounds must use the current pose.
	var box: AABB = boxes.get(part, AABB()) if part != "Torso" else AABB()
	var rb := Effects.make_debris(node, impulse + velocity * 0.5, 25.0, box)
	if rb and spurt:
		Effects.blood_spurt(rb, Vector3.ZERO, Vector3.UP, 1.2)
	parts.erase(part)


## A single sound mix covers the whole sweep, even with dozens of simultaneous hits.
func swept_by_car(dir: Vector3) -> void:
	if not is_alive():
		return
	if spawn_order % 3 == 0:
		Effects.blood_burst(global_position + Vector3.UP * 1.45, dir + Vector3.UP * 0.6, 12)
	_detach("Head", dir * randf_range(4.0, 9.0) + Vector3.UP * randf_range(2.0, 5.0), false)
	for arm in ["Arm_L", "Arm_R"]:
		parts[arm].transform = rest[arm]
	# The bodies topple away from the crouching player, clear of the lens.
	velocity = global_basis.z * randf_range(5.0, 9.0) + dir
	_die(global_basis.z, true, true)
	set_physics_process(true)


## Running over with the car: she bursts apart.
func run_over(car_velocity: Vector3) -> void:
	if not is_alive():
		return
	Audio.play_at("car_hit", global_position, 2.0)
	Audio.play_at(Audio.pick("gore_splat", 3), global_position, 0.0)
	Effects.blood_burst(global_position + Vector3.UP, car_velocity.normalized() + Vector3.UP, 70, true)
	for p in PARTS.duplicate():
		if parts.has(p):
			var imp := car_velocity * randf_range(0.5, 0.9) + Vector3(randf_range(-3, 3), randf_range(4, 9), randf_range(-3, 3))
			_detach(p, imp)
	_die(car_velocity, true)


## A shotgun blast throws her back (or throws the corpse, if it killed her).
func knockback(dir: Vector3, force: float) -> void:
	if state == S.DEAD or force <= 0.0:
		return
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	velocity = d * force + Vector3.UP * clampf(force * 0.35, 2.5, 7.0)
	if is_alive() and state != S.AMBUSH:
		state = S.STAGGER
		_state_t = 0.0
		_leap_cd = maxf(_leap_cd, 0.8)


## A granny that lies in wait by the road for him on the scooter: pounces from further, aiming well ahead.
func pounce() -> void:
	leap_range = 10.5
	leap_lead = 0.5
	leap_speed = 17.0
	leap_up = 6.0
	windup_time = 0.5    # at a scooter: time to see her crouch and jink aside
	leap_reach = 1.0
	_leap_cd = 0.0
	interceptor = true
	speed = maxf(speed, 6.8)
	aggro_radius = 40.0  # waiting by the road, she sets off while he is still ~2.5 s away


## Out from behind a house straight onto his way ahead; the chase starts there (or when she sees him close).
func run_out(point: Vector3) -> void:
	goal_override = point
	avenue_entry_time = 7.0
	_flank = 0.0
	_flank_t = avenue_entry_time


## On the road in front of the car: straight at it, no going round.
func charge() -> void:
	leash = INF
	_flank = 0.0
	_flank_t = INF
	_weave_a = 0.15


## Reuse a stranded enemy without changing wounds or kill counts.
func resume_at(spot: Vector3) -> void:
	global_position = spot
	home = spot
	velocity = Vector3.ZERO
	_path.clear()
	_path_i = 0
	_repath_t = 0.0
	_detour = false
	start_chase()


func start_chase(alarm := false) -> void:
	if blinded or not is_alive() or state == S.AMBUSH:
		return
	seated = false
	standing = false
	if state == S.WANDER:
		state = S.CHASE
		_state_t = 0.0
		Audio.play_at(Audio.pick("granny_scream", 4), global_position, -3.0, 0.2)
	wake_delay = -1.0
	# she screams and the grannies around her join in
	if alarm and Game.director:
		for o in Game.director.nearby_grannies(global_position, 10.0):
			if o != self and o.state == S.WANDER:
				o.start_chase(false)


## credit: false for a death that is no kill (a spoiled rage target that gives up by herself).
func _die(dir: Vector3, gibbed: bool, quiet := false, credit := true) -> void:
	if not is_alive():
		return
	state = S.DYING
	if crowd:
		crowd.untrack_granny(self)
	_state_t = 0.0
	collision_layer = 0
	collision_mask = Game.LAYER_WORLD  # мёртвые тела не упираются в машину
	for h in hitboxes.values():
		h.queue_free()
	hitboxes.clear()
	if not quiet:
		Audio.play_at(Audio.pick("granny_death", 2), global_position, -2.0)
		Effects.ground_splat(global_position, 2.2)
	if credit:
		Game.add_kill()
		if Game.director:
			Game.director.on_granny_killed(self)
	_flinch_dir = 1.0 if dir.dot(global_basis.z) > 0.0 else -1.0
	if gibbed and parts.is_empty():
		_dead_t = 0.5


# ------------------------------------------------------------------ behaviour

func _physics_process(delta: float) -> void:
	_state_t += delta
	if state == S.DYING or state == S.DEAD:
		_process_dead(delta)
		return
	if target == null or not is_instance_valid(target):
		return
	if global_position.y < ABYSS and entry != Vector3.INF:
		resume_at(entry)   # an arena would wait for her death for ever
		reset_physics_interpolation()
	if avenue_entry_time > 0.0:
		avenue_entry_time -= delta
		var spotted := global_position.distance_squared_to(target.global_position) < 8.0*8.0 and not _wall_between()
		if avenue_entry_time <= 0.0 or global_position.distance_squared_to(goal_override) < 1.6 or spotted:
			avenue_entry_time = 0.0
			goal_override = Vector3.INF
	var goal := _goal_pos()
	var to_p := goal - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	_leap_cd -= delta
	_scream_t -= delta
	if _scream_t <= 0.0:
		_scream_t = randf_range(3.0, 7.0)
		var sound := Audio.pick("granny_cackle", 2) if not blinded and randf() < 0.5 else _cry()
		Audio.play_at(sound, global_position, -6.0, 0.2)

	var hspeed := 0.0
	match state:
		S.BLIND:
			hspeed = _stumble(delta)
		S.WANDER:
			if wake_delay > 0.0:
				wake_delay -= delta
				if wake_delay <= 0.0:
					start_chase(false)
			if dist < (aggro_radius * 0.7 if seated else aggro_radius):
				start_chase(true)
			elif seated or standing:
				velocity.x = 0.0
				velocity.z = 0.0
			else:
				hspeed = _wander(delta)
		S.CHASE:
			if not arena and dist > leash:
				# lost the player: stop following and loiter here
				state = S.WANDER
				home = global_position
				_wander_goal = Vector3.INF
				_path = PackedVector3Array()
			var dir := _steer(delta, goal, dist)
			_burst_t -= delta
			if _burst_t <= 0.0:
				_burst_t = randf_range(0.6, 2.2)
				_burst = randf_range(0.8, 1.3)
			var sp := speed * pace * _burst * (1.0 - _flinch * 0.8) * slow
			if avenue_entry_time > 0.0:
				sp *= RUN_OUT
			if standoff > 0:
				sp *= smoothstep(standoff, standoff + 1.1, dist)
				if dist < standoff + 0.6:
					dir = to_p.normalized()
			velocity.x = lerpf(velocity.x, dir.x * sp, delta * 6.0)
			velocity.z = lerpf(velocity.z, dir.z * sp, delta * 6.0)
			if dir.length() > 0.1:
				_face(dir, delta * 8.0)
			hspeed = Vector2(velocity.x, velocity.z).length()
			if standoff == 0 and not target.is_dead and _touches_player(KILL_RADIUS) and not _wall_between():
				if on_avenue and (target.is_invulnerable() or target.velocity.slide(Vector3.UP).length() > 3.5 or target.forward().dot(to_p) >= 0):
					knockback(-to_p + target.global_basis.x * signf(-to_p.dot(target.global_basis.x)), 7.5)
				elif not target.is_invulnerable():
					_catch_player()
			elif dist < leap_range and _leap_cd <= 0.0 and legs_left() > 0 and is_on_floor() and _flinch < 0.3 and not target.is_dead \
					and goal_override == Vector3.INF and absf(goal.y - global_position.y) < 1.5:
				state = S.WINDUP
				_state_t = 0.0
				Audio.play_at("granny_jump", global_position, 2.0, 0.1)
		S.WINDUP:
			velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
			_face(to_p, delta * 12.0)
			if _state_t > windup_time:
				state = S.LEAP
				_state_t = 0.0
				var lead := target.velocity * leap_lead
				lead.y = 0.0
				var aim := (goal + lead - global_position)
				aim.y = 0.0
				var power := leap_speed * (1.0 if legs_left() == 2 else 0.65)
				velocity = aim.normalized() * minf(power, aim.length() * 2.6 + 4.0)
				velocity.y = leap_up
		S.LEAP:
			hspeed = 0.0
			if not target.is_dead and not target.is_invulnerable():
				var d3 := (target.global_position + Vector3.UP * 0.9).distance_to(global_position + Vector3.UP * 0.9)
				if d3 < leap_reach and not _wall_between():
					_catch_player()
			if is_on_floor() and _state_t > 0.15:
				state = S.RECOVER
				_state_t = 0.0
				_leap_cd = randf_range(1.6, 2.6)
		S.RECOVER:
			velocity.x = lerpf(velocity.x, 0.0, delta * 6.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 6.0)
			if not blinded:
				_face(to_p, delta * 4.0)
			if _state_t > 0.55:
				state = S.BLIND if blinded else S.CHASE
		S.STAGGER:
			# thrown back by a blast: slide, land, get up
			if is_on_floor():
				velocity.x = lerpf(velocity.x, 0.0, delta * 5.0)
				velocity.z = lerpf(velocity.z, 0.0, delta * 5.0)
				if _state_t > 0.35:
					state = S.RECOVER
					_state_t = 0.2
			_flinch = 1.0
		S.AMBUSH:
			velocity = Vector3.ZERO
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	move_and_slide()
	_flinch = maxf(_flinch - delta * 2.2, 0.0)
	_animate(delta, hspeed)
	# The next origin is known after move_and_slide. Against a stationary
	# target (especially the mounted gun), use the time between physics ticks.
	if state == S.CHASE and _repath_t <= delta and _flank_t > delta and crowd \
			and crowd.map and crowd.map.is_nav_ready and (goal_override != Vector3.INF \
			or (target.velocity == Vector3.ZERO and crowd.phase != Director.Phase.DRIVE)):
		prepare_path(true)
	if state == S.CHASE and standoff == 0 and not interceptor and not (raider and goal_override != Vector3.INF):
		_check_progress(delta, goal, dist)
	else:
		_stuck_t = 0.0
		_prog_pos = Vector3.INF   # a leap or a stand is no lack of progress: measure afresh afterwards


func _catch_player() -> void:
	if crowd and crowd.raid and (crowd._front_stage or (raider and crowd.raid.guards_alerted)) \
			and crowd.raid.break_free():
		return
	target.kill("granny", self)


func _face(dir: Vector3, w: float) -> void:
	if dir.length() < 0.01:
		return
	var yaw := atan2(dir.x, dir.z) + PI   # model front is -Z
	rotation.y = lerp_angle(rotation.y, yaw, clampf(w, 0.0, 1.0))


## What she runs at: the player on foot, the getaway car once he is driving.
func _goal_pos() -> Vector3:
	if goal_override != Vector3.INF:
		return goal_override
	if Game.director and Game.director.has_method("chase_target"):
		return Game.director.chase_target()
	return target.global_position


## A wall, roof or floor between the body centres of her and the player: no kill through it.
## Only called once the kill range is already met, so the ray is always short.
func _wall_between() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.9,
		target.global_position + Vector3.UP * 0.9, Game.LAYER_WORLD | Game.LAYER_VEHICLE)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## No wall, roof or trunk on the straight line from her to p (body centres).
func _clear_to(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.9, p + Vector3.UP * 0.9,
		Game.LAYER_WORLD | Game.LAYER_VEHICLE)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## A chasing granny that makes no way for half a second (a tree trunk, a corner, a path through a gap
## she cannot pass) sidesteps round it for a moment, and the path is planned again from there.
func _check_progress(delta: float, goal: Vector3, dist: float) -> void:
	_stuck_t -= delta
	_prog_t -= delta
	if _prog_t > 0.0:
		return
	_prog_t = 0.5
	var moved := 99.0 if _prog_pos == Vector3.INF else Vector2(global_position.x - _prog_pos.x, global_position.z - _prog_pos.z).length()
	_prog_pos = global_position
	var expected := speed * pace * slow * (1.0 - _flinch * 0.8) * 0.5
	# Beside him the crowd holds her, and under him (he is on a roof) there is no way up: neither is being stuck.
	if dist < 2.5 or (dist < 5.0 and (not is_on_wall() or absf(goal.y - global_position.y) >= 1.5)):
		return
	if _stuck_t <= 0.0 and moved < 0.3 * expected:
		_stuck_t = 1.2
		_side = _pick_side(goal)
		_repath_t = 0.0


## The first way round, 40 to 160 degrees off her line to him, that is clear for 1.2 m at knee height.
func _pick_side(goal: Vector3) -> Vector3:
	var d := goal - global_position
	d.y = 0.0
	var dn := d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	_side_tries += 1
	if _side_tries % 2 == 0:
		_side_sign = -_side_sign   # two tries on each side: one is not enough for a longer fence
	var space := get_world_3d().direct_space_state
	for a in [0.7, 1.4, 2.1, 2.8]:
		var s := dn.rotated(Vector3.UP, a * _side_sign)
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5,
			global_position + Vector3.UP * 0.5 + s * 1.2, Game.LAYER_WORLD | Game.LAYER_VEHICLE)
		q.exclude = [get_rid()]
		if space.intersect_ray(q).is_empty():
			return s
	return -dn   # boxed in on every side: back off, the path is planned again after it


func _touches_player(r: float) -> bool:
	var d := target.global_position - global_position
	# jumping (or shotgun-jumping) over her head is safe
	if d.y > 1.15 or d.y < -1.2:
		return false
	return Vector2(d.x, d.z).length() < r


# Workers only see a map RID and a snapshot of the endpoints. No scene tree,
# physics or random calls run on the worker. Use a result only for the exact
# tick, endpoints and navigation map revision for which it was scheduled.
class PathRequest:
	var tick := Engine.get_physics_frames()
	var map: RID
	var iteration: int
	var origin: Vector3
	var goal: Vector3
	var result: PackedVector3Array
	var task := -1

	func run() -> void:
		result = NavigationServer3D.map_get_path(map, origin, goal, true)

	func join() -> void:
		WorkerThreadPool.wait_for_task_completion(task)


var _pending: PathRequest


func _exit_tree() -> void:
	if _pending:
		_pending.join()
		_pending = null


func prepare_path(early := false) -> void:
	if _stuck_t > 0.0:
		return   # on a sidestep: nobody would take the path
	if interceptor or (raider and goal_override != Vector3.INF):
		return   # her paths are short and to a moving point: asked for when needed (_intercept_steer)
	var goal := _goal_pos()
	var direct := goal - global_position
	direct.y = 0.0
	var dist := direct.length()
	if (dist < 9.0 and absf(goal.y - global_position.y) < 1.5) or (not arena and dist > leash):
		return
	var dn := direct.normalized() if dist > 0.01 else Vector3.ZERO
	var side := Vector3(-dn.z, 0.0, dn.x)
	var end := goal + side * _flank * clampf(dist * 0.45, 0.0, 14.0)
	var nav := get_world_3d().navigation_map
	var iteration := NavigationServer3D.map_get_iteration_id(nav)
	if _pending:
		if not early and _pending.tick == Engine.get_physics_frames() and _pending.map == nav \
				and _pending.iteration == iteration and _pending.origin == global_position and _pending.goal == end:
			return
		_pending.join()
	_pending = PathRequest.new()
	if early:
		_pending.tick += 1
	_pending.map = nav
	_pending.iteration = iteration
	_pending.origin = global_position
	_pending.goal = end
	_pending.task = WorkerThreadPool.add_task(_pending.run, true, "Granny path")


func _query_path(goal: Vector3) -> PackedVector3Array:
	var nav_map := get_world_3d().navigation_map
	if _pending:
		var request := _pending
		_pending = null
		request.join()
		if request.tick == Engine.get_physics_frames() and request.map == nav_map \
				and request.origin == global_position and request.goal == goal \
				and request.iteration == NavigationServer3D.map_get_iteration_id(nav_map):
			return request.result
	return NavigationServer3D.map_get_path(nav_map, global_position, goal, true)


## Each granny comes from her own side (flank), zigzags across the line to the player
## and follows a path to her own offset goal, so a crowd spreads out instead of forming a queue.
func _steer(delta: float, goal: Vector3, dist: float) -> Vector3:
	if interceptor and target.vehicle != null:
		return _intercept_steer(delta, goal)
	var map_b: MapBuilder = Game.map as MapBuilder
	var direct := goal - global_position
	direct.y = 0.0
	var dn := direct.normalized() if direct.length() > 0.01 else Vector3.ZERO
	if raider and goal_override != Vector3.INF:
		return dn + _separation() * 0.42
	var side := Vector3(-dn.z, 0.0, dn.x)
	_flank_t -= delta
	if _flank_t <= 0.0:
		_flank_t = randf_range(2.5, 6.0)
		_flank = clampf(_flank + randf_range(-1.0, 1.0), -1.0, 1.0)
	var t := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)  # physics time: repeatable runs
	var weave := side * sin(t * _weave_f + _seed) * _weave_a * clampf(dist / 7.0, 0.15, 1.0)
	var nav_ok := map_b != null and map_b.is_nav_ready
	# close and on the same level: straight at him (not over the bar's cellar while he is down in it)
	var near := dist < 9.0 and absf(goal.y - global_position.y) < 1.5
	if not near or not nav_ok:
		_detour = false
	elif not _detour and is_on_wall():
		_detour = true   # close and pressed against a wall: walk the nav path round it
		_repath_t = 0.0  # a fresh close path at once, never the old far one
	if _stuck_t > 0.0:
		return (_side + dn * 0.4).normalized() + _separation() * 0.3   # round what holds her, no flank or weave
	if nav_ok and (_detour or not near):
		_repath_t -= delta
		if _repath_t <= 0.0:
			_repath_t = randf_range(0.4, 0.9)
			if _detour and _clear_to(goal):
				_detour = false   # the straight line to him is free: the detour ends with this path timer
			else:
				var sub_goal := goal if _detour else goal + side * _flank * clampf(dist * 0.45, 0.0, 14.0)
				_path = _query_path(sub_goal)
				_path_i = 0
	if not nav_ok or (near and not _detour):
		return (dn + weave).normalized() + _separation()
	var reach := 0.35 if _detour else 1.2  # a tight detour must hug the corner
	while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < reach:
		_path_i += 1
	if _path_i < _path.size():
		var d := _path[_path_i] - global_position
		d.y = 0.0
		return (d.normalized() + weave * 0.7).normalized() + _separation() * 0.8
	return (dn + weave).normalized() + _separation()


## A roadside granny at him on the scooter: straight across to the point where he will be when she gets there,
## no flanking and no zigzag; round a fence or a tree by a navigation path only while one is in the way.
## Being met from the side is the point: a jink or a swerve away and her leap misses.
func _intercept_steer(delta: float, goal: Vector3) -> Vector3:
	var v := target.velocity
	v.y = 0.0
	var vl := v.length()
	var aim := goal
	if vl > 2.0:
		# across onto his line: to the foot of it if she is there before him, else to the point a little further
		# on where her run and his ride take equally long (the earliest she can meet him); level or past: at him
		var f := v / vl
		var rel := global_position - goal
		rel.y = 0.0
		var ahead := rel.dot(f)
		if ahead > 1.0:
			var lat := (rel - f * ahead).length()
			var x := ahead
			if lat / maxf(speed * pace, 0.1) > ahead / vl:
				var r := minf(speed * pace / vl, 0.9)
				x += lat * r / sqrt(1.0 - r * r)
			aim = goal + f * x
	var direct := aim - global_position
	direct.y = 0.0
	if direct.length() < 0.3:
		return _separation()
	_icpt_t -= delta
	if _icpt_t <= 0.0:
		_icpt_t = 0.25
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, aim + Vector3.UP * 0.6, Game.LAYER_WORLD)
		q.exclude = [get_rid()]
		_icpt_clear = get_world_3d().direct_space_state.intersect_ray(q).is_empty() and not is_on_wall()
		var map_b: MapBuilder = Game.map as MapBuilder
		if not _icpt_clear and map_b != null and map_b.is_nav_ready:
			_path = _query_path(aim)
			_path_i = 0
	if not _icpt_clear:
		while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 0.8:
			_path_i += 1
		if _path_i < _path.size():
			var d := _path[_path_i] - global_position
			d.y = 0.0
			return d.normalized() + _separation() * 0.5
	return direct.normalized() + _separation() * 0.5


func _separation() -> Vector3:
	var push := Vector3.ZERO
	if Game.director == null:
		return push
	var pos := global_position
	for o: Granny in Game.director.nearby_grannies(pos, SEP_RADIUS):
		if o == self:
			continue
		var d := pos - o.global_position
		d.y = 0.0
		var l := d.length()
		if l > 0.01:
			push += d / l * (SEP_RADIUS - l)
		else:
			push += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	return push * 0.9


## Uneven loops around the spot where she lost sight. Turn away from walls immediately.
func _stumble(delta: float) -> float:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = randf_range(2.2, 5.5)
		_blind_turn = -signf(_blind_turn) * randf_range(0.9, 1.6)
	_blind_dir = _blind_dir.rotated(Vector3.UP, _blind_turn * delta)
	var back := home - global_position
	back.y = 0.0
	if back.length() > 1.6:
		_blind_dir = _blind_dir.lerp(back.normalized(), minf(delta * 3.0, 1.0)).normalized()
	if is_on_wall():
		var n := get_wall_normal()
		n.y = 0.0
		_blind_dir = n.normalized().rotated(Vector3.UP, randf_range(-0.8, 0.8))
		_blind_turn *= -1.0
	var pace := minf(1.25, speed * 0.25) * (0.72 + 0.28 * sin(_phase * 1.5))
	velocity.x = _blind_dir.x * pace
	velocity.z = _blind_dir.z * pace
	_face(_blind_dir, delta * 6.0)
	return pace


## Loiter around home: shuffle to a random spot, stand there muttering, repeat.
func _wander(delta: float) -> float:
	if home == Vector3.INF:
		home = global_position
	_wander_t -= delta
	if _wander_goal == Vector3.INF or _wander_t <= 0.0:
		_wander_t = randf_range(2.0, 5.0)
		if randf() < 0.35:
			_wander_goal = global_position   # stand still for a while
		else:
			var a := randf() * TAU
			_wander_goal = home + Vector3(cos(a), 0, sin(a)) * randf_range(1.5, 7.0)
	var d := _wander_goal - global_position
	d.y = 0.0
	var v := Vector3.ZERO
	if d.length() > 0.6:
		v = (d.normalized() + _separation()) * speed * 0.3
		_face(d, delta * 4.0)
	velocity.x = lerpf(velocity.x, v.x, delta * 4.0)
	velocity.z = lerpf(velocity.z, v.z, delta * 4.0)
	return Vector2(velocity.x, velocity.z).length()


# ------------------------------------------------------------------ procedural animation

func _animate(delta: float, hspeed: float) -> void:
	var legs := legs_left()
	_phase += delta * (4.0 + hspeed * 1.6)
	_twitch_t -= delta
	if _twitch_t <= 0.0:
		_twitch_t = randf_range(0.06, 0.25)
		_twitch = Vector3(randf_range(-0.5, 0.5), randf_range(-0.7, 0.7), randf_range(-0.5, 0.5))
	var s := sin(_phase)
	var run := clampf(hspeed / 4.0, 0.0, 1.0)
	var lean := 0.35 * run
	var body_y := 0.0
	var body_pitch := 0.0
	var sit := seated and state == S.WANDER and legs == 2
	if sit:
		# hips on the seat behind her body, legs stretched forward to the ground
		body_y = -SIT_DROP
		lean = -0.08
	if state == S.WINDUP:
		lean = 0.7
		body_y = -0.15 * clampf(_state_t / 0.3, 0, 1)
	elif state == S.LEAP:
		lean = -0.2
	elif blinded:
		lean = 0.28 + 0.06 * s
	if steroid:
		var door: Vector3 = Game.map.yarche.to_local(global_position)
		var low := 1.0 - smoothstep(1.1, 3.2, absf(door.z + 7.86)) if absf(door.x) < 3.0 else 0.0
		_duck = move_toward(_duck, low, delta * 8.0)
		lean += 0.9 * _duck
		body_y -= 0.25 * _duck
	if legs == 1:
		_hop += delta * 7.0
		body_y += absf(sin(_hop)) * 0.25 - 0.05
	elif legs == 0:
		body_pitch = 1.25

	if legs > 0:
		var pos := model.position
		if sit or pos.z != 0.0 or body_y != 0.0 or pos.y != 0.0:
			pos.z = lerpf(pos.z, SIT_BACK if sit else 0.0, delta * 8.0)
			pos.y = lerpf(pos.y, body_y, delta * 12.0)
			model.position = pos
	if body_pitch != 0.0 or model.rotation.x != 0.0:
		model.rotation.x = lerpf(model.rotation.x, -body_pitch, delta * 6.0)

	if parts.has("Torso"):
		var t: Transform3D = rest["Torso"]
		var flinch_rot := _flinch * 0.9 * _flinch_dir
		var tr := Basis.from_euler(Vector3(-lean + flinch_rot + sin(_phase * 2.0) * 0.05, s * 0.12, s * 0.08))
		parts["Torso"].transform = Transform3D(tr * t.basis, t.origin)
	if parts.has("Head"):
		var h: Transform3D = rest["Head"]
		var hb := Basis.from_euler(_twitch * 0.6 + Vector3(lean * 0.6, 0, 0))
		if blinded:
			hb = Basis.from_euler(Vector3(0.42 + 0.12 * s, 0.25 * sin(_phase * 1.8), s * 0.12))
		parts["Head"].transform = Transform3D(hb * h.basis, h.origin)
	for side in 2:
		var sgn := 1.0 if side == 0 else -1.0
		var leg := "Leg_L" if side == 0 else "Leg_R"
		var arm := "Arm_L" if side == 0 else "Arm_R"
		if parts.has(leg):
			var lr: Transform3D = rest[leg]
			var swing := s * sgn * 0.75 * run
			if legs == 1:
				swing = -0.3 + sin(_hop) * 0.2
			if state == S.LEAP:
				swing = -0.9 * sgn
			if sit:
				swing = SIT_LEG + 0.05 * sgn
			parts[leg].transform = Transform3D(Basis(Vector3.RIGHT, swing) * lr.basis, lr.origin)
		if parts.has(arm):
			var ar: Transform3D = rest[arm]
			if blinded and parts.has("Head"):
				# One rigid mesh per arm: aim the palm at the moving eye and foreshorten the sleeve.
				var rub := sin(_phase * 3.5 + sgn)
				var eye := Vector3(-sgn * (0.055 + rub * 0.018), 0.165 + rub * 0.014, -0.16)
				var reach_eye: Vector3 = parts["Head"].transform * eye - ar.origin
				var palm := Vector3(-sgn * 0.14, -0.43, -0.17)
				var lift := Basis(Quaternion(palm.normalized(), reach_eye.normalized()))
				ar.basis = lift.scaled(Vector3.ONE * (reach_eye.length() / palm.length()))
				parts[arm].transform = ar
				continue
			# arms stretched forward and clawing like a maniac
			var reach := -1.4 - 0.4 * sin(_phase * 2.0 + sgn) * run
			if state == S.WINDUP:
				reach = -2.6
			elif state == S.LEAP:
				reach = -2.9
			elif legs == 0:
				reach = -2.2 + sin(_phase * 1.5 + sgn) * 0.8
			var side_flail := sgn * (0.25 + 0.2 * sin(_phase * 3.0 + sgn * 2.0))
			if standoff > 0:
				# Keep both arms visible from the front, then spread them on the snow.
				reach = (1.28 if legs == 0 else 0.76) + 0.12 * s
				side_flail = -sgn * (1.23 if legs == 0 else 0.45 + 0.14*sin(_phase + sgn))
			if sit:
				# hands on the knees, fidgeting
				reach = SIT_ARM + 0.08 * sin(_phase * 0.7 + sgn)
				side_flail = sgn * 0.12
			parts[arm].transform = Transform3D(Basis.from_euler(Vector3(reach, 0, side_flail)) * ar.basis, ar.origin)
	if legs == 0:
		_settle_crawl(delta)


## Legless she crawls on her belly. Whatever the torso is doing (lean, flinch, blast), she rests
## on the snow, not under it, with her body over her own position, so she can always be shot.
func _settle_crawl(delta: float) -> void:
	var to_local := global_transform.affine_inverse()
	var body := AABB()
	var first := true
	for p in ["Torso", "Head"]:
		if parts.has(p) and boxes.has(p):
			var b: AABB = to_local * (parts[p] as Node3D).global_transform * (boxes[p] as AABB)
			body = b if first else body.merge(b)
			first = false
	if first:
		return
	var w := minf(delta * 8.0, 1.0)
	var low := body.position.y
	model.position.y -= low * w if low > 0.0 else low   # sink gently, lift at once
	model.position.z -= body.get_center().z * w


func _process_dead(delta: float) -> void:
	if state == S.DYING:
		velocity.x = lerpf(velocity.x, 0.0, delta * 4.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 4.0)
		if not is_on_floor():
			velocity.y -= 20.0 * delta
		move_and_slide()
		# collapse: tip over forward/back and drop to the ground
		var k := clampf(_state_t / 0.55, 0.0, 1.0)
		if legs_left() == 0:
			# already on her belly: stay face down instead of swinging through the upright pose
			model.rotation.x = lerpf(model.rotation.x, -1.45, k * 0.25)
			_settle_crawl(delta)
		else:
			model.rotation.x = lerpf(model.rotation.x, 1.45 * _flinch_dir, k * 0.25)
			model.position.y = lerpf(model.position.y, 0.15, k * 0.2)
		# shot in mid-leap or thrown off a roof, she falls all the way before she stops
		if _state_t > 0.8 and (is_on_floor() or _state_t > FALL_LIMIT):
			state = S.DEAD
			_state_t = 0.0
			Effects.ground_splat(global_position + global_basis.z * 0.6 * _flinch_dir, 2.0)
			if delta == 1.0 / 60.0:
				# The corpse is stationary for 1080 physics ticks. A physics timer
				# pauses with the scene and counts this tick as its first step.
				set_physics_process(false)
				get_tree().create_timer(18.0, false, true).timeout.connect(_resume_sinking)
	elif state == S.DEAD:
		if _state_t > 18.0:
			model.position.y -= delta * 0.4
			if _state_t > 21.0:
				queue_free()


func _resume_sinking() -> void:
	if Game.director and Game.director.phase == Director.Phase.ENDED:
		return  # the ending deliberately froze all grannies
	# Original repeated 60 Hz additions cross the strict > boundaries at ticks
	# 1080 and 1260. Keep the same ticks despite floating-point roundoff.
	_state_t = 18.0 - 1.0 / 60.0 + 1.0e-9
	set_physics_process(true)
