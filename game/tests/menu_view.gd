extends Node
## Snapshots of the menu pages, as the player sees them:
##   godot --path game --resolution 2560x1600 res://tests/menu_view.tscn -- --out=<abs dir> [--size=2560x1600]
## Writes main.png, main_<n>.png (focus on each button), settings, controls, achievements, credits, pause,
## difficulty and difficulty_<n> (per card), loading.png, then quits.
## The pages render in a SubViewport of the size: the window (and the screen) may be smaller.

const Menu := preload("res://scripts/menu.gd")
const Loading := preload("res://scripts/loading_screen.gd")
const DifficultyScene := preload("res://scenes/difficulty.tscn")

var out := ""
var size := Vector2i(2560, 1600)
var view: SubViewport


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--size="):
			var parts := a.trim_prefix("--size=").split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
	# otherwise menu.gd starts the command line level on the first visit
	Menu._launch_level_done = true
	view = SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	await get_tree().process_frame
	print("view size ", view.get_visible_rect().size)
	await _shoot_all()
	get_tree().quit()


func _shoot_all() -> void:
	var menu = Menu.new()
	view.add_child(menu)
	await _snap("main")
	var i := 0
	for b in menu.stage.get_children():
		if b is Button:
			if not b.disabled:
				# the ice of the chosen button follows the focus
				b.grab_focus()
				await get_tree().create_timer(0.7).timeout
				await _snap("main_%d" % (i + 1))
			i += 1
	menu.call("_settings")
	await _snap("settings")
	menu.call("_back")
	menu.call("_controls")
	await _snap("controls")
	menu.call("_back")
	menu.call("_achievements")
	await _snap("achievements")
	menu.call("_back")
	menu.call("_credits")
	await _snap("credits")
	menu.call("_back")
	menu.queue_free()
	await get_tree().process_frame

	var grey := ColorRect.new()
	grey.color = Color("4a5058")
	grey.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(grey)
	var pause = Menu.new()
	pause.resume_mode = true
	view.add_child(pause)
	pause.call("_pause")
	await _snap("pause")
	grey.queue_free()
	pause.queue_free()
	await get_tree().process_frame

	var diff = DifficultyScene.instantiate()
	view.add_child(diff)
	await _snap("difficulty")
	var cards: Array = diff.cards
	for n in cards.size():
		cards[n].grab_focus()
		await get_tree().create_timer(0.7).timeout
		await _snap("difficulty_%d" % (n + 1))
	diff.queue_free()
	await get_tree().process_frame

	var loading = Loading.new()
	view.add_child(loading)
	loading.percent.text = "47%"
	await _snap("loading")
	loading.queue_free()


func _snap(name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [out, name])
