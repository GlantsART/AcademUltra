class_name DeathSequence
extends Node
## Decapitation: the camera is the head — it flies off, rolls and comes to rest on the snow
## next to the body, which collapses a couple of seconds later. Then the caption.

var head: RigidBody3D
var cam: Camera3D
var body: Node3D
var _faller: Player  # killed in the air: falls until it lands, then the body topples
var t := 0.0
var _look_target := Vector3.ZERO
var _settled_basis := Basis.IDENTITY
var _start_basis := Basis.IDENTITY
var _body_gain_db := 0.0


static func play(player: Player, cause: String, attacker: Node3D) -> void:
	var seq := DeathSequence.new()
	seq.name = "DeathSequence"
	player.get_parent().add_child(seq)
	seq._start(player, cause, attacker)


func _start(player: Player, cause: String, attacker: Node3D) -> void:
	var world := player.get_parent() as Node3D
	cam = player.camera
	var eye := cam.global_position
	var away := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	if attacker and is_instance_valid(attacker):
		var d := eye - attacker.global_position
		d.y = 0.0
		if d.length() > 0.1:
			away = d.normalized()

	# the headless body
	body = Models.instance("anton")
	world.add_child(body)
	body.global_position = Vector3(player.global_position.x, player.global_position.y, player.global_position.z)
	body.rotation.y = player.rotation.y
	var h := Models.find(body, "Head")
	if h:
		h.visible = false
	var torso := Models.find(body, "Torso")
	var neck := Vector3(0, 1.5, 0)
	if h:
		neck = body.to_local(h.global_position)
	Effects.blood_spurt(body, neck, Vector3.UP, 5.0)
	Effects.blood_burst(eye, Vector3.UP + away, 80, true)
	player.collision_layer = 0
	if player.is_on_floor():
		player.collision_mask = 0
	else:
		_faller = player   # keeps its world / vehicle mask and falls on until it lands (_physics_process)

	# the head
	head = RigidBody3D.new()
	head.collision_layer = Game.LAYER_DEBRIS
	head.collision_mask = Game.LAYER_WORLD
	head.mass = 4.5
	head.angular_damp = 2.5
	head.linear_damp = 0.4
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.14
	cs.shape = sp
	head.add_child(cs)
	world.add_child(head)
	head.global_position = eye
	cam.reparent(head, true)
	head.linear_velocity = away * 3.2 + Vector3.UP * 3.8
	head.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
	_start_basis = cam.global_basis

	# Keep the blast audible through the fall and the music cue on a timeout.
	var blast := cause == "explosion"
	if blast:
		_body_gain_db = -17.0
	Audio.play("player_death", 2.0 + _body_gain_db, 0.0)
	Audio.stop_music()
	Audio.stop_loop("siren_loop")
	var caption := Game.TEXT_DEATH
	if cause == "forest":
		caption = Game.TEXT_FOREST
	elif blast:
		caption = Game.TEXT_TIMEOUT
	elif cause == "drone":
		caption = Game.TEXT_DRONE
	elif cause == "rocket":
		caption = "Бабка успела перезарядиться"
	Game.set_state(Game.State.DEAD)
	if Game.hud:
		Game.hud.show_death(caption, 2.8)
	var tw := create_tween()   # dies with the scene: no such music in the main menu
	tw.tween_interval(2.8)
	tw.tween_callback(func(): Audio.play("music_death", -7.0 if blast else -2.0, 0.0))

	# on the ground the body falls after a couple of seconds, in the air right after it lands
	if _faller == null:
		_topple(1.9)
	_look_target = body.global_position + Vector3.UP * 0.9


## The headless body collapses after `delay` seconds.
func _topple(delay: float) -> void:
	var fall_dir := -1.0 if randf() < 0.5 else 1.0
	var tw := body.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func(): Audio.play_at("land", body.global_position, 2.0 + _body_gain_db))
	tw.tween_property(body, "rotation:x", fall_dir * 1.5, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(body, "position:y", body.position.y + 0.12, 0.55)
	tw.tween_callback(func():
		Effects.ground_splat(body.global_position + body.global_basis.z * -fall_dir * 0.6, 2.6)
		Audio.play_at(Audio.pick("gore_splat", 3), body.global_position, _body_gain_db))


## A player killed in the air falls to the ground as a normal capsule; the body model follows it.
func _physics_process(delta: float) -> void:
	if _faller == null or not is_instance_valid(_faller):
		return
	_faller.velocity.y -= Player.GRAVITY * delta
	_faller.move_and_slide()
	body.global_position = _faller.global_position
	if _faller.is_on_floor():
		_faller.velocity = Vector3.ZERO
		_faller.collision_mask = 0
		_faller = null
		_topple(0.0)


func _process(delta: float) -> void:
	if head == null or not is_instance_valid(head):
		return
	t += delta
	# aim at the chest, lower as the body tilts (also right after an early landing)
	_look_target = body.global_position + Vector3.UP * lerpf(0.9, 0.3, clampf(absf(body.rotation.x) / 1.5, 0.0, 1.0))
	# first the head tumbles freely (camera follows the rigid body), then it settles lying on its side
	if t > 0.9:
		var k := clampf((t - 0.9) / 1.4, 0.0, 1.0)
		var to := _look_target - cam.global_position
		if to.length() > 0.2:
			var want := Basis.looking_at(to.normalized(), Vector3.UP)
			want = want * Basis(Vector3.FORWARD, deg_to_rad(68.0))
			cam.global_basis = cam.global_basis.slerp(want.orthonormalized(), clampf(k * delta * 6.0 + k * 0.02, 0.0, 1.0))
	if t > 1.6 and head.linear_velocity.length() < 0.6:
		head.freeze = true
