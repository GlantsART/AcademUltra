extends Node
## The difficulty levels, from the click in the menu to the grannies in the level.
## godot --headless --path game res://tests/difficulty.tscn -- --screen      the choice screen
## godot --headless --path game res://tests/difficulty.tscn -- --difficulty=casual|normal|nightmare|aleksei
##   the same level in the game: numbers, speed, spawns behind his back, death and return.
## DIFFICULTY_SAVE=1 APPDATA=<empty folder> godot --headless --path game res://tests/difficulty.tscn
##   the whole way through the real menu with a real save file; refuses to run where there already is one.
## DIFFICULTY_CAPTURE=<folder>: screenshots of the screen (not headless).
const Difficulty := preload("res://scripts/difficulty.gd")
var errors := 0
var d: Director
var p: Player


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func _ready() -> void:
	seed(12)
	run.call_deferred()


func run() -> void:
	get_tree().current_scene = null
	reparent(get_tree().root)
	if OS.get_cmdline_user_args().has("--screen"):
		await screen()
	elif OS.has_environment("DIFFICULTY_SAVE"):
		await saves()
	else:
		await level()
	print("DIFFICULTY FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func point(at: Vector2, click := false) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	get_viewport().push_input(move, true)
	await frames(2)
	for pressed in ([true, false] if click else []):
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		get_viewport().push_input(event, true)


func open() -> Node:
	get_tree().change_scene_to_file("res://scenes/difficulty.tscn")
	await get_tree().scene_changed
	await frames(3)
	return get_tree().current_scene


func shot(label: String) -> void:
	var folder := OS.get_environment("DIFFICULTY_CAPTURE")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(label + ".png"))


func screen() -> void:
	var menu: Node = load("res://scripts/menu.gd").new()
	menu.resume_mode = true   # otherwise the menu steps aside when there are command line arguments
	add_child(menu)
	menu._start(false)
	await get_tree().scene_changed
	await frames(3)
	menu.free()
	var s := get_tree().current_scene
	check(s.scene_file_path.ends_with("difficulty.tscn"), "a new game asks for the difficulty first")
	await point(Vector2(3, 3))   # the real cursor may lie on a button
	check(s.cards.size() == 4 and s.shown == -1 and not s.info.visible, "four buttons, no information before one is pointed at")
	await shot("idle")
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		await get_tree().create_timer(1.5).timeout
		var from := Engine.get_process_frames()
		await get_tree().create_timer(3.0).timeout
		print("INFO %d FPS on this screen" % ((Engine.get_process_frames() - from) / 3))
	var words := [["есть", "медленные"], ["есть", "нормальные"], ["нет", "нормальные"], ["нет", "быстрые"]]
	for i in 4:
		await point(s.cards[i].get_global_rect().get_center())
		check(s.shown == i and s.info.visible and s._values[0].text == words[i][0].to_upper() and s._values[1].text == words[i][1].to_upper(),
			"information of " + Difficulty.LEVELS[i].title)
		check(s._values.all(func(l: Label) -> bool: return not RegEx.create_from_string("\\d").search(l.text)), "no numbers in it")
		check(s._values.all(func(l: Label) -> bool: return l.get_global_rect().end.x <= get_viewport().get_visible_rect().end.x), "it fits the screen")
		await shot(Difficulty.LEVELS[i].id)
	await point(Vector2(3, 3))
	check(s.shown == -1 and not s.info.visible, "pointed away: no information")
	var key := InputEventAction.new()
	key.action = "ui_down"
	key.pressed = true
	get_viewport().push_input(key)
	await frames(2)
	check(s.shown == Difficulty.NORMAL, "the keyboard starts from the usual level")
	# a click starts the run on that level
	for i in 4:
		s = await open()
		Game.difficulty = (i + 1) % 4
		Game.respawn = {"wp": 3}
		await point(s.cards[i].get_global_rect().get_center(), true)
		await loaded()
		check(get_tree().current_scene == Game.main and Game.difficulty == i and Game.respawn.is_empty() and Game.state == Game.State.INTRO,
			"a click on %s starts it from the phone call" % Difficulty.LEVELS[i].title)
		await frames(3)


func press(button: String) -> void:
	for b: Button in get_tree().current_scene.find_children("*", "Button", true, false):
		if b.accessibility_name == button:
			await point(b.get_global_rect().get_center(), true)
			return
	check(false, "no button " + button)


func to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
	await get_tree().scene_changed
	await frames(5)


func saves() -> void:
	if FileAccess.file_exists(Game.SAVE) or not OS.get_cmdline_user_args().is_empty():
		check(false, "needs no arguments and a user folder without a save")
		return
	await to_menu()
	await get_tree().create_timer(0.3).timeout
	var played := Audio._music.get_playback_position()
	check(Audio._music.playing and Audio._music.stream == Audio.get_stream("menu_theme", true), "the menu theme plays")
	await press("Начать игру")
	await get_tree().scene_changed
	await frames(3)
	check(get_tree().current_scene.scene_file_path.ends_with("difficulty.tscn"), "Начать игру opens the difficulty screen")
	check(Audio._music.playing, "the menu theme goes on on the difficulty screen")
	await press("Назад")
	await get_tree().scene_changed
	await frames(3)
	check(get_tree().current_scene.scene_file_path.ends_with("menu.tscn"), "back to the menu")
	check(Audio._music.playing and Audio._music.get_playback_position() >= played, "the menu theme is not started again")
	await press("Начать игру")
	await get_tree().scene_changed
	await frames(3)
	await press("Казуал")
	await start()
	d.skip_intro(1)
	check(Game.checkpoint().get("difficulty") == "casual", "the save knows the level")
	Game.difficulty = Difficulty.NORMAL
	await to_menu()
	await press("Продолжить игру")
	await start()
	check(Game.difficulty == Difficulty.CASUAL and d.wp_index == 1 and Game.state == Game.State.PLAY, "Продолжить игру: same place, same level")
	await to_menu()
	await press("Начать игру")
	await get_tree().scene_changed
	await frames(3)
	await press("Ночной Кошмар")
	await start()
	d.skip_intro(3)
	check(Game.difficulty == Difficulty.NIGHTMARE and Game.checkpoint().wp == 1 and Game.checkpoint().difficulty == "casual",
		"without checkpoints nothing is written, the older save stays")
	var old := Game.checkpoint()
	old.erase("difficulty")
	var file := FileAccess.open(Game.SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	await to_menu()
	await press("Продолжить игру")
	await start()
	check(Game.difficulty == Difficulty.NORMAL and d.wp_index == 1, "a save from before the levels is the normal one")


## The level is there. With a loading screen it is still being built after the scene has changed.
func loaded() -> void:
	await get_tree().scene_changed
	for i in 3000:
		if Game.director != null and Game.get("loading") == null:
			return
		await get_tree().process_frame
	check(false, "the level has loaded")


func start() -> void:
	await loaded()
	d = Game.director
	p = Game.player
	p.invulnerable_until = INF
	for i in 1500:
		if d.map.is_nav_ready:
			break
		await get_tree().physics_frame
	check(d.map.is_nav_ready, "navigation")


func clear() -> void:
	for g in d.grannies.duplicate():
		if is_instance_valid(g):
			d._remove_granny(g)
			g.free()


## Share of the grannies a call puts close behind his back.
func behind(spawn: Callable) -> Vector2i:
	var out := Vector2i.ZERO
	for i in 40:
		p.set_look(randf() * TAU, 0.0)
		await get_tree().physics_frame
		clear()
		spawn.call()
		for g in d._living:
			var to: Vector3 = (g.global_position - p.global_position) * Vector3(1, 0, 1)
			out.x += 1
			out.y += int(to.length() < Director.FAIR_DIST - 3.0 and to.normalized().dot(p.forward()) < -0.1)
	clear()
	return out


func level() -> void:
	var chosen: Dictionary = Difficulty.LEVELS[Game.difficulty]
	var many: float = chosen.crowd
	print("LEVEL ", chosen.id)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await start()
	d.skip_intro(0)
	await frames(2)
	check(Game.respawn.is_empty() != chosen.checkpoints, "a checkpoint exactly where there should be one")
	if chosen.checkpoints:
		check(Game.respawn.difficulty == chosen.id, "the level is saved with it")

	# how fast she runs: the same granny, the same open road
	d.set_process(false)
	clear()
	var g := d.spawn_granny(p.global_position + p.forward() * 30.0)
	g.arena = true   # or she gives up on so far a goal
	g.speed = 5.0
	g._weave_a = 0.0
	g.goal_override = p.global_position + p.forward() * 400.0
	var top := 0.0
	for i in 40:
		g._burst = 1.0
		g._burst_t = 9.0
		await get_tree().physics_frame
		top = maxf(top, Vector2(g.velocity.x, g.velocity.z).length())
	check(absf(top / 5.0 - chosen.pace) < 0.08, "she runs %.2f m/s, expected %.2f" % [top, 5.0 * chosen.pace])

	g.goal_override = Vector3.INF
	g.global_position.y = -30.0
	for i in 5:
		await get_tree().physics_frame
	check(g.is_alive() and g.global_position.y > -1.0, "one that fell through the map is back")

	# waves: as many as promised really come, and never more at once than allowed
	var wp: Dictionary = d.map.waypoints[0]
	var kills := int(wp.arena_kills)
	p.global_position = MapBuilder.v3(wp.pos) + Vector3.UP * 0.2
	clear()
	var first := d._spawn_order
	var peak := 0
	d._start_arena(MapBuilder.v3(wp.pos), kills, false)
	check(d.arena_target == roundi(kills * many), "arena of %d" % d.arena_target)
	for i in 4000:
		if d.arena_budget <= 0:
			break
		d._arena_spawn(0.1)
		peak = maxi(peak, d.alive_count())
		if d.alive_count() >= roundi(8 * many):
			await get_tree().physics_frame
			clear()
	var came := d._spawn_order - first
	check(came >= d.arena_target - 2, "%d of %d came" % [came, d.arena_target])
	print("INFO most at once ", peak)
	d.arena_active = false
	clear()
	# nobody dies: the arena stops at its limit
	d._start_arena(MapBuilder.v3(wp.pos), kills, false)
	for i in 1500:
		d._arena_spawn(0.1)
	var limit := Game.crowd(clampi(6 + kills / 4, 8, 16))
	check(d.alive_count() <= limit and d.alive_count() >= limit - 3, "never more at once than allowed: %d of %d" % [d.alive_count(), limit])
	d.arena_active = false
	clear()

	# behind his back
	var center := MapBuilder.v3(wp.pos)
	var arena := await behind(func() -> void: d._spawn_near_arena(center, randf() * TAU))
	d._spawn_t = 0.0
	var street := await behind(func() -> void:
		d._spawn_t = 0.0
		d.wp_index = 5
		d.elapsed = 300.0
		d._ambient_spawn(0.0))
	print("INFO behind him: arena %s, street %s" % [arena, street])
	check(arena.x > 25 and street.x > 25, "there are grannies to judge by")
	check((arena.y == 0 and street.y == 0) if chosen.fair else arena.y > 0, "close behind his back: " + ("nobody" if chosen.fair else "it happens"))
	d.wp_index = 0

	# the store
	var raid: RefCounted = Director.Raid.new(d)
	await get_tree().physics_frame
	print("INFO store ", raid.total, " guards ", raid.guards.size(), " packs ", raid.packs.map(func(row: Array) -> int: return row.size()))
	check(absf(raid.total / 119.0 - many) < 0.03, "the store's raid is %d" % raid.total)
	var held := 0
	for guard in d._living:
		var from: Transform3D = guard.global_transform.translated(Vector3.UP * 0.25)
		held += int(guard.test_move(from, Vector3.UP * 0.01) or not d.map.in_town(guard.global_position))
	check(d.alive_count() == roundi(9 * many) and held == 0, "its guards stand free, %d are stuck" % held)
	clear()

	# death
	d.wp_index = 2
	d._save_route()
	d.set_process(true)
	p.invulnerable_until = 0.0
	p.fail("difficulty test")
	await frames(3)
	check(Game.respawn.is_empty() != chosen.checkpoints, "checkpoint after the death")
	Game.restart()
	await start()
	await frames(2)
	check(Game.Difficulty.LEVELS[Game.difficulty].id == chosen.id, "the level outlives the death")
	if chosen.checkpoints:
		check(d.wp_index == 2 and Game.deaths == 1 and Game.state == Game.State.PLAY, "back at the checkpoint")
	else:
		check(d.wp_index == 0 and d.phase == Director.Phase.INTRO and Game.kills == 0, "the game starts again with the phone call")
		check(p.global_position.distance_to(d.map.spawn_xf.origin) < 3.0, "at the first crossroads")
