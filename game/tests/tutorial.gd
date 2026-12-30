extends Node
## The tutorial cards on the real main.tscn: order, what is learnt, H, the settings, the end of it.
##   godot --headless --fixed-fps 60 --path game res://tests/tutorial.tscn
## Without --headless: -- --out=<abs dir> [--size=2560x1600] saves the cards over the game. APPDATA points at an empty folder.
## Exit code: number of failures.

const Tutorial := preload("res://scripts/tutorial.gd")
const DevMode := preload("res://scripts/dev_mode.gd")
var errors := 0
var out := ""
var d: Director
var p: Player
var t: Tutorial


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	errors += int(not ok)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func snap(shot: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot])


func hold(action: String, ticks: int) -> void:
	Input.action_press(action)
	await phys(ticks)
	Input.action_release(action)


## Until the card of this step is on the screen.
func comes(id: String, ticks := 240) -> bool:
	for i in ticks:
		if t.current.get("id", "") == id and t._card.visible:
			return true
		await get_tree().physics_frame
	return false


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


func add_tutorial() -> void:
	t = Tutorial.new()
	Game.main.add_child(t)


func run() -> void:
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
	Game.dev = DevMode.new()
	Game.dev.god = true
	Game.dev.random_spawns = false
	check(not Game.main.has_node("Tutorial"), "no tutorial in tests by itself")
	Prefs.change("hints", 1)
	check(Prefs.hints_seen().is_empty(), "switched on: from the beginning")
	add_tutorial()
	check(await comes("move"), "during the call: how to walk")
	await phys(30)
	await snap("tutorial_call")
	var phone := Rect2(Game.hud._phone.global_position, Game.hud._phone.size)
	check(not phone.intersects(t._card.get_global_rect()), "the card does not cover the call")
	d.skip_intro()
	await phys(30)
	await hold("move_forward", 50)
	check(t.seen.has("move"), "walking is learnt")
	check(await comes("jump"), "then the jump")
	await phys(20)
	await snap("tutorial_jump")
	var card := t._card.get_global_rect()
	check(not Game.hud._obj_panel.get_global_rect().intersects(card), "the card is under the objective")
	var view := get_viewport().get_visible_rect().size
	check(card.end.x < view.x * 0.35 and card.end.y < view.y * 0.6, "it keeps to the left side: %s" % card)
	await hold("jump", 3)
	check(t.seen.has("jump"), "the jump is learnt")
	check(await comes("dash"), "then the dash")
	# a granny: the calm card gives way
	var g := d.spawn_granny(p.global_position + p.forward() * 18.0, 1, Granny.S.WANDER)
	g.standing = true
	g.aggro_radius = 0.0
	await phys(40)
	check(t.current.get("id") == "dash", "a granny near: a full gun needs no card, the dash stays")
	Game.kills = 3
	check(await comes("switch", 60) and not t.seen.has("dash"), "in a fight the other gun comes first, the dash is not lost")
	await phys(20)
	await snap("tutorial_fight")
	p.weapons.mags[0] = 4
	p.weapons.reload()
	await phys(10)
	check(t.seen.has("reload") and Prefs.hints_seen().has("reload"), "a reload without a card is learnt too, and saved")
	await phys(90)
	p.weapons.switch_to(1)
	await phys(5)
	check(t.seen.has("switch"), "the other gun is learnt")
	await phys(30)   # the gun is being raised
	p.weapons.switch_to(0)
	check(p.weapons.current == 0, "the shotgun again")
	# a death: a new node goes on from there
	var known: Array = t.seen.duplicate()
	t._card.queue_free()
	t.free()
	add_tutorial()
	check(t.seen == known, "after a death it goes on, not from the beginning")
	g._die(Vector3.FORWARD, false, true, false)
	check(await comes("dash"), "the dash comes back")
	await phys(int(Tutorial.TIME * 60.0) + 10)
	check(t.seen.has("dash"), "a card nobody obeys goes by itself")
	check(await comes("blast"), "then the boost with the shotgun")
	await phys(20)
	await snap("tutorial_blast")
	p.set_look(p.rotation.y, 0.2)
	await hold("fire", 5)
	await phys(60)
	check(not t.seen.has("blast"), "an ordinary shot is not a boost")
	p.set_look(p.rotation.y, -PI * 0.5)
	await hold("fire", 5)
	check(t.seen.has("blast") and p.velocity.y > 2.0, "a shot under himself is")
	p.set_look(p.rotation.y, 0.0)
	check(await comes("slide"), "the next one")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_H
	key.pressed = true
	Input.parse_input_event(key)
	await phys(5)
	check(Prefs.values.hints == 0 and t.current.get("id") == "off", "H switches them off")
	await snap("tutorial_off")
	await phys(260)
	check(not t._card.visible, "and the card is gone")
	# the cards of older versions in the file do not count as the ones there are now
	Prefs.change("hints", 1)
	t.seen = ["fire", "piss"]
	for step in Tutorial.STEPS.slice(0, -1):
		t.seen.append(step.id)
	await phys(3)
	check(Prefs.values.hints == 1, "one card is left: not the end yet")
	t.seen.append(Tutorial.STEPS[-1].id)
	t._hide()
	await phys(3)
	check(Prefs.values.hints == 0, "all the cards are known: the end")
	Prefs.change("hints", 1)
	t.seen = ["move"]
	Prefs.save_hints_seen(t.seen)
	d.wp_index = 2
	await phys(3)
	check(Prefs.values.hints == 1 and not t._card.visible, "a developer's jump along the route does not end it")
	Game.dev = null
	await phys(3)
	check(Prefs.values.hints == 0 and not t._card.visible, "past the yards a started tutorial ends")
	t.seen = ["move", "jump"]
	t._show({"id": "off", "rows": [], "note": ""})
	t._walked = 9.0
	Prefs.change("hints", 1)   # in the pause, far along the route
	check(t.current.is_empty() and t._walked == 0.0, "the card about switching off goes at once")
	await phys(60)
	check(Prefs.values.hints == 1 and not t._card.visible and Prefs.hints_seen().is_empty(), "switched on past the yards: stays on and waits for a new game")
	Game.dev = DevMode.new()
	Game.dev.god = true
	print("TUTORIAL FAILURES ", errors)
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p)
