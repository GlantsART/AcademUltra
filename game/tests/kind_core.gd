extends Node3D
## godot --headless --fixed-fps 60 --path game res://tests/kind_core.tscn

const TestExit := preload("res://tests/test_exit.gd")
const DT := 1.0 / 60.0
const WISH := Vector3.FORWARD

var player: Player
var _failed := 0


class TestKind extends GrannyKind:
	var calls: Array[String] = []
	var absorb := true
	var animated_state: Granny.S

	func setup() -> void:
		if g.parts.has("Arm_R") and g.rest.has("Arm_R"):
			calls.append("setup")

	func joined_raid() -> void:
		if g.raider and is_equal_approx(g.windup_time, 0.52):
			calls.append("joined_raid")

	func chase(_delta: float, _goal: Vector3, _dist: float) -> bool:
		calls.append("chase")
		g.state = Granny.S.ACT
		return true

	func act(_delta: float, _goal: Vector3, _dist: float) -> float:
		calls.append("act")
		g.velocity.x = 2.0
		return 2.0

	func hit(part: String, _damage: float, _dir: Vector3, _point: Vector3) -> bool:
		calls.append(part)
		return absorb

	func animate(_delta: float) -> void:
		calls.append("animate")
		animated_state = g.state

	func blinded() -> void:
		if g.state == Granny.S.BLIND:
			calls.append("blinded")

	func died() -> void:
		if g.state == Granny.S.DYING:
			calls.append("died")


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	collider.shape = box
	collider.position.y = -0.5
	floor_body.add_child(collider)
	add_child(floor_body)
	player = Player.new()
	add_child(player)
	player.controls_enabled = true
	_run.call_deferred()


func _run() -> void:
	_test_granny()
	await _test_mire()
	print("KIND_CORE failures=", _failed)
	TestExit.quit(get_tree(), int(_failed > 0), player)


func _test_granny() -> void:
	for variant in range(1, 4):
		var ordinary := Granny.new()
		ordinary.setup(variant, player)
		ordinary.position = Vector3(0.0, 3.0, 15.0)
		add_child(ordinary)
		_check(ordinary.kind == null, "ordinary variant %d" % variant)
		if variant == 1:
			ordinary._burst_t = INF
			ordinary._weave_a = 0.0
			ordinary._physics_process(DT)
			var normal_speed := absf(ordinary.velocity.z)
			ordinary.velocity = Vector3.ZERO
			ordinary.rally = 1.3
			ordinary._physics_process(DT)
			_check(normal_speed > 0.0 and is_equal_approx(absf(ordinary.velocity.z), normal_speed * 1.3), "rally speeds up the chase")
		ordinary.free()

	var g := Granny.new()
	var kind := TestKind.new()
	g.setup(1, player)
	g.kind = kind
	kind.g = g
	g.position = Vector3(0.0, 3.0, 15.0)
	add_child(g)
	_check(kind.calls == ["setup"], "setup sees the assembled rig")
	var arm := g.parts["Arm_R"]
	var shoulder := arm.global_position
	var aim := shoulder + Vector3.FORWARD * 2.0
	var palm := g.reach("Arm_R", aim)
	_check(shoulder.is_equal_approx(arm.global_position) and palm.distance_to(aim) < 2.0
		and (palm - shoulder).normalized().is_equal_approx(Vector3.FORWARD), "reach aims from a fixed shoulder")
	g.goal_override = Vector3(1.0, 0.0, 2.0)
	g._physics_process(DT)
	_check(not kind.calls.has("chase"), "story goal uses the ordinary chase")
	g.join_raid(false)
	g._physics_process(DT)
	_check(kind.calls.has("joined_raid") and kind.calls.has("chase") and g.state == Granny.S.ACT, "raid setup and custom chase")
	var pos := g.global_position
	g._physics_process(DT)
	_check(kind.calls.has("act") and kind.animated_state == Granny.S.ACT and g.position.x > pos.x
		and g.position.y < pos.y and g._prog_pos == Vector3.INF, "ACT moves, falls and animates")
	var hp := g.torso_hp
	g.take_hit("Torso", hp, Vector3.FORWARD, g.global_position)
	_check(kind.calls.has("Torso") and g.torso_hp == hp and g.state == Granny.S.ACT, "hit absorbs damage")
	kind.absorb = false
	g.take_hit("Weapon", hp, Vector3.FORWARD, g.global_position)
	_check(kind.calls.has("Weapon") and not g.limb_hp.has("Weapon") and g.torso_hp == hp, "unhandled Weapon is harmless")
	g.knockback(Vector3.RIGHT, 4.0)
	g._physics_process(DT)
	_check(g.state == Granny.S.STAGGER and kind.animated_state == Granny.S.STAGGER, "knockback interrupts ACT")
	g.state = Granny.S.ACT
	g.blind()
	g._physics_process(DT)
	_check(kind.calls.has("blinded") and kind.animated_state == Granny.S.BLIND, "blindness interrupts ACT")
	g.state = Granny.S.ACT
	g._die(Vector3.FORWARD, false, true, false)
	_check(kind.calls.has("died") and g.state == Granny.S.DYING, "death interrupts ACT")
	g.free()


func _test_mire() -> void:
	Input.action_press("move_forward")
	await _step(20)
	var walk := absf(player.velocity.z)
	player.mire(0.7)
	player.mire(0.25)
	await _step(15)
	_check(walk > 0.0 and is_equal_approx(absf(player.velocity.z), walk * 0.5), "brine halves walk speed")
	var left := player._mired_t
	get_tree().paused = true
	await get_tree().create_timer(0.2, true, true).timeout
	get_tree().paused = false
	_check(left > 0.0 and player._mired_t == left, "pause preserves brine")
	var charges := player.dash_charges
	var jump := player._dash_input(true, false, WISH, Basis.IDENTITY, 0.0)
	player._dash_step(DT, false)
	_check(player._dash_t > 0.0 and player.dash_charges == charges - 1.0 and is_equal_approx(absf(player.velocity.z), 12.0),
		"a dash in brine has 60 % of the speed for a whole charge")
	jump = player._dash_input(false, true, WISH, Basis.IDENTITY, 0.0)
	_check(jump and not player._dash_super and player.dash_charges == charges - 1.0, "Space cannot upgrade it")
	player._mired_t = 0.0
	jump = player._dash_input(false, true, WISH, Basis.IDENTITY, 0.0)
	_check(jump and not player._dash_super, "not even when it has carried him out of the brine")
	player.mire(left)
	player._dash_t = 0.0
	player.dash_charges = charges
	player._jump_press_at = player._clock
	jump = player._dash_input(true, true, WISH, Basis.IDENTITY, 0.0)
	_check(jump and player._dash_t > 0.0 and not player._dash_super and player.dash_charges == charges - 1.0,
		"Space+Shift in brine is a weak dash for one charge")
	player.dash_charges = charges
	player._jump_press_at = -100.0
	player._dash_t = 0.0
	player._locomotion(DT, WISH, false, true, true)
	_check(not player._sliding and player._slide_cd == 0.0, "Ctrl slide blocked on the ground")
	player._was_on_floor = false
	player._after_move(WISH, true, false)
	_check(not player._sliding and player._slide_cd == 0.0, "held Ctrl slide blocked when landing")
	player._locomotion(DT, WISH, jump, false, false)
	_check(is_equal_approx(player.velocity.y, Player.JUMP_V), "ordinary jump works in brine")
	player._mired_t = 0.0
	player._begin_dash(WISH, Basis.IDENTITY, 0.0, true)
	player._dash_step(DT, false)
	_check(is_equal_approx(absf(player.velocity.z), Player.DASH_SPEED), "out of brine the dash is as strong as ever")
	player._dash_t = 0.0
	player.mire(0.3)
	await _step(45)
	Input.action_release("move_forward")
	_check(not player.is_mired() and is_equal_approx(absf(player.velocity.z), walk), "brine wears off")


func _step(count := 1) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_failed += 1
