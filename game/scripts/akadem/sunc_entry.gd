extends Area3D
## Two sliding leaves. The sensor covers both approaches, including the vestibule.
## The frame is static for navigation; only the moving glass is outside the bake.

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const HALF := Kit.DOOR_W * 0.5
const H := Kit.DOOR_H
const TRACK := HALF + 0.02
var _leaves: Array[AnimatableBody3D] = []
var _travel := 0.0
var _hold := 0.0
var locked := false:          # shut for everyone (Order67)
	set(value):
		locked = value
		_hold = 0.0
		set_physics_process(true)


func build(k: Kit, width: float) -> void:
	name = "Entrance"
	transform = Kit.at(Vector3(Kit.HALF - 0.16, Kit.GROUND, Kit.DOOR_Z), PI / 2)
	collision_layer = 0
	collision_mask = Game.LAYER_PLAYER | Game.LAYER_ENEMY
	monitorable = false
	k.root.add_child(self)
	# Even at full dash speed, there is time to open before the capsule reaches the glass.
	_box(self, Vector3(0, 1.45, 0), Vector3(5.2, 2.9, 11.0))
	body_entered.connect(_wake)
	body_exited.connect(_wake)
	set_physics_process(false)

	var glass := Kit.Sheets.new()
	glass.rect(Kit.at(Vector3(-HALF / 2, 0, 0)), Vector2(HALF, H), Vector2(-1, 0), Rect2(0, 0, 1, 1))
	var mesh := glass.commit(preload("res://scripts/akadem/sunc_glass.gdshader"))
	for s: float in [-1, 1]:
		var leaf := AnimatableBody3D.new()
		leaf.name = "Left" if s < 0 else "Right"
		leaf.position = Vector3(s * HALF / 2, 0, 0)
		leaf.collision_layer = Game.LAYER_WORLD
		leaf.collision_mask = 0
		add_child(leaf)
		_leaves.append(leaf)
		# A rubber seal overlaps at the centre. Repeated world/local transforms at
		# district coordinates otherwise leave a hairline gap between closed leaves.
		_box(leaf, Vector3(0, H / 2, 0), Vector3(HALF + 0.012, H, 0.085))
		var b := AkademKit.Builder.new()
		for end: float in [-1, 1]:
			b.box(Vector3(end * (HALF / 2 - 0.04), H / 2, 0), Vector3(0.08, H, 0.085), Kit.FRAME)
			b.box(Vector3(-s * 0.71, 1.14, end * 0.105), Vector3(0.035, 0.62, 0.035), Color("c4cbcb"))
			for y: float in [0.91, 1.37]:
				b.box(Vector3(-s * 0.71, y, end * 0.068), Vector3(0.032, 0.032, 0.075), Kit.STEEL)
		b.box(Vector3(0, 0.085, 0), Vector3(HALF, 0.17, 0.085), Kit.FRAME)
		b.box(Vector3(0, H - 0.053, 0), Vector3(HALF, 0.106, 0.085), Kit.FRAME, Transform3D.IDENTITY, false)
		b.box(Vector3(-s * 0.68, 1.68, 0), Vector3(0.15, 0.205, 0.008), Kit.WHITE)
		b.box(Vector3(-s * 0.68, 1.75, 0), Vector3(0.13, 0.03, 0.012), Kit.BLUE)
		for part: Mesh in [mesh, b.commit()]:
			var mi := MeshInstance3D.new()
			mi.mesh = part
			if part == mesh:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			leaf.add_child(mi)

	# Fixed panes are set behind the tracks. The inner doors of the air lock stand open.
	for depth: float in [-0.12, -2.32]:
		var f := transform.translated_local(Vector3(0, 0, depth))
		var w := width * 0.5
		for s: float in [-1, 1]:
			var side := (w + HALF) * 0.5 * s
			k.pane(f.translated_local(Vector3(side - (w - HALF) / 2, 0, 0)), w - HALF, H, -1)
			for x: float in [HALF, (w + HALF) * 0.5, w - 0.035]:
				k.shell.box(Vector3(x * s, H / 2, 0), Vector3(0.075, H, 0.085), Kit.FRAME, f)
			k.shell.box(Vector3(side, 0.065, 0), Vector3(w - HALF, 0.13, 0.08), Kit.FRAME, f)
			if depth < -1:
				k.shape(Vector3(side, H / 2, 0), Vector3(w - HALF, H, 0.08), f)
				var flank := f * Kit.at(Vector3(w * s, 0, 1.1), s * PI / 2)
				k.pane(flank.translated_local(Vector3(-1.1, 0, 0)), 2.2, Kit.CEIL, -1)
				k.solid(k.inside, Vector3(0, H / 2, 0), Vector3(0.07, H, 0.07), Kit.FRAME, flank)
				k.shape(Vector3(0, Kit.CEIL / 2, 0), Vector3(2.2, Kit.CEIL, 0.065), flank)
		k.pane(f.translated_local(Vector3(-w, H, 0)), width, Kit.CEIL - H, -1)
		for x in range(-3, 4):
			k.shell.box(Vector3(x * w / 4, (H + Kit.CEIL) / 2, 0), Vector3(0.055, Kit.CEIL - H, 0.09), Kit.FRAME, f)
		k.shell.box(Vector3(0, H + 0.075, 0), Vector3(width, 0.15, 0.20), Kit.FRAME, f, false)
		k.shape(Vector3(0, (H + Kit.CEIL) / 2, 0), Vector3(width, Kit.CEIL - H, 0.12), f, false)
	k.detail.box(Vector3(0, H + 0.09, 0.02), Vector3(0.36, 0.11, 0.13), Kit.FRAME, transform, false)
	k.glow.box(Vector3(0, H + 0.09, 0.09), Vector3(0.11, 0.025, 0.01), Kit.WHITE, transform)
	k.inside.box(Vector3(0, H + 0.19, -2.43), Vector3(1.08, 0.35, 0.07), Color("137d60"), transform)
	k.label(transform * Kit.at(Vector3(0, H + 0.19, -2.48), PI), "ВЫХОД", 1.0, 0.32, Color.WHITE)


static func _box(parent: CollisionObject3D, center: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.position = center
	parent.add_child(cs)


func _wake(_body: Node3D) -> void:
	_hold = 0.65
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var occupied := has_overlapping_bodies()
	_hold = maxf(0.0, _hold - delta)
	var target := TRACK if (occupied or _hold > 0) and not locked else 0.0
	_travel = move_toward(_travel, target, delta * (7.0 if target > 0 or locked else 2.7))
	_leaves[0].position = Vector3.LEFT * (HALF * 0.5 + _travel)
	_leaves[1].position = Vector3.RIGHT * (HALF * 0.5 + _travel)
	if _travel == target and (occupied or _hold <= 0 or locked):
		set_physics_process(false)
