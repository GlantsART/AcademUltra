extends Node
## The secret developer mode: three clicks on each developer's name, the title, the cheats in the level, the panel of
## the pause (teleport and mission start for every route point) and the way back to the ordinary game.
## godot --headless --path game res://tests/dev_mode.tscn
## APPDATA points at an empty folder (gd.ps1): the test writes its own route.json there and checks that it is untouched.
const MenuScript := preload("res://scripts/menu.gd")
const DevMenuScript := preload("res://scripts/dev_menu.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
const SENTINEL := "{\"sentinel\":true}"
var errors := 0
var d: Director
var p: Player


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func _ready() -> void:
	if load("res://tests/test_exit.gd").players_folder(get_tree()):
		return
	seed(12)
	run.call_deferred()


func run() -> void:
	get_tree().current_scene = null
	reparent(get_tree().root)
	var file := FileAccess.open(Game.SAVE, FileAccess.WRITE)
	file.store_string(SENTINEL)
	file.close()
	await menu_secrets()
	await level()
	await panel()
	await rules()
	await missions()
	await back_to_menu()
	print("DEV MODE FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p if is_instance_valid(p) else null)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Until the level is built and shown (the loading screen is gone).
func loaded() -> void:
	var waited := 0
	while (Game.main == null or Game.director == null or get_tree().current_scene != Game.main or Game.loading != null) and waited < 5000:
		if waited == 4999:
			check(false, "the level did not load")
		await get_tree().process_frame
		waited += 1
	await frames(3)


## After Game.restart(): the reload starts on a later frame, so wait for its loading screen first.
func reloaded() -> void:
	var waited := 0
	while Game.loading == null and waited < 300:
		await get_tree().process_frame
		waited += 1
	await loaded()


func click(control: Control, times: int) -> void:
	for i in times:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		control.gui_input.emit(event)


func named(root: Node, text: String) -> Label:
	for label: Label in root.find_children("*", "Label", true, false):
		if label.text == text:
			return label
	return null


## The title's centre, a left click on it.
func title_click(menu: Node) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = MenuScript.TITLE_RECT.get_center()
	menu._poster_input(event)


func menu_secrets() -> void:
	var menu: Node = MenuScript.new()
	add_child(menu)
	await frames(3)
	title_click(menu)
	check(Game.dev == null, "a click on the title before the secret does nothing")
	menu._credits()
	await frames(2)
	var kekerdev := named(menu.page, "KekerDev")
	var lirow := named(menu.page, "Lirow_Dango")
	check(kekerdev != null and lirow != null, "both developers' names are on the page")
	click(kekerdev, 2)
	click(lirow, 3)
	check(not MenuScript.dev_open, "two and three clicks do not open it")
	click(kekerdev, 1)
	check(MenuScript.dev_open, "three and three clicks open it")
	menu._back()   # the title is clickable on the main page only
	await frames(2)
	title_click(menu)
	check(Game.dev != null and Game.difficulty == Difficulty.NORMAL, "a click on the title starts the developer game on the normal level")
	menu.queue_free()
	await loaded()


func level() -> void:
	check(Game.state == Game.State.INTRO and get_tree().current_scene == Game.main, "the level starts from the phone call")
	check(Game.dev.checkpoints and Game.has_checkpoints(), "checkpoints on by default")
	d = Game.director
	p = Game.player
	check(teleport_enabled(1), "the teleport works during the phone call")
	# Keep roaming enemies out of the flight and ammo checks.
	Game.dev.random_spawns = false
	d.skip_intro()
	await frames(3)
	check(Game.state == Game.State.PLAY, "the intro is skipped")
	# the route is remembered in memory only
	d.reach_mission()
	var saved := FileAccess.get_file_as_string(Game.SAVE)
	check(not Game.respawn.is_empty() and saved == SENTINEL, "a checkpoint is kept, route.json is untouched")
	# god: nothing kills him
	Game.dev.god = true
	p.kill("granny")
	check(p.is_invulnerable() and not p.is_dead, "god mode: kill does nothing")
	Game.dev.god = false
	# a flight begun in a slide: the slide's sound and snow stop at once
	p._sliding = true
	p._update_slide_fx(0.1)
	check(p._slide_loop.playing, "the slide is heard")
	Game.dev.fly = true
	await phys(2)
	check(not p._sliding and not p._slide_loop.playing and p._slide_fx.all(func(f): return not f.emitting), "flight begun in a slide: no slide sound or snow")
	Game.dev.fly = false
	await phys(2)
	# flight along the view, Space up
	var start := p.global_position
	Game.dev.fly = true
	p.set_look(p.rotation.y, 0.0)
	Input.action_press("move_forward")
	await phys(30)
	Input.action_release("move_forward")
	var forward := (p.global_position - start) * Vector3(1, 0, 1)
	check(forward.length() > 3.0 and forward.dot(p.forward()) > 0.9 * forward.length(), "flight forward along the view")
	start = p.global_position
	Input.action_press("jump")
	await phys(30)
	Input.action_release("jump")
	check(p.global_position.y - start.y > 2.0, "Space flies up")
	# a wall ahead: the flight stops at it; noclip goes through
	var mask := p.collision_mask
	var fwd := p.forward()
	var wall := StaticBody3D.new()
	wall.collision_layer = Game.LAYER_WORLD
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 6, 0.6)
	shape.shape = box
	wall.add_child(shape)
	Game.main.add_child(wall)
	wall.global_position = p.global_position + fwd * 5.0
	wall.look_at(wall.global_position - fwd, Vector3.UP)
	await phys(2)
	Input.action_press("move_forward")
	await phys(90)
	Input.action_release("move_forward")
	check((p.global_position - wall.global_position).dot(fwd) < -0.2, "flight stops at a wall")
	Game.dev.fly = false
	Game.dev.noclip = true
	p.global_position = start
	Input.action_press("move_forward")
	await phys(90)
	Input.action_release("move_forward")
	check((p.global_position - wall.global_position).dot(fwd) > 0.5 and p.collision_mask == 0, "noclip goes through the wall")
	Game.dev.noclip = false
	await phys(2)
	check(not Game.flying() and p.collision_mask == mask, "noclip off: the collision mask is back")
	wall.queue_free()
	await phys(2)
	# endless dash: full charges
	Game.dev.endless_dash = true
	p.dash_charges = 0.0
	await phys(2)
	check(p.dash_charges == float(Player.DASH_CHARGES), "endless dash: charges are full")
	p.dash_charges = 0.0
	p._ride_swerve(0.0, 0.0)
	check(p.dash_charges == float(Player.DASH_CHARGES), "endless dash: full on the scooter too")
	Game.dev.endless_dash = false
	# he stands still and mortal for some seconds: no stray granny may come and kill him
	d.dev_clear_random()
	await endless_ammo()
	# random grannies off: no ambient, avenue or ride spawns
	var before := d.grannies.size()
	d._ambient_spawn(100.0)
	d._avenue_spawn(100.0)
	d._ride_spawn(100.0)
	check(d.grannies.size() == before, "random grannies off: nothing spawns")
	Game.dev.random_spawns = true
	# clearing the random grannies: no kills counted, story grannies not touched
	var kills := Game.kills
	var g: Granny = d.spawn_granny(p.global_position + p.forward() * 9.0, 0, Granny.S.WANDER)
	await phys(2)
	var alive := d.alive_count()
	var n := d.dev_clear_random()
	check(n >= 1 and d.alive_count() == alive - n and Game.kills == kills, "clearing: %d grannies gone, no kill credited" % n)
	check(not g.is_alive(), "the clear granny is dead")


## Endless ammo: no weapon runs dry or reloads, the raid's three as well; off again, they spend as usual.
func endless_ammo() -> void:
	var w: Weapons = p.weapons
	p.set_look(p.rotation.y, 0.0)
	for i in 2:
		w._switch_t = 0.0
		w.switch_to(i)
		var full: int = Weapons.DEFS[i].mag
		w.mags[i] = 0
		w.reload()
		Game.dev.endless_ammo = true
		await phys(2)
		check(w.mags[i] == full and w._reload_t < 0.0 and Game.hud._ammo.text == "∞", "endless ammo: gun %d is full at once, no reload" % i)
		w._switch_t = 0.0
		for shot in full + 3:
			w._cooldown = 0.0
			w._fire()
		check(w.mags[i] == full, "endless ammo: gun %d fired more than a magazine" % i)
		Game.dev.endless_ammo = false
		w._fire()
		check(w.mags[i] == full - 1 and Game.hud._ammo.text != "∞", "endless ammo off: gun %d spends again" % i)
		await phys(2)
	# loading shell by shell, and R asked for during the pump stroke: both are over at once
	w._switch_t = 0.0
	w.switch_to(0)
	w.mags[0] = 2
	w.reload()
	await phys(20)
	check(w._by_shell() and w._reload_t > 0.0, "the shotgun is being loaded shell by shell")
	Game.dev.endless_ammo = true
	await phys(2)
	check(w._reload_t < 0.0 and w.mags[0] == int(Weapons.DEFS[0].mag), "endless ammo: the loading ends, the tube is full")
	Game.dev.endless_ammo = false
	w._fire()
	w.reload()
	check(w._reload_queued, "a reload waits for the pump")
	Game.dev.endless_ammo = true
	await phys(60)
	Game.dev.endless_ammo = false
	w._fire()
	await phys(60)
	check(w._reload_t < 0.0 and w.mags[0] == int(Weapons.DEFS[0].mag) - 1, "endless ammo: the waiting reload is forgotten")
	for item in 3:
		w.equip_special(item)
		var s := w.special
		var full: float = s.DEFS[item].capacity
		s.supply[item] = 0.0
		Game.dev.endless_ammo = true
		await phys(2)
		for click in 6:   # more grenades than the launcher holds
			w._switch_t = 0.0
			w._cooldown = 0.0
			Input.action_press("fire")
			await phys(8)
			Input.action_release("fire")
			await phys(2)
		check(s.remaining() == full and Game.hud._ammo.text == "∞", "endless ammo: raid weapon %d never runs dry" % item)
		Game.dev.endless_ammo = false
		w._cooldown = 0.0
		Input.action_press("fire")
		await phys(6)
		Input.action_release("fire")
		await phys(2)
		check(s.remaining() < full and Game.hud._ammo.text != "∞", "endless ammo off: raid weapon %d spends again" % item)
	w._switch_t = 0.0
	w.switch_to(0)


## The panel of the pause: every change works at once (checked through the buttons of the panel).
func panel() -> void:
	var pause: Node = MenuScript.new()
	pause.resume_mode = true
	add_child(pause)
	pause._pause()
	await frames(3)
	var dev: Control = null
	var card_x := -1.0
	for child in pause.page.get_children():
		if child.get_script() == DevMenuScript:
			dev = child
		elif child.name == "Card":
			card_x = child.position.x + child.size.x
	check(dev != null and card_x > 0.0 and card_x <= dev.position.x, "the developer panel is at the right, beside the pause card")
	check(dev.get_rect().end.x <= 1672 and dev.get_rect().end.y <= 941, "the panel fits the 1672x941 stage")
	var list: VBoxContainer = dev._list
	# switches show their state
	var god: Button = _button_with(dev, "Бессмертие")
	check(god != null and god.get_child(0).text.ends_with("ВЫКЛ"), "switch shows ВЫКЛ at first")
	god.pressed.emit()
	check(Game.dev.god and god.get_child(0).text.ends_with("ВКЛ"), "switch turns on at once: ВКЛ")
	god.pressed.emit()
	check(not Game.dev.god, "and off again")
	# checkpoints off: the route is forgotten, on: it is remembered now
	var cp: Button = _button_with(dev, "Точки респавна")
	cp.pressed.emit()
	check(not Game.dev.checkpoints and Game.respawn.is_empty() and not Game.has_checkpoints(), "checkpoints off: nothing remembered")
	cp.pressed.emit()
	check(Game.dev.checkpoints and not Game.respawn.is_empty(), "checkpoints on: the current place is remembered")
	# difficulty cycles and the living grannies get its pace
	var g: Granny = d.spawn_granny(p.global_position + p.forward() * 12.0, 0, Granny.S.WANDER)
	var level := Game.difficulty
	dev._cycle_level()
	check(Game.difficulty == (level + 1) % 4 and is_equal_approx(g.pace, Game.granny_pace()), "difficulty changes, the granny's pace follows")
	check(Game.Difficulty.LEVELS[Game.difficulty].checkpoints == Game.dev.checkpoints, "the checkpoints switch follows the level")
	while Game.difficulty != Difficulty.NORMAL:
		dev._cycle_level()
	check(Game.dev.checkpoints, "back to the normal level with checkpoints")
	# teleport: on foot only; the revenge has no place of its own. Rows: start, route points, Order 67, revenge, button, escape.
	var rows := list.get_children()
	check(rows.size() == Game.map.waypoints.size() + 5, "the list: start, every route point, Order 67, revenge, button, escape")
	var size: int = rows.size()
	for i in size:
		var tp: Button = rows[i].get_child(1)
		check(tp.disabled == (i == size - 3), "teleport enabled on foot, not for the revenge (row %d)" % i)
	var target: Array = StoryStart.SPOTS[String(Game.map.waypoints[2]["id"])]
	rows[3].get_child(1).pressed.emit()
	await frames(2)
	check(p.global_position.distance_to(Vector3(target[0], StoryStart.SPOT_Y, target[1])) < 0.6, "teleport moves him to the point")
	check(Game.director.wp_index == 0, "teleport keeps the route")
	await frames(2)   # the pause closes itself after a teleport
	var again := panel_open()
	dev_of(again)._list.get_child(size - 4).get_child(1).pressed.emit()
	await frames(4)
	check(at_school() and Game.director.wp_index == 0, "teleport to the entrance of SUNC")


## On the square, a few steps from the glass doors and facing them.
func at_school() -> bool:
	var sunc: Node3D = Game.map.world.sunc
	var to: Vector3 = (sunc.get_node("Entrance").global_position - p.global_position) * Vector3(1, 0, 1)
	return not sunc.contains(p.global_position) and to.length() < 10.0 and to.normalized().dot(p.forward()) > 0.95


## A fresh pause with the developer panel. Synchronous: the panel reads the state when it is built.
func panel_open() -> Node:
	var pause: Node = MenuScript.new()
	pause.resume_mode = true
	add_child(pause)
	pause._pause()
	return pause


func dev_of(pause: Node) -> Control:
	for child in pause.page.get_children():
		if child.get_script() == DevMenuScript:
			return child
	return null


## Whether the teleport button of route row `row` is on in a fresh panel.
func teleport_enabled(row: int) -> bool:
	var pause := panel_open()
	var enabled: bool = not dev_of(pause)._list.get_child(row).get_child(1).disabled
	pause.queue_free()
	return enabled


## Immortality and the rules around it: the ambush forbids the teleport, the forest and the escape clock stand still,
## a story flag is not lost on a checkpoints switch, and the flight follows the controls.
func rules() -> void:
	d = Game.director
	p = Game.player
	d.arena_active = true
	check(not teleport_enabled(1), "an ambush: no teleport")
	Game.dev.god = true
	check(teleport_enabled(1), "an ambush, immortal: the teleport is there")
	Game.dev.god = false
	d.arena_active = false
	# the forest: a spot outside the town
	var home := p.global_position
	var far := Vector3.INF
	for r in [300.0, 500.0, 800.0]:
		for a in 8:
			var q: Vector3 = home + Vector3(cos(a * TAU / 8.0), 0.0, sin(a * TAU / 8.0)) * r
			if far == Vector3.INF and not Game.map.in_town(q):
				far = q
	check(far != Vector3.INF, "there is a spot outside the town")
	if far != Vector3.INF:
		p.global_position = Vector3(far.x, home.y + 1.0, far.z)
		Game.dev.god = true
		d._outside_t = 0.0
		for i in 14:
			d._forest_check(0.5)
		check(not d._ambush_done and p.controls_enabled and not p.is_dead, "immortal in the forest: no ambush, control stays")
		Game.dev.god = false
		d._outside_t = 0.0
		p.global_position = home
		await phys(30)
	# with the checkpoints off a story flag and a death write nothing (no dictionary without a wp)
	Game.dev.checkpoints = false
	Game.respawn = {}
	d._press_button()
	d._record_death("granny")
	check(Game.respawn.is_empty(), "checkpoints off: the escape and a death write nothing")
	# the escape clock stands still while immortal (the button is pressed: phase ESCAPE_FOOT)
	var t: float = d.timer_left
	Game.dev.god = true
	d._escape_logic(5.0)
	check(d.timer_left == t, "immortal: the escape clock stands still")
	Game.dev.god = false
	d._escape_logic(5.0)
	check(is_equal_approx(d.timer_left, t - 5.0), "mortal: the escape clock runs")
	# the escape survives the checkpoints switch: off, then on again, as the panel does it
	var pause := panel_open()
	await frames(2)   # the layout is made: the switches fill their grid columns, not the width of their captions
	var god_button: Button = dev_of(pause)._switch_buttons["god"]
	check(god_button.size.x > 150.0, "the panel's switches have a full column (%d px)" % god_button.size.x)
	var cp := _button_with(dev_of(pause), "Точки респавна")
	cp.pressed.emit()   # on (it was off)
	check(Game.dev.checkpoints and Game.respawn.get("escape", false) == true, "switched on: the escape is remembered")
	cp.pressed.emit()   # off: nothing remembered
	cp.pressed.emit()   # on again
	check(Game.dev.checkpoints and Game.respawn.get("escape", false) == true, "off and on again: the escape is still remembered")
	pause.queue_free()
	# the flight follows the controls: a car, a rescue or a scene (controls off) gets the usual body
	Game.dev.noclip = true
	await phys(2)
	check(p.collision_mask == 0, "noclip on: no collisions")
	p.controls_enabled = false
	await phys(2)
	check(p.collision_mask == Game.BODY_MASK, "controls off: the usual collision mask")
	p.controls_enabled = true
	await phys(2)
	check(p.collision_mask == 0, "controls back: the flight goes on")
	Game.dev.noclip = false
	await phys(2)
	check(p.collision_mask == Game.BODY_MASK, "noclip off: the usual collision mask")


func _button_with(root: Node, caption: String) -> Button:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.get_child_count() > 0 and b.get_child(0) is Label and b.get_child(0).text.begins_with(caption):
			return b
	return null


## Every route point, the start, Order 67, the revenge, the button and the escape: a mission start builds the level again.
func missions() -> void:
	var n: int = Game.map.waypoints.size() + 5
	for row in n:
		var pause: Node = MenuScript.new()
		pause.resume_mode = true
		add_child(pause)
		pause._pause()
		await frames(2)
		var dev: Control = null
		for child in pause.page.get_children():
			if child.get_script() == DevMenuScript:
				dev = child
		var line: HBoxContainer = dev._list.get_child(row)
		var start: Button = line.get_child(2)
		start.pressed.emit()
		await reloaded()
		for i in 5:   # the revenge and the escape begin two physics ticks after the load (Director._come_back)
			await get_tree().physics_frame
		d = Game.director
		p = Game.player
		var size: int = Game.map.waypoints.size()
		var ok := false
		if row == 0:
			ok = Game.state == Game.State.INTRO
		elif row <= size:
			ok = d.wp_index == row - 1 and d.phase == Director.Phase.ROUTE and d._mission_reached
			if Game.map.waypoints[row - 1].get("ride", false):
				ok = ok and p.vehicle != null
		elif row == size + 1:
			ok = at_school() and d.phase == Director.Phase.ROUTE and not d.order.is_done()
			await order_starts()
		elif row == size + 2:
			ok = d.mission != null
		elif row == size + 3:
			ok = d.phase == Director.Phase.BUTTON
		else:
			ok = d.phase == Director.Phase.ESCAPE_FOOT
		check(ok, "mission start, row %d: the route point is where it should be" % row)
	# the same with the checkpoints off: the route is forgotten after the load
	Game.dev.checkpoints = false
	var pause: Node = MenuScript.new()
	pause.resume_mode = true
	add_child(pause)
	pause._pause()
	await frames(2)
	for child in pause.page.get_children():
		if child.get_script() == DevMenuScript:
			child._list.get_child(3).get_child(2).pressed.emit()
	await reloaded()
	d = Game.director
	p = Game.player
	check(Game.respawn.is_empty() and Game.director.wp_index == 2, "checkpoints off: the mission starts, then the route is forgotten")
	Game.dev.checkpoints = true


## Straight on from the row's place: the doors shut behind him. The button for the random grannies keeps off the order's.
func order_starts() -> void:
	Game.dev.god = true
	Input.action_press("move_forward")
	for i in 400:
		await get_tree().physics_frame
		if d.order.is_running():
			break
	Input.action_release("move_forward")
	check(d.order.is_running(), "he walks in and Order 67 begins")
	d.order._answer()
	await frames(10)
	var squad := d.order.squad.size()
	var stage := d.mission
	d.mission = null   # as on a point without a story stage, which would refuse by itself
	check(squad > 0 and d.dev_clear_random() == -1 and d.order.squad.all(func(g): return g.is_alive()), "the order's %d grannies are no random ones" % squad)
	d.mission = stage
	Game.dev.god = false


func back_to_menu() -> void:
	Game.to_menu()
	await get_tree().scene_changed
	await frames(3)
	check(Game.dev == null and get_tree().current_scene.scene_file_path.ends_with("menu.tscn"), "the menu: the developer mode is off")
	Game.new_game(Difficulty.NORMAL)
	await loaded()
	check(Game.dev == null and Game.state == Game.State.INTRO, "an ordinary new game: no developer mode")
