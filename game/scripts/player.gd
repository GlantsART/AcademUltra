class_name Player
extends CharacterBody3D
## First-person student Anton: fast movement, dash with i-frames and weapon slots.

signal died(cause: String)

var blast_air := false   # thrown up by his own shotgun, not landed yet
var hands_busy := false  # a glass in them: no stream (mission_bar.gd)
var _paused_at := 0
var super_air := false   # flies on a super dash, not landed yet; both at once: the superboost

const WALK := 9.0
const ACCEL_GROUND := 80.0
const ACCEL_AIR := 20.0
const FRICTION := 12.0
const JUMP_V := 7.2
const GRAVITY := 22.0
const DASH_SPEED := 20.0
const DASH_TIME := 0.18
const DASH_EXIT_SPEED := WALK * 1.4  # speed an air dash is braked down to (at ACCEL_GROUND) once it ends
const DASH_CHARGES := 3
const MIRED_DASH := 0.6    # brine (mire): a dash in it has this much of the speed, a super dash does not work
const DASH_REGEN := 1.25  # seconds per charge (regen is delta / DASH_REGEN)
const EYE_HEIGHT := 1.62
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.0
const EYE_CROUCH := 0.75
const CROUCH_SPEED := 5.0  # m/s while crouched on the ground

# Super dash (Space + Shift): costs 2 of 3 charges, stronger and lifts you up.
const SUPER_COST := 2.0
const SUPER_SPEED := 28.0
const SUPER_TIME := 0.24
const SUPER_LIFT := 8.0
const SUPER_GRAVITY := 0.35  # fraction of GRAVITY applied while super dashing
const INPUT_WINDOW := 0.1  # seconds in which Space and Shift count as one chord

# Wall bounce (Space next to a wall in the air): once per airtime.
const WALL_REACH := 0.85
const WALL_UP := 8.4
const WALL_PUSH := 9.0

# Fast fall (Ctrl in the air) and slide (Ctrl on the ground).
const SLAM_START := 14.0
const SLAM_SPEED := 40.0
const SLAM_ACCEL := 90.0
const SLIDE_START := 12.0  # speed boost when a slide begins (limited by cooldown)
const SLIDE_MAX := 24.0  # above this a slide bleeds speed faster (fast dash / super dash slides)
const SLIDE_CAP := SUPER_SPEED  # upper limit of a slide's starting speed (a super dash)
const DASH_SLIDE_CAP := 16.0  # starting speed limit of a slide that continues an ordinary dash's inertia
const SLIDE_END := 6.0
const SLIDE_FRICTION := 9.0
const SLIDE_EXCESS_DECEL := 1.5  # extra 1/s of braking per m/s above SLIDE_MAX (smooth, not a cut)
const SLIDE_SUPER_DECEL := 1.5  # multiplier of the whole slide friction for a slide that follows a super dash
const SLIDE_RESTART_SPEED := 2.0  # below this (and no WASD) Ctrl on the ground is only a crouch
const SLIDE_STEER := 2.5
const SLIDE_COOLDOWN := 1.2
const SLIDE_JUMP_V := 7.6
const AIR_CARRY_MAX := 24.0  # horizontal speed cap after slide jump / wall bounce
const AIR_CARRY_DECEL := 0.3  # air braking multiplier while overspeed is carried
const SLIDE_LOOP_DB := -9.0
## Loudness of the steps by what is under his feet (MapBuilder.surface); the recordings are levelled to each other.
const STEP_DB := {&"snow": -9.0, &"asphalt": -10.0, &"stone": -10.0, &"tile": -11.0, &"lino": -12.0, &"ice": -9.0}
const SLIDE_FADE := 0.12  # seconds to fade the slide loop in/out
const SLAM_DIP := 0.34
const SLIDE_FX_AHEAD := 1.2  # slide spray distance in front of the player (fixed, not speed-dependent)
const SLIDE_FX_SIDE := 0.65  # slide spray offset to each side
const MoveFx := preload("res://scripts/movement_effects.gd")
const Piss := preload("res://scripts/piss.gd")

# Riding the scooter (Scooter, stage 5 on): W/S throttle and brake, A/D steer, the view turns with it.
const RIDE_MAX := 16.5         # ~60 km/h: faster than a leaping granny flies (17 m/s only for a moment)
const RIDE_ACCEL := 6.5
const RIDE_BRAKE := 11.0
const RIDE_REVERSE := 2.5
const RIDE_COAST := 1.2
const RIDE_TURN := Vector2(2.4, 1.6)   # rad/s at a crawl and at full speed
const SWERVE_SPEED := 12.0     # Shift on the scooter: a jink sideways (steer side, else away from the nearest granny)
const SWERVE_DECAY := 30.0     # m/s² it fades with: ~2.4 m aside in 0.4 s
const SWERVE_SAFE := 0.4       # seconds no granny can take him
const RIDE_COURSE := 0.7       # s his course is averaged over: wagging the handlebar does not change it
# Drunk (the cider in Co.Mein): the view swims, now and then he lurches aside, shots go wide.
const LURCH_PUSH := 0.42  # sideways wish (x WALK) at the top of a lurch
const SOBER_WAVE := 5.5   # seconds between the waves of sobering up

var head: Node3D
var camera: Camera3D
var weapons: Weapons
var piss: Piss
var duel: Node:
	set(value):
		duel = value
		if value:
			_mired_t = 0.0
var rage: Node:
	set(value):
		rage = value
		if value:
			_mired_t = 0.0
var fury := 0.0
var breath_clock := 0.0
var _weapon_commands: Array[Callable] = []
var controls_enabled := false:
	set(value):
		controls_enabled = value
		if not value:
			# also covers the car (controls off, then PROCESS_MODE_DISABLED): no physics tick follows
			if _was_flying:
				_switch_flight(false)
			_sliding = false
			_slam = false
			_slide_queued = false
			_post_dash = false
			_super_slide = false
			_blast_carry = false
			_mired_t = 0.0
			_weapon_commands.clear()
			_stop_move_fx()
			if piss:
				piss.stop()
var is_dead := false
## A mounted gun (Minigun) while he stands behind it: it holds his body at its seat, turns his view and
## takes the fire button; his own guns are put away.
var mount: Node3D = null
## The scooter he rides (ride / dismount): he stays this body, standing on its deck, shotgun in one hand.
var vehicle: Scooter = null
## Order 67 (SUNC): the guns and the stream are put away; all he has is the light sword (LightSaber) he takes there.
var sword_only := false:
	set(value):
		if value == sword_only:
			return
		sword_only = value
		_weapon_commands.clear()
		piss.stop()   # unholsters: before the guns are put away
		weapons.set_holstered(value)
## 0 sober .. 1 drunk (get_drunk / sober_up).
var drunk := 0.0
var dash_charges := float(DASH_CHARGES)
var invulnerable_until := 0.0
## Developer flight (Game.flying): speeds in m/s.
const FLY_SPEED := 14.0
const FLY_FAST := 40.0
var _was_flying := false

var _yaw := 0.0
var _pitch := 0.0
var _dash_t := 0.0
var _mired_t := 0.0
var _dash_weak := false    # begun in brine
var _dash_dir := Vector3.ZERO
var _step_acc := 0.0
var _step_no := 0          # the variant heard last: never the same twice in a row
var _bob_t := 0.0
var _trauma := 0.0
var _recoil := 0.0
var _land_dip := 0.0
var _was_on_floor := true
var _fov_base := float(Prefs.values.fov)
var _look_delta := Vector2.ZERO
var _snow: GPUParticles3D
var _indoors := false
var _cs: CollisionShape3D
var _cap: CapsuleShape3D
var _clock := 0.0  # physics time, used for input buffering
var _eye_y := EYE_HEIGHT
var _crouched := false
var _sliding := false
var _slide_dir := Vector3.ZERO
var _slide_speed := 0.0
var _slide_cd := 0.0
var _slam := false
var _slide_queued := false  # Ctrl pressed during a dash, applied when it ends
var _super_slide := false  # the current/next slide comes from a super dash: brakes harder. Reset in _after_move
var _post_dash := false  # the dash's inertia is still being carried (set when a dash ends)
var _slam_fx: Array[CPUParticles3D] = []
var _slide_fx: Array[CPUParticles3D] = []
var _slide_fx_on := false
var _slide_loop: AudioStreamPlayer
var _slide_fade := 0.0
var _wall_ready := true
var _air_carry := false
var _dash_super := false
var _dash_blast := false  # a shotgun blast hit mid-dash: _dash_step keeps the real velocity instead of overwriting it
var _blast := Vector3.ZERO      # the last shotgun push and when (_blast_at): a dash starting within INPUT_WINDOW takes it along
var _blast_at := -100.0
var _blast_carry := false  # an angled blast is in the air: its horizontal speed is kept until landing / a wall
var _dash_press_at := -100.0
var _jump_press_at := -100.0
var _dash_paid_from := 0.0  # charges owned when the current dash was bought
var _ride_heading := 0.0
var _ride_speed := 0.0
var _ride_steer := 0.0
var ride_course := Vector3.ZERO   # where the ride goes on the whole, m/s: what the roadside grannies reckon with
var _swerve_v := Vector3.ZERO
var _drunk_goal := 0.0
var _drunk_rate := 0.25
var _sober_t := -1.0
var _sober_len := 1.0
var _drunk_t := 0.0
var _lurch_wait := 3.0
var _lurch_t := 0.0
var _lurch_len := 1.0
var _lurch_side := 1.0
var _hiccup_t := 6.0
var _drunk_fx: DrunkFx


func _ready() -> void:
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.BODY_MASK
	floor_snap_length = 0.4
	_cs = CollisionShape3D.new()
	_cap = CapsuleShape3D.new()
	_cap.radius = 0.4
	_cap.height = STAND_HEIGHT
	_cs.shape = _cap
	_cs.position.y = STAND_HEIGHT * 0.5
	add_child(_cs)

	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_HEIGHT
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = _fov_base
	camera.near = 0.03
	camera.far = 2500.0
	head.add_child(camera)
	camera.make_current()

	weapons = Weapons.new()
	weapons.name = "Weapons"
	weapons.player = self
	camera.add_child(weapons)
	piss = Piss.new()
	piss.name = "Piss"
	piss.weapons = weapons
	add_child(piss)
	_make_snowfall()
	_make_move_fx()
	_drunk_fx = DrunkFx.new()
	_drunk_fx.name = "DrunkFx"
	add_child(_drunk_fx)


## Reusable emitters and the slide loop, created once. Nothing is spawned per frame.
## invulnerable_until is real time: a pause must not eat the protection.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_paused_at = Time.get_ticks_msec()
	elif what == NOTIFICATION_UNPAUSED and _paused_at > 0:
		invulnerable_until += (Time.get_ticks_msec() - _paused_at) / 1000.0
		_paused_at = 0


func _make_move_fx() -> void:
	# hard-fall burst: a patch of ground ahead of the feet, crumbs and dust roll outward and low
	var slam_chunks := MoveFx.slam_chunks()
	slam_chunks.position = Vector3(0, 0.1, -1.3)
	var slam_powder := MoveFx.slam_powder()
	slam_powder.position = Vector3(0, 0.18, -1.3)  # dust sprites sit higher so their base doesn't cut the ground
	for p in [slam_chunks, slam_powder]:
		add_child(p)
		_slam_fx.append(p)
	# slide spray: crumb jets and low powder along the lower left / right of the view
	for side in [-1.0, 1.0]:
		var chunks := MoveFx.slide_chunks(side)
		chunks.position = Vector3(side * SLIDE_FX_SIDE, 0.05, -SLIDE_FX_AHEAD)
		var powder := MoveFx.slide_powder(side)
		powder.position = Vector3(side * SLIDE_FX_SIDE, 0.23, -SLIDE_FX_AHEAD)  # raised: no ground-cut line at the sprite base
		for p in [chunks, powder]:
			add_child(p)
			_slide_fx.append(p)
	Audio.get_stream("slam_snow")  # warm the cache so the first impact doesn't hitch
	_slide_loop = AudioStreamPlayer.new()
	_slide_loop.bus = "Effects"
	_slide_loop.name = "SlideLoop"
	_slide_loop.stream = Audio.get_stream("slide_snow_loop", true)
	_slide_loop.volume_db = -40.0
	add_child(_slide_loop)


## Slide loop volume/pitch and spray emission follow _sliding, with a short fade.
func _update_slide_fx(delta: float) -> void:
	var on := _sliding and controls_enabled and not is_dead and not _indoors
	if on != _slide_fx_on:
		_slide_fx_on = on
		for p in _slide_fx:
			p.emitting = on
	_slide_fade = move_toward(_slide_fade, 1.0 if on else 0.0, delta / SLIDE_FADE)
	if _slide_fade <= 0.0:
		if _slide_loop.playing:
			_slide_loop.stop()
		return
	if not _slide_loop.playing and _slide_loop.stream != null:
		_slide_loop.play()
	_slide_loop.volume_db = lerpf(-40.0, SLIDE_LOOP_DB, _slide_fade)
	_slide_loop.pitch_scale = lerpf(0.8, 1.3, clampf(_slide_speed / SLIDE_MAX, 0.0, 1.0))


## Immediate shut-off (death, controls off, car); the normal path fades out in _update_slide_fx.
func _stop_move_fx() -> void:
	_slide_fade = 0.0
	_slide_fx_on = false
	if _slide_loop and _slide_loop.playing:
		_slide_loop.stop()
	for p in _slide_fx:
		p.emitting = false


func _slam_impact() -> void:
	if not _indoors:
		for p in _slam_fx:
			p.restart()
			p.emitting = true
	_land_dip = SLAM_DIP
	add_trauma(0.4)
	camera.fov = _fov_base + 5.0
	Audio.play("land" if _indoors else "slam_snow", -4.0, 0.035)


func _make_snowfall() -> void:
	_snow = GPUParticles3D.new()
	_snow.amount = 900
	_snow.lifetime = 6.0
	_snow.preprocess = 6.0
	_snow.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(28, 1, 28)
	pm.direction = Vector3(0.3, -1, 0.1)
	pm.spread = 15.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, -0.4, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	_snow.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1, 1, 1, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.material = m
	_snow.draw_pass_1 = qm
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow.local_coords = false
	_snow.position = Vector3(0, 12, 0)
	add_child(_snow)


func set_look(yaw: float, pitch := 0.0) -> void:
	_yaw = yaw
	_pitch = pitch
	rotation.y = _yaw
	head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if rage and rage.handle_input(event):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and controls_enabled and mount:
		mount.aim_input((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and controls_enabled:
		var m := event as InputEventMouseMotion
		_yaw -= m.relative.x * Game.mouse_sensitivity
		_pitch = clampf(_pitch - m.relative.y * Game.mouse_sensitivity, -PI * 0.5, 1.5)
		_look_delta += m.relative
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not controls_enabled:
		return
	if duel:
		duel.handle_input(event)
		return
	if event.is_action_pressed("interact") and Game.director:
		Game.director.on_interact()
	# Resolve the whole batch on the physics tick: F may arrive after these events.
	if mount == null:
		if vehicle:
			pass   # one hand on the handlebar: the shotgun only
		elif event.is_action_pressed("weapon_1"):
			_weapon_commands.append(weapons.switch_to.bind(0))
		elif event.is_action_pressed("weapon_2"):
			_weapon_commands.append(weapons.switch_to.bind(1))
		elif event.is_action_pressed("weapon_3"):
			_weapon_commands.append(weapons.switch_to.bind(Weapons.SPECIAL_SLOT))
		elif event is InputEventMouseButton and event.pressed:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var step := 1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
				_weapon_commands.append(weapons.switch_to.bind(posmod(weapons.current + step, weapons.models.size())))
		if event.is_action_pressed("reload"):
			_weapon_commands.append(weapons.reload)
		if event.is_action_pressed("inspect"):
			_weapon_commands.append(weapons.inspect)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_update_drunk(delta)
	var map := Game.map as MapBuilder
	_indoors = map != null and map.indoors(global_position)
	_snow.visible = not _indoors   # no snowfall in the bar's cellar and in the school
	# Developer flight only on foot: a duel, a gun, the scooter, a rage and a controls-off scene keep the usual body
	var flying: bool = Game.flying() and controls_enabled and duel == null and mount == null and vehicle == null \
		and not (rage and rage.busy())
	if flying != _was_flying:
		_switch_flight(flying)
	if flying:
		_fly_step()
		_update_camera(delta, Vector2(velocity.x, velocity.z).length(), Input.get_vector("move_left", "move_right", "move_forward", "move_back"))
		_act(delta, false)
		return
	if duel:
		rotation.y = _yaw
		duel.step(delta)
		return
	if rage and rage.busy():
		rage.step(delta)
		return
	if mount:
		_mounted_step(delta)
		return
	if vehicle:
		_ride_step(delta)
		return
	var now := Time.get_ticks_msec() / 1000.0
	_clock += delta
	_slide_cd = maxf(_slide_cd - delta, 0.0)
	dash_charges = minf(DASH_CHARGES, dash_charges + delta / DASH_REGEN)
	if absf(dash_charges - roundi(dash_charges)) < 1e-9:
		dash_charges = roundi(dash_charges)  # float drift: 75 ticks at 60 Hz must give exactly 1.0
	if Game.cheat(&"endless_dash"):
		dash_charges = float(DASH_CHARGES)

	var input := Vector2.ZERO
	var dash_pressed := false
	var jump_pressed := false
	var slide_pressed := false
	var slide_held := false
	if controls_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		dash_pressed = Input.is_action_just_pressed("dash")
		jump_pressed = Input.is_action_just_pressed("jump")
		slide_pressed = Input.is_action_just_pressed("slide")
		slide_held = Input.is_action_pressed("slide")
	if jump_pressed:
		_jump_press_at = _clock
	var basis_y := Basis(Vector3.UP, _yaw)
	var wish := (basis_y * Vector3(input.x, 0, input.y))
	if wish.length() > 1.0:
		wish = wish.normalized()
	if controls_enabled and _lurch_t > 0.0:
		wish += basis_y.x * _lurch() * LURCH_PUSH   # drunk: his legs take him aside for a moment

	jump_pressed = _dash_input(dash_pressed, jump_pressed, wish, basis_y, now)
	var dash_ended := false
	if _dash_t > 0.0:
		if slide_pressed:
			_slide_queued = true  # Ctrl during a dash is remembered, not lost
		_dash_step(delta, slide_held)
		dash_ended = _dash_t <= 0.0
	else:
		_locomotion(delta, wish, jump_pressed, slide_pressed, slide_held)

	_update_crouch(_sliding or (slide_held and _was_on_floor))
	move_and_slide()
	_after_move(wish, slide_held, dash_ended)
	if _dash_t > 0.0 and _dash_press_at == _clock and _in_window(_blast_at):
		# fired just before this dash: the same push as a shot in its first tick (the dash wiped the first one)
		_push_dash(_blast)
		_blast_at = -100.0   # used up
	_update_slide_fx(delta)
	var on_floor_now := is_on_floor()
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if on_floor_now and not _sliding and hspeed > 1.0:
		_step_acc += hspeed * delta
		_bob_t += hspeed * delta * 1.3
		if _step_acc > 2.3:
			_step_acc = 0.0
			_step(map)
	_update_camera(delta, hspeed, input)
	_mired_t = maxf(_mired_t - delta, 0.0)
	_act(delta, dash_ended)


func _step(map: MapBuilder) -> void:
	var kind := map.surface(global_position) if map else &"snow"
	_step_no = (_step_no + randi_range(1, Audio.STEP_VARIANTS - 1)) % Audio.STEP_VARIANTS
	Audio.play("footstep_%s_%d" % [kind, _step_no + 1], STEP_DB[kind], 0.05)


## The end of a tick: a grab in a rage, then the piss stream or the queued shots and reloads. Flight runs it too.
func _act(delta: float, dash_ended: bool) -> void:
	if rage and controls_enabled and rage.try_grab(_dash_t > 0.0 or dash_ended):
		return
	if controls_enabled and Game.is_playing() and not hands_busy and not sword_only and Input.is_action_pressed("piss"):
		piss.advance(delta, _eye_y, camera)
	else:
		piss.stop()
		for command in _weapon_commands:
			command.call()
	_weapon_commands.clear()


## Shift fires at once for 1 charge. Space within INPUT_WINDOW before Shift (checked here) or
## after it (upgrade branch) makes it a super dash that costs 2 charges in total.
## Returns jump_pressed, cleared when the Space press was spent on a super dash.
func _dash_input(dash_pressed: bool, jump_pressed: bool, wish: Vector3, basis_y: Basis, now: float) -> bool:
	var upgrade := jump_pressed and _dash_t > 0.0 and not _dash_super and _dash_paid_from >= SUPER_COST \
		and _in_window(_dash_press_at)
	var no_super := is_mired() or _dash_weak and _dash_t > 0.0
	if upgrade and no_super:
		Audio.play("dry_fire", -22.0)
		return jump_pressed
	if dash_pressed and dash_charges >= 1.0:
		var owned := dash_charges
		var is_super := owned >= SUPER_COST and _in_window(_jump_press_at) and not no_super
		dash_charges -= SUPER_COST if is_super else 1.0
		_dash_paid_from = owned
		_begin_dash(wish, basis_y, now, is_super)
		if is_super:
			_make_super(now)
			_jump_press_at = -100.0
			return false
	elif upgrade:
		dash_charges = maxf(dash_charges - (SUPER_COST - 1.0), 0.0)
		_make_super(now)
		_jump_press_at = -100.0
		return false
	return jump_pressed


## Within INPUT_WINDOW of time `at`. The clock sums 1/60 steps, so exactly 6 ticks can read 0.1 + a rounding error:
## 1 ms of slack keeps the edge deterministic (a tick is 16.7 ms).
func _in_window(at: float) -> bool:
	return _clock - at <= INPUT_WINDOW + 0.001


func _dash_step(delta: float, slide_held: bool) -> void:
	_dash_t -= delta
	if _dash_blast:
		# after a blast the real velocity (collisions included) goes on, under gravity
		velocity.y -= GRAVITY * (SUPER_GRAVITY if _dash_super else 1.0) * delta
	else:
		var spd := SUPER_SPEED if _dash_super else DASH_SPEED * (MIRED_DASH if _dash_weak else 1.0)
		velocity.x = _dash_dir.x * spd
		velocity.z = _dash_dir.z * spd
		if _dash_super:
			velocity.y -= GRAVITY * SUPER_GRAVITY * delta
		else:
			velocity.y = 0.0
	if _dash_t > 0.0:
		return
	# The dash speed is not cut: ground friction / the air braking in _locomotion take it down.
	_super_slide = _dash_super
	_dash_super = false
	_dash_blast = false
	_post_dash = true
	# Ctrl handed over after the dash: in the air -> fast fall at once; on the ground the held
	# Ctrl turns into a slide in _after_move, at the real speed left by this tick's move_and_slide.
	if not is_on_floor() and (_slide_queued or slide_held) and controls_enabled:
		_begin_slam()
	_slide_queued = false


func _begin_dash(wish: Vector3, basis_y: Basis, now: float, quiet: bool) -> void:
	_sliding = false
	_slam = false
	_slide_queued = false
	_air_carry = false
	_dash_super = false
	_dash_blast = false
	_blast_carry = false
	_post_dash = false
	_dash_press_at = _clock
	_dash_t = DASH_TIME
	_dash_weak = is_mired()
	_dash_dir = wish.normalized() if wish.length() > 0.1 else -(basis_y.z)
	invulnerable_until = maxf(invulnerable_until, now + DASH_TIME + 0.12)
	if not quiet:  # a super dash plays its own sound
		Audio.play("dash", -4.0)
		camera.fov = _fov_base + 12.0


## Turns the running dash into a super dash (strong, with a lift). The caller pays the charges.
func _make_super(now: float) -> void:
	_dash_super = true
	super_air = true
	_check_superboost()
	_dash_t = SUPER_TIME
	invulnerable_until = maxf(invulnerable_until, now + SUPER_TIME + 0.15)
	if _dash_blast:
		# upgraded after a blast: add the speed difference and the lift on top, the blast stays
		velocity += _dash_dir * (SUPER_SPEED - DASH_SPEED)
		velocity.y += SUPER_LIFT
	else:
		velocity.y = SUPER_LIFT
	camera.fov = _fov_base + 22.0
	add_trauma(0.3)
	Audio.play("dash", 0.0, 0.03)


## A super dash and a shotgun blast in one flight, in any order.
func _check_superboost() -> void:
	if blast_air and super_air:
		Achievements.unlock(&"superboost")


## Walking, air control, jumps, wall bounce, fast fall and slide (everything except dashing).
func _locomotion(delta: float, wish: Vector3, jump_pressed: bool, slide_pressed: bool, slide_held: bool) -> void:
	var on_floor := is_on_floor() and not (_blast_carry and velocity.y > 0.0)  # just blasted off: airborne
	if on_floor and velocity.y < 0.0:
		velocity.y = 0.0
	if slide_pressed:
		if not on_floor:
			if not _slam:
				_begin_slam()
		elif not _sliding:
			_start_slide(wish)
	if _sliding and (not on_floor or not slide_held or _slide_speed < SLIDE_END):
		_sliding = false
		_air_carry = not on_floor
	if _sliding:
		_slide_step(delta, wish, jump_pressed)
		return

	var hv := Vector3(velocity.x, 0, velocity.z)
	var top := CROUCH_SPEED if _crouched and on_floor else WALK
	if is_mired():
		top *= 0.5
	var target := wish * top
	if not on_floor and hv.length() > WALK and hv.dot(wish) > 0.0 and (_blast_carry or (_super_slide and _slam and slide_held)):
		target = wish.normalized() * hv.length()  # a super-dash slam / blast keeps its real speed, WASD still steers
	var accel := ACCEL_GROUND if on_floor else ACCEL_AIR
	if not on_floor and ((_air_carry and hv.length() > WALK) or (_blast_carry and wish.length() < 0.05)):
		accel *= AIR_CARRY_DECEL
	if _post_dash:
		# brake only the real overspeed, fast, in the air and not in a slam (the flag waits for the
		# landing slide); any other impulse or lost inertia takes over
		# an ordinary dash keeps the mark while faster than WALK, a super dash down to DASH_EXIT_SPEED
		if _air_carry or hv.length() <= (DASH_EXIT_SPEED if _super_slide else WALK):
			_post_dash = false
		elif not on_floor and not _slam and not _blast_carry and hv.length() > DASH_EXIT_SPEED:
			hv = hv.move_toward(hv.normalized() * DASH_EXIT_SPEED, ACCEL_GROUND * delta)
	if on_floor and wish.length() < 0.05:
		hv = hv.move_toward(Vector3.ZERO, FRICTION * WALK * delta)
	else:
		hv = hv.move_toward(target, accel * delta)
	if _air_carry:
		hv = hv.limit_length(AIR_CARRY_MAX)
	velocity.x = hv.x
	velocity.z = hv.z
	if not on_floor:
		if _slam:
			velocity.y = maxf(velocity.y - SLAM_ACCEL * delta, -SLAM_SPEED)
		else:
			velocity.y -= GRAVITY * delta
		if jump_pressed and _wall_ready:
			var wall := _find_wall()
			if wall != Vector3.ZERO:
				_wall_bounce(wall)
	elif jump_pressed:
		velocity.y = JUMP_V
		Audio.play("jump", -8.0)


func _slide_step(delta: float, wish: Vector3, jump_pressed: bool) -> void:
	if jump_pressed:
		velocity.x = _slide_dir.x * _slide_speed * 0.95
		velocity.z = _slide_dir.z * _slide_speed * 0.95
		velocity.y = SLIDE_JUMP_V
		_sliding = false
		_air_carry = true
		Audio.play("jump", -6.0)
		return
	if wish.length() > 0.1:
		var steer := _slide_dir.lerp(wish.normalized(), clampf(delta * SLIDE_STEER, 0.0, 1.0))
		if steer.length() > 0.05:
			_slide_dir = steer.normalized()
	var friction := SLIDE_FRICTION + maxf(_slide_speed - SLIDE_MAX, 0.0) * SLIDE_EXCESS_DECEL
	if _super_slide:
		friction *= SLIDE_SUPER_DECEL
	_slide_speed = move_toward(_slide_speed, 0.0, friction * delta)
	velocity.x = _slide_dir.x * _slide_speed
	velocity.z = _slide_dir.z * _slide_speed


func _begin_slam() -> void:
	_slam = true
	_blast_carry = false
	velocity.y = minf(velocity.y, -SLAM_START)
	Audio.play("dash", -10.0)


## Floor bookkeeping and slide/landing reactions after move_and_slide().
## dash_ended: the last tick of a dash was just moved; a held Ctrl turns into a slide once, here.
func _after_move(wish: Vector3, slide_held: bool, dash_ended: bool) -> void:
	var on_floor_now := is_on_floor()
	var hv := Vector2(velocity.x, velocity.z)  # the real speed left by move_and_slide
	var hl := hv.length()
	if on_floor_now:
		blast_air = false
		super_air = false
		# only a real touch of the floor (also during dashes) restores the wall bounce
		_wall_ready = true
		_air_carry = false
	if on_floor_now or is_on_wall():
		_blast_carry = false  # landed (a slide may follow) or hit a wall: nothing is carried on
	if hl <= SLIDE_RESTART_SPEED:
		_post_dash = false  # stopped dead (e.g. against a wall): no inertia left to carry
	if _sliding:
		# a wall hit bleeds the slide speed and turns the slide along the real motion
		if (hl < _slide_speed or is_on_wall()) and hl > 0.1:
			_slide_dir = Vector3(hv.x, 0, hv.y) / hl
		_slide_speed = minf(_slide_speed, hl)
	# a slam begun in the tick after a shot under his feet never leaves the floor: it has landed too
	var landed := on_floor_now and (_slam or not _was_on_floor)
	if landed:
		if _slam:
			_slam = false
			_slam_impact()
			# hard fall without WASD: stand still (_start_slide then only crouches, no cooldown spent)
			if wish.length() < 0.1 or hv.dot(Vector2(wish.x, wish.z)) < 0.0:
				velocity.x = 0.0  # old momentum against the new input: slide where WASD points
				velocity.z = 0.0
				_post_dash = false  # the dash inertia is gone
		else:
			_land_dip = 0.12
			Audio.play("land", -8.0)
	# Ctrl still held on landing, or right after a ground dash, continues into a slide. A dash
	# that ended against a wall (no real speed left) does not slide from a standstill.
	if on_floor_now and (landed or dash_ended) and slide_held and not _sliding and _dash_t <= 0.0 \
			and not (dash_ended and hl <= SLIDE_RESTART_SPEED):
		_start_slide(wish)
	# the super-dash mark lives until its slide ends; in the air it waits only for a slam / the braking state
	if _super_slide and not _sliding and (on_floor_now or _air_carry or not (_post_dash or _slam)):
		_super_slide = false
		_post_dash = false  # no slide came of it: a stale flag must not pass for an ordinary dash
	_was_on_floor = on_floor_now


func _start_slide(wish: Vector3) -> void:
	if is_mired():
		return
	var hv := Vector3(velocity.x, 0, velocity.z)
	var speed := hv.length()
	if speed <= SLIDE_RESTART_SPEED and wish.length() < 0.1:
		return  # Ctrl alone at a standstill: only a crouch, no boost, cooldown not spent
	var dir := wish.normalized()
	if speed > SLIDE_RESTART_SPEED:
		dir = hv / speed
	if _slide_cd <= 0.0:
		speed = maxf(speed, SLIDE_START)
		_slide_cd = SLIDE_COOLDOWN
	speed = minf(speed, DASH_SLIDE_CAP if _post_dash and not _super_slide else SLIDE_CAP)
	if speed < SLIDE_END:
		return  # too slow: just crouch
	_sliding = true
	_post_dash = false
	_slide_dir = dir
	_slide_speed = speed
	velocity.x = dir.x * speed  # apply the slide speed right away, not on the next tick
	velocity.z = dir.z * speed


## Nearest near-vertical surface around the chest, as a horizontal normal pointing away from it.
func _find_wall() -> Vector3:
	if is_on_wall():
		var wn := get_wall_normal()
		if absf(wn.y) <= 0.3:  # same steepness test as the rays below
			wn.y = 0.0
			if wn.length() > 0.1:
				return wn.normalized()
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.9, 0)
	var best := Vector3.ZERO
	var best_d := INF
	for i in 8:
		var a := TAU * float(i) / 8.0
		var q := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(cos(a), 0, sin(a)) * WALL_REACH, collision_mask)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if absf(n.y) > 0.3:
			continue
		var d := origin.distance_to(hit["position"])
		if d < best_d:
			best_d = d
			best = Vector3(n.x, 0, n.z).normalized()
	return best


func _wall_bounce(n: Vector3) -> void:
	_wall_ready = false
	_blast_carry = false
	_slam = false
	_air_carry = true
	var hv := Vector3(velocity.x, 0, velocity.z)
	var into := hv.dot(n)
	if into < 0.0:
		hv -= n * into
	hv = (hv + n * WALL_PUSH).limit_length(AIR_CARRY_MAX)
	velocity = Vector3(hv.x, WALL_UP, hv.z)
	_land_dip = -0.05
	camera.fov = _fov_base + 6.0
	add_trauma(0.15)
	Audio.play("jump", -4.0, 0.1)


func _update_crouch(want: bool) -> void:
	if want and not _crouched:
		_set_crouched(true)
	elif not want and _crouched and _can_stand():
		_set_crouched(false)


func _set_crouched(c: bool) -> void:
	_crouched = c
	_cap.height = CROUCH_HEIGHT if c else STAND_HEIGHT
	_cs.position.y = _cap.height * 0.5


func _can_stand() -> bool:
	return not test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT))


func _update_camera(delta: float, hspeed: float, input: Vector2) -> void:
	var roll := 0.0
	if drunk > 0.0 and controls_enabled and mount == null:
		# the view wanders on its own and leans with the lurches
		_yaw += (sin(_drunk_t * 0.53) * 0.16 * drunk + _lurch() * 0.22) * delta
		_pitch = clampf(_pitch + sin(_drunk_t * 0.71 + 1.0) * 0.07 * drunk * delta, -PI * 0.5, 1.5)
		roll = sin(_drunk_t * 0.9) * 0.045 * drunk + _lurch() * 0.07
	rotation.y = _yaw
	_recoil = lerpf(_recoil, 0.0, delta * 10.0)
	head.rotation.x = clampf(_pitch + _recoil, -PI * 0.5, 1.55)
	_land_dip = lerpf(_land_dip, 0.0, delta * 8.0)
	var bob := sin(_bob_t * 2.0) * 0.045 * clampf(hspeed / WALK, 0.0, 1.0)
	_eye_y = lerpf(_eye_y, EYE_CROUCH if _crouched else EYE_HEIGHT, minf(delta * 14.0, 1.0))
	head.position.y = _eye_y + bob * (0.0 if _sliding else 1.0) - _land_dip + (Scooter.DECK_Y if vehicle else 0.0)
	var tilt := -input.x * (0.07 if _sliding else 0.035)
	if fury > 0:
		# The breath moves the sight and the shot together, never the saved aim.
		breath_clock += delta
		var t := breath_clock
		var breath := sin(5.5*t) - 0.24*sin(11*t)
		head.position.y += fury * (0.046*breath + 0.005*sin(23*t))
		head.rotation.x += fury * (0.012*breath + 0.003*sin(27*t))
		roll += fury * (0.025*sin(3.1*t) + 0.01*sin(14*t))
	camera.rotation.z = lerpf(camera.rotation.z, tilt + roll, delta * 8.0)
	var fov_goal := _fov_base + (12.0 if _slam else 7.0 if _sliding else 0.0) + sin(_drunk_t * 0.8) * 2.5 * drunk
	if vehicle:
		fov_goal += 8.0 * clampf(_ride_speed / RIDE_MAX, 0.0, 1.0)
	camera.fov = lerpf(camera.fov, fov_goal, delta * 6.0)
	_trauma = maxf(_trauma - delta * 1.6, 0.0)
	var s := _trauma * _trauma * (1.0 + 0.55*fury)
	camera.h_offset = randf_range(-1, 1) * 0.08 * s
	camera.v_offset = randf_range(-1, 1) * 0.08 * s
	weapons.sway(_look_delta, hspeed / WALK, _bob_t, delta)
	_look_delta = Vector2.ZERO


## Takes (m) or leaves (null) a mounted gun. While mounted he does not move and his own guns are away.
func set_mount(m: Node3D) -> void:
	mount = m
	_mired_t = 0.0
	_weapon_commands.clear()
	if piss:
		piss.stop()   # unholsters: before hiding the guns
	weapons.visible = m == null
	velocity = Vector3.ZERO
	_dash_t = 0.0   # a dash does not go on after the gun is left
	_dash_super = false
	_dash_blast = false
	_sliding = false
	_slam = false
	_slide_queued = false
	_stop_move_fx()
	if _crouched:
		_set_crouched(false)
	if m == null:
		set_look(_yaw, _pitch)


## Behind a mounted gun: the body stays at its seat, the view follows the gun (which turns slower than the mouse).
func _mounted_step(delta: float) -> void:
	dash_charges = minf(DASH_CHARGES, dash_charges + delta / DASH_REGEN)
	velocity = Vector3.ZERO
	global_position = mount.seat_position()
	_yaw = mount.view_yaw()
	_pitch = mount.view_pitch()
	_update_camera(delta, 0.0, Vector2.ZERO)


## A story failure that counts as death without killing him (the exam ticket is lost): controls go, the view
## turns to `focus`, the caption comes up and a click restarts the game.
func fail(caption: String, focus := Vector3.INF) -> void:
	if is_dead:
		return
	is_dead = true
	controls_enabled = false
	_leave_vehicle_dead()
	if mount:
		set_mount(null)
	weapons.visible = false
	velocity = Vector3.ZERO
	died.emit("fail")
	Audio.stop_music()
	Audio.play("player_death", -4.0, 0.0)
	Game.set_state(Game.State.DEAD)
	if Game.hud:
		Game.hud.show_death(caption, 1.6)
	if focus != Vector3.INF:
		var to := focus - head.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "rotation:y", rotation.y + wrapf(yaw - rotation.y, -PI, PI), 0.9)
		tw.parallel().tween_property(head, "rotation:x", pitch, 0.9)


## The rage is over: the heavy breathing that rocks the view fades out in a moment.
func calm_down() -> void:
	create_tween().tween_property(self, "fury", 0.0, 0.7)
	if Game.hud.rage:
		Game.hud.rage.quiet()


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## Shotgun blast at your own feet. impulse: world velocity to add, m/s (y up, xz away from the shot).
## A running dash is not interrupted: the impulse is added once on top of the real velocity.
## An angled blast (horizontal part, away from the shot) is carried to landing.
func blast_jump(impulse: Vector3) -> void:
	if is_dead:
		return
	_blast = impulse   # a dash that starts within INPUT_WINDOW takes it along (see _physics_process)
	_blast_at = _clock
	blast_air = true
	_check_superboost()
	if _dash_t > 0.0:
		_push_dash(impulse)
	else:
		_blast_carry = Vector2(impulse.x, impulse.z).length() > 0.001
		_slam = false
		_sliding = false
		_slide_queued = false
		_air_carry = false
		_post_dash = false
		velocity.y = maxf(velocity.y, 0.0) * 0.5
		velocity += impulse
	_land_dip = -0.08
	add_trauma(0.25)
	Audio.play("jump", -4.0)


## The blast on top of a running dash, once.
func _push_dash(impulse: Vector3) -> void:
	_dash_blast = true
	_blast_carry = Vector2(impulse.x, impulse.z).length() > 0.001
	velocity += impulse


func add_recoil(pitch: float) -> void:
	_recoil += pitch
	_pitch = clampf(_pitch + pitch * 0.35, -PI * 0.5, 1.5)


func is_invulnerable() -> bool:
	return Time.get_ticks_msec() / 1000.0 < invulnerable_until or is_dead or not controls_enabled or Game.cheat(&"god")


## Brine under his feet: half the walk, weak dashes, no super dash, no slide.
func mire(seconds: float) -> void:
	if is_dead or not controls_enabled or duel or rage or mount or vehicle or Game.flying():
		return
	_mired_t = maxf(_mired_t, seconds)


func is_mired() -> bool:
	return _mired_t > 0.0


## Developer flight: a flight starts or ends. Dash, slide and blast states are dropped, the inertia is zero, the
## collisions come back when noclip ends (the mask is the one he had before).
func _switch_flight(on: bool) -> void:
	_was_flying = on
	_mired_t = 0.0
	_dash_t = 0.0
	_sliding = false
	_slam = false
	_slide_queued = false
	_post_dash = false
	_super_slide = false
	_blast_carry = false
	_air_carry = false
	_dash_super = false
	_dash_blast = false
	_stop_move_fx()   # flight does not run _update_slide_fx
	velocity = Vector3.ZERO
	# standing up where there is room; the body mask comes back (flight sets 0 per tick for noclip)
	if on and _crouched and _can_stand():
		_set_crouched(false)
	collision_mask = Game.BODY_MASK


## Look direction: W/S/A/D, Space up, Ctrl down, Shift (the dash key) faster. No gravity; walls stop it unless noclip.
func _fly_step() -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var up := Input.get_axis("slide", "jump")
	var look := camera.global_basis
	var dir := look.x * input.x + look.z * input.y + Vector3.UP * up
	if dir.length() > 1.0:
		dir = dir.normalized()
	velocity = dir * (FLY_FAST if Input.is_action_pressed("dash") else FLY_SPEED)
	collision_mask = 0 if Game.cheat(&"noclip") else Game.BODY_MASK
	move_and_slide()


func eye_position() -> Vector3:
	return head.global_position


func forward() -> Vector3:
	return -global_basis.z  # horizontal facing of the body (yaw only), stays valid up to 90° down


## cause: "granny" | "forest" | "explosion" | "drone"
func kill(cause: String, attacker: Node3D = null) -> void:
	if is_dead or Game.cheat(&"god"):   # god mode: nothing kills him (fail() of the story still works)
		return
	is_dead = true
	controls_enabled = false  # the setter also stops slide/slam and their effects
	_leave_vehicle_dead()
	_drunk_fx.set_amount(0.0, 0.0)
	weapons.visible = false
	velocity = Vector3(0.0, 0.0 if is_on_floor() else minf(velocity.y, 0.0), 0.0)  # in the air the body keeps falling, see DeathSequence
	_snow.reparent(get_parent())
	died.emit(cause)
	DeathSequence.play(self, cause, attacker)


# ------------------------------------------------------------------ the scooter

## Gets on the scooter: stands on its deck, looks where it points, the shotgun in the right hand only.
func ride(s: Scooter) -> void:
	if vehicle or s == null or is_dead:
		return
	if mount:
		set_mount(null)
	vehicle = s
	_mired_t = 0.0
	_ride_heading = s.global_rotation.y
	_ride_speed = 0.0
	_ride_steer = 0.0
	ride_course = Vector3.ZERO
	_dash_t = 0.0
	_sliding = false
	_slam = false
	_slide_queued = false
	_weapon_commands.clear()
	_stop_move_fx()
	if piss:
		piss.stop()
	if _crouched:
		_set_crouched(false)
	velocity = Vector3.ZERO
	global_position = s.global_position + Basis(Vector3.UP, _ride_heading).z * Scooter.RIDER_Z + Vector3(0, 0.05, 0)
	set_look(_ride_heading, -0.3)   # the handlebar and his hand on it in the lower part of the view
	_swerve_v = Vector3.ZERO
	s.mount(self)
	s.follow(global_position, _ride_heading, 0.0, 0.0, 0.0)
	weapons.set_one_handed(true)
	Audio.play("scooter_beep", -6.0, 0.0)


## Steps off to the left; the scooter stays where it stopped.
func dismount() -> void:
	if vehicle == null:
		return
	var s := vehicle
	vehicle = null
	s.dismount()
	weapons.set_one_handed(false)
	velocity = Vector3(velocity.x, 0.0, velocity.z) * 0.3
	var left := -Basis(Vector3.UP, _ride_heading).x * 0.75
	if not test_move(global_transform, left):
		global_position += left


func _leave_vehicle_dead() -> void:
	if vehicle:
		var s := vehicle
		vehicle = null
		s.fall_over(_ride_speed)
		weapons.set_one_handed(false)


func _ride_step(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if controls_enabled else Vector2.ZERO
	var throttle := -input.y
	var steer := -input.x
	if throttle > 0.05:
		if _ride_speed < 0.0:
			_ride_speed = move_toward(_ride_speed, 0.0, RIDE_BRAKE * delta)
		else:
			_ride_speed = move_toward(_ride_speed, RIDE_MAX * throttle, RIDE_ACCEL * delta)
	elif throttle < -0.05:
		if _ride_speed > 0.0:
			_ride_speed = move_toward(_ride_speed, 0.0, RIDE_BRAKE * delta)
		else:
			_ride_speed = move_toward(_ride_speed, -RIDE_REVERSE, RIDE_ACCEL * 0.5 * delta)
	else:
		_ride_speed = move_toward(_ride_speed, 0.0, RIDE_COAST * delta)
	var k := clampf(absf(_ride_speed) / RIDE_MAX, 0.0, 1.0)
	var turn := steer * lerpf(RIDE_TURN.x, RIDE_TURN.y, k) * clampf(0.35 + absf(_ride_speed) / 3.0, 0.0, 1.0)
	if _ride_speed < -0.1:
		turn = -turn
	if drunk > 0.05:
		turn += (sin(_drunk_t * 1.3) * 0.3 * drunk + _lurch() * 0.5) * k   # the handlebar wobbles
	_ride_steer = lerpf(_ride_steer, steer, minf(delta * 8.0, 1.0))
	_ride_heading += turn * delta
	_yaw += turn * delta
	var fwd := -Basis(Vector3.UP, _ride_heading).z
	_ride_swerve(delta, steer)
	velocity.x = fwd.x * _ride_speed + _swerve_v.x
	velocity.z = fwd.z * _ride_speed + _swerve_v.z
	if is_on_floor():
		velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# a wall or a post takes the speed (a hard knock shakes him)
	var along := Vector2(velocity.x, velocity.z).dot(Vector2(fwd.x, fwd.z))
	var lost := absf(_ride_speed) - absf(along)
	if lost > 2.5:
		add_trauma(clampf(lost * 0.05, 0.08, 0.5))
		Audio.play("land", -2.0, 0.1)
	if _ride_speed > 0.0:
		_ride_speed = minf(_ride_speed, maxf(along, 0.0))
	elif _ride_speed < 0.0:
		_ride_speed = maxf(_ride_speed, minf(along, 0.0))
	ride_course = ride_course.lerp(fwd * _ride_speed, 1.0 - exp(-delta / RIDE_COURSE))
	_was_on_floor = is_on_floor()
	vehicle.follow(global_position, _ride_heading, -_ride_steer * k * 0.12, _ride_speed, delta, _ride_steer)
	_update_camera(delta, 0.0, Vector2(-_ride_steer * k, 0.0))
	for command in _weapon_commands:
		command.call()
	_weapon_commands.clear()


## Shift on the scooter: a sharp jink to the side (the steering side, or away from the nearest granny), a moment
## no granny can take him. Uses a dash charge; the charges come back as on foot.
func _ride_swerve(delta: float, steer: float) -> void:
	dash_charges = minf(DASH_CHARGES, dash_charges + delta / DASH_REGEN)
	if Game.cheat(&"endless_dash"):
		dash_charges = float(DASH_CHARGES)
	_swerve_v = _swerve_v.move_toward(Vector3.ZERO, SWERVE_DECAY * delta)
	if not controls_enabled or not Input.is_action_just_pressed("dash") or dash_charges < 1.0:
		return
	dash_charges -= 1.0
	var left := -Basis(Vector3.UP, _ride_heading).x
	var dir := signf(steer)
	if dir == 0.0:
		dir = 1.0
		var best := INF
		if Game.director:
			for g in Game.director.nearby_grannies(global_position, 25.0):
				var to: Vector3 = g.global_position - global_position
				if to.length() < best:
					best = to.length()
					dir = -1.0 if to.dot(left) > 0.0 else 1.0
	_swerve_v = left * dir * SWERVE_SPEED
	invulnerable_until = maxf(invulnerable_until, Time.get_ticks_msec() / 1000.0 + SWERVE_SAFE)
	Audio.play("dash", -4.0, 0.05)
	camera.fov = _fov_base + 10.0
	add_trauma(0.12)


# ------------------------------------------------------------------ drunk

## The cider goes to his head over `ramp` seconds.
func get_drunk(ramp := 4.0) -> void:
	_drunk_goal = 1.0
	_drunk_rate = 1.0 / maxf(ramp, 0.1)
	_sober_t = -1.0
	_lurch_wait = randf_range(1.5, 3.0)
	_hiccup_t = randf_range(3.0, 6.0)


## It lets go over `duration` seconds, in waves: each wave of the swimming a little weaker than the last.
func sober_up(duration := 24.0) -> void:
	_sober_t = 0.0
	_sober_len = maxf(duration, 1.0)
	_drunk_goal = 0.0


func _update_drunk(delta: float) -> void:
	if _sober_t >= 0.0:
		_sober_t += delta
		var u := _sober_t / _sober_len
		if u >= 1.0:
			_sober_t = -1.0
			drunk = 0.0
		else:
			drunk = (1.0 - u) * (0.62 + 0.38 * cos(TAU * _sober_t / SOBER_WAVE))
	else:
		drunk = move_toward(drunk, _drunk_goal, _drunk_rate * delta)
	_drunk_t += delta
	_drunk_fx.set_amount(drunk, delta)
	if drunk < 0.05:
		_lurch_t = 0.0
		return
	if _lurch_t > 0.0:
		_lurch_t -= delta
	else:
		_lurch_wait -= delta
		if _lurch_wait <= 0.0 and drunk > 0.25:
			_lurch_len = randf_range(0.7, 1.15)
			_lurch_t = _lurch_len
			_lurch_side = -1.0 if randf() < 0.5 else 1.0
			_lurch_wait = randf_range(2.5, 6.0) / (0.5 + drunk * 0.5)
	_hiccup_t -= delta
	if _hiccup_t <= 0.0:
		_hiccup_t = randf_range(5.0, 11.0)
		if drunk > 0.35 and controls_enabled:
			Audio.play("hiccup", -8.0, 0.1)
			add_trauma(0.08)


## The lurch going on now: -1..1 (scaled by how drunk he is), 0 between lurches.
func _lurch() -> float:
	if _lurch_t <= 0.0:
		return 0.0
	return _lurch_side * sin(PI * (1.0 - _lurch_t / _lurch_len)) * drunk


## How far his shot goes off the sight (yaw, pitch in radians): wide and to the side he is lurching to.
func drunk_aim() -> Vector2:
	if drunk <= 0.01:
		return Vector2.ZERO
	var yaw := (sin(_drunk_t * 1.7) * 3.5 + _lurch() * 4.0 + randf_range(-2.0, 2.0)) * drunk
	var pitch := (sin(_drunk_t * 2.3 + 0.7) * 2.0 + randf_range(-1.5, 1.5)) * drunk
	return Vector2(deg_to_rad(yaw), deg_to_rad(pitch))
