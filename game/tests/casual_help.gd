extends Node
## The help of the casual level: marks over grannies, how many are left, the warning about one behind.
##   godot --headless --fixed-fps 60 --path game res://tests/casual_help.tscn
const TestExit := preload("res://tests/test_exit.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
const DevMode := preload("res://scripts/dev_mode.gd")

var errors := 0
var d: Director
var p: Player


func _ready() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


## One that stands still at `at` (metres to his right and ahead of him).
func granny(at: Vector2, state := Granny.S.CHASE) -> Granny:
	var g := d.spawn_granny(p.global_position + p.global_basis * Vector3(at.x, 0.05, -at.y), 1, state)
	g.set_physics_process(false)
	return g


func clear() -> void:
	for g in d._living.duplicate():
		g.queue_free()
	await phys(30)


func run() -> void:
	Game.dev = DevMode.new()
	Game.dev.god = true
	Game.dev.random_spawns = false
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	while Game.director == null or not Game.map.is_nav_ready:
		await get_tree().process_frame
		OS.delay_msec(2)
	d = Game.director
	p = Game.player
	d.skip_intro()
	p.set_look(0.0, 0.0)
	await phys(10)
	await clear()
	var help = Game.hud.help
	var left: Label = Game.hud._obj_left

	Game.difficulty = Difficulty.CASUAL
	var g := granny(Vector2(1.0, 10.0))
	await phys(10)
	check(help.marks.size() == 1 and not help.warning.visible, "one ahead: a mark and no warning")
	var over: Vector2 = p.camera.unproject_position(g.global_position + Vector3.UP * 1.95 * g.model.scale.y)
	check(Vector2(help.marks[0].x, help.marks[0].y).distance_to(over) < 6.0, "the mark is over her head")
	Game.difficulty = Difficulty.NORMAL
	await phys(5)
	check(help.marks.is_empty(), "the normal level: no marks")
	Game.difficulty = Difficulty.CASUAL
	granny(Vector2(0.0, 80.0))
	await phys(5)
	check(help.marks.size() == 1, "too far away: no mark")
	await clear()
	# Almost level with the camera: on the screen's plane she is half a million pixels away, too far to draw there.
	granny(Vector2(58.0, 0.05))
	await phys(5)
	check(help.marks.is_empty(), "far at his side, off the screen: no mark")
	await clear()

	granny(Vector2(0.5, -3.0))
	await phys(10)
	check(help.warning.visible and help.warning.text == "СЗАДИ" and help.marks.is_empty(), "one 3 m behind: the warning")
	Game.difficulty = Difficulty.NORMAL
	await phys(5)
	check(not help.warning.visible, "the normal level does not warn")
	Game.difficulty = Difficulty.CASUAL
	p.set_look(PI, 0.0)
	await phys(40)
	check(not help.warning.visible and help.marks.size() == 1, "he has turned to her: no warning, a mark")
	p.set_look(0.0, 0.0)
	await clear()
	granny(Vector2(0.0, -6.5))
	granny(Vector2(3.0, 0.5))
	granny(Vector2(0.0, -3.0), Granny.S.WANDER)
	await phys(10)
	check(not help.warning.visible, "6.5 m behind, at his side or not noticing him: no warning")
	await clear()

	var blind := granny(Vector2(0.0, -3.0))
	blind.blind()
	await phys(10)
	check(not help.warning.visible, "a blinded one behind does not chase him: no warning")
	await clear()

	# He is in the bar's cellar, they are in the street.
	var street := p.global_position
	p.global_position = Game.map.mission_props["bar"]["center"]
	p.set_physics_process(false)
	p.set_look(0.0, 0.0)
	var up := granny(Vector2(0.0, 12.0))
	up.global_position.y = 0.05
	await phys(10)
	check(Game.map.in_cellar(p.global_position) and not Game.map.in_cellar(up.global_position), "he is in the cellar, she is in the street")
	check(help.marks.is_empty(), "a passer-by over the cellar: no mark")
	up.arena = true
	await phys(5)
	check(help.marks.size() == 1, "one of the raid up in the street: a mark")
	p.global_position = street
	p.set_physics_process(true)
	await clear()

	check(not left.visible, "no fight: nothing to count")
	d.start_arena(p.global_position, 7)
	await phys(5)
	check(left.visible and left.text == "Осталось бабок: 7", "a fight of seven: " + left.text)
	(d._living[0] as Granny).take_hit("Head", 1000.0, Vector3.FORWARD, d._living[0].global_position)
	await phys(5)
	check(left.text == "Осталось бабок: 6", "one is dead: " + left.text)
	Game.difficulty = Difficulty.NORMAL
	await phys(5)
	check(not left.visible, "the normal level keeps it to itself")
	Game.difficulty = Difficulty.CASUAL
	d.arena_budget = 0
	await clear()
	await phys(20)
	check(not d.arena_active and not left.visible, "the point is clear, the count is gone")
	Game.difficulty = Difficulty.NORMAL
	TestExit.quit(get_tree(), errors, p)
