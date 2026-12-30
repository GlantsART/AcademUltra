extends Node
const Menu := preload("res://scripts/menu.gd")
const Poster := preload("res://scripts/menu_action.gd")
var menu: Menu
var poster: Poster
var failed := false

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		push_error(reason)

func _click(x: int, y: int) -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = menu.stage.get_global_transform_with_canvas()*Vector2(x,y)
		get_viewport().push_input(event,true)

func _step(ticks:int) -> void:
	for i in ticks:
		await get_tree().physics_frame

func _reset() -> void:
	if menu:
		menu.free()
	menu = preload("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	poster = menu.action
	await _step(5)

func _shot(label: String) -> void:
	if not OS.has_environment("MENU_CAPTURE") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var screenshot := get_viewport().get_texture().get_image()
	var area := Rect2i(screenshot.get_width()/2,0,screenshot.get_width()/2,screenshot.get_height())
	screenshot.get_region(area).save_png(ProjectSettings.globalize_path("res://../build/volume_"+label+".png"))

func _point(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	get_viewport().push_input(move,true)

## The buttons freeze under the mouse or when the arrow keys reach them, never on their own.
func _hover_checks() -> void:
	await _reset()
	_point(Vector2(2,2))
	await _step(40)
	_check(Array(menu.frost).max() == 0.0,"Nothing is frozen when the menu opens")
	var settings: Button = menu._buttons[2]
	_point(settings.get_global_rect().get_center())
	await _step(40)
	_check(menu.frost[2] == 1.0 and menu.frost[0] == 0.0,"The button under the mouse freezes")
	_point(Vector2(2,2))
	await _step(40)
	_check(Array(menu.frost).max() == 0.0,"It thaws when the mouse leaves")
	for pressed in [true,false]:
		var key := InputEventAction.new()
		key.action = "ui_down"
		key.pressed = pressed
		get_viewport().push_input(key)
	await _step(40)
	_check(menu.frost[3] == 1.0 and menu.frost[2] == 0.0,"The arrow keys freeze the button they reach")
	menu._settings()
	await _step(40)
	_check(Array(menu.frost).max() == 0.0,"Nothing is frozen under a panel")
	for b: Button in menu.page.find_children("*","Button",true,false):
		for body in b.get_children():
			if body is ColorRect and body.material:
				_check(body.material.get_shader_parameter("frost") == 0.0,"A panel opens with thawed buttons")
	menu._back()

func _ready() -> void:
	seed(42)
	_check(Audio.get_stream("sword_slash") != null,"Sword sound")
	await _reset()
	for b in poster.bodies:
		var mesh := b.get_child(0) as MeshInstance3D
		_check(mesh.get_aabb().size.z>0.12 and mesh.mesh.get_faces().size()>200,"Volume "+b.part)
	await _shot("idle")
	var red := poster.figures[1]
	var green := poster.figures[0]
	menu._settings()
	_click(1100,380)
	_check(red.parts.has("head"), "Hit through settings")
	menu._back()
	await _step(3)
	_click(1110,482)
	_check(red.flinch>0 and red.parts.size()==6 and poster.jets.is_empty(),"Torso")
	await _step(20)
	var arm: Poster.Body = red.parts.arm_l
	_click(1021,395)
	_click(1210,454)
	_check(poster.figures.has(red) and red.parts.size()==4,"Arms")
	await _step(2)
	_check(arm.released and arm.angular_velocity.length()>1,"Physical spin")
	menu._credits()
	await _step(3)
	var frozen := arm.transform
	await _step(10)
	_check(arm.transform.is_equal_approx(frozen),"Physics paused in credits")
	menu._back()
	await _step(13)
	_click(1154,647)
	_check(poster.figures.has(red) and not red.parts.has("leg_r"),"First leg")
	_click(1025,688)
	_check(not poster.figures.has(red) and red.parts.size()==2,"Second leg")
	_click(1295,363)
	_check(not poster.figures.has(green) and not green.parts.has("head"),"Head")
	await _step(19)
	await _shot("fall")
	_click(770,467)
	_check(poster.figures.is_empty(),"Shotgun")
	await _step(22)
	await _shot("blast")
	await _step(210)
	await _shot("end")
	for b in poster.bodies:
		_check(b.released and b.transform.is_finite(), "Released "+b.part)
		_check(b.lowest_point() > -0.05 and b.lowest_point() < 0.85, "Ground contact "+b.part)
	_check(poster.drops.is_empty() and poster.jets.is_empty(),"Particles expire")
	_check(poster.stains.count > 200 and poster.blood.count == 0,"Stains persist after the spray")
	_click(770,467)
	_check(poster.flash==0,"No live targets")
	await _reset()
	_click(1104,377)
	await _step(22)
	await _shot("neck")
	_check(poster.drops.size()>24,"Neck fountain")
	_check(poster.blood.count == poster.trails.count and poster.blood.count > 24,"Visible drops and trails")
	_click(1400,681)
	await _step(25)
	_check(poster.figures.any(func(f):return not f.parts.has("leg_l")),"Survives one leg")
	_click(748,467)
	_click(848,473)
	await _step(240)
	await _shot("shots")
	_check(poster.figures.is_empty(),"Repeated shots")
	await _reset()
	var blue := poster.figures[2]
	_click(1600,582)
	_check(not blue.parts.has("arm_r"),"Bag follows the hand")
	_click(1458,414)
	_click(1254,563)
	_click(1288,601)
	await _step(20)
	_check(poster.figures.size()==1,"Rear legs and blue head")
	await _reset()
	for i in 3:
		_click(770,467)
		await _step(8)
	_check(poster.figures.is_empty() and poster.bodies.size()==18,"Three full blasts")
	_check(poster.bodies.all(func(b): return b.released and not b.freeze),"All pieces simulated")
	await _step(240)
	await _shot("triple")
	await _hover_checks()
	print("Menu poster: ", "FAIL" if failed else "OK")
	await preload("res://tests/test_exit.gd").quit(get_tree(),int(failed),null)
