extends Node
## Every place at a house door and at a bench where grannies appear, before the navigation is ready and after: none of them
## may be put inside a porch, and from the doors with a high porch they get to the player.
##   godot --headless --fixed-fps 60 --path game res://tests/door_spots.tscn
## Exit code: number of failures.

const DevMode := preload("res://scripts/dev_mode.gd")
const RUN := 20.0          # s for a granny to come from the high porch
var errors := 0
var d: Director
var p: Player


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	seed(7)
	run.call_deferred()


## Something solid over the feet, lower than her head: she stands inside a porch, not on it.
func buried(at: Vector3) -> bool:
	var space := (Game.map as Node3D).get_world_3d().direct_space_state
	var feet := at + Vector3.UP * 0.05
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * (Granny.BODY_HEIGHT + 0.4), feet, Game.LAYER_NAV)
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and hit.position.y - at.y > 0.6


func scan(when: String) -> void:
	var bad := 0
	for spot: Array in Game.map.spots:
		var s := d._snap_nav(spot[0])
		if s != Vector3.INF and buried(s):
			bad += 1
			print("  buried ", when, " spot ", spot, " -> ", s)
	# any point of the high porch, not only the place at its door
	for e: Array in Game.map.world.data.entrances:
		if int(e[4]) != 6:
			continue
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(e[2])), Vector3(e[0], 0, e[1]))
		for i in 26:
			for j in 8:
				var s := d._snap_nav(xf * Vector3(-1.4 + i * 0.2, 0, j * 0.2))
				if s != Vector3.INF and (buried(s) or Game.map.in_building(s, 0.2)):
					bad += 1
					print("  buried ", when, " porch ", i, " ", j, " -> ", s)
	check(bad == 0, "%s: %d of %d places are inside something" % [when, bad, Game.map.spots.size()])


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
	await phys(3)
	check(not Game.map.is_nav_ready, "the navigation is not ready yet")
	scan("before the navigation")
	while not Game.map.is_nav_ready:
		await get_tree().process_frame
	await phys(5)
	scan("with the navigation")
	d.set_process(true)
	d.skip_intro()
	await porches()
	print("DOOR SPOTS FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p)


## The high porches (kind 6 of the entrances): three grannies out of the door reach him in the street.
func porches() -> void:
	for e: Array in Game.map.world.data.entrances:
		if int(e[4]) != 6:
			continue
		var out := Vector3(sin(deg_to_rad(e[2])), 0, cos(deg_to_rad(e[2])))
		var best := -1
		for i in Game.map.spots.size():
			if best < 0 or (Game.map.spots[i][0] as Vector3).distance_to(Vector3(e[0], 0, e[1])) < (Game.map.spots[best][0] as Vector3).distance_to(Vector3(e[0], 0, e[1])):
				best = i
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(e[2])), Vector3(e[0], 0.2, e[1]))
		# round the porch: by the corner of the house, in front, past the flight of steps, far along the wall
		for from: Vector3 in [Vector3(-7, 0, 3), Vector3(-3, 0, 12), Vector3(2, 0, 14), Vector3(9, 0, 8), Vector3(14, 0, 2), Vector3(-5, 0, 6)]:
			for turn in 2:
				await group(best, xf * from, "%s, group %d" % [from, turn])


func group(spot: int, stand: Vector3, what: String) -> void:
	p.global_position = stand
	p.velocity = Vector3.ZERO
	await phys(10)
	var first := d.grannies.size()
	for k in 2:
		d._spawn_at_spot(spot, 3, Granny.S.CHASE)
		await phys(50)
	var left := d.grannies.slice(first)
	var all := left.duplicate()
	for i in int(RUN * 60.0):
		await get_tree().physics_frame
		p.global_position = Vector3(stand.x, p.global_position.y, stand.z)
		left = left.filter(func(g: Granny) -> bool: return g.global_position.distance_to(p.global_position) > 2.5)
		if left.is_empty():
			break
	check(all.size() >= 4 and left.is_empty(), "%s: %d come, still away %s" % [what, all.size(),
		left.map(func(g: Granny) -> String: return "%s state %d" % [g.global_position, g.state])])
	for g: Granny in all:
		d._remove_granny(g)
		g.queue_free()
	await phys(3)
