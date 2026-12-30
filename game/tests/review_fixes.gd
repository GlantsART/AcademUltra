extends Node
## Small faults found by reading the code, one check for each, on the real main.tscn.
##   godot --headless --fixed-fps 60 --path game res://tests/review_fixes.tscn
## Exit code: number of failures.

const DevMode := preload("res://scripts/dev_mode.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
var errors := 0
var d: Director
var p: Player


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func clear() -> void:
	for g: Granny in d._living.duplicate():
		d._remove_granny(g)
		g.queue_free()


func _ready() -> void:
	seed(11)
	run.call_deferred()


func run() -> void:
	Game.dev = DevMode.new()
	Game.dev.god = true
	Game.dev.random_spawns = false
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	while Game.director == null:
		await get_tree().process_frame
	d = Game.director
	p = Game.player
	d.set_process(false)
	while not Game.map.is_nav_ready:
		await get_tree().process_frame
	d.skip_intro()
	await phys(10)
	await minigun()
	await paused()
	await bar()
	await dorm()
	await car()
	await stump()
	await death_music()
	print("REVIEW FIXES FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p)


## A dash and a shot asked for before the minigun do not come after it, the dashes come back behind it.
func minigun() -> void:
	var gun: Node3D = Game.map.mission_props.dorm.minigun
	p.global_position = gun.seat_position()
	await phys(5)
	p.weapons.mags[0] = 3
	p.weapons.reload()
	await phys(25)
	Input.action_press("fire")
	await phys(2)
	Input.action_release("fire")
	check(p.weapons._fire_queued, "a shot is asked for during the loading")
	p._begin_dash(p.forward(), p.global_basis, Time.get_ticks_msec() / 1000.0, true)
	p.dash_charges = 0.0
	gun.mount(p)
	await phys(90)
	check(p.dash_charges > 1.0, "the dashes come back at the minigun: %.2f" % p.dash_charges)
	var mag: int = p.weapons.mags[0]
	gun.dismount()
	var at := p.global_position
	await phys(60)
	check(p.weapons.mags[0] == mag, "no shot by itself afterwards")
	check(Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < 0.3, "no dash either")


## Real time goes on in a pause, the protection does not.
func paused() -> void:
	Game.dev.god = false
	p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 0.4
	get_tree().paused = true
	OS.delay_msec(700)
	await get_tree().process_frame
	get_tree().paused = false
	check(p.is_invulnerable(), "the protection outlives a pause")
	OS.delay_msec(500)
	check(not p.is_invulnerable(), "and ends after it")
	Game.dev.god = true


func bar() -> void:
	for i in Game.map.waypoints.size():
		if Game.map.waypoints[i].get("mission", "") == "bar":
			d.wp_index = i
	d._show_waypoint()
	var m: MissionBar = d.mission
	var door: Vector3 = Game.map.mission_props.bar.door_out
	check(Director._flat_dist(d._marker.global_position, door) < 0.1, "the mark stands at the door of the bar")
	# the glass: F does not take the guns out
	m._drink()
	Input.action_press("piss")
	await phys(40)
	Input.action_release("piss")
	await phys(5)
	check(not p.weapons.visible and p.weapons._holstered, "F with the glass in hand: the guns stay away")
	for i in 900:
		m._drink_anim(1.0 / 60.0)
		if m.state != MissionBar.St.DRINK:
			break
		await get_tree().physics_frame
	check(m.state == MissionBar.St.TIPSY and p.weapons.visible and not p.hands_busy, "the glass is empty: the guns are back")
	# the raid with the player in the street, where they appear
	var out: Vector3 = Game.map.mission_props.bar.out
	for level in [Difficulty.NORMAL, Difficulty.CASUAL]:
		Game.difficulty = level
		p.global_position = d._snap_nav(door + out * 32.0)
		p.set_look(atan2(out.x, out.z), 0.0)   # he looks at the bar
		await phys(3)
		var closest := INF
		var unfair := 0
		var made := 0
		for i in 150:
			if m._spawn_one(randf() * TAU):
				made += 1
				var g: Granny = d._living[-1]
				closest = minf(closest, g.global_position.distance_to(p.global_position))
				unfair += int(not d.fair_spot(g.global_position))
			clear()
		check(made > 75 and closest >= MissionBar.NEAR_PLAYER - 0.5 and unfair == 0, "raid of the bar, level %d: %d came, the closest at %.1f m, behind his back %d" % [level, made, closest, unfair])
	Game.difficulty = Difficulty.NORMAL
	d.mission.free()
	d.mission = null


func dorm() -> void:
	for i in Game.map.waypoints.size():
		if Game.map.waypoints[i].get("mission", "") == "dorm":
			d.wp_index = i
	d._show_waypoint()
	var m: MissionDorm = d.mission
	await phys(2)
	p.global_position = d._snap_nav(m._spawn_from + m._front * 60.0)
	await phys(3)
	var closest := INF
	var made := 0
	for i in 150:
		if m._spawn_one(randf() * TAU):
			made += 1
			closest = minf(closest, (d._living[-1] as Granny).global_position.distance_to(p.global_position))
		clear()
	check(made > 75 and closest >= 15.5, "raid of the dormitory: %d came, the closest at %.1f m" % [made, closest])
	d.mission.free()
	d.mission = null


## The crowd looks at the car; those left on the avenue do not take the places of the reinforcements.
func car() -> void:
	StoryStart.at_escape(d)
	await phys(5)
	clear()
	d.phase = Director.Phase.ESCAPE_FOOT
	d._spawn_escape_crowd()
	var wrong := 0
	for g: Granny in d._living:
		var to := (d.car.global_position - g.global_position) * Vector3(1, 0, 1)
		wrong += int((-g.global_basis.z).dot(to.normalized()) < 0.9)
	check(d.alive_count() >= 8 and wrong == 0, "the crowd of %d looks at the car, %d do not" % [d.alive_count(), wrong])
	clear()
	for i in 30:   # far away on the avenue
		d.spawn_granny(d.car.global_position + Vector3(300, 0, 0)).set_physics_process(false)
	var before := d.alive_count()
	for i in 6:
		d._spawn_t = 0.0
		d._escape_trickle(0.1)
	check(d.alive_count() > before, "reinforcements come: %d" % (d.alive_count() - before))
	clear()


## The blood of a torn arm comes out of the shoulder.
func stump() -> void:
	var g := d.spawn_granny(p.global_position + Vector3(0, 0, -6), 1, Granny.S.WANDER)
	await phys(2)
	var torso: Node3D = g.parts.Torso
	var shoulder: Vector3 = g.parts.Arm_L.global_position
	var known := torso.get_children()
	g.take_hit("Arm_L", 500.0, Vector3.FORWARD, shoulder)
	var spurts := torso.get_children().filter(func(c: Node) -> bool: return not known.has(c) and c is Node3D)
	check(not spurts.is_empty() and (spurts[0] as Node3D).global_position.distance_to(shoulder) < 0.35, "the spurt is at the shoulder")
	clear()


## Dead, and out to the menu at once: the music of death does not follow.
func death_music() -> void:
	Game.dev.god = false
	p.invulnerable_until = 0.0
	p.controls_enabled = true
	var heard := [false]
	p.kill("granny")
	await phys(10)
	d.get_parent().free()   # what the change of the scene does
	Audio.stop_all()
	for i in 240:
		await get_tree().process_frame
		for player: AudioStreamPlayer in Audio._pool2d:
			heard[0] = heard[0] or (player.playing and player.stream == Audio.get_stream("music_death"))
	check(not heard[0], "no music of death in the menu")
	Game.player = null
	p = null
