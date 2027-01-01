extends Node
## The leap of a roadside granny at Anton on the scooter: she comes down where he rides, wagging the handlebar does
## not save him, a jink (Shift) or a real turn does.
##   godot --headless --fixed-fps 60 --path game res://tests/scooter_leap.tscn
const TestExit := preload("res://tests/test_exit.gd")
const DevMode := preload("res://scripts/dev_mode.gd")
const LANE := Vector3(-277.48, 0, -140.24)        # Ильича street, 665 m straight on to the crossing with Морской
const JUNCTION := Vector3(127.88, 0, 388.36)

var errors := 0
var d: Director
var p: Player
var way := LANE.direction_to(JUNCTION)
var side := Vector3(-way.z, 0, way.x)


func _ready() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func release() -> void:
	for action in ["move_forward", "move_left", "move_right", "dash"]:
		Input.action_release(action)


## One ride past one granny. Her nearest distance to him in the leap, INF if she has not leapt; 0.9 s of speed first.
func ride(mode: String, aside: float) -> float:
	for g in d._living.duplicate():
		g.queue_free()
	if p.vehicle:
		p.dismount()
	release()
	for i in 3:
		await get_tree().physics_frame
	d.scooter.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), LANE + way * 60.0)
	p.ride(d.scooter)
	p._ride_speed = Player.RIDE_MAX
	p.ride_course = way * Player.RIDE_MAX
	p.dash_charges = 3.0
	Input.action_press("move_forward")
	var g: Granny
	var near := INF
	var jinked := false
	for t in 60 * 6:
		if t == 54:
			g = d.spawn_granny(d._snap_nav(p.global_position + way * 34.0 + side * aside), 1)
			g.pounce()
		for action in ["move_left", "move_right", "dash"]:
			Input.action_release(action)
		var steer := 0.0    # + to the left
		if mode == "wag":
			steer = 1.0 if t % 30 < 15 else -1.0
		elif g and g.state == Granny.S.LEAP:
			if mode == "turn":
				steer = signf(aside) * -signf(side.dot(-Basis(Vector3.UP, p._ride_heading).x))
			elif mode == "jink" and not jinked:
				jinked = true
				Input.action_press("dash")
		if steer != 0.0:
			Input.action_press("move_left" if steer > 0.0 else "move_right")
		await get_tree().physics_frame
		if g and g.state == Granny.S.LEAP:
			near = minf(near, g.global_position.distance_to(p.global_position))
		elif near < INF:
			break
	release()
	return near


func run() -> void:
	seed(4)
	Game.dev = DevMode.new()
	Game.dev.god = true
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	while Game.director == null or not Game.map.is_nav_ready:
		await get_tree().process_frame
		OS.delay_msec(2)
	d = Game.director
	p = Game.player
	Game.main.get_node("StuckWatch").process_mode = Node.PROCESS_MODE_DISABLED
	d.skip_intro(d.map.waypoints.find_custom(func(w: Dictionary) -> bool: return w.get("id") == "dom_uchenyh"))
	Game.dev.random_spawns = false
	for mode: String in ["straight", "wag", "jink", "turn"]:
		var reached := 0
		var text := PackedStringArray()
		for aside: float in [-4.0, -2.0, 2.0, 4.0]:
			var near := await ride(mode, aside)
			reached += int(near < 1.0)   # pounce(): leap_reach
			text.append("%.1f" % near)
		var ok := reached >= 3 if mode in ["straight", "wag"] else reached <= 1
		check(ok, "%s: %d of 4 reach him, nearest %s m" % [mode, reached, ", ".join(text)])
	TestExit.quit(get_tree(), errors, p)