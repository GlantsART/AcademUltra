extends "res://tests/mission_yarche.gd"
## The new kinds of grannies in the real raid at the store: the three special weapons on each of them, the elder
## among the raiders.
## godot --headless --fixed-fps 60 --path game res://tests/kind_raid.tscn

const KINDS := [GrannyKind.JAR, GrannyKind.MOON, GrannyKind.ELDER, GrannyKind.BASIN]


func run() -> void:
	seed(91)
	d = Game.director
	p = d.player
	w = p.weapons
	shop = d.map.yarche
	d.skip_intro(d.map.waypoints.size() - 1)
	await wait_frames(5)
	for g in d._living.duplicate():
		g.queue_free()
	await wait_frames(2)
	p.invulnerable_until = INF
	d._start_arena(d._front_point(), d.raid.total, true)
	d.raid.delay = INF   # no waves of its own
	await _laser()
	await _grenade()
	await _flame()
	await _elder()
	print("KIND_RAID failures=", errors)
	Exit.quit(get_tree(), int(errors > 0), p)


## A raider of this kind that stands still, in the pose of a chase.
func _raider(v: int, x: float, z: float) -> Granny:
	var g := d.spawn_arena_granny(shop.to_global(Vector3(x, 0.12, z)), v)
	g.join_raid(false)
	g.set_physics_process(false)
	g.rotation.y = shop.global_rotation.y + PI
	for i in 30:
		g._animate(1.0 / 60.0, 4.0)
		if g.kind:
			g.kind.animate(1.0 / 60.0)
	return g


func _fire_at(item: int, at: Vector3, frames: int) -> void:
	w.equip_special(item)
	w.special.fill()
	aim(shop.to_global(at))
	await wait_frames(25)
	Input.action_press("fire")
	await wait_frames(frames)
	Input.action_release("fire")
	await wait_frames(3)


func _all_dead(line: Array) -> bool:
	return line.all(func(g: Granny) -> bool: return not g.is_alive() and g.hitboxes.is_empty())


## The beam goes through a list of hitboxes: a kind that frees its own at once would break it. The order of the list
## is the engine's, so several basins from both sides are tried.
func _laser() -> void:
	place(0, 2)
	for turn in 4:
		var line := []
		for i in KINDS.size():
			line.append(_raider(KINDS[(i + turn) % KINDS.size()], 0, -1.5 - i * 1.5))
		await _fire_at(Art.EYES, Vector3(0, 1.3, -9), 10)
		check(_all_dead(line), "laser through all four kinds, order %d" % turn)
		await wait_frames(30)
	for turn in 6:
		var line := []
		for i in 5:
			var g := _raider(GrannyKind.BASIN, (turn - 2.5) * 0.04, -1.5 - i * 1.4)
			if (i + turn) % 2 == 1:   # her back to him
				g.rotation.y += PI
			line.append(g)
		await _fire_at(Art.EYES, Vector3(0, 1.0 + turn * 0.1, -9), 10)
		check(_all_dead(line), "laser through five basins, %d" % turn)
		await wait_frames(20)


func _grenade() -> void:
	place(0, 2)
	var group := []
	for i in KINDS.size():
		group.append(_raider(KINDS[i], (i - 1.5) * 0.9, -4.0))
	await _fire_at(Art.DRUM, Vector3(0, 0.9, -4), 30)
	check(_all_dead(group), "one grenade kills all four kinds")
	await wait_frames(30)


## Fire goes past the basin and does not set off the bottle by itself.
func _flame() -> void:
	place(0, 2)
	for v: int in KINDS:
		var g := _raider(v, 0, -2.5)
		await _fire_at(Art.FIRE, Vector3(0, 1.1, -2.5), 60)
		check(_all_dead([g]), "the flamethrower burns kind %d" % v)
		await wait_frames(20)


## The raid leads her by waypoints. In his sight she keeps back and shouts; alone she comes for him.
func _elder() -> void:
	place(0, -12)
	var mates := [_raider(1, -2, -26), _raider(2, 2, -26)]
	var elder := _raider(GrannyKind.ELDER, 0, -34)
	elder.set_physics_process(true)
	var shouted := false
	for i in 900:
		await wait_frames(1)
		if mates.all(func(g: Granny) -> bool: return g.rally > 1.0):
			shouted = true
			break
	check(shouted and elder.raider, "an elder of the raid shouts and drives the raiders on")
	check(elder.global_position.distance_to(p.global_position) > 11.0, "from a distance: %.1f m" % elder.global_position.distance_to(p.global_position))
	elder.blind()
	await wait_frames(2)
	check(not Models.find(elder.model, "Weapon").visible and mates.all(func(g: Granny) -> bool: return g.rally == 1.0),
		"blinded she lets go of the megaphone, the raiders slow down")
	elder._die(Vector3.FORWARD, false, true)
	for g in mates:
		g._die(Vector3.FORWARD, false, true)
	var alone := _raider(GrannyKind.ELDER, 0, -30)
	alone.set_physics_process(true)
	var came := false
	for i in 1800:
		await wait_frames(1)
		if alone.state == Granny.S.WINDUP or alone.global_position.distance_to(p.global_position) < 1.5:
			came = true
			break
	check(came and alone.leap_range == 4.5, "alone she comes for him like an ordinary raider")
	alone._die(Vector3.FORWARD, false, true)
	await wait_frames(5)
