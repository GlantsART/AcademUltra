class_name Granny
extends CharacterBody3D
## Insane granny. Body parts are separate nodes: shooting a limb tears it off,
## a headshot pops the head, torso hits make her flinch and eventually kill her.

enum S { CHASE, WINDUP, LEAP, RECOVER, DYING, DEAD, AMBUSH, WANDER, STAGGER, BLIND, PREP, VAULT, ACT, CHOKED, FLEE }

signal limb_shot(part: String)

var hunted := false   # she has chased him on foot: letting her go counts (Achievements.let_go)

const PARTS := ["Head", "Torso", "Arm_L", "Arm_R", "Leg_L", "Leg_R"]
const LIMB_HP := 30.0
const TORSO_HP := 100.0
const LEAP_RANGE := 6.5
const LEAP_SPEED := 15.0
const RIDE_LEAP_MAX := 17.0    # the furthest she crouches for a leap at the scooter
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
const JUMP_MAX := 4.3         # the highest obstacle she clears: a one-storey house
const NECK := 1.25            # above this (from her feet, times her size) she crouches and jumps high; a rink board is below
# a detour and a straight run are compared in seconds
const JUMP_CLEAR_COST := 0.3  # straight on, only low things on the line (the run-through)
const JUMP_HIGH_COST := 1.6   # a high thing on the line: stop, crouch, jump, settle
const STRAIGHT_MARGIN := 0.4  # one must be faster than the other by this much to change the choice
const MAX_JUMP_VH := 9.0      # the fastest horizontal speed over an obstacle in a flight
const CHOKE_LIFT := 0.95      # m off the floor while she is choked

static var _capsule: CapsuleShape3D
static var _hit_geometry := {}  # variant -> part -> local box and immutable shape

var crowd: Director
var crowd_cell: Vector2i
var spawn_order: int
var variant := 1
var kind: GrannyKind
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
var lone := false             # neither raises nor hears an alarm (one in every classroom, see Order67)
var beat := PackedVector3Array()   # she walks about between these places (Order67: the corridors) until the chase starts
var goal_override := Vector3.INF   # a story goal she runs at instead of the player (the exam ticket on the altar)
var slow := 1.0               # speed factor set by the director (wading through barbed wire)
var rally := 1.0              # speed factor from the elder's megaphone (kinds/elder.gd)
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
var size := 1.0               # DwarfGranny is smaller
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
var _round_t := 0.0       # > 0: her path was a long way round a house (see _path_goal)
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
# jumping over obstacles
const JUDGE_T := 0.6          # s a judgement of an obstacle holds
const MAX_CLEAR := 1.4         # the most clearance over an obstacle's top a flight takes
const COS_TURN := 0.966        # cos 15 degrees: the profile of the obstacle is looked at again after a bigger turn
var can_jump := true           # off for scripted grannies
var jumps := 0                 # jumps started
var last_jump := {}            # h, prep, onto, from, to of the last jump
var _straight := false         # the run is straight at him (_choose); false: by the path
var _over := false             # the judgement of the obstacle on her line: over it (true) or round it
var _judge_t := 0.0            # > 0: the judgement holds
var _prof := {}                # the obstacle on her line (see _profile); {}: none
var _prof_t := 0.0             # > 0: the profile is kept as it is
var _pause_t := 0.0            # > 0: no new jump (after a failed crouch)
var _choose_t := 0.0          # > 0: far from him, the choice straight or round is kept
static var _asked := -1        # the physics tick of the last path asked for by _choose: one a tick for the whole crowd
var _prep_t := 0.0
var _prep_dur := 0.3
var _plan := {}                # the flight in progress (see _flight_fit)
var _jump_t := 0.0             # time since take-off
var _jump_T := 0.0             # flight time (the pose)
var _jump_dir := Vector3.ZERO
var _jump_low := true
var _jump_settle := 0.0        # > 0: crouching after a high landing
var _jump_pose := 0.0          # 0..1: how far the jump pose is blended in
var _roof_age := 0.0           # s since the last landing on a roof (a drop off its edge waits 0.3 s)
var _roof := false             # on a roof: no navigation, straight on and off the edge
var _roof_y := 0.0
var _roof_still := 0.0
var _choke_time := 0.0
var _choke_y := 0.0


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


static func prepare_rig(v: int, targets := true) -> Rig:
	var rig := Rig.new()
	rig.model = Models.instance("granny_%d" % v)
	for p: String in PARTS:
		var n := Models.find(rig.model, p)
		if n == null:
			n = Models.find_prefix(rig.model, p)
		if n:
			rig.parts[p] = n
			if targets:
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
	if kind == null:
		kind = GrannyKind.make(self)
	if kind != null:
		kind.setup()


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
	if kind != null:
		kind.joined_raid()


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
	if raider and standing and crowd and crowd.raid:
		crowd.alert_store_guards()
	Achievements.granny_blinded()
	seated = false
	wake_delay = -1.0
	home = global_position
	_blind_dir = -global_basis.z
	_wander_t = 0.0
	state = S.BLIND
	_state_t = 0.0
	velocity = Vector3.UP * minf(velocity.y, 0.0)
	if kind != null:
		kind.blinded()
	else:
		var prop := Models.find(model, "Weapon")
		if prop:
			prop.visible = false
	_scream_t = randf_range(4.0, 8.0)
	Audio.play_at(Audio.pick("granny_blind", 3), global_position)


# ------------------------------------------------------------------ damage

func take_hit(part: String, damage: float, dir: Vector3, point: Vector3) -> void:
	if not is_alive() or lost.has(part):
		return
	if kind != null and kind.hit(part, damage, dir, point):
		if state == S.WANDER:
			start_chase(true)
		return
	if part not in PARTS:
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
			if state != S.VAULT:   # in the air she flies on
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
				var stump_pos: Vector3 = rest[part].origin   # of an arm: already in the torso's space (_ready)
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
	Achievements.granny_run_over()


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
	_jump_reset()
	start_chase()


func start_chase(alarm := false) -> void:
	if blinded or not is_alive() or state == S.AMBUSH:
		return
	seated = false
	standing = false
	if state == S.WANDER:
		state = S.CHASE
		if is_instance_valid(target) and target.vehicle == null and not lone:   # (the order's own never count)
			hunted = true
		_state_t = 0.0
		if not beat.is_empty():
			_path = PackedVector3Array()   # not the one of her walk
			_repath_t = 0.0
		Audio.play_at(Audio.pick("granny_scream", 4), global_position, -3.0, 0.2)
	wake_delay = -1.0
	# she screams and the grannies around her join in
	if alarm and not lone and Game.director:
		for o in Game.director.nearby_grannies(global_position, 10.0):
			if o != self and o.state == S.WANDER and not o.lone:
				o.start_chase(false)


## The light sword goes through her: the head off, or in two at the waist. Seared, so no fountains of blood.
func cut(dir: Vector3, neck: bool) -> void:
	if not is_alive():
		return
	var side := dir.cross(Vector3.UP).normalized() * randf_range(-1.0, 1.0)
	_detach("Head" if neck else "Torso", dir * 3.0 + side + Vector3.UP * randf_range(2.0, 3.5), false)
	velocity = dir * 2.0
	_die(dir, true)
	set_physics_process(true)


## Lifted off the floor by the throat (the choke of Order 67); after `time` seconds her neck gives.
func choke(time: float) -> void:
	if not is_alive() or state == S.CHOKED:
		return
	seated = false
	standing = false
	wake_delay = -1.0
	state = S.CHOKED
	_state_t = 0.0
	_choke_time = time
	_choke_y = global_position.y + CHOKE_LIFT
	_scream_t = time + 1.0
	_say(Audio.pick("granny_blind", 3), -2.0, 0.25)
	set_physics_process(true)


func _say(sound: String, volume_db := 0.0, pitch_var := 0.08) -> void:
	Audio.play_at(sound, global_position, volume_db, pitch_var)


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
		if is_instance_valid(h):
			h.queue_free()
	hitboxes.clear()
	if not quiet:
		_say(Audio.pick("granny_death", 2), -2.0)
		Effects.ground_splat(global_position, 2.2 * size)
	if credit:
		Game.add_kill()
		Achievements.granny_killed()
		if Game.director:
			Game.director.on_granny_killed(self)
	_flinch_dir = 1.0 if dir.dot(global_basis.z) > 0.0 else -1.0
	if gibbed and parts.is_empty():
		_dead_t = 0.5
	if kind != null:
		kind.died()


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
	_jump_tick(delta)
	_scream_t -= delta
	if _scream_t <= 0.0:
		_scream_t = randf_range(3.0, 7.0)
		var sound := Audio.pick("granny_cackle", 2) if not blinded and randf() < 0.5 else _cry()
		Audio.play_at(sound, global_position, -6.0, 0.2)

	var hspeed := 0.0
	var led := false   # her kind moves her this tick: no path, no getting unstuck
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
		S.CHASE when kind != null and (goal_override == Vector3.INF or raider) and kind.chase(delta, goal, dist):
			led = true
			hspeed = Vector2(velocity.x, velocity.z).length()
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
			var sp := speed * pace * _burst * (1.0 - _flinch * 0.8) * slow * rally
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
			if standoff == 0 and _grab(to_p):
				pass
			elif dist < _leap_from() and _leap_cd <= 0.0 and legs_left() > 0 and is_on_floor() and _flinch < 0.3 and not target.is_dead \
					and goal_override == Vector3.INF and absf(goal.y - global_position.y) < 1.5:
				state = S.WINDUP
				_state_t = 0.0
				Audio.play_at("granny_jump", global_position, 2.0, 0.1)
			if state == S.CHASE and is_on_floor():
				_look_for_jump(delta, goal, dist)
		S.WINDUP when legs_left() == 0:   # shot off while she crouched: she only crawls
			state = S.CHASE
		S.WINDUP:
			velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
			_face(to_p, delta * 12.0)
			if _state_t > windup_time:
				state = S.LEAP
				_state_t = 0.0
				var lead := _target_course() * leap_lead
				lead.y = 0.0
				var aim := (goal + lead - global_position)
				aim.y = 0.0
				var power := leap_speed * (1.0 if legs_left() == 2 else 0.65)
				velocity = aim.normalized() * minf(power, aim.length() * 2.6 + 4.0)
				if interceptor and target.vehicle != null:   # there together with him, neither past his line nor ahead of him
					velocity = (aim / leap_lead).limit_length(power)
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
		S.PREP:
			hspeed = _prep(delta)
		S.VAULT:
			hspeed = _vault(delta)
		S.ACT:
			hspeed = kind.act(delta, goal, dist)
			if not is_alive():
				return
		S.AMBUSH:
			velocity = Vector3.ZERO
		S.CHOKED:
			velocity = Vector3.UP * clampf((_choke_y - global_position.y) * 6.0, -3.0, 3.0)
			hspeed = 4.0   # her legs kick
			if _state_t > _choke_time:
				Audio.play_at("neck_snap", global_position + Vector3.UP * 1.4 * size, 2.0 if size == 1.0 else -8.0)
				_die(-global_basis.z, false)
	if not is_on_floor() and state != S.CHOKED:
		velocity.y -= 20.0 * delta
	# no floor snap on a take-off, or she is pulled back to the ground
	floor_snap_length = 0.0 if state == S.VAULT else 0.5
	move_and_slide()
	_flinch = maxf(_flinch - delta * 2.2, 0.0)
	_animate(delta, hspeed)
	if kind != null:
		kind.animate(delta)
	# The next origin is known after move_and_slide. Against a stationary
	# target (especially the mounted gun), use the time between physics ticks.
	if state == S.CHASE and not led and _repath_t <= delta and _flank_t > delta and crowd \
			and crowd.map and crowd.map.is_nav_ready and (goal_override != Vector3.INF \
			or (target.velocity == Vector3.ZERO and crowd.phase != Director.Phase.DRIVE)):
		prepare_path(true)
	if led:
		_repath_t = maxf(_repath_t, 0.1)   # the director asks for paths by this timer
	if state == S.CHASE and not led and standoff == 0 and not interceptor and not _roof and not (raider and goal_override != Vector3.INF):
		_check_progress(delta, goal, dist)
	else:
		_stuck_t = 0.0
		_prog_pos = Vector3.INF   # a leap or a stand is no lack of progress: measure afresh afterwards


## By him: she takes him, or is shouldered aside (the crowd on the avenue). True if she was close enough.
func _grab(to_p: Vector3) -> bool:
	if target.is_dead or not _touches_player(KILL_RADIUS) or _wall_between():
		return false
	if on_avenue and (target.is_invulnerable() or target.velocity.slide(Vector3.UP).length() > 3.5 or target.forward().dot(to_p) >= 0):
		knockback(-to_p + target.global_basis.x * signf(-to_p.dot(target.global_basis.x)), 7.5)
	elif not target.is_invulnerable():
		_catch_player()
	return true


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
	var expected := speed * pace * slow * (1.0 - _flinch * 0.8) * 0.5 * rally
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


## A street-sized flanking offset can put the destination across a classroom wall or outside.
func _school_route(goal: Vector3) -> bool:
	var m := Game.map as AkademMap
	return m != null and (m.in_school(goal) or m.in_school(global_position))


func prepare_path(early := false) -> void:
	if _stuck_t > 0.0 or _roof:
		return   # on a sidestep or on a roof: nobody would take the path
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
	var end := _path_goal(goal, side, dist)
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


## Where her path leads: beside him, on her own flank. On a long way round (a house between them), and 5 s after it,
## straight to him: the place beside him can be past the other end of the house, and she would run back and forth.
func _path_goal(goal: Vector3, side: Vector3, dist: float) -> Vector3:
	return goal if _round_t > 0.0 or _school_route(goal) else goal + side * _flank * clampf(dist * 0.45, 0.0, 14.0)


## Each granny comes from her own side (flank), zigzags across the line to the player
## and follows a path to her own offset goal, so a crowd spreads out instead of forming a queue.
func _steer(delta: float, goal: Vector3, dist: float) -> Vector3:
	if _roof:
		return Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z).normalized()   # no navigation up here
	if interceptor and target.vehicle != null:
		return _intercept_steer(delta, goal)
	var map_b: MapBuilder = Game.map as MapBuilder
	var direct := goal - global_position
	direct.y = 0.0
	var dn := direct.normalized() if direct.length() > 0.01 else Vector3.ZERO
	if raider and goal_override != Vector3.INF:
		return dn + _separation() * 0.42
	var side := Vector3(-dn.z, 0.0, dn.x)
	_round_t -= delta
	_flank_t -= delta
	if _flank_t <= 0.0:
		_flank_t = randf_range(2.5, 6.0)
		_flank = clampf(_flank + randf_range(-1.0, 1.0), -1.0, 1.0)
	var t := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)  # physics time: repeatable runs
	var weave := side * sin(t * _weave_f + _seed) * _weave_a * clampf(dist / 7.0, 0.15, 1.0)
	var nav_ok := map_b != null and map_b.is_nav_ready
	var school := nav_ok and _school_route(goal)
	var near := dist < 9.0 and absf(goal.y - global_position.y) < 1.5
	if not nav_ok or (not near and _judge_t <= 0.0):
		_detour = false
	elif near and not _detour and is_on_wall():
		_detour = true   # close and pressed against a wall: walk the nav path round it
		_repath_t = 0.0  # a fresh close path at once, never the old far one
	if _stuck_t > 0.0:
		return (_side + dn * 0.4).normalized() + _separation() * 0.3   # round what holds her, no flank or weave
	if nav_ok:
		_repath_t -= delta
		if _repath_t <= 0.0:
			_repath_t = randf_range(0.4, 0.9)
			if _detour and _clear_to(goal):
				_detour = false   # the straight line to him is free: the detour ends with this path timer
			if _detour or not near:
				_path = _query_path(goal if _detour else _path_goal(goal, side, dist))
				_path_i = 0
				var way := 0.0
				for i in range(1, _path.size()):
					way += _path[i - 1].distance_to(_path[i])
				if way > dist * 1.4 + 4.0:
					_round_t = 5.0
			if not _detour and not near:
				_straight = _choose(goal, dist)
	if not nav_ok or (not _detour and (near or _straight)):
		return (dn + weave).normalized() + _separation()
	# Cutting corners by a metre catches the capsule on the stair divider and the glass vestibule.
	var reach := 0.35 if _detour or school else 1.2
	if school:
		weave *= 0.2
	while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < reach:
		_path_i += 1
	if _path_i < _path.size():
		var d := _path[_path_i] - global_position
		d.y = 0.0
		return (d.normalized() + weave * 0.7).normalized() + _separation() * 0.8
	return (dn + weave).normalized() + _separation()


## How close he must be for her to crouch. Before the scooter: far enough for the crouch and the flight.
func _leap_from() -> float:
	if not interceptor or target.vehicle == null:
		return leap_range
	return clampf(target.ride_course.length() * (windup_time + leap_lead), LEAP_RANGE, RIDE_LEAP_MAX)


## Where he is heading, m/s. On the scooter it is his course on the whole: at 16 m/s a flick of the handlebar would
## throw the point she leaps at metres aside, though he rides on almost straight.
func _target_course() -> Vector3:
	return target.ride_course if target.vehicle != null else target.velocity * Vector3(1, 0, 1)


## A roadside granny at him on the scooter: straight across to the point where he will be when she gets there,
## no flanking and no zigzag; round a fence or a tree by a navigation path only while one is in the way.
## Being met from the side is the point: a jink or a swerve away and her leap misses.
func _intercept_steer(delta: float, goal: Vector3) -> Vector3:
	var v := _target_course()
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
		if o == self or o.size < size:   # she wades through the small ones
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


## Walks her beat: along the navigation mesh to one of the places not too far away, a pause, on to another.
func _walk_beat(delta: float) -> float:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = randf_range(9.0, 15.0)   # (by then she is there, or something holds her)
		var goal := beat[randi() % beat.size()]
		for i in 6:
			if goal.distance_to(global_position) < 24.0:
				break
			goal = beat[randi() % beat.size()]
		_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, goal, true)
		_path_i = 0
	while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 0.4:
		_path_i += 1
	var v := Vector3.ZERO
	if _path_i < _path.size():
		var d := _path[_path_i] - global_position
		d.y = 0.0
		v = (d.normalized() + _separation() * 0.5).limit_length(1.0) * speed * 0.32
		_face(d, delta * 5.0)
	else:
		_wander_t = minf(_wander_t, randf_range(0.5, 2.5))
	velocity.x = lerpf(velocity.x, v.x, delta * 4.0)
	velocity.z = lerpf(velocity.z, v.z, delta * 4.0)
	return Vector2(velocity.x, velocity.z).length()


## Loiter around home: shuffle to a random spot, stand there muttering, repeat.
func _wander(delta: float) -> float:
	if not beat.is_empty():
		return _walk_beat(delta)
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


# ------------------------------------------------------------------ jumping over obstacles

## Her own jump: the rules that hold on any ground (steering and the look alike).
func _base_ok(goal: Vector3) -> bool:
	if not can_jump or legs_left() < 2 or raider or steroid or standoff > 0:
		return false
	if Game.director == null or Game.director.phase == Director.Phase.DRIVE:
		return false
	var map_b: MapBuilder = Game.map as MapBuilder
	if map_b == null:
		return false
	return not (map_b.in_yarche(goal) or map_b.in_yarche(global_position) \
		or map_b.indoors(goal) or map_b.indoors(global_position))


func _may_jump(goal: Vector3) -> bool:
	return _base_ok(goal) and _pause_t <= 0.0


## Straight at him (over what is on the line), or round by the path: the choice by time. The path is queried
## fresh. A path that does not reach him, or whose first 3 m are blocked by what stands on her line, is no way round.
## Once straight, the way round must be faster by STRAIGHT_MARGIN to change; and the other way too.
## Never straight with nothing to jump on the line (the usual path then) or with something too tall on it.
## A path costs almost 3 ms: the rays come first, far from him (not fresh) the choice is kept for a while.
func _choose(goal: Vector3, dist: float, fresh := false) -> bool:
	var map_b: MapBuilder = Game.map as MapBuilder
	if map_b == null or not map_b.is_nav_ready:
		return true
	var solid := Game.LAYER_WORLD | Game.LAYER_VEHICLE
	if not _may_jump(goal) or _line_clear(goal, global_position.y + 0.35, solid | Game.LAYER_BREAKABLE) \
			or not _line_clear(goal, maxf(global_position.y, goal.y) + JUMP_MAX + 0.2, solid):
		return false
	if not fresh and (_choose_t > 0.0 or _asked == Engine.get_physics_frames()):
		return _straight
	_choose_t = randf_range(1.0, 1.6)
	_asked = Engine.get_physics_frames()
	var space := get_world_3d().direct_space_state
	var cost := JUMP_CLEAR_COST if _line_clear(goal, global_position.y + NECK * model.scale.y, solid) else JUMP_HIGH_COST
	var run := maxf(speed * pace * slow, 1.0)
	var straight_t := dist / run + cost
	var detour_t := INF
	var path := _query_path(goal)
	if not path.is_empty():
		var end := path[path.size() - 1]
		if Vector2(end.x - goal.x, end.z - goal.z).length() <= 2.5 and absf(end.y - goal.y) <= 1.5:
			var length := 0.0
			var prev := global_position
			var blocked := false
			var mask := solid | Game.LAYER_BREAKABLE   # the same as _survey: a breakable fence on the path is in the way too
			for p in path:
				var seg := Vector2(p.x - prev.x, p.z - prev.z).length()
				if length < 3.0:
					# each segment of the first 3 m (a corner of the way round is no straight line through the car),
					# at the same heights as _survey
					for lift: float in [0.35, 0.8]:
						var q3 := PhysicsRayQueryParameters3D.create(prev + Vector3.UP * lift, p + Vector3.UP * lift, mask)
						q3.exclude = [get_rid()]
						blocked = blocked or not space.intersect_ray(q3).is_empty()
				length += seg
				prev = p
			if not blocked:
				detour_t = length / run
	if _straight:
		return detour_t + STRAIGHT_MARGIN >= straight_t
	return straight_t + STRAIGHT_MARGIN < detour_t


## Nothing solid between her and the goal at the height y.
func _line_clear(goal: Vector3, y: float, mask: int) -> bool:
	var q := PhysicsRayQueryParameters3D.create(Vector3(global_position.x, y, global_position.z), Vector3(goal.x, y, goal.z), mask)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The judgement on the obstacle on her line: over it (straight) or round (_detour). Held for JUDGE_T seconds.
func _judge(goal: Vector3, dist: float) -> void:
	if _asked == Engine.get_physics_frames():
		return   # another one's turn: the next tick
	_over = _choose(goal, dist, true)
	_straight = _over
	_detour = not _over
	_judge_t = JUDGE_T


## Every tick in the run: the profile of the obstacle on her line (looked at again after a turn of 15 degrees
## or 0.5 s), the judgement, and the jump when it is time. A high one: a crouch at 2.6 m, then the flight from
## where she stands. A low one: from the run, when the face is one run-rise ahead.
func _look_for_jump(delta: float, goal: Vector3, dist: float) -> void:
	_judge_t = maxf(_judge_t - delta, 0.0)
	_prof_t -= delta
	if dist < 0.05 or not _may_jump(goal):
		return
	var dn := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z) / dist
	if _roof and _roof_age >= 0.3:
		var drop := _roof_drop(dn, dist)
		if not drop.is_empty():
			_take_off(dn, drop, false)
			return
	if _prof_t <= 0.0 or (not _prof.is_empty() and dn.dot(_prof["dn"]) < COS_TURN):
		_prof = _profile(dn)
		_prof_t = 0.07 if _prof.is_empty() else 0.5
	if _prof.is_empty() or bool(_prof["done"]):
		return
	var f := _along(_prof["face"], dn)
	if f < -0.3:
		_prof = {}   # passed
		_prof_t = 0.0
		return
	if f > 3.5 or (f > dist and goal.y - global_position.y < 1.5):
		return   # far, or behind him
	if not _roof and not bool(_prof["brk"]):
		if _judge_t <= 0.0:
			_judge(goal, dist)
		if _judge_t <= 0.0 or not _over:
			return   # round it: her path, no jump
	if float(_prof["h"]) >= NECK * model.scale.y:
		if interceptor or f > 2.6:
			return
		_start_prep(dn)
		return
	var v := speed * pace * slow
	if f - BODY_RADIUS - 0.03 > v * (_rise_time(float(_prof["h"]), 0.3) + delta):
		return   # not yet: the run carries her to the take-off at full speed
	_prof["done"] = true
	var plan := _plan_now(dn, v, 0.3)
	if not plan.is_empty():
		_take_off(dn, plan, true)
	elif not bool(_prof["brk"]):
		_give_up()


## No room for the flight (a canopy over it, no landing): round it, by the path, for a while.
func _give_up() -> void:
	_pause_t = 4.0
	_straight = false
	_over = false
	_detour = true
	_judge_t = JUDGE_T
	_repath_t = 0.0


## The obstacle on her line as points (so it stays in place while she moves): the face, the far face, the landing.
func _profile(dn: Vector3) -> Dictionary:
	var s := _survey(dn)
	if s.is_empty():
		return {}
	var o := global_position
	s["dn"] = dn
	s["face"] = o + dn * float(s["f"])
	s["pe"] = o + dn * float(s["edge"])
	s["pd"] = (o + dn * float(s["d"])) if float(s["d"]) >= 0.0 else o
	s["done"] = false
	return s


## Distance along dn from her, to a point (flat).
func _along(p: Vector3, dn: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).dot(Vector2(dn.x, dn.z))


## The flight over the kept profile from where she stands now.
func _plan_now(dn: Vector3, v: float, clear: float) -> Dictionary:
	var f := _along(_prof["face"], dn)
	var edge := _along(_prof["pe"], dn)
	var d := _along(_prof["pd"], dn) if float(_prof["d"]) >= 0.0 else -1.0
	return _plan_flight(dn, f, edge, float(_prof["h"]), d, float(_prof["hl"]), v, clear)


## The first obstacle on her line within 4 m, as distances along dn from her feet: f (near face), h (top),
## edge (far face), and a landing on the ground beyond it (d, hl) when one is found within 6 m (else d = -1).
## {}: nothing to jump (a post, a wall, too tall, too low).
func _survey(dn: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var o := global_position
	var solid := Game.LAYER_WORLD | Game.LAYER_VEHICLE
	var mask := solid | Game.LAYER_BREAKABLE   # a breakable fence does not stop her walking: always jumped
	var f := -1.0
	var brk := false
	for lift: float in [0.35, 0.8]:   # shin height and rail height
		var q := PhysicsRayQueryParameters3D.create(o + Vector3.UP * lift, o + Vector3.UP * lift + dn * 4.0, mask)
		q.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty() and absf(hit["normal"].y) < 0.5:
			var fd := Vector2(hit["position"].x - o.x, hit["position"].z - o.z).length()
			if f < 0.0 or fd < f:
				f = fd
				brk = _is_breakable(hit)
	if f < 0.0 or not _wide(dn, f, mask):   # a post, a sign, a trunk: run round
		return {}
	# nothing tall on the way (a tree, a high house, the wall round the town)
	var top := Vector3.UP * (JUMP_MAX + 0.2)
	var hz := PhysicsRayQueryParameters3D.create(o + top, o + top + dn * (f + 4.5), solid)
	hz.exclude = [get_rid()]
	if not space.intersect_ray(hz).is_empty():
		return {}
	var h := 0.0
	var edge := f
	var d := -1.0
	var hl := 0.0
	var s := f + 0.02
	while s <= f + 6.0:
		var yr := _surface(dn, s, mask)
		if yr != INF and yr > 0.5:
			h = maxf(h, yr)
			edge = s
		elif yr == INF:
			edge = s   # a drop
		elif s >= edge + BODY_RADIUS + 0.25 and _fits(o + dn * s + Vector3.UP * yr):
			d = s
			hl = yr
			break
		s += 0.35
	if h < 0.45 or h > JUMP_MAX:
		return {}
	return {"f": f, "h": h, "edge": edge, "d": d, "hl": hl, "brk": brk}


## Height of the first surface down from above at distance s along dn from her feet; INF: none.
func _surface(dn: Vector3, s: float, mask: int, depth := 3.5) -> float:
	var p := global_position + dn * s
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * (JUMP_MAX + 0.2), p + Vector3.DOWN * depth, mask)
	q.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return INF
	return float(hit["position"].y - global_position.y)


## Both sides, 0.6 m off her line at knee height, hit the same thing within a metre past f: a wall-like obstacle.
func _wide(dn: Vector3, f: float, mask: int) -> bool:
	var side := Vector3(-dn.z, 0.0, dn.x)
	var space := get_world_3d().direct_space_state
	for sg: float in [-1.0, 1.0]:
		var o := global_position + side * (0.6 * sg) + Vector3.UP * 0.35
		var q := PhysicsRayQueryParameters3D.create(o, o + dn * (f + 1.0), mask)
		q.exclude = [get_rid()]
		if space.intersect_ray(q).is_empty():
			return false
	return true


func _is_breakable(hit: Dictionary) -> bool:
	var col = hit["collider"]
	return col is CollisionObject3D and (col.collision_layer & Game.LAYER_BREAKABLE) != 0


## Room for the body with her feet at p (no house, nothing solid in the capsule).
func _fits(p: Vector3) -> bool:
	var map_b: MapBuilder = Game.map as MapBuilder
	# lifted off the roof top: a point exactly on it counts as inside the house
	if map_b != null and map_b.in_building(p + Vector3.UP * 0.2, BODY_RADIUS):
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body_capsule()
	q.transform = Transform3D(Basis(), p + Vector3.UP * (BODY_HEIGHT * 0.5 + 0.08))
	q.collision_mask = Game.LAYER_WORLD | Game.LAYER_VEHICLE
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Time to rise past the top of an obstacle of height h (with clearance clear): the first part of the flight.
func _rise_time(h: float, clear: float) -> float:
	var vy := sqrt(40.0 * (h + clear))
	var root := sqrt(maxf(vy * vy - 40.0 * (h + 0.06), 0.0))
	return (vy - root) / 20.0


## One flight over the obstacle (or onto/beyond it). The height is ballistic (gravity 20); the horizontal
## distance is in three parts: [0, t1] 0..s1 (not nearer to the face than s1 before the rise), [t1, t2] s1..s2
## (over the obstacle, past its far face at t2), [t2, T] s2..d (down to the landing). Keys: vy, T, t1, t2,
## s1, s2, d, hl, onto, v1, v2, v3, h, clear. {} when no clearance fits.
func _flight_fit(dn: Vector3, f: float, edge: float, h: float, d: float, hl: float, onto: bool, v: float, clear: float) -> Dictionary:
	var s1 := maxf(f - BODY_RADIUS - 0.03, 0.0)
	var c := h + 0.06   # the feet over the top
	var top := maxf(h, hl) if onto else h
	var cl := clear
	while cl <= MAX_CLEAR + 0.001:
		var H := top + cl
		var vy := sqrt(40.0 * H)
		var T := vy / 20.0 + sqrt(2.0 * (H - hl) / 20.0)
		var root := sqrt(maxf(vy * vy - 40.0 * c, 0.0))
		var t1 := (vy - root) / 20.0
		var t2 := T if onto else (vy + root) / 20.0
		# part 1 at the run speed (or slower: a take-off from a stand, or closer than a run-rise); she is at v1 * t1 <= s1
		var v1 := minf(s1 / maxf(t1, 0.01), v if v > 0.0 else 6.0)
		var s1e := v1 * t1
		# past the far face by t2, and never slower than she ran
		var s2 := d if onto else maxf(edge + BODY_RADIUS + 0.03, s1e + v * (t2 - t1))
		var dd := d if onto else maxf(d, s2 + v * (T - t2))
		var v2 := (s2 - s1e) / maxf(t2 - t1, 0.01)
		var v3 := 0.0 if onto else (dd - s2) / maxf(T - t2, 0.01)
		if v2 <= MAX_JUMP_VH:
			var p := {"vy": vy, "T": T, "t1": t1, "t2": t2, "s1": s1e, "s2": s2, "d": dd, "hl": hl, "onto": onto,
				"v1": v1, "v2": v2, "v3": v3, "h": h, "clear": cl}
			if _flight_free(dn, p):
				return p
		cl += 0.15
	return {}


## On top of the obstacle: the farthest landing (within 2 m of the face) where a body fits on a roof.
func _flight_top(dn: Vector3, f: float, edge: float, h: float, v: float, clear: float) -> Dictionary:
	var solid := Game.LAYER_WORLD | Game.LAYER_VEHICLE
	for x: float in [2.0, 1.6, 1.2, 0.9]:
		var dx: float = f + x
		var hx := _surface(dn, dx, solid)
		if hx == INF or hx <= 0.5 or hx > JUMP_MAX or not _fits(global_position + dn * dx + Vector3.UP * hx):
			continue
		var p := _flight_fit(dn, f, edge, h, dx, hx, true, v, clear)
		if not p.is_empty():
			return p
	return {}


## The flight over an obstacle at distance f with its top h: through (landing at d on the ground at hl) first,
## then on top. d < 0: there is no landing beyond it (on top only). {} when neither fits.
func _plan_flight(dn: Vector3, f: float, edge: float, h: float, d: float, hl: float, v: float, clear: float) -> Dictionary:
	if d >= 0.0:
		var p := _flight_fit(dn, f, edge, h, d, hl, false, v, clear)
		if not p.is_empty():
			return p
	return _flight_top(dn, f, edge, h, v, clear)


## Along the flight at time t (distance from the take-off, along dn).
func _flight_s(p: Dictionary, t: float) -> float:
	if t < float(p["t1"]):
		return float(p["v1"]) * t
	if t < float(p["t2"]):
		return float(p["s1"]) + float(p["v2"]) * (t - float(p["t1"]))
	return float(p["s2"]) + float(p["v3"]) * (t - float(p["t2"]))


## The body's capsule at 7 points of the flight (not the start and the end), and the landing: the ground at hl
## and room for the body there.
func _flight_free(dn: Vector3, p: Dictionary) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body_capsule()
	q.collision_mask = Game.LAYER_WORLD | Game.LAYER_VEHICLE
	q.exclude = [get_rid()]
	var lift := Vector3.UP * (BODY_HEIGHT * 0.5)
	var T: float = p["T"]
	for k in range(1, 8):
		var t := T * k / 8.0
		var s := _flight_s(p, t)
		var y := float(p["vy"]) * t - 10.0 * t * t
		q.transform = Transform3D(Basis(), global_position + dn * s + Vector3.UP * y + lift)
		if not space.intersect_shape(q, 1).is_empty():
			return false
	var d := float(p["d"])
	var yl := _surface(dn, d, Game.LAYER_WORLD | Game.LAYER_VEHICLE, 4.5)
	if yl == INF or absf(yl - float(p["hl"])) > 0.3:
		return false
	return _fits(global_position + dn * d + Vector3.UP * yl)


## A roof's edge (no floor 0.5 m ahead) with a free place below: a small hop off it, no obstacle.
func _roof_drop(dn: Vector3, dist: float) -> Dictionary:
	var solid := Game.LAYER_WORLD | Game.LAYER_VEHICLE
	var ahead := _surface(dn, 0.5, solid, 6.0)   # deep enough to see the roof itself (her feet are at its level)
	if ahead != INF and ahead > -0.5:
		return {}
	var v := clampf((dist - 1.0) / 0.9, 1.5, maxf(speed * pace * slow, 3.0))   # down by him, not past him
	for dd: float in [1.0, 1.5, 2.0, 2.5, 3.0]:
		var hl := _surface(dn, dd, solid, 6.0)
		if hl == INF or hl > -0.5:
			continue
		var p := _flight_fit(dn, BODY_RADIUS + 0.03, 0.5, 0.0, dd, hl, false, v, 0.35)
		if not p.is_empty():
			return p
	return {}


## Start of the crouch before a high jump: she stops by the obstacle, then flies from where she stands.
func _start_prep(dn: Vector3) -> void:
	state = S.PREP
	_state_t = 0.0
	_prep_t = 0.0
	_jump_dir = dn
	_prep_dur = lerpf(0.28, 0.6, clampf((float(_prof["h"]) - NECK) / (JUMP_MAX - NECK), 0.0, 1.0))
	Audio.play_at("granny_jump", global_position, -4.0, 0.1)


func _prep(delta: float) -> float:
	velocity.x = lerpf(velocity.x, 0.0, delta * 6.0)
	velocity.z = lerpf(velocity.z, 0.0, delta * 6.0)
	_face(_jump_dir, delta * 12.0)
	_prep_t += delta
	if _prep_t < _prep_dur:
		return 0.0
	var plan := {}
	if not _prof.is_empty() and legs_left() == 2:   # a leg may have been shot off meanwhile
		plan = _plan_now(_jump_dir, 0.0, 0.6)
	if plan.is_empty():
		state = S.CHASE
		_prof = {}
		_give_up()
		return 0.0
	_take_off(_jump_dir, plan, false)
	return 0.0


## Takes off on a flight plan: the vertical speed is the plan's, gravity does the rest.
func _take_off(dn: Vector3, p: Dictionary, low: bool) -> void:
	_plan = p
	state = S.VAULT
	_state_t = 0.0
	_jump_dir = dn
	_jump_t = 0.0
	_jump_T = float(p["T"])
	_jump_low = low
	_jump_settle = 0.0
	jumps += 1
	var v1 := float(p["v1"])
	velocity = Vector3(dn.x * v1, float(p["vy"]), dn.z * v1)
	var land := global_position + dn * float(p["d"])
	land.y = global_position.y + float(p["hl"])
	last_jump = {"h": p["h"], "prep": 0.0 if low else _prep_dur, "onto": p["onto"], "from": global_position, "to": land}
	if low:
		Audio.play_at("granny_jump", global_position, -12.0, 0.1)


## Horizontal speed of the current part of the flight.
func _seg_speed(t: float) -> float:
	if t < float(_plan["t1"]):
		return float(_plan["v1"])
	if t < float(_plan["t2"]):
		return float(_plan["v2"])
	return float(_plan["v3"])


func _vault(delta: float) -> float:
	if _jump_settle > 0.0:
		_jump_settle -= delta
		velocity.x = lerpf(velocity.x, 0.0, delta * 12.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 12.0)
		if _jump_settle <= 0.0:
			state = S.CHASE
		return 0.0
	_jump_t += delta
	var seg := _seg_speed(_jump_t)
	velocity.x = _jump_dir.x * seg
	velocity.z = _jump_dir.z * seg
	_face(_jump_dir, delta * 6.0)
	_grab((target.global_position - global_position) * Vector3(1, 0, 1))
	if state != S.VAULT:
		return seg   # shouldered aside
	if (is_on_floor() and _jump_t > maxf(float(_plan["t1"]), 0.1)) or _jump_t > _jump_T + 0.5:
		_land()
	return seg


## Down: on the floor after the rise (over the obstacle, or on top of it), or the flight's time is out.
func _land() -> void:
	var on := is_on_floor()
	if on and bool(_plan["onto"]) and global_position.y > float(last_jump["to"].y) - 0.4:
		_roof = true
		_roof_y = global_position.y
		_roof_still = 0.0
		_roof_age = 0.0
	elif on and _roof and global_position.y > _roof_y:
		_roof_y = global_position.y   # a higher roof
		_roof_age = 0.0
	if on and not _jump_low:
		_jump_settle = 0.22   # a short crouch on the landing
	else:
		state = S.CHASE


## Timers and the roof (the states themselves run in _prep and _vault).
func _jump_tick(delta: float) -> void:
	_pause_t = maxf(_pause_t - delta, 0.0)
	_choose_t = maxf(_choose_t - delta, 0.0)
	if state != S.PREP and state != S.VAULT:
		_jump_settle = 0.0
	if _roof:
		_roof_age += delta
		if is_on_floor() and global_position.y < _roof_y - 0.4:
			_roof = false   # down on the ground (a drop off the edge lands at least 0.5 m lower)
		elif is_on_floor() and Vector2(velocity.x, velocity.z).length() < 0.5:
			_roof_still += delta
			if _roof_still > 3.0:
				# stuck up there: by the path again, it leads off the nearest edge
				_roof = false
				_straight = false
		else:
			_roof_still = 0.0


## Back to plain running (a resume after a fall, or a fresh start).
func _jump_reset() -> void:
	_straight = false
	_roof = false
	_jump_settle = 0.0
	_pause_t = 0.0
	_judge_t = 0.0
	_prof = {}
	if state == S.PREP or state == S.VAULT:
		state = S.CHASE


## Jump pose by state, blended in by _jump_pose: [lean, body drop, leg swing, reach left arm, reach right arm].
func _jump_target(s: float) -> Array:
	if _jump_settle > 0.0:
		var k := _jump_settle / 0.22
		return [0.5 * k, -0.28 * k, 0.5 * k, -0.4, -0.4]
	if state == S.PREP:
		var kp := clampf(_state_t / maxf(_prep_dur, 0.01), 0.0, 1.0)
		return [0.6 + 0.3 * kp, -0.33 * kp + _twitch.y * 0.02 * kp, 0.45 * kp, 0.9 + 0.1 * s, 0.9 + 0.1 * s]
	var p := clampf(_jump_t / maxf(_jump_T, 0.01), 0.0, 1.0)
	if _jump_low:
		# a short nod, legs tucked forward, one arm up
		return [0.3 * sin(PI * p), 0.0, 0.75, -2.8, -1.0]
	# high: stretched on the way up, tucked at the top, legs forward on the way down
	return [lerpf(-0.3, 0.2, smoothstep(0.25, 0.55, p)), 0.0, lerpf(-0.6, 0.9, smoothstep(0.45, 0.75, p)), -2.9, -2.9]


# ------------------------------------------------------------------ procedural animation

## Aim the palm from the fixed shoulder. The offset is for the right arm at rest.
func reach(arm: String, target_global: Vector3, palm := Vector3(0.143, -0.45, -0.169)) -> Vector3:
	if not parts.has(arm):
		return target_global
	var node := parts[arm]
	var shoulder := rest[arm]
	if arm == "Arm_L":
		palm.x = -palm.x
	var parent := node.get_parent() as Node3D
	var to := parent.to_local(target_global) - shoulder.origin
	if not to.is_zero_approx() and not palm.is_zero_approx():
		var swing := Quaternion((shoulder.basis * palm).normalized(), to.normalized())
		shoulder.basis = Basis(swing) * shoulder.basis
	node.transform = shoulder
	return node.to_global(palm)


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
	elif state == S.CHOKED:
		lean = -0.25
	elif blinded:
		lean = 0.28 + 0.06 * s
	if steroid:
		var door: Vector3 = Game.map.yarche.to_local(global_position)
		var low := 1.0 - smoothstep(1.1, 3.2, absf(door.z + 7.86)) if absf(door.x) < 3.0 else 0.0
		_duck = move_toward(_duck, low, delta * 8.0)
		lean += 0.9 * _duck
		body_y -= 0.25 * _duck
	# the jump pose blends in and out, so it flows from the run and back
	var jt: Array = []
	_jump_pose = move_toward(_jump_pose, 1.0 if (state == S.PREP or state == S.VAULT) else 0.0, delta * 6.0)
	if _jump_pose > 0.0:
		jt = _jump_target(s)
		lean = lerpf(lean, jt[0], _jump_pose)
		body_y = lerpf(body_y, jt[1], _jump_pose)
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
			if _jump_pose > 0.0:
				swing = lerpf(swing, jt[2], _jump_pose)
			parts[leg].transform = Transform3D(Basis(Vector3.RIGHT, swing) * lr.basis, lr.origin)
		if parts.has(arm):
			var ar: Transform3D = rest[arm]
			if (blinded or state == S.CHOKED) and parts.has("Head"):
				# One rigid mesh per arm: aim the palm at the moving eye and foreshorten the sleeve.
				var rub := sin(_phase * 3.5 + sgn)
				var eye := Vector3(-sgn * (0.055 + rub * 0.018), 0.165 + rub * 0.014, -0.16)
				if state == S.CHOKED:
					eye = Vector3(-sgn * (0.07 + rub * 0.012), -0.03, -0.09)   # both hands at her throat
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
			elif state == S.LEAP or state == S.FLEE:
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
			if _jump_pose > 0.0:
				reach = lerpf(reach, jt[3 + side], _jump_pose)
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
			Effects.ground_splat(global_position + global_basis.z * 0.6 * size * _flinch_dir, 2.0 * size)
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
