extends RefCounted
## Extend the till along the centre aisle so all three items face the doorway.
const Special := preload("res://scripts/raid_weapon.gd")
const Art := preload("res://scripts/raid_models.gd")
const TINT := [Color("ff9a38"), Color("95d5ff"), Color("ff415c")]
const REACH := 3.4
var player: Player
var stands: Array[Node3D] = []
var items := [Art.FIRE, Art.DRUM, Art.EYES]
var displays: Array[Node3D] = []
var labels: Array[Label3D] = []


func _init(shop: Node3D, p: Player) -> void:
	player = p
	var counter := StaticBody3D.new()
	counter.collision_layer = Game.LAYER_PROP
	shop.add_child(counter)
	counter.position = Vector3(2.87,0.65,-4.6)
	var size := Vector3(1.06,1.06,2.68)
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = size
	counter.add_child(cs)
	Models._box(counter, "Counter", size, Vector3.ZERO, Color("398449"))
	Models._box(counter, "Trim", Vector3(1.1,0.1,2.72), Vector3.UP * 0.49, Color("ffd53b"))
	for i in items.size():
		var stand := Node3D.new()
		shop.add_child(stand)
		stand.position = Vector3(2.87, 1.19, -5.48 + i * 0.88)
		stand.rotation.y = PI/2
		stands.append(stand)
		Models._box(stand, "Tray", Vector3(0.62, 0.045, 0.98), Vector3.UP * 0.023, Color("1a2732"))
		var label := Label3D.new()
		label.position = Vector3(0,0.59,0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 44
		label.outline_size = 12
		label.pixel_size = 0.0022
		label.visibility_range_end = 4.6
		stand.add_child(label)
		labels.append(label)
		var model := Art.make(i)
		stand.add_child(model)
		displays.append(model)
		_place(i, i)
	var light := OmniLight3D.new()
	shop.add_child(light)
	light.position = Vector3(2.35,2.65,-4.76)
	light.omni_range = 3.3
	light.light_energy = 2.0


func _place(slot: int, item: int) -> void:
	items[slot] = item
	var stand := stands[slot]
	var pad := stand.get_child(0) as MeshInstance3D
	pad.material_override = Models.mat(Color("1a2732") if item < 0 else TINT[item].darkened(0.61))
	labels[slot].visible = item >= 0
	if item < 0:
		return
	var model := displays[item]
	if model.get_parent() != stand:
		model.reparent(stand, false)
	model.position = Vector3(0,0.16 if item == Art.EYES else 0.28,-0.1 if item == Art.EYES else 0.0)
	model.rotation.y = -0.33 if item == Art.EYES else 0.38
	model.show()
	labels[slot].text = Special.DEFS[item].get("pickup", Special.DEFS[item].title)
	labels[slot].modulate = TINT[item]


func _aimed() -> int:
	var cam := player.camera
	var origin := cam.global_position
	if origin.distance_squared_to(stands[1].global_position) > 25.0 or player.weapons._holstered:
		return -1
	var to := origin - cam.global_basis.z * REACH
	var q := PhysicsRayQueryParameters3D.create(origin, to, Game.LAYER_WORLD)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		to = hit.position
	var best := -1
	var nearest := INF
	for i in items.size():
		if items[i] < 0:
			continue
		var model := displays[items[i]] as MeshInstance3D
		var bounds := model.mesh.get_aabb().grow(0.073)
		var at = bounds.intersects_segment(model.to_local(origin), model.to_local(to))
		if at != null:
			var dist := (model.global_position-origin).cross(cam.global_basis.z).length_squared()
			if dist < nearest:
				nearest = dist
				best = i
	return best


func prompt() -> String:
	var i := _aimed()
	if i < 0:
		return ""
	var item: int = items[i]
	var w := player.weapons.special
	var verb := "Обменять на" if w else "Взять"
	var left: float = w.supply[item] if w else Special.DEFS[item].capacity
	return "[{interact}] %s %s  ·  %s" % [verb, labels[i].text.to_lower(), Special.amount(item, left)]


func interact() -> bool:
	var slot := _aimed()
	if slot < 0:
		return false
	var item: int = items[slot]
	var w := player.weapons
	var old := w.special.held if w.special else -1
	displays[item].hide()
	_place(slot, old)
	w.equip_special(item)
	Game.hud.set_objective_sub("")
	Game.hud.special_hint(Special.DEFS[item].title, Special.DEFS[item].hint)
	return true
