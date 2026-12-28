class_name StoryStart
## Puts the player right before a part of the story: for the --mission launch option and for coming back after a
## death. The Director is then brought there by the caller through its own steps.


## Just outside the activation circle of route point `idx`, on the side he comes from, facing it.
static func at_mission(d: Director, idx: int) -> bool:
	var m := d.map
	var front := idx == m.waypoints.size() - 1
	var wp: Dictionary = m.waypoints[idx]
	var target := d.store_capture_point() if front else AkademTerrain.ground(MapBuilder.v3(wp["pos"]))
	var radius := Director.STORE_CAPTURE_RADIUS if front else float(wp.get("radius", 12.0))
	var prev := m.spawn_xf.origin if idx == 0 else MapBuilder.v3(m.waypoints[idx - 1]["pos"])
	var out := _out(m)
	var back := out if front else prev - target
	back.y = 0.0
	back = back.normalized() if back.length() > 0.1 else out
	return place(d.player, target + back * (radius + 6.0), back, m.yarche_door if front else target)


## Fixed checkpoints: route point id -> [x, z, own, next]. The spot is 45-55 m before the point, on the way in
## from the previous one. `own` is the yaw along the nav path to this point, `next` the yaw along it to the
## following point (used when he is on his way to that one; the last point has next = own). The yaws are the nav
## path direction on the real terrain, computed as tests/checkpoints.gd path_dir does (~10 m ahead, atan2(-x, -z)).
## Recompute them after any change of the map or the route. The spots stand on the carriageway of the nearest
## street, except tsvetnoy, ngu_new and ilyich.
const SPOTS := {
	"tsvetnoy_stop": [-570.17, 83.55, -1.9412, -1.9412],
	"tsvetnoy": [-230.42, 215.94, -1.2341, 0.5010],
	"ngu_new": [-416.1, -192.3, 0.1986, -1.1898],
	"dorm4": [-337.7, -479.0, -0.6702, -2.0955],   # past the stop of the raid's bus (hidden there from the start)
	"comein": [-219.54, -193.84, -1.4667, 1.9606],
	"ilyich": [-241.99, -171.41, 1.8389, -2.8027],
	"dom_uchenyh": [115.91, 372.85, -2.3668, -1.5814],
	"yarche": [569.13, -171.56, -1.1728, -1.1728],   # the last point has no next one
}
const SPOT_Y := 0.2


## Where a death brings him back. The start until the first route point is reached. Then the spot of the point
## he is at; while he walks to the next one, the spot of the one before it (that one is already done).
static func checkpoint(d: Director) -> Dictionary:
	var m := d.map
	var idx := d.wp_index if d._mission_reached else d.wp_index - 1
	if idx < 0:
		var o := m.spawn_xf.origin
		return {"pos": AkademTerrain.ground(o, SPOT_Y), "yaw": m.spawn_xf.basis.get_euler().y}
	idx = mini(idx, m.waypoints.size() - 1)
	var spot: Array = SPOTS[String(m.waypoints[idx]["id"])]
	var yaw: float = spot[2] if d._mission_reached else spot[3]   # on the way to the next point: its yaw
	return {"pos": AkademTerrain.ground(Vector3(spot[0], 0.0, spot[1]), SPOT_Y), "yaw": yaw}


## Inside the store by the entrance, facing the button.
static func at_button(d: Director) -> bool:
	var out := _out(d.map)
	return place(d.player, d.map.yarche_door - out * 6.0, -out, d.map.red_button.global_position, true)


## At the button, facing the exit.
static func at_escape(d: Director) -> bool:
	var button := d.map.red_button.global_position
	var to_door := d.map.yarche_door - button
	to_door.y = 0.0
	to_door = to_door.normalized()
	return place(d.player, button + to_door * 1.2, to_door, d.map.yarche_door, true)


## From the store outwards, as in Director._front_point.
static func _out(m: MapBuilder) -> Vector3:
	var out := m.yarche_door - m.yarche.global_position
	out.y = 0.0
	return out.normalized()


## Jump directly to the smouldering car without playing the duel or the stunt.
static func rage(d: Director) -> void:
	const Rescue := preload("res://scripts/sonya_rescue.gd")
	d.skip_intro(d.map.waypoints.find_custom(func(w): return w.get("id") == "dom_uchenyh"))
	d.start_duel()
	var front: Vector3 = d.mission.front
	var plaza := Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), d.mission.center)
	var coupe := Rescue.Coupe.new()
	d.get_parent().add_child(coupe)
	var wreck := AkademTerrain.ground(plaza * Rescue.WRECK)
	coupe.global_transform = Transform3D(plaza.basis * Basis(Vector3.UP, -PI/2), wreck)
	Rescue.ignite_wreck(coupe)
	d.player.global_position = AkademTerrain.ground(plaza * Rescue.GROUND, 0.1)
	d.player.velocity = Vector3.ZERO
	var dir := coupe.global_position - d.player.global_position
	d.player.set_look(atan2(-dir.x, -dir.z), -0.12)
	d.mission.start_rage(coupe)


## Puts the player on a free spot near `pos` and looks at `focus`. False (and a warning) if there is none.
static func place(p: Player, pos: Vector3, along: Vector3, focus: Vector3, inside := false) -> bool:
	var spot := free_spot(p, pos, along, inside)
	if spot == Vector3.INF:
		push_warning("no free spot near %s" % pos)
		return false
	p.global_position = spot
	p.velocity = Vector3.ZERO
	var to := focus - spot
	p.set_look(atan2(-to.x, -to.z), -0.05)
	return true


## The wanted point or the nearest free one (further along `along`, then aside); Vector3.INF if none. The
## player's capsule is tested 0.2 m above the ground, then 1.2 m as a fallback; any overlap counts as busy.
static func free_spot(p: Player, pos: Vector3, along: Vector3, inside: bool) -> Vector3:
	# the body's own walls count here, even while the developer's noclip has the mask at 0
	var mask := p.collision_mask
	p.collision_mask = Game.BODY_MASK
	var spot := _first_free(p, pos, along, inside)
	p.collision_mask = mask
	return spot


static func _first_free(p: Player, pos: Vector3, along: Vector3, inside: bool) -> Vector3:
	var m: MapBuilder = Game.map
	var side := along.cross(Vector3.UP)
	for y in [0.2, 1.2]:
		for push in [0.0, 3.0, 6.0]:
			for shift in [0.0, 2.0, -2.0, 4.0, -4.0]:
				var c: Vector3 = pos + along * push + side * shift
				c.y = m.yarche.global_position.y + y if inside else AkademTerrain.at(c) + y
				if m.in_town(c) and m.in_yarche(c, 0.0 if inside else 1.0) == inside and not m.in_building(c, 0.4) \
						and not p.test_move(Transform3D(Basis.IDENTITY, c), Vector3.DOWN * 0.05, null, 0.001, true):
					return c
	return Vector3.INF
