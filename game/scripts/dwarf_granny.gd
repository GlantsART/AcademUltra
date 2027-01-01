class_name DwarfGranny
extends Granny
## A knee-high granny with a big head: harmless, and runs from the player as fast as her legs carry her.
## Fifteen of them share a classroom with an ordinary granny (Order67). One sees him and the whole pack scatters:
## round the desks, out of the door, past his legs when there is nowhere else to go.
## There can be hundreds of them: no hit areas (only the light sword meets them) and a cheap search for the way,
## a fan of short rays instead of the navigation mesh, which does not reach in between the desks.

signal killed

const SIZE := 0.45
const HEAD := 1.45            # times bigger than the rest of her
const RADIUS := 0.17
const HEIGHT := 0.62
const SEE := 8.0
const CALM := 14.0            # further than this from him she stops
const LOOK := 3.5             # m, the rays
const DIRS := 12
const VOICE := 1.7            # pitch
const SPEED := Vector2(5.0, 6.8)   # he walks at 9

static var _small: CapsuleShape3D
static var _part_boxes := {}   # variant/part -> AABB
static var _squeak_at := 0     # ms: a pack does not scream with fifteen voices at once

var pack: Array[DwarfGranny] = []
var _run := Vector3.ZERO
var stroll := false            # toddles about while nothing frightens her (the corridors)
var _idle_t := 0.0
var _think := randf() * 0.25
var _ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, Game.LAYER_WORLD)


func _ready() -> void:
	if prepared_rig == null:
		prepared_rig = prepare_rig(variant, false)
	super()
	size = SIZE
	lone = true
	speed = randf_range(SPEED.x, SPEED.y)
	model.scale = Vector3.ONE * SIZE * randf_range(0.9, 1.12)
	if rest.has("Head"):
		rest["Head"].basis = (rest["Head"].basis as Basis).scaled(Vector3.ONE * HEAD)
		parts["Head"].transform = rest["Head"]
	if _small == null:
		_small = CapsuleShape3D.new()
		_small.radius = RADIUS
		_small.height = HEIGHT
	for c in get_children():
		if c is CollisionShape3D:
			c.shape = _small
			c.position.y = HEIGHT * 0.5


## Only the bounds, for the flying pieces.
func _attach_hitbox(p: String) -> void:
	var key := "%d/%s" % [variant, p]
	if not _part_boxes.has(key):
		_part_boxes[key] = _part_box(parts[p])
	boxes[p] = _part_boxes[key]


func start_chase(_alarm := false) -> void:
	pass


## No credit: the dwarfs have a count of their own (Order67).
func _die(dir: Vector3, gibbed: bool, quiet := false, _credit := true) -> void:
	if not is_alive():
		return
	super(dir, gibbed, quiet, false)
	killed.emit()


func _say(sound: String, volume_db := 0.0, pitch_var := 0.12) -> void:
	var now := Time.get_ticks_msec()
	if now - _squeak_at < 90:
		return
	_squeak_at = now
	Audio.play_at(sound, global_position, volume_db - 3.0, pitch_var, VOICE)


func flee() -> void:
	if state == S.WANDER:
		state = S.FLEE
		_think = randf() * 0.15


func _physics_process(delta: float) -> void:
	if state != S.WANDER and state != S.FLEE:
		super(delta)   # choked, dying, dead
		return
	if not is_instance_valid(target):
		return
	var to := target.global_position - global_position
	var level := absf(to.y) < 2.2
	to.y = 0.0
	var dist := to.length()
	_think -= delta
	if _think <= 0.0:
		_think = randf_range(0.16, 0.28)
		if state == S.WANDER:
			if level and dist < SEE and not _wall_between():
				_say(Audio.pick("granny_scream", 4), -2.0)
				for d in pack:
					if is_instance_valid(d):
						d.flee()
				flee()
		elif dist > CALM or not level:
			state = S.WANDER
		if state == S.FLEE:
			_run = _way_out()
	_scream_t -= delta
	if _scream_t <= 0.0 and state == S.FLEE:
		_scream_t = randf_range(4.0, 12.0)
		_say(Audio.pick("granny_scream", 4), -6.0)
	var v := _run * speed if state == S.FLEE else Vector3.ZERO
	if stroll and state == S.WANDER:
		v = _toddle(delta)
	velocity.x = lerpf(velocity.x, v.x, minf(delta * 9.0, 1.0))
	velocity.z = lerpf(velocity.z, v.z, minf(delta * 9.0, 1.0))
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	move_and_slide()
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if state == S.FLEE and is_on_wall() and hspeed < 1.0:
		_think = minf(_think, 0.05)
	_face(velocity if hspeed > 0.6 or stroll and hspeed > 0.2 else to, delta * 12.0)
	_animate(delta, hspeed)


## A few steps in a free direction, then she stands for a while.
func _toddle(delta: float) -> Vector3:
	_idle_t -= delta
	if _idle_t <= 0.0:
		_idle_t = randf_range(1.0, 3.5)
		_run = Vector3.ZERO
		if randf() < 0.7:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			_ray.from = global_position + Vector3.UP * 0.3
			_ray.to = _ray.from + dir * 2.2
			if get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
				_run = dir
	elif is_on_wall():
		_run = Vector3.ZERO
	return _run * 1.1


## The direction that ends furthest from him. Running through his legs costs a lot, so she does it only when cornered.
func _way_out() -> Vector3:
	var space := get_world_3d().direct_space_state
	var here := Vector2(global_position.x, global_position.z)
	var he := Vector2(target.global_position.x, target.global_position.z)
	var from := global_position + Vector3.UP * 0.3
	var best := Vector3.ZERO
	var best_score := -INF
	_ray.from = from
	for i in DIRS:
		var a := _seed + TAU * i / DIRS
		var dir := Vector3(cos(a), 0.0, sin(a))
		_ray.to = from + dir * LOOK
		var hit := space.intersect_ray(_ray)
		var clear := LOOK if hit.is_empty() else maxf(from.distance_to(hit.position) - RADIUS - 0.08, 0.0)
		var end := here + Vector2(dir.x, dir.z) * clear
		var score := end.distance_to(he) + clear * 0.3 + dir.dot(_run) * 0.7 + randf() * 0.5
		if end.distance_to(he) < here.distance_to(he) or Vector2(dir.x, dir.z).dot(he - here) > 0.0:
			var near := Geometry2D.get_closest_point_to_segment(he, here, end).distance_to(he)
			if near < 1.5:
				score -= 5.0
		if score > best_score:
			best_score = score
			best = dir * minf(clear / 0.4, 1.0)   # in a corner she stays there and trembles
	# not all in one heap
	for d in pack:
		if is_instance_valid(d) and d != self:
			var off := global_position - d.global_position
			off.y = 0.0
			var l := off.length()
			if l < 0.45:
				best += (off / l if l > 0.01 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))) * (0.45 - l)
	return best.limit_length(1.0)
