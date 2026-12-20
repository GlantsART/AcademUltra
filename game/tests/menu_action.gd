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
		event.position = menu.stage.get_global_transform_with_canvas() * Vector2(x,y)
		get_viewport().push_input(event,true)

func _advance(ticks: int) -> void:
	for i in ticks:
		poster._process(1.0/60.0)

func _reset() -> void:
	if menu:
		menu.free()
	menu = preload("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	poster = menu.action
	poster.set_process(false)
	await get_tree().process_frame

func _ready() -> void:
	seed(42)
	await _reset()
	var green := poster.bodies[0]
	var red := poster.bodies[1]
	var blue := poster.bodies[2]
	menu._settings()
	_click(1100,380)
	_check(red.alive, "Hit through settings")
	menu._back()
	await get_tree().process_frame
	poster.set_process(false)
	_click(1110,482)
	_check(red.flinch > 0 and red.parts.size() == 6 and poster.spurts.is_empty(), "Torso")
	_advance(20)
	_click(1021,395)
	_click(1210,454)
	_check(red.alive and red.parts.size() == 4 and not poster.spurts.is_empty(), "Arms")
	_click(1154,647)
	_check(red.alive and not red.parts.has("leg_r"), "First leg")
	_click(1025,688)
	_check(not red.alive and red.parts.size() == 2, "Second leg")
	_click(1295,363)
	_check(not green.alive and not green.parts.has("head"), "Head")
	_advance(14)
	_click(770,467)
	_check(not blue.alive and not poster.bodies.has(blue) and poster.bodies.size() == 13, "Shotgun")
	_advance(200)
	for b in poster.bodies:
		_check(b.sleeping and absf(b.pos.y + b.bottom / b.initial_scale) < 0.01, "Ground contact")
	_check(poster.drops.is_empty() and poster.spurts.is_empty(), "Expired blood")
	_click(770,467)
	_check(poster.bodies.size() == 13 and poster.flash == 0, "No live targets")
	await _reset()
	_click(1104,377)
	_advance(20)
	_check(poster.drops.size() > 24, "Neck fountain")
	_click(1400,681)
	_advance(25)
	_check(poster.bodies.any(func(b): return b.alive and not b.parts.has("leg_l")), "Survives one leg")
	_click(748,467)
	_click(848,473)
	_advance(240)
	_check(poster.bodies.size() == 14 and poster.bodies.all(func(b): return b.sleeping), "Repeated shots")
	await _reset()
	_click(1600,582)
	_check(not poster.bodies[2].parts.has("arm_r"), "Bag follows the hand")
	_click(1458,414)
	_click(1254,563)
	_click(1288,601)
	_advance(200)
	_check(poster.bodies.filter(func(b): return b.alive).size() == 1, "Rear legs and blue head")
	await _reset()
	for i in 3:
		_click(770,467)
		_advance(8)
	_advance(180)
	_check(poster.bodies.size() == 18 and not poster.moving, "Three full blasts")
	print("Menu poster: ", "FAIL" if failed else "OK")
	await preload("res://tests/test_exit.gd").quit(get_tree(), int(failed), null)
