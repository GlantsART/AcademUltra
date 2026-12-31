extends Node3D
## godot --headless --fixed-fps 60 --path game res://tests/kind_elder.tscn
## Pictures of the shout (windowed): godot --fixed-fps 60 --path game res://tests/kind_elder.tscn -- --shots=<abs dir>

const TestExit := preload("res://tests/test_exit.gd")
const RallyFx := preload("res://scripts/kinds/rally_fx.gd")
const DT := 1.0 / 60.0

class ElderDirector extends Director:
	func _ready() -> void:
		set_physics_process(false)


## A steroid granny reads the bar's door in the map (Granny._animate): a stand-in with that one node.
class FakeMap extends Node3D:
	var yarche: Node3D

var player: Player
var d: ElderDirector
var _failed := 0
var _shots := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	add_child(floor_body)
	player = Player.new()
	add_child(player)
	var fake := FakeMap.new()
	fake.yarche = Node3D.new()
	add_child(fake)
	fake.add_child(fake.yarche)
	Game.map = fake
	Effects.reset(self)
	Models.prepare_grannies()
	d = ElderDirector.new()
	add_child(d)
	d.player = player
	Game.director = d
	_run.call_deferred()


func _run() -> void:
	await _step(2)
	if _shots != "":
		await _pictures()
	else:
		await _scenes()
	Game.director = null
	Game.map = null
	print("KIND_ELDER failures=", _failed)
	TestExit.quit(get_tree(), int(_failed > 0), player)


func _scenes() -> void:
	await _t_shout()
	await _t_release()
	await _t_two()
	await _t_hold()
	await _t_approach()
	await _t_alone()
	await _t_knockback()
	await _t_budget()
	await _t_pace()


# ------------------------------------------------------------------ scenes

func _t_shout() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -22.0))
	var k = e.kind
	var near := _mate(Vector3(0.0, 0.1, -9.0))       # 13 m from her
	var far := _mate(Vector3(0.0, 0.1, -5.0))        # 17 m
	var steroid := _mate(Vector3(1.0, 0.1, -10.0))   # 12 m, a steroid one
	steroid.steroid = true
	var other := _elder(Vector3(-2.0, 0.1, -20.0))   # another elder, 2 m away
	var ko = other.kind
	ko._cry_cd = 99.0
	k._cry_cd = 0.0
	var rings0 := RallyFx.rings_sent
	var last_cry := 0.0
	var act_ticks := 0
	var found := false
	for i in 240:
		await _step()
		if e.state == Granny.S.ACT:
			act_ticks += 1
		if near.rally > 1.0:
			found = true
			break
		last_cry = k._cry_t
	_check(found, "the shout rallies the granny 13 m away")
	# 0.9 s from the spec, not the kind's constant
	_check(act_ticks >= int(0.9 / DT) - 1 and k._cry_t >= 0.9 and last_cry < 0.9,
		"the rally comes only after the 0.9 s windup (%d ticks)" % act_ticks)
	_check(near.rally == 1.3 and far.rally == 1.0 and steroid.rally == 1.0 and other.rally == 1.0,
		"rally 1.3 within 14 m only; not 17 m, not steroid, not the other elder")
	_check(RallyFx.rings_sent - rings0 >= 2, "two or three rings leave the bell")


func _t_release() -> void:
	var s := await _shouted()
	var e: Granny = s[0]
	var m: Granny = s[1]
	_check(m.rally == 1.3, "release: rallied to start with")
	await _step(270)   # 4.5 s
	_check(m.rally == 1.3, "the rally lasts 5 s")
	await _step(42)    # 5.2 s
	_check(m.rally == 1.0 and not m.has_meta("rally_owner"), "the rally ends by time")

	s = await _shouted()
	e = s[0]
	m = s[1]
	e._die(Vector3.FORWARD, false, true, false)
	await _step(2)
	_check(m.rally == 1.0 and not m.has_meta("rally_owner") and _mark_hidden(m), "the elder's death ends the rally")

	s = await _shouted()
	e = s[0]
	m = s[1]
	e.blind()
	await _step(2)
	_check(m.rally == 1.0 and not m.has_meta("rally_owner") and _mark_hidden(m), "her blindness ends the rally")

	s = await _shouted()
	e = s[0]
	m = s[1]
	e.queue_free()
	await _step(3)
	_check(m.rally == 1.0 and not m.has_meta("rally_owner") and _mark_hidden(m), "leaving the tree ends the rally")

	s = await _shouted()
	e = s[0]
	m = s[1]
	var ke = s[2]
	e.take_hit("Arm_R", Granny.LIMB_HP + 1.0, Vector3.FORWARD, e.global_position)
	await _step(2)
	_check(m.rally == 1.0 and not m.has_meta("rally_owner") and _mark_hidden(m), "losing the right arm ends the rally")
	_check(ke._retired and is_equal_approx(e.leap_range, Granny.LEAP_RANGE) and e.state != Granny.S.ACT,
		"without the arm she is an ordinary granny")


func _t_two() -> void:
	await _clear()
	var e1 := _elder(Vector3(0.0, 0.1, -22.0))
	var e2 := _elder(Vector3(0.0, 0.1, -20.0))
	var m := _mate(Vector3(0.0, 0.1, -9.0))
	var k1 = e1.kind
	var k2 = e2.kind
	k2._cry_cd = 99.0
	k1._cry_cd = 0.0
	await _until(func() -> bool: return m.rally > 1.0)
	_check(m.get_meta("rally_owner", 0) == e1.get_instance_id() and e2.rally == 1.0,
		"the first elder rallies it; the other elder is not")
	k2._cry_cd = 0.0
	await _until(func() -> bool: return m.get_meta("rally_owner", 0) == e2.get_instance_id())
	_check(m.get_meta("rally_owner", 0) == e2.get_instance_id(), "the second shout takes the rally over")
	e1._die(Vector3.FORWARD, false, true, false)
	await _step(2)
	_check(m.rally == 1.3, "the first elder's death does not undo the second one's rally")
	e2._die(Vector3.FORWARD, false, true, false)
	await _step(2)
	_check(m.rally == 1.0 and not m.has_meta("rally_owner"), "the owner's death ends it")


func _t_hold() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -20.0))
	var a := _mate(Vector3(3.0, 0.1, -9.0))
	var b := _mate(Vector3(-3.0, 0.1, -9.0))
	var k = e.kind
	k._cry_cd = 99.0   # no shouts here
	await _step(240)
	var lo := INF
	var hi := 0.0
	var path := 0.0
	var last := e.global_position
	for i in 360:
		await _step()
		var dd := _dist(e.global_position)
		lo = minf(lo, dd)
		hi = maxf(hi, dd)
		path += e.global_position.distance_to(last)
		last = e.global_position
	_check(lo >= 15.9 and hi <= 24.1, "holds 16-24 m from him (%.1f..%.1f m)" % [lo, hi])
	_check(path >= 1.5, "walks, does not stand (%.1f m in 6 s)" % path)
	_check(e.global_position.z < minf(a.global_position.z, b.global_position.z) - 3.0, "behind the crowd")


func _t_approach() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -16.0))
	var a := _mate(Vector3(3.0, 0.1, -9.0))
	var b := _mate(Vector3(-3.0, 0.1, -9.0))
	var k = e.kind
	k._cry_cd = 99.0
	await _step(120)
	player.global_position = Vector3(0.0, 0.1, -8.0)   # he comes to her, through the crowd
	await _step(6 * 60)
	var gap := _dist(e.global_position)
	_check(gap >= 15.0 and not player.is_dead, "she backs off when he comes close (now %.1f m)" % gap)
	player.global_position = Vector3.ZERO


func _t_alone() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -20.0))
	var k = e.kind
	var start := e.global_position
	var t_retire := -1.0
	var t_windup := -1.0
	var moved := 0.0
	for i in 900:
		await _step()
		var t := i * DT
		if t_retire < 0.0 and k._retired:
			t_retire = t
			moved = e.global_position.distance_to(start)
		if e.state == Granny.S.WINDUP:
			t_windup = t
			break
	_check(t_retire >= 2.5 and t_retire <= 4.0, "alone, she waits about 3 s (%.1f s)" % t_retire)
	_check(moved < 1.5, "while alone she stays where she is (%.1f m)" % moved)
	_check(t_windup > t_retire and t_windup - t_retire < 9.0, "then she rushes and leaps (%.1f s)" % t_windup)


func _t_knockback() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -22.0))
	var m := _mate(Vector3(0.0, 0.1, -9.0))
	var k = e.kind
	k._cry_cd = 0.0
	await _until(func() -> bool: return e.state == Granny.S.ACT)
	await _step(20)
	e.knockback(Vector3.RIGHT, 4.0)
	await _step(90)
	_check(m.rally == 1.0 and not k._shouting, "a knock-back ends the shout without the rally")


func _t_budget() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -20.0))
	var a := _mate(Vector3(3.0, 0.1, -9.0))
	var b := _mate(Vector3(-3.0, 0.1, -9.0))
	var k = e.kind
	k._cry_cd = 99.0
	await _step(39 * 60)
	_check(not k._retired, "still an elder at 39 s of chase")
	e.state = Granny.S.WANDER   # pauses are no chase: they neither count nor reset
	e.standing = true
	e.aggro_radius = 0.0
	await _step(5 * 60)
	e.state = Granny.S.CHASE
	await _step(6)
	_check(not k._retired, "a pause does not count as chase")
	await _step(2 * 60 + 12)
	_check(k._retired and is_equal_approx(e.leap_range, Granny.LEAP_RANGE), "after 40 s of chase she is an ordinary granny")


## On the hardest level grannies are fast already: with the shout they still do not outrun his walk on average.
func _t_pace() -> void:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -22.0))
	var m := _mate(Vector3(0.0, 0.1, -9.0))
	m.pace = 1.25
	e.kind._cry_cd = 0.0
	await _until(func() -> bool: return m.rally > 1.0)
	_check(m.rally > 1.1 and 5.65 * m.pace * m.rally < Player.WALK, "the hardest level: rally %.2f" % m.rally)


# ------------------------------------------------------------------ pictures

func _pictures() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.6, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.72)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160.0, 160.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	add_child(ground)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -16.0))
	_mate(Vector3(-4.0, 0.1, -13.0))
	_mate(Vector3(4.0, 0.1, -12.0))
	_mate(Vector3(0.0, 0.1, -11.0))
	var k = e.kind
	k._cry_cd = 0.0
	await _until(func() -> bool: return e.state == Granny.S.ACT)
	await _step(30)   # half a second into the shout: the rings are out
	_look_at(cam, Vector3(0.0, 1.7, 0.0), Vector3(0.0, 1.6, -16.0))
	await _save("elder_eye_shout.png")
	_look_at(cam, Vector3(-3.5, 1.6, -16.0), Vector3(0.0, 1.6, -16.0))
	await _save("elder_side_shout.png")
	await _step(45)   # past the rally: the marks are on
	_look_at(cam, Vector3(0.0, 1.7, 0.0), Vector3(0.0, 1.6, -16.0))
	await _save("elder_eye_marks.png")
	_look_at(cam, Vector3(-3.5, 1.6, -16.0), Vector3(0.0, 1.6, -16.0))
	await _save("elder_side_marks.png")
	_look_at(cam, Vector3(3.5, 1.6, -16.0), Vector3(0.0, 1.6, -16.0))
	await _save("elder_side2_marks.png")
	print("KIND_ELDER pictures=", _shots)


func _look_at(cam: Camera3D, at: Vector3, target: Vector3) -> void:
	cam.global_position = at
	cam.look_at(target)


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shots.path_join(file))


# ------------------------------------------------------------------ helpers

## An elder in the chase who has shouted once: [elder, the mate she rallied, her kind].
func _shouted() -> Array:
	await _clear()
	var e := _elder(Vector3(0.0, 0.1, -22.0))
	var m := _mate(Vector3(0.0, 0.1, -9.0))
	var k = e.kind
	k._cry_cd = 0.0
	await _until(func() -> bool: return m.rally > 1.0)
	return [e, m, k]


func _elder(at: Vector3) -> Granny:
	var e := d.spawn_granny(at, 6, Granny.S.CHASE)
	e.arena = true   # an arena granny never gives up the chase
	return e


## A standing granny of the crowd (not chasing).
func _mate(at: Vector3) -> Granny:
	var m := d.spawn_granny(at, 1, Granny.S.WANDER)
	m.standing = true
	m.aggro_radius = 0.0
	return m


func _clear() -> void:
	for g: Granny in d.grannies.duplicate():
		g.queue_free()
	await _step(3)


func _mark_hidden(m: Granny) -> bool:
	var mk := m.get_node_or_null("RallyMark") as Node3D
	return mk == null or not mk.visible


func _dist(p: Vector3) -> float:
	return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()


func _until(cond: Callable, limit := 240) -> bool:
	for i in limit:
		await _step()
		if cond.call():
			return true
	return false


func _step(count := 1) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_failed += 1
