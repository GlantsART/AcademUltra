extends Node
## Small faults found by reading the code, one check for each, on the real main.tscn.
##   godot --headless --fixed-fps 60 --path game res://tests/review_fixes.tscn
## Exit code: number of failures.

const DevMode := preload("res://scripts/dev_mode.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
const PARKING := Vector2(603.5, -305.7)   # a lot drawn only on the ground picture, far from the roads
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
	if load("res://tests/test_exit.gd").players_folder(get_tree()):
		return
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
	check(AudioServer.is_bus_mute(0), "a test is silent")
	await minigun()
	await paused()
	await bar()
	await dorm()
	await car()
	await stump()
	await legs()
	await slam()
	await store()
	await hunters()
	drone()
	await school()
	steps()
	await shells()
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
		check(made >= 145 and closest >= MissionBar.NEAR_PLAYER - 0.5 and unfair == 0, "raid of the bar, level %d: %d came, the closest at %.1f m, behind his back %d" % [level, made, closest, unfair])
	# one lost behind the house while he stands at the door: back into the street, not beside him
	Game.difficulty = Difficulty.NORMAL
	p.global_position = d._snap_nav(door + out * 2.0)
	p.set_look(atan2(-out.x, -out.z), 0.0)
	await phys(3)
	var lost := d.spawn_granny(door - out * 45.0, 1, Granny.S.AMBUSH)
	lost.arena = true
	lost.set_meta("raid_t", d.elapsed - 100.0)
	await phys(1)
	m._return_strays()
	var gap := lost.global_position.distance_to(p.global_position)
	check(lost.global_position.distance_to(door - out * 45.0) > 5.0 and gap >= 15.5, "a stray comes back with him at the door, %.1f m away" % gap)
	clear()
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
	check(made >= 145 and closest >= 15.5, "raid of the dormitory: %d came, the closest at %.1f m" % [made, closest])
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
	d._press_button()
	for i in 80:
		d._spawn_t = 0.0
		d._escape_trickle(0.1)
		for g: Granny in d._living:   # he leads the crowd away from the car
			g.set_physics_process(false)
			g.global_position = d.car.global_position + Vector3(300, 0, 0)
	var came := d.alive_count() - before
	var limit := Game.crowd(Director.CROWD_SIZE + Director.CROWD_MORE)
	check(came >= limit and came <= limit + 1, "reinforcements come, but not without end: %d of %d" % [came, limit])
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


## Legs shot off in the crouch: no leap at him.
func legs() -> void:
	StoryStart.place(p, d.store_capture_point(), Vector3.FORWARD, d.map.yarche_door)
	await phys(10)
	var g := d.spawn_granny(d._snap_nav(p.global_position + p.forward() * 5.0), 1)
	await phys(2)
	g.state = Granny.S.WINDUP
	g._state_t = 0.0
	g.take_hit("Leg_L", 500.0, Vector3.FORWARD, g.global_position)
	g.take_hit("Leg_R", 500.0, Vector3.FORWARD, g.global_position)
	var leapt := false
	for i in 90:
		await phys(1)
		leapt = leapt or g.state == Granny.S.LEAP
	check(g.is_alive() and not leapt, "no legs: no leap")
	clear()


## A shot under his feet and Ctrl in the next tick.
func slam() -> void:
	StoryStart.place(p, d.store_capture_point(), Vector3.FORWARD, d.map.yarche_door)
	await phys(30)
	check(p.is_on_floor(), "he stands")
	Input.action_press("slide")   # the player sees the press in the next tick
	await phys(1)
	p.blast_jump(Vector3(6, 6, 0))
	await phys(1)
	check(p.is_on_floor() and not p._blast_carry, "the slam has cut the flight off at once")
	Input.action_release("slide")
	await phys(5)
	check(not p._slam, "the hard landing is over on the ground")
	# at a gun taken in the fall he is not on a height any more
	var watch: Node = get_tree().root.find_children("*", "CheeseWatch", true, false)[0]
	var gun: Node3D = Game.map.mission_props.dorm.minigun
	Game.dev.god = false
	p.invulnerable_until = INF
	p.global_position = gun.seat_position() + Vector3.UP * 2.0
	await phys(2)
	watch.elevated = true
	gun.mount(p)
	await phys(3)
	check(not p.is_on_floor() and not watch.elevated, "at the minigun taken in the air: no cheese")
	gun.dismount()
	p.invulnerable_until = 0.0
	Game.dev.god = true
	await phys(60)


## The sentries of the store and the button behind the wall.
func store() -> void:
	d.phase = Director.Phase.ROUTE
	d._front_cleared = false
	d.wp_index = Game.map.waypoints.size() - 1
	d._show_waypoint()
	var guards := d._living.filter(func(g: Granny) -> bool: return g.raider)
	var shop: Node3D = d.map.yarche
	p.global_position = shop.to_global(Vector3(-30, 0.2, -30))
	d._route_logic()
	check(guards.size() >= 9 and not d.raid.guards_alerted, "far aside: %d guards stand" % guards.size())
	guards[0].blind()
	check(d.raid.guards_alerted and guards[1].state == Granny.S.CHASE and guards[0].state == Granny.S.BLIND, "one blinded: the others charge")
	d.raid.guards_alerted = false
	var last: Granny = guards.reduce(func(a: Granny, b: Granny) -> Granny: return a if shop.to_local(a.global_position).x < shop.to_local(b.global_position).x else b)
	p.global_position = last.global_position - shop.global_basis.x.normalized() * 9.0
	check(Director._flat_dist(p.global_position, d.store_capture_point()) > Director.STORE_CAPTURE_RADIUS + 1.0, "past the mark")
	d._route_logic()
	check(d.raid.guards_alerted, "9 m from a guard: they see him")
	clear()
	d.phase = Director.Phase.BUTTON
	var button: Vector3 = d.map.red_button.global_position
	var local := shop.to_local(button)
	p.global_position = shop.to_global(Vector3(local.x, 0.0, d.map.yarche_box.end.z + 0.4))
	check(p.global_position.distance_to(button) < 2.8 and not d._at_button(), "behind the back wall, %.2f m from the button: no" % p.global_position.distance_to(button))
	p.global_position = shop.to_global(Vector3(local.x, 0.0, local.z - 1.2))
	check(d._at_button(), "in front of it: yes")


## Those still chasing him at the button come back with the checkpoint.
func hunters() -> void:
	clear()
	var from := d.store_capture_point()
	p.global_position = from + Vector3.UP * 0.1
	for i in 3:
		var g := d.spawn_granny(from + Vector3(3.0 + i * 2.0, 0.1, 0))
		g.hunted = true
	d.spawn_granny(from + Vector3(0, 0.1, 5))
	var spots := d._hunter_spots()
	clear()
	d._hunters = JSON.parse_string(JSON.stringify(spots))
	check(Achievements.hunt_status().ends_with("живы: 3"), "they count before they are placed")
	d._return_hunters()
	var near := INF
	for g: Granny in d._living:
		near = minf(near, g.global_position.distance_to(p.global_position))
	check(spots.size() == 3 and d.alive_count() == 3 and d._living.all(func(g: Granny) -> bool: return g.hunted) and near > 30.0 and d._hunters.is_empty(), "three chasers come back, the nearest at %.1f m" % near)
	clear()


func drone() -> void:
	var it: Node3D = load("res://scripts/fpv_drone.gd").new()
	add_child(it)
	check(it._buzz.bus == &"Effects", "the drone obeys the volume")
	it.free()


## He rides into SUNC and Order 67 locks him in: the scooter waits in the square, not behind the doors locked for good.
func school() -> void:
	clear()
	var sunc: Node3D = Game.map.world.sunc
	var scooter: Scooter = Game.map.mission_props.bar.scooter
	d.scooter = scooter
	for over: bool in [false, true]:   # carried out before he has the sword; the whole order
		p.global_position = sunc.to_global(Vector3(6.5, 0.15, 10.25))
		scooter.follow(p.global_position, 0.0, 0.0, 0.0, 0.0)
		p.ride(scooter)
		Game.spared = 0
		var chaser := d.spawn_granny(sunc.to_global(Vector3(17, 0.2, 10.25)), 1)
		chaser.hunted = true
		d.order._lock_in()
		check(chaser.is_queued_for_deletion() and Game.spared == 0, "the street's chaser is gone, he did not let her go: %d" % Game.spared)
		check(p.vehicle == null and sunc.contains(scooter.global_position), "the scooter is in the hall with him")
		if over:
			d.order._cleared()
			d.order._finish()
		else:
			d.order._reset()
		await phys(3)
		var at := scooter.global_position
		var far := Director._flat_dist(at, sunc.get_node("Entrance").global_position)
		check(not sunc.contains(at) and far < 6.0, "%s: it stands by the entrance, %.1f m from it" % ["the order is done" if over else "the order is off", far])
		check(d._body_fits(at + Vector3.UP * 0.35 + scooter.global_basis.z * 1.3), "and there is room to get on")
		p.global_position = at + Vector3(0.8, 0.2, 0.0)
		await phys(2)
		check(d._scooter_interact() and p.vehicle == scooter, "he gets on")
		await phys(20)
		check(not p.test_move(p.global_transform, p.forward() * 3.0), "and rides off")
		p.dismount()
	d.scooter = null


## Dead, and out to the menu at once: the music of death does not follow.
## The sound of his steps goes by the ground under him, and every kind has all its recordings.
func steps() -> void:
	var map := Game.map as AkademMap
	var w := map.world
	var near := func(p: Vector2) -> Vector3: return Vector3(p.x, 0.0, p.y)
	var mid := func(cls: String) -> Vector3:
		for r: Dictionary in w.data.roads:
			var a := Vector2(r.pts[0][0], r.pts[0][1])
			var b := Vector2(r.pts[1][0], r.pts[1][1])
			if r.cls == cls and w.in_play(near.call((a + b) / 2)) and a.distance_to(b) > 20.0:
				return near.call((a + b) / 2)
		return Vector3.INF
	var rink: Array = w.data.rinks.filter(func(r: Array) -> bool: return int(r[5]) == 0)[0]
	var store := map.yarche.global_transform * map.yarche_box.get_center()
	var bar: Dictionary = map.mission_props.bar
	var places := {
		"a street": [mid.call("residential"), &"asphalt"], "the avenue": [mid.call("secondary"), &"asphalt"],
		"a parking lot": [Vector3(PARKING.x, 0.0, PARKING.y), &"asphalt"],
		"a footway": [mid.call("footway"), &"stone"], "a forest path": [mid.call("path"), &"snow"],
		"the snow by the start": [Vector3(-500.0, 0.0, 20.0), &"snow"], "a roof": [Vector3(0.0, 12.0, 0.0), &"snow"],
		"a porch": [mid.call("path") + Vector3.UP * 0.6, &"stone"], "a rink": [Vector3(rink[0], 0.0, rink[1]), &"ice"],
		"the store": [Vector3(store.x, 0.1, store.z), &"tile"], "the bar": [bar.center, &"stone"],
		"SUNC": [w.sunc.to_global(Vector3(0.0, 0.2, 10.0)), &"lino"],
		"SUNC's square": [w.sunc.to_global(Vector3(22.0, 0.0, 12.0)), &"stone"],
	}
	for place: String in places:
		var kind := map.surface(places[place][0])
		check(kind == places[place][1], "%s sounds as %s: %s" % [place, places[place][1], kind])
	for kind: String in Audio.STEP_KINDS:
		check(Player.STEP_DB.has(StringName(kind)), "the steps on %s have a level" % kind)
		for i in Audio.STEP_VARIANTS:
			if Audio.get_stream("footstep_%s_%d" % [kind, i + 1]) == null:
				check(false, "footstep_%s_%d is there" % [kind, i + 1])
	p.global_position = map.spawn_xf.origin
	p._step_acc = 0.0
	var last := -1
	var same := false
	for i in 40:
		p._step(map)
		same = same or p._step_no == last
		last = p._step_no
	check(not same, "no step sounds twice in a row")


## Every cartridge is heard once, just before it counts.
func shells() -> void:
	Audio.stop_all()
	p.controls_enabled = true
	p.sword_only = false
	p.weapons.set_holstered(false)
	p.weapons.switch_to(0)
	await phys(40)
	p.weapons.mags[0] = 3
	p.weapons.reload()
	var early := 0
	for i in 150:
		await phys(1)
		early = maxi(early, p.weapons._shells_heard - p.weapons._shells_in)
	check(p.weapons.mags[0] == 6 and p.weapons._shells_heard == 3 and early == 1,
		"three cartridges, three sounds: %d, %d" % [p.weapons.mags[0], p.weapons._shells_heard])


func death_music() -> void:
	Game.dev.god = false
	p.invulnerable_until = 0.0
	p.controls_enabled = true
	var heard := [false]
	# with the glass in his hand and the phone on the screen
	d.phase = Director.Phase.ROUTE
	for i in Game.map.waypoints.size():
		if Game.map.waypoints[i].get("mission", "") == "bar":
			d.wp_index = i
	d._show_waypoint()
	d.mission._drink()
	Game.hud.show_phone_line("...", "...")
	Game.respawn = {"wp": 3, "deaths": 0}
	Game.deaths = 4
	Game.dev = null
	p.kill("granny")
	await phys(10)
	check(not is_instance_valid(d.mission._glass), "no glass before the camera of the dead")
	check(not Game.hud._phone.visible, "no phone either")
	check(int(JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE)).deaths) == 5, "the death is in the file at once")
	Game.respawn = {}
	DirAccess.remove_absolute(Game.SAVE)
	d.get_parent().free()   # what the change of the scene does
	Audio.stop_all()
	for i in 240:
		await get_tree().process_frame
		for player: AudioStreamPlayer in Audio._pool2d:
			heard[0] = heard[0] or (player.playing and player.stream == Audio.get_stream("music_death"))
	check(not heard[0], "no music of death in the menu")
	Game.player = null
	p = null
