extends Node
## The page "Управление", the keys in the texts and the new pause, on the real main.tscn.
##   godot --headless --fixed-fps 60 --path game res://tests/controls.tscn
## Without --headless: -- --out=<abs dir> [--size=2560x1600] saves the pages. APPDATA points at an empty folder.
## Exit code: number of failures.

const Controls := preload("res://scripts/controls.gd")
const DevMode := preload("res://scripts/dev_mode.gd")
const MenuScript := preload("res://scripts/menu.gd")
const DevMenuScript := preload("res://scripts/dev_menu.gd")
var errors := 0
var out := ""
var p: Player


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func snap(shot: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot])


func send(code: Key, pressed := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(2)


func click(button: MouseButton, pressed := true) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(2)


func _ready() -> void:
	if load("res://tests/test_exit.gd").players_folder(get_tree()):
		return
	seed(5)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--size="):
			var parts := a.trim_prefix("--size=").split("x")
			get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	run.call_deferred()


func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.dev = DevMode.new()
	Game.dev.god = true
	Game.dev.random_spawns = false
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	while Game.director == null:
		await get_tree().process_frame
	p = Game.player
	Game.director.skip_intro()
	await frames(20)
	names()
	await pause()
	await rebind()
	await in_game()
	await main_menu()
	clashes()
	newcomer()
	print("CONTROLS FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p)


func names() -> void:
	var expected := {"interact": "E", "dash": "Shift", "slide": "Ctrl", "jump": "Пробел", "skip": "Enter", "fire": "ЛКМ", "block": "ПКМ",
		"kick": "Колесо", "weapon_1": "1", "hide_hints": "H"}
	for action in expected:
		check(Controls.key(action) == expected[action], "%s is %s" % [action, Controls.key(action)])
	for row in Controls.ACTIONS:
		check(InputMap.has_action(row[0]), "the action exists: " + row[0])
	check(Controls.fill("[{interact}] Открыть {50%}") == "[E] Открыть {50%}", "a text gets its keys")
	var code := RegEx.create_from_string("\\{([a-z_0-9]+)\\}")
	for file in DirAccess.get_files_at("res://scripts"):
		if file.ends_with(".gd") and file != "controls.gd":
			for m in code.search_all(FileAccess.get_file_as_string("res://scripts/" + file)):
				check(InputMap.has_action(m.get_string(1)), "%s names a real action: %s" % [file, m.get_string()])


func open_pause() -> Node:
	var menu: Node = MenuScript.new()
	menu.resume_mode = true
	get_tree().paused = true
	add_child(menu)
	menu._pause()
	return menu


func button(menu: Node, text: String) -> Button:
	for b: Button in menu.page.find_children("*", "Button", true, false):
		for label in b.find_children("*", "Label", true, false):
			if label.text == text:
				return b
	return null


func pause() -> void:
	var menu := open_pause()
	await frames(3)
	var column: Array = ["ПРОДОЛЖИТЬ", "НАСТРОЙКИ", "ДОСТИЖЕНИЯ", "ГЛАВНОЕ МЕНЮ"].map(func(t): return button(menu, t))
	check(not column.has(null), "the pause has its four buttons")
	for i in 3:
		check(column[i + 1].global_position.y > column[i].get_global_rect().end.y and is_equal_approx(column[i + 1].global_position.x, column[i].global_position.x), "one under another")
	var dev: Control = menu.page.get_children().filter(func(c): return c.get_script() == DevMenuScript)[0]
	var card: Control = menu.page.get_node("Card")
	check(dev.position == Vector2(1160, 38) and card.position.x + card.size.x <= dev.position.x, "the developer panel keeps its place, the card is beside it")
	check(card.get_child(0).get_combined_minimum_size().y <= card.size.y - 64, "the buttons fit the card")
	check(not Game.hud.visible, "the HUD does not lie on the pause")
	await snap("pause_dev")
	column[1].pressed.emit()
	await frames(2)
	check(button(menu, "УПРАВЛЕНИЕ") != null, "the settings have the button of the keys")
	var body: Control = menu.page.get_node("Card").get_child(0)
	check(body.get_combined_minimum_size().y <= 801.0, "the settings fit the card: %d" % body.get_combined_minimum_size().y)
	await snap("settings_pause")
	button(menu, "УПРАВЛЕНИЕ").pressed.emit()
	await frames(2)
	body = menu.page.get_node("Card").get_child(0)
	check(menu._key_buttons.size() == Controls.ACTIONS.size() and body.get_combined_minimum_size().y <= 801.0 and body.get_combined_minimum_size().x <= 960.0,
		"every key is on the page and it fits: %s" % body.get_combined_minimum_size())
	for row in Controls.ACTIONS:
		var caption: Label = menu._key_buttons[row[0]].get_parent().get_child(0)
		check(caption.get_minimum_size().x <= 265.0, "the caption fits: " + caption.text)
	await snap("controls")
	menu._back()
	await frames(2)
	check(button(menu, "УПРАВЛЕНИЕ") != null, "back to the settings")
	menu._back()
	await frames(2)
	check(button(menu, "ПРОДОЛЖИТЬ") != null and get_tree().paused, "back to the pause")
	menu._back()
	await frames(3)
	check(not get_tree().paused and Game.hud.visible, "back to the game, the HUD is there again")


func rebind() -> void:
	Game.hud.set_prompt("[{interact}] Открыть дверь")
	check(Game.hud._prompt.text == "[E] Открыть дверь", "the prompt before")
	var menu := open_pause()
	menu._goto(menu._controls, menu._pause)
	await frames(2)
	menu._key_buttons.interact.pressed.emit()
	await frames(2)
	await snap("controls_wait")
	await send(KEY_ESCAPE)
	check(Controls.key("interact") == "E" and menu._captured == "" and menu._key_buttons.interact.text == "E", "Esc leaves the key and the page")
	menu._key_buttons.interact.pressed.emit()
	await click(MOUSE_BUTTON_WHEEL_UP)
	check(menu._captured == "interact" and Controls.key("interact") == "E", "the wheel cannot be taken")
	await send(KEY_G)
	await send(KEY_G, false)
	check(Controls.key("interact") == "G" and menu._key_buttons.interact.text == "G", "a free key")
	check(Game.hud._prompt.text == "[G] Открыть дверь", "the prompt on the screen follows")
	menu._key_buttons.dash.pressed.emit()
	await send(KEY_R)
	await send(KEY_R, false)
	check(Controls.key("dash") == "R" and Controls.key("reload") == "Shift", "a taken key: the two change places")
	check(Game.hud._dash_label.text == "РЫВОК [R]", "the dash label follows")
	menu._key_buttons.jump.pressed.emit()
	await click(MOUSE_BUTTON_XBUTTON1)
	await click(MOUSE_BUTTON_XBUTTON1, false)
	check(Controls.key("jump") == "Мышь 4", "a mouse button")
	menu._key_buttons.handbrake.pressed.emit()
	await send(KEY_G)
	await send(KEY_G, false)
	check(Controls.key("handbrake") == "G" and Controls.key("interact") == "G", "the hand brake may share a key with an action on foot")
	await snap("controls_changed")
	menu._back()
	menu._back()
	await frames(3)
	# the file: a new start of the game reads the same keys
	var config := ConfigFile.new()
	config.load(Prefs.FILE)
	for row in Controls.ACTIONS:
		Controls._put(row[0], Controls._defaults[row[0]])
	check(Controls.key("dash") == "Shift", "the defaults")
	for action in ["interact", "dash", "reload", "jump", "handbrake"]:
		Controls._put(action, config.get_value(Controls.SECTION, action))
	check([Controls.key("interact"), Controls.key("dash"), Controls.key("reload"), Controls.key("jump")] == ["G", "R", "Shift", "Мышь 4"], "the file has them")
	check(not config.has_section_key(Controls.SECTION, "fire"), "only what was changed is in the file")


## The new keys work in the game, the old ones do not.
func in_game() -> void:
	p.dash_charges = 3.0
	await send(KEY_SHIFT)
	await send(KEY_SHIFT, false)
	check(p._dash_t <= 0.0, "the old key does not dash")
	await send(KEY_R)
	check(p._dash_t > 0.0, "the new one does")
	await send(KEY_R, false)
	var menu := open_pause()
	menu._goto(menu._controls, menu._pause)
	await frames(2)
	var b := menu.page.find_child("ResetControls", true, false) as Button
	b.pressed.emit()
	check(Controls.key("dash") == "R", "one press only asks")
	b.pressed.emit()
	check(Controls.key("dash") == "Shift" and Controls.key("jump") == "Пробел" and menu._key_buttons.dash.text == "Shift", "two presses: the usual keys")
	var config := ConfigFile.new()
	config.load(Prefs.FILE)
	check(not config.has_section(Controls.SECTION) or config.get_section_keys(Controls.SECTION).is_empty(), "the file has none")
	menu._back()
	menu._back()
	await frames(3)


## Any key given to any action, many times over: no two actions that exclude each other end up on one key.
func clashes() -> void:
	var one := Controls.event_of("k%d" % KEY_SPACE)
	Controls.reset()
	Controls.assign("move_forward", one)
	check(Controls.key("handbrake") != Controls.key("move_forward") and Controls.key("jump") == "W", "forward on Space: the brake is not on it")
	Controls.reset()
	Controls.assign("jump", Controls.event_of("k%d" % KEY_W))
	check(Controls.key("handbrake") != Controls.key("move_forward"), "jump on W: the brake does not meet forward on Space")
	Controls.reset()
	check(Controls.refused("handbrake", Controls.event_of("k%d" % KEY_W)) == "move_forward", "the brake cannot take W")
	check(Controls.refused("handbrake", Controls.event_of("k%d" % KEY_E)) == "", "it may take E")
	var bad := 0
	for turn in 3000:
		var action: String = Controls.ACTIONS.pick_random()[0]
		var event := Controls._event(Controls.ACTIONS.pick_random()[0]) if randf() < 0.8 else Controls.event_of("k%d" % randi_range(KEY_A, KEY_Z))
		if Controls.refused(action, event) != "":
			continue
		Controls.assign(action, event)
		for a in Controls.ACTIONS:
			for b in Controls.ACTIONS:
				if a[0] < b[0] and Controls.code_of(Controls._event(a[0])) == Controls.code_of(Controls._event(b[0])) and Controls._clash(a[0], b[0]):
					bad += 1
	check(bad == 0, "3000 changes, clashes: %d" % bad)
	Controls.reset()


## Keys saved before an action was added to the game: the action does not share its usual key with what he has put there.
func newcomer() -> void:
	var q := "k%d" % KEY_Q
	for saved: Dictionary in [{"dash": q}, {"dash": q, "reload": Controls._defaults["dash"]}, {"jump": q, "handbrake": q}, {"move_left": q, "fire": "k%d" % KEY_A}, {}]:
		Controls.reset()
		var config := ConfigFile.new()
		for action in saved:
			config.set_value(Controls.SECTION, action, saved[action])
		Controls.setup(config)
		var bad := []
		for a in Controls.ACTIONS:
			if saved.has(a[0]) and Controls.code_of(Controls._event(a[0])) != saved[a[0]]:
				bad.append(a[0])
			for b in Controls.ACTIONS:
				if a[0] < b[0] and Controls.code_of(Controls._event(a[0])) == Controls.code_of(Controls._event(b[0])) and Controls._clash(a[0], b[0]):
					bad.append([a[0], b[0]])
		check(bad.is_empty() and Controls._defaults["saber_throw"] == q, "an old file %s: the throw is on %s %s" % [saved, Controls.key("saber_throw"), bad])
	check(Controls.key("saber_throw") == "Q", "nobody took Q: it is the throw's")
	Controls.reset()


## In the main menu the settings close to the menu.
func main_menu() -> void:
	MenuScript._launch_level_done = true
	var menu: Node = MenuScript.new()
	add_child(menu)
	await frames(2)
	menu._settings()
	button(menu, "УПРАВЛЕНИЕ").pressed.emit()
	await frames(2)
	check(not menu._key_buttons.is_empty(), "the keys from the main menu")
	menu._back()
	await frames(2)
	check(button(menu, "УПРАВЛЕНИЕ") != null, "back to the settings")
	menu._back()
	check(menu.page == null, "back to the menu")
	menu.free()
