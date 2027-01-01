extends Node
## Achievements on the real main.tscn: every one is given by its event, none by cheats and tests, the file, the card.
##   godot --headless --fixed-fps 60 --path game res://tests/achievements.tscn
## Without --headless: -- --out=<abs dir> [--size=2560x1600] saves the card over the game and the pages (toast.png, page*.png).
## APPDATA points at an empty folder: the test writes its own achievements.json. Exit code: number of failures.

const DevMode := preload("res://scripts/dev_mode.gd")
const MenuScript := preload("res://scripts/menu.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
var errors := 0
var out := ""
var d: Director
var p: Player


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func has(id: String) -> bool:
	return Achievements.done.has(id)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func snap(shot: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot])


func _ready() -> void:
	if load("res://tests/test_exit.gd").players_folder(get_tree()):
		return
	seed(5)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--size="):   # the settings have their own size of the window
			var parts := a.trim_prefix("--size=").split("x")
			get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	run.call_deferred()


func granny(dist: float) -> Granny:
	return d.spawn_granny(p.global_position + p.forward() * dist + Vector3.UP * 0.1, 1, Granny.S.WANDER)


func kill(n: int) -> void:
	for i in n:
		granny(8.0)._die(Vector3.FORWARD, false)


func run() -> void:
	rules()
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	while Game.director == null:
		await get_tree().process_frame
	# the navigation takes real time: without this the call ends meanwhile and the streets fill
	Game.director.set_process(false)
	while not Game.map.is_nav_ready:
		await get_tree().process_frame
	Game.director.set_process(true)
	d = Game.director
	p = Game.player
	Achievements.done = {}
	Achievements.counts = {}
	Game.dev = DevMode.new()   # nobody disturbs the test; "testing" counts all the same
	Game.dev.god = true
	Game.dev.random_spawns = false
	d.skip_intro()
	await phys(30)
	kill(5)
	check(Achievements.done.is_empty() and Achievements.counts.is_empty(), "a test and the developer mode count nothing")
	Achievements.testing = true
	casual()
	await skill()
	await card()
	await story()
	await hunt()
	await fiend()
	await ending()
	files()
	await pages()
	await ordinary_game()
	print("ACHIEVEMENTS FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, Game.player)


func rules() -> void:
	check(not Game.ordinary_run() and not Achievements.counting(), "a test scene is not an ordinary game")
	Game._launched_for_work = false
	check(Game.ordinary_run(), "an ordinary launch is")
	Game.dev = DevMode.new()
	check(not Game.ordinary_run(), "the developer mode is not")
	Game.dev = null
	Game._launched_for_work = true
	var ids := {}
	for a in Achievements.LIST:
		ids[a.id] = true
	check(ids.size() == 24 and Achievements.LIST.filter(func(a): return a.get("hidden", false)).size() == 6, "24 different ones, 6 hidden")


## The easiest level gives nothing, its kills do not go to the counters either.
func casual() -> void:
	Game.difficulty = Difficulty.CASUAL
	kill(5)
	granny(8.0).blind()
	Achievements.unlock(&"stop")
	Achievements.escaped()
	check(Achievements.done.is_empty() and Achievements.counts.is_empty(), "the casual level: no achievements, no counters")
	check(Achievements.hunt_status() == "", "and no count of those who got away")
	Game.difficulty = Difficulty.NORMAL
	Achievements.done = {}
	Achievements.counts = {}


func skill() -> void:
	# 5 kills, but too slowly
	for i in 5:
		kill(1)
		Game.play_time += 0.7
	check(not has("bulk"), "five kills in 2.8 s are not enough")
	Game.play_time += 5.0
	p.mount = Node3D.new()
	kill(6)
	p.mount.free()
	p.mount = null
	check(not has("bulk"), "the minigun does not count")
	Game.play_time += 5.0
	kill(5)
	check(has("bulk"), "five kills at once")
	check(Achievements.counts.get("kills") == 16, "all the kills are counted: %s" % Achievements.counts.get("kills"))
	check(not has("blast"), "a kill from the ground is no flight")
	p.blast_jump(Vector3.UP * 8.0)
	await phys(3)
	check(p.blast_air, "thrown up by the shotgun")
	kill(1)
	check(has("blast"), "a kill in the flight")
	await phys(150)
	check(not p.blast_air and p.is_on_floor(), "landed: the flight is over")
	await superboost()
	for i in 9:
		granny(8.0).blind()
	var g := granny(8.0)
	check(Achievements.counts.get("blind") == 9 and not has("blind"), "nine blinded")
	g.blind()
	g.blind()
	check(has("blind") and Achievements.counts.blind == 10, "the tenth; twice the same one is once")
	d.dev_clear_random()
	await phys(5)
	p.weapons.inspect()
	await phys(5)
	check(p.weapons._inspect_t >= 0.0 and not has("inspect"), "an inspection with nobody near")
	granny(4.0)
	await phys(3)
	check(has("inspect"), "an inspection with a granny at 4 m")
	d.dev_clear_random()
	Achievements.counts.kills = 999
	kill(1)
	check(has("kills"), "the thousandth")


## The keys as a player presses them: Space + Shift, then a shot straight down.
func superboost() -> void:
	p.dash_charges = 3.0
	await super_dash()
	check(p.super_air and not has("superboost"), "a super dash alone is not enough")
	await phys(200)
	check(not p.super_air and p.is_on_floor(), "landed")
	p.set_look(p.rotation.y, -PI * 0.5)
	await shoot()
	check(p.blast_air and not has("superboost"), "a blast alone is not enough")
	await phys(200)
	p.dash_charges = 3.0
	await super_dash()
	await shoot()
	check(has("superboost"), "both in one flight")
	p.set_look(p.rotation.y, 0.0)
	await phys(260)


func super_dash() -> void:
	Input.action_press("jump")
	Input.action_press("dash")
	await phys(3)
	Input.action_release("jump")
	Input.action_release("dash")


func shoot() -> void:
	Input.action_press("fire")
	await phys(3)
	Input.action_release("fire")


## The card: one at a time in the corner, under a call, not during the pause.
func card() -> void:
	var toast: CanvasLayer = Achievements.toast
	check(toast.queue.size() + int(not toast.current.is_empty()) >= 2, "the cards wait in a queue")
	toast.queue.clear()
	toast.current = {}
	Game.hud.show_phone_line("…", "СПЕЦАГЕНТ")
	toast.push(Achievements.find(&"bulk"))
	await phys(40)
	var call_box := Rect2(Game.hud._phone.global_position, Game.hud._phone.size)
	check(toast._card.visible and not call_box.intersects(Rect2(toast._card.position, toast._card.size)), "a call: the card is under it")
	await snap("toast_call")
	Game.hud.hide_phone()
	await phys(60)
	check(absf(toast._card.position.y - toast.TOP) < 2.0, "the call is over: it goes up to the corner")
	check(toast._card.visible and toast._title.text == "ОПТОМ ДЕШЕВЛЕ", "the card is on the screen")
	var view := get_viewport().get_visible_rect().size
	var rect := Rect2(toast._card.position, toast._card.size)
	check(Rect2(Vector2.ZERO, view).encloses(rect) and not rect.has_point(view * 0.5), "it is inside the screen, away from the sight")
	for label: Label in [toast._title, toast._text]:
		check(label.position.x + label.get_minimum_size().x < rect.size.x - 12.0, "the text fits: " + label.text)
	await snap("toast")
	for a in Achievements.LIST:   # the longest texts fit too
		toast._title.text = String(a.title).to_upper()
		toast._text.text = a.text
		var width := maxf(toast._title.get_minimum_size().x, toast._text.get_minimum_size().x)
		if toast._title.position.x + width > rect.size.x - 12.0:
			check(false, "too long for the card: " + a.id)
	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(not toast._card.visible, "the pause hides it")
	get_tree().paused = false
	await phys(320)
	check(not toast._card.visible and toast.current.is_empty(), "and it goes away in the end")


func story() -> void:
	d.wp_index = 0
	d._advance()
	check(has("stop"), "the bus stop")
	d._advance()
	check(has("yards"), "the yards")
	d.order._lock_in()
	d.order._cleared()
	check(not has("chosen"), "Order 67: the last granny is dead, he is still inside")
	d.order._finish()
	check(has("chosen") and Achievements.find(&"chosen").hidden, "out of SUNC: the chosen one")
	for i in Game.map.waypoints.size():
		var kind := String(Game.map.waypoints[i].get("mission", ""))
		var id: String = {"altar": "ticket", "dorm": "dorm", "bar": "bar"}.get(kind, "")
		if id == "":
			continue
		d.wp_index = i
		d._show_waypoint()
		check(not has(id), "not yet: " + id)
		d.mission.arena_cleared()
		check(has(id), "after the fight: " + id)
	d.mission.free()
	d.mission = null
	p.sober_up(0.1)
	for i in Game.map.waypoints.size():
		if Game.map.waypoints[i].get("id") == "dom_uchenyh":
			d.wp_index = i
	p.global_position = MapBuilder.v3(Game.map.waypoints[d.wp_index].pos) + Vector3.UP * 0.2
	d.start_duel(true)
	for i in 900:
		await get_tree().physics_frame
		if d.mission.stage == d.mission.Stage.FIGHT:
			break
	check(d.mission.boss != null and not has("duel"), "the duel is on")
	d.mission._down()
	check(has("duel"), "the duel is won")
	d.mission.free()
	d.mission = null
	StoryStart.rage(d)
	await phys(5)
	var rage = d.mission.rage
	rage._complete(0)
	rage._complete(2)
	check(not has("revenge"), "two tasks of the revenge")
	rage._complete(1)
	check(has("revenge"), "all three")
	await phys(120)
	d.wp_index = Game.map.waypoints.size() - 1
	d._show_waypoint()
	d.arena_active = true
	d._front_stage = true
	d.arena_budget = 0
	for g: Granny in d._living.duplicate():
		g._die(Vector3.FORWARD, false, true, false)
	d._route_logic()
	check(has("store") and d.phase == Director.Phase.BUTTON, "the store")


## The stream on Ildar and on the burning car: the real one, along its arc.
func fiend() -> void:
	var ildar: Node3D = Game.map.mission_props.dorm.ildar
	await stream(ildar.global_position + Vector3.UP * 0.6, ildar.global_position)
	check(Achievements.counts.get("fiend") == 1 and not has("fiend"), "Ildar: a half of it")
	var coupe: Node3D = load("res://scripts/rescue_car.gd").new()
	d.get_parent().add_child(coupe)
	coupe.global_position = Game.map.spawn_xf.origin + Vector3(0, 0, -6)
	load("res://scripts/sonya_rescue.gd").ignite_wreck(coupe)
	await stream(coupe.global_position + Vector3.UP * 0.6, coupe.global_position)
	check(has("fiend"), "and the car with Sonya")
	coupe.queue_free()


func stream(aim: Vector3, target: Vector3) -> void:
	var away := Vector3(p.global_position.x - target.x, 0, p.global_position.z - target.z).normalized()
	for turn in 8:   # from a side with nothing between
		p.global_position = target + away.rotated(Vector3.UP, turn * TAU / 8.0) * 3.2 + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		await phys(12)
		var to := aim - p.eye_position()
		p.set_look(atan2(-to.x, -to.z), 0.0)
		var before := Achievements.counts.duplicate()
		Input.action_press("piss")
		await phys(75)
		Input.action_release("piss")
		await phys(5)
		if Achievements.counts != before or has("fiend"):
			return


## Who counts as let go: those that chased him on foot, when they vanish or are left at the button.
func hunt() -> void:
	d.phase = Director.Phase.ROUTE
	d.wp_index = 0
	Game.spared = 0
	for g: Granny in d._living.duplicate():
		g._die(Vector3.FORWARD, false, true, false)
	var calm := granny(8.0)
	calm.hunted = false
	Achievements.let_go(calm)
	check(Game.spared == 0, "one that never chased him does not count")
	var g := granny(30.0)
	g.start_chase()
	check(g.hunted and Achievements.hunt_status() == "ушло: 0, ещё живы: 1", "a chase begins: " + Achievements.hunt_status())
	g._die(Vector3.FORWARD, false)
	check(Game.spared == 0 and Achievements.hunt_status() == "ушло: 0, ещё живы: 0", "killed: nobody got away")
	g = granny(30.0)
	g.start_chase()
	g.set_physics_process(false)
	g.global_position = p.global_position - p.forward() * 400.0
	for i in 5:
		d._despawn_strays(2.0)
	check(Game.spared == 1, "left far behind: she got away")
	p.vehicle = Scooter.new()
	g = granny(30.0)
	g.start_chase()
	check(not g.hunted, "on the scooter it does not count")
	p.vehicle.free()
	p.vehicle = null
	g = granny(30.0)
	g.start_chase()
	Game.respawn = {"wp": 0, "spared": 0}
	d._press_button()
	check(Game.spared == 2 and Game.respawn.spared == 2, "alive when the button is pressed: she got away")
	check(Achievements.hunt_status() == "", "after the button there is nothing to tell")
	Game.respawn = {}
	d.phase = Director.Phase.ROUTE


func ending() -> void:
	Achievements.died("granny")
	check(not has("drone") and not has("forest"), "an ordinary death gives nothing")
	d._record_death("drone")
	d._record_death("forest")
	check(has("drone") and has("forest"), "the drone and the forest")
	var watch: Node = Game.main.get_node("StuckWatch")
	watch.rescue_now("test")
	check(has("arkady"), "Arkady")
	await phys(420)
	Game.state = Game.State.DRIVE
	Achievements.drive_started()
	for i in 19:
		granny(8.0).run_over(Vector3.FORWARD * 15.0)
	Achievements.drive_started()
	granny(8.0).run_over(Vector3.FORWARD * 15.0)
	check(not has("bus"), "19 in one drive and one in the next")
	for i in 19:
		granny(8.0).run_over(Vector3.FORWARD * 15.0)
	check(has("bus"), "20 in one drive")
	Game.state = Game.State.PLAY
	Game.difficulty = Difficulty.NORMAL
	Achievements.escaped()
	check(has("escape") and not has("nightmare"), "the normal level")
	check(not has("genocide"), "two got away: no genocide")
	Game.spared = -1
	Achievements.escaped()
	check(not has("genocide"), "an old save: unknown, no genocide")
	Game.spared = 0
	Achievements.escaped()
	check(has("genocide"), "nobody got away")
	Game.difficulty = Difficulty.NIGHTMARE
	Achievements.escaped()
	check(has("nightmare") and not has("aleksei"), "the nightmare")
	Game.difficulty = Difficulty.ALEKSEI
	Achievements.escaped()
	check(has("aleksei"), "Alexey must die")
	Game.difficulty = Difficulty.NORMAL
	check(Achievements.done.size() == Achievements.LIST.size(), "every achievement of the list was given: %d" % Achievements.done.size())


func files() -> void:
	var done: Dictionary = Achievements.done.duplicate()
	Achievements.counts = {"kills": 321, "blind": 10}
	Achievements.save_file()
	Achievements.load_file()
	check(Achievements.done == done and Achievements.counts == {"kills": 321, "blind": 10}, "the file gives back the same")
	Game.reset_run()
	check(Achievements.done == done, "a new run keeps them")
	var file := FileAccess.open(Achievements.FILE, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	Achievements.load_file()
	check(Achievements.done.is_empty() and FileAccess.file_exists(Achievements.FILE + ".bad"), "a broken file: empty, a copy is kept")
	Achievements.done = done


func pages() -> void:
	Game.dev = null
	var hud := d.get_parent().get_node("HUD") as Hud   # (the run is reset: Game.hud is empty)
	hud.hide()
	MenuScript._launch_level_done = true
	percents()
	Achievements.toast.queue.clear()
	Achievements.toast.current = {}
	for full: bool in [true, false]:
		if not full:
			Achievements.done = {"stop": 1, "yards": 1, "ticket": 1, "blast": 1, "forest": 1}
			Achievements.counts = {"kills": 340, "blind": 7}
		var menu: Node = MenuScript.new()
		add_child(menu)
		await get_tree().process_frame
		menu._achievements()
		await phys(40)
		var page: Control = menu.page.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == MenuScript.AchievementsPage)[0]
		var card_box: Control = menu.page.get_node("Card").get_child(0)
		var scroll: ScrollContainer = page.get_parent()
		check(scroll.size.y > 480.0 and page.size.y > scroll.size.y, "the list scrolls: %d of %d" % [scroll.size.y, page.size.y])
		scroll.scroll_vertical = 10000
		check(scroll.scroll_vertical + scroll.size.y >= page.size.y - 1.0, "down to its end")
		if not full:
			await snap("page_end")
		scroll.scroll_vertical = 0
		check(card_box.get_combined_minimum_size().y <= 805.0, "the page fits the card: %d" % card_box.get_combined_minimum_size().y)
		for a in Achievements.LIST:
			var width: float = maxf(page.title_font.get_string_size(String(a.title).to_upper(), 0, -1, page.TITLE_PX).x, page.text_font.get_string_size(a.text, 0, -1, page.TEXT_PX).x)
			if width > page.COLUMN - 80.0:
				check(false, "too long for the page: %s %d" % [a.id, width])
		await snap("page_full" if full else "page")
		if not full:
			await reset_button(menu)
		menu._back()
		check(menu.page == null, "back to the menu")
		menu.free()
	var pause: Node = MenuScript.new()
	pause.resume_mode = true
	Game.hud = hud
	Game.director = d   # the line of the genocide tells how this run stands
	hud.show()
	add_child(pause)
	get_tree().paused = true
	pause._pause()
	await get_tree().process_frame
	await snap("pause")
	pause._goto(pause._settings, pause._pause)
	await get_tree().process_frame
	var fits: Control = pause.page.find_children("*", "HSlider", true, false)[0].get_parent().get_parent()
	check(fits.get_combined_minimum_size().y <= 805.0 and fits.get_combined_minimum_size().x <= 905.0, "the settings fit: %s" % fits.get_combined_minimum_size())
	pause._goto(pause._achievements, pause._pause)
	await get_tree().process_frame
	check(not hud.visible, "the HUD does not lie on the list")
	await snap("page_pause")
	pause._back()
	check(pause.page != null and get_tree().paused and not hud.visible, "from the page back to the pause, not to the game")
	pause._back()
	check(not get_tree().paused, "then to the game")


## 100 percent are the open ones; the hidden ones come on top, and only then.
func percents() -> void:
	var real: Dictionary = Achievements.done
	var hidden: Array = Achievements.LIST.filter(func(a): return a.get("hidden", false)).map(func(a): return a.id)
	var open: Array = Achievements.LIST.filter(func(a): return not a.get("hidden", false)).map(func(a): return a.id)
	Achievements.done = {}
	check(Achievements.summary().percent == 0, "nothing: 0%")
	for id in hidden:
		Achievements.done[id] = 1
	check(Achievements.summary().percent == 0 and Achievements.summary().hidden == 6, "only the hidden ones: still 0%")
	Achievements.done = {}
	for id in open:
		Achievements.done[id] = 1
	check(Achievements.summary().percent == 100, "all the open ones: 100%")
	Achievements.done[hidden[0]] = 1
	check(Achievements.summary().percent == 102, "and one hidden: 102%")
	Achievements.done.erase(open[0])
	check(Achievements.summary().percent < 100, "one open is missing: under 100%")
	Achievements.done = real


func reset_button(menu: Node) -> void:
	var b := menu.page.find_child("ResetAchievements", true, false) as Button
	var row := b.get_parent() as Control
	check(row.get_combined_minimum_size().x <= 960.0, "the buttons fit the card")
	var before: Dictionary = Achievements.done.duplicate()
	var numbers: Dictionary = Achievements.counts.duplicate()
	b.pressed.emit()
	check(Achievements.done == before, "one press only asks")
	await get_tree().process_frame
	await snap("page_reset")
	await get_tree().create_timer(menu.RESET_TIME + 0.2).timeout
	b.pressed.emit()
	check(Achievements.done == before, "too late: it asks again")
	b.pressed.emit()
	Achievements.load_file()
	check(Achievements.done.is_empty() and Achievements.counts.is_empty(), "two presses erase everything, in the file too")
	b.pressed.emit()
	Achievements.done = before
	Achievements.counts = numbers


## The way of the player: a new game from the menu, without "testing". Then the menu, a second game, the developer mode.
func ordinary_game() -> void:
	d.get_parent().free()
	get_tree().current_scene = null
	reparent(get_tree().root)
	Achievements.testing = false
	Achievements.done = {}
	Achievements.counts = {}
	Achievements.save_file()
	Prefs.change("hints", 1)
	Game._launched_for_work = false
	Game.new_game(Difficulty.NORMAL)
	await loaded()
	check(Game.main.has_node("Tutorial") and Achievements.counting(), "a new game: the tutorial is there, the achievements count")
	d = Game.director
	p = Game.player
	d.skip_intro()
	await phys(5)
	kill(3)
	d._advance()
	check(has("stop") and Achievements.counts.get("kills") == 3, "three kills and the first point count")
	Game.to_menu()
	await get_tree().scene_changed
	kills_saved()
	Game._test_launch = false
	Game.new_dev_game()
	await loaded()
	d = Game.director
	p = Game.player
	d.skip_intro()
	await phys(5)
	kill(2)
	check(Game.main.has_node("Tutorial") and Achievements.trial, "the developer game: the tutorial is there, the achievements are for a try")
	check(Achievements.counts == {"kills": 2} and not has("stop") and not has("bulk"), "the try has a list of its own; the kills of the last game do not add up with these")
	Achievements.toast.queue.clear()
	Achievements.toast.current = {}
	d._advance()
	check(has("stop") and (not Achievements.toast.queue.is_empty() or not Achievements.toast.current.is_empty()), "the card comes")
	check(Achievements.toast.layer > 100, "it is over the menus")
	Achievements.save_file()
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Achievements.FILE))
	check(int(file.counts.kills) == 3, "the file is not touched")
	var pause: Node = MenuScript.new()
	pause.resume_mode = true
	add_child(pause)
	pause._goto(pause._achievements, pause._pause)
	await phys(3)
	await snap("page_dev")
	pause.free()
	Achievements.reset()
	Game.to_menu()
	await get_tree().scene_changed
	await get_tree().process_frame
	await get_tree().process_frame
	check(not Achievements.trial and has("stop") and Achievements.counts.get("kills") == 3, "back in the menu: the real list, a reset in the try did not hurt it")
	Prefs.change("hints", 0)
	Game._test_launch = true
	Game._launched_for_work = true


func kills_saved() -> void:
	Achievements.save_file()   # (in the game: within 10 s or on the exit)
	Achievements.load_file()
	check(has("stop") and Achievements.counts.get("kills") == 3, "the menu: everything is in the file")


func loaded() -> void:
	for i in 5000:
		if Game.main != null and Game.director != null and get_tree().current_scene == Game.main and Game.loading == null:
			break
		await get_tree().process_frame
	await phys(3)
