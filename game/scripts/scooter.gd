class_name Scooter
extends Node3D
## The yellow sharing e-scooter by the Co.Mein porch (stage 5, then the ride along улица Ильича). Anton rides it
## standing on the deck: the player stays a CharacterBody3D (Player.ride / Player.dismount) and this node only
## follows him. While he rides, his left hand shows on the left grip of this very handlebar (in the world: it
## stays with the scooter when he looks round and turns only with the steering); the shotgun is in his right hand,
## in first person. Parked, it is a small obstacle (Game.LAYER_PROP).
## Model axes: front -Z, the origin on the ground under the middle of the deck.

const DECK_Y := 0.14          # the deck's height: the rider's eyes are this much higher than on foot
const RIDER_Z := 0.34         # where the rider stands, behind the origin (the bar ~0.7 m before his eyes)
const STEM_Z := -0.37         # the stem's axis: the handlebar turns about it
const STEER_MAX := 0.38       # the handlebar's turn at full lock, rad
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
var _top: Node3D                 # stem top and handlebar: turns about the stem with the steering
var _hand: Node3D                # Anton's left hand on the grip and his sleeve: shown while he rides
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
	low.box(Vector3.ZERO, Vector3(0.07, 0.022, 0.26), YELLOW, Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, 0.215, 0.42)))   # rear mudguard
	low.box(Vector3(0, 0.19, 0.5), Vector3(0.05, 0.03, 0.03), Color("d02a2a"))   # tail light
	_strut(low, Vector3(0, 0.11, -0.46), Vector3(0, 0.34, -0.43), 0.05, YELLOW)    # fork
	_strut(low, Vector3(0, 0.3, -0.43), Vector3(0, 0.95, -0.38), 0.05, YELLOW)     # stem, lower part
	low.box(Vector3(0, 0.82, -0.415), Vector3(0.07, 0.05, 0.03), Color("fffbe8"))   # headlight
	_add(low, "Body")
	_top = Node3D.new()
	_top.name = "Top"
	_top.position = Vector3(0, 0, STEM_Z)
	add_child(_top)
	var top := AkademKit.Builder.new()
	_handlebar(top)
	_add(top, "Handlebar", _top).position = Vector3(0, 0, -STEM_Z)
	_hand = Node3D.new()
	_hand.name = "LeftHand"
	_hand.position = Vector3(0, 0, -STEM_Z)
	_hand.visible = false
	_top.add_child(_hand)
	var hb := AkademKit.Builder.new()
	_left_hand(hb)
	_add(hb, "Glove", _hand).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
static func _handlebar(b: AkademKit.Builder) -> void:
	_strut(b, Vector3(0, 0.95, -0.38), Vector3(0, 1.18, -0.36), 0.045, YELLOW)
	b.box(Vector3(0, 1.19, -0.36), Vector3(0.5, 0.032, 0.032), BLACK)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * 0.29, 1.19, -0.36), Vector3(0.11, 0.042, 0.042), RUBBER)
		b.box(Vector3(s * 0.2, 1.205, -0.39), Vector3(0.1, 0.012, 0.02), GREY)   # brake levers
	b.box(Vector3(0, 1.215, -0.36), Vector3(0.1, 0.03, 0.07), BLACK)
	b.box(Vector3(0.07, 1.21, -0.355), Vector3(0.025, 0.02, 0.025), YELLOW)       # bell


## Anton's left glove round the left grip, the cuff, the forearm and the sleeve up to his shoulder (he stands at
## RIDER_Z, the shoulder a little left of and below his eyes).
static func _left_hand(b: AkademKit.Builder) -> void:
	b.box(Vector3(-0.29, 1.195, -0.36), Vector3(0.1, 0.07, 0.075), GLOVE)
	b.box(Vector3(-0.29, 1.232, -0.37), Vector3(0.095, 0.025, 0.05), KNUCKLE)
	b.box(Vector3(-0.3, 1.18, -0.318), Vector3(0.07, 0.045, 0.05), GLOVE)    # thumb under the grip
	_strut(b, Vector3(-0.29, 1.2, -0.31), Vector3(-0.28, 1.17, -0.24), 0.08, CUFF)
	_strut(b, Vector3(-0.28, 1.17, -0.24), Vector3(-0.27, 1.12, 0.02), 0.095, CLOTH)    # forearm to the elbow
	_strut(b, Vector3(-0.27, 1.12, 0.02), Vector3(-0.21, 1.4, RIDER_Z - 0.02), 0.11, CLOTH)   # upper arm


static func _strut(b: AkademKit.Builder, a: Vector3, c: Vector3, t: float, col: Color) -> void:
	var d := c - a
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	b.box(Vector3.ZERO, Vector3(t, d.length(), t), col, Transform3D(Basis(x, y, x.cross(y)), (a + c) * 0.5), false)


func _add(b: AkademKit.Builder, n: String, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = b.commit()
	mi.layers = Models.MOVING
	(parent if parent else self).add_child(mi)
	return mi


func mount(p: Player) -> void:
	rider = p
	_fallen = false
	_hand.visible = true
	_stand.visible = false
	rotation = Vector3(0, rotation.y, 0)
	(_body.get_child(0) as CollisionShape3D).disabled = true
	if _motor.stream:
		_motor.play()


func dismount() -> void:
	rider = null
	_hand.visible = false
	_top.rotation.y = 0.0
	_stand.visible = true
	(_body.get_child(0) as CollisionShape3D).disabled = false
	_motor.stop()
	var t := global_transform
	global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y) * Basis(Vector3.BACK, 0.05), t.origin)


## Follows the rider: he stands RIDER_Z behind the origin; lean (rad) into the turns, the handlebar by steer
## (-1 right .. 1 left), wheels and motor by speed.
func follow(rider_pos: Vector3, heading: float, lean: float, speed: float, delta: float, steer := 0.0) -> void:
	_top.rotation.y = steer * STEER_MAX
	var basis := Basis(Vector3.UP, heading)
	global_transform = Transform3D(basis * Basis(Vector3.BACK, lean), rider_pos - basis.z * RIDER_Z)
	_spin -= speed * delta / WHEEL_R
	for w in _wheels:
		w.rotation.x = _spin
	var k := clampf(absf(speed) / Player.RIDE_MAX, 0.0, 1.0)
	_motor.volume_db = lerpf(MOTOR_DB - 10.0, MOTOR_DB, k)
	_motor.pitch_scale = lerpf(0.75, 1.45, k)


## The rider is dead: it rolls on a little and falls on its side.
func fall_over(speed: float) -> void:
	if _fallen:
		return
	_fallen = true
	rider = null
	_motor.stop()
	_hand.visible = false
	var fwd := -global_basis.z
	fwd.y = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position", global_position + fwd.normalized() * clampf(speed * 0.25, 0.0, 3.0), 0.6)
	tw.tween_property(self, "rotation:z", 1.45, 0.55).set_trans(Tween.TRANS_BOUNCE)
	Audio.play_at("car_hit", global_position, -10.0, 0.1)
