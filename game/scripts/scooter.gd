class_name Scooter
extends Node3D
## The yellow sharing e-scooter by the Co.Mein porch (stage 5, then the ride along улица Ильича). Anton rides it
## standing on the deck: the player stays a CharacterBody3D (Player.ride / Player.dismount) and this node only
## follows him. While he rides, its handlebar is drawn in first person instead (make_viewmodel: his left hand on
## the grip, the shotgun stays in the right). Parked, it is a small obstacle (Game.LAYER_PROP).
## Model axes: front -Z, the origin on the ground under the middle of the deck.

const DECK_Y := 0.14          # the deck's height: the rider's eyes are this much higher than on foot
const RIDER_Z := 0.24         # where the rider stands, behind the origin
const WHEEL_R := 0.11
const MOTOR_DB := -9.0

const YELLOW := Color("f2c21b")
const BLACK := Color("23262a")
const RUBBER := Color("17181a")
const GREY := Color("8a9096")
# Anton's gloves and sleeves (the shotgun model's palette)
const GLOVE := Color("38454d")
const KNUCKLE := Color("526169")
const CLOTH := Color("3b5c52")
const CUFF := Color("2a403b")

var rider: Player = null
var _top: Node3D                 # stem top and handlebar: hidden while ridden (drawn in first person)
var _stand: Node3D               # the kickstand: out when parked
var _wheels: Array[Node3D] = []
var _body: StaticBody3D
var _motor: AudioStreamPlayer3D
var _spin := 0.0
var _fallen := false


func _ready() -> void:
	var low := AkademKit.Builder.new()
	low.box(Vector3(0, 0.12, 0.02), Vector3(0.19, 0.05, 0.8), BLACK)
	low.box(Vector3(0, 0.1, 0.02), Vector3(0.205, 0.035, 0.82), YELLOW)
	low.box(Vector3(0, 0.148, 0.06), Vector3(0.16, 0.008, 0.62), Color("2e3236"))   # grip tape
	low.box(Vector3(0, 0.24, 0.43), Vector3(0.07, 0.025, 0.26), YELLOW, Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3.ZERO))
	low.box(Vector3(0, 0.19, 0.5), Vector3(0.05, 0.03, 0.03), Color("d02a2a"))   # tail light
	_strut(low, Vector3(0, 0.11, -0.46), Vector3(0, 0.34, -0.43), 0.05, YELLOW)    # fork
	_strut(low, Vector3(0, 0.3, -0.43), Vector3(0, 0.95, -0.38), 0.05, YELLOW)     # stem, lower part
	low.box(Vector3(0, 0.82, -0.415), Vector3(0.07, 0.05, 0.03), Color("fffbe8"))   # headlight
	_add(low, "Body")
	_top = Node3D.new()
	_top.name = "Top"
	add_child(_top)
	var top := AkademKit.Builder.new()
	_handlebar(top, false)
	_add(top, "Handlebar", _top)
	_stand = Node3D.new()
	add_child(_stand)
	var st := AkademKit.Builder.new()
	_strut(st, Vector3(-0.1, 0.1, 0.05), Vector3(-0.2, 0.0, 0.15), 0.02, BLACK)
	_add(st, "Kickstand", _stand)
	for z: float in [-0.46, 0.43]:
		var w := Node3D.new()
		w.position = Vector3(0, WHEEL_R, z)
		add_child(w)
		var wb := AkademKit.Builder.new()
		var axle := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
		wb.cyl(Vector3(0, -0.028, 0), WHEEL_R, WHEEL_R, 0.056, 12, RUBBER, true, axle)
		wb.cyl(Vector3(0, -0.03, 0), 0.055, 0.055, 0.06, 8, GREY, true, axle)
		_add(wb, "Wheel", w)
		_wheels.append(w)
	_body = StaticBody3D.new()
	_body.collision_layer = Game.LAYER_PROP
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 1.15, 1.0)
	cs.shape = box
	cs.position = Vector3(0, 0.58, 0.0)
	_body.add_child(cs)
	add_child(_body)
	rotation.z = 0.05   # leaning on its stand
	_motor = AudioStreamPlayer3D.new()
	_motor.bus = "Effects"
	_motor.stream = Audio.get_stream("scooter_motor_loop", true)
	_motor.unit_size = 6.0
	_motor.max_distance = 60.0
	_motor.volume_db = -60.0
	add_child(_motor)


## The stem top, the bar, the grips, the display and the bell, in the model's frame.
static func _handlebar(b: AkademKit.Builder, with_hand: bool) -> void:
	_strut(b, Vector3(0, 0.95, -0.38), Vector3(0, 1.18, -0.36), 0.045, YELLOW)
	b.box(Vector3(0, 1.19, -0.36), Vector3(0.5, 0.032, 0.032), BLACK)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * 0.29, 1.19, -0.36), Vector3(0.11, 0.042, 0.042), RUBBER)
		b.box(Vector3(s * 0.2, 1.205, -0.39), Vector3(0.1, 0.012, 0.02), GREY)   # brake levers
	b.box(Vector3(0, 1.215, -0.36), Vector3(0.1, 0.03, 0.07), BLACK)
	b.box(Vector3(0.07, 1.21, -0.355), Vector3(0.025, 0.02, 0.025), YELLOW)       # bell
	if with_hand:
		# the left glove round the grip, the cuff and the sleeve going back towards the shoulder
		b.box(Vector3(-0.29, 1.195, -0.36), Vector3(0.1, 0.07, 0.075), GLOVE)
		b.box(Vector3(-0.29, 1.23, -0.37), Vector3(0.095, 0.025, 0.05), KNUCKLE)
		b.box(Vector3(-0.3, 1.18, -0.315), Vector3(0.07, 0.045, 0.05), GLOVE)    # thumb under the grip
		_strut(b, Vector3(-0.3, 1.2, -0.3), Vector3(-0.29, 1.17, -0.22), 0.085, CUFF)
		_strut(b, Vector3(-0.29, 1.17, -0.22), Vector3(-0.25, 1.1, 0.12), 0.1, CLOTH)


static func _strut(b: AkademKit.Builder, a: Vector3, c: Vector3, t: float, col: Color) -> void:
	var d := c - a
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	b.box(Vector3.ZERO, Vector3(t, d.length(), t), col, Transform3D(Basis(x, y, x.cross(y)), (a + c) * 0.5), false)


func _add(b: AkademKit.Builder, n: String, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = b.commit()
	(parent if parent else self).add_child(mi)
	return mi


## First person while riding: the stem top, the handlebar and the left hand on its grip, in the view's frame
## (a child of the camera, drawn over the world like the guns). Steer turns it about the stem.
static func make_viewmodel() -> Node3D:
	var root := Node3D.new()
	root.name = "ScooterView"
	var pivot := Node3D.new()
	pivot.name = "Bar"
	root.add_child(pivot)
	var b := AkademKit.Builder.new()
	_handlebar(b, true)
	var mesh := b.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://scripts/viewmodel_vc.gdshader")
	mi.material_override = sm
	pivot.add_child(mi)
	# the model's frame seen from the rider's eyes, the stem on the pivot; brought up and closer than it really
	# is (0.6 m below the eyes it would be out of view), so the hand on the grip shows at the bottom left
	mi.position = Vector3(0.0, -(Player.EYE_HEIGHT + DECK_Y) + 0.26, 0.36)
	pivot.position = Vector3(0, 0, -0.5)
	return root


func mount(p: Player) -> void:
	rider = p
	_fallen = false
	_top.visible = false
	_stand.visible = false
	rotation = Vector3(0, rotation.y, 0)
	(_body.get_child(0) as CollisionShape3D).disabled = true
	if _motor.stream:
		_motor.play()


func dismount() -> void:
	rider = null
	_top.visible = true
	_stand.visible = true
	(_body.get_child(0) as CollisionShape3D).disabled = false
	_motor.stop()
	var t := global_transform
	global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y) * Basis(Vector3.BACK, 0.05), t.origin)


## Follows the rider: he stands RIDER_Z behind the origin; lean (rad) into the turns, wheels and motor by speed.
func follow(rider_pos: Vector3, heading: float, lean: float, speed: float, delta: float) -> void:
	var basis := Basis(Vector3.UP, heading)
	global_transform = Transform3D(basis * Basis(Vector3.BACK, lean), rider_pos - basis.z * RIDER_Z)
	_spin -= speed * delta / WHEEL_R
	for w in _wheels:
		w.rotation.x = _spin
	var k := clampf(absf(speed) / 12.0, 0.0, 1.0)
	_motor.volume_db = lerpf(MOTOR_DB - 10.0, MOTOR_DB, k)
	_motor.pitch_scale = lerpf(0.75, 1.45, k)


## The rider is dead: it rolls on a little and falls on its side.
func fall_over(speed: float) -> void:
	if _fallen:
		return
	_fallen = true
	rider = null
	_motor.stop()
	_top.visible = true
	var fwd := -global_basis.z
	fwd.y = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position", global_position + fwd.normalized() * clampf(speed * 0.25, 0.0, 3.0), 0.6)
	tw.tween_property(self, "rotation:z", 1.45, 0.55).set_trans(Tween.TRANS_BOUNCE)
	Audio.play_at("car_hit", global_position, -10.0, 0.1)
