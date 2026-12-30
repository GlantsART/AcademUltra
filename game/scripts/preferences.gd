extends Node

## A key was given to another action: the texts on the screen change.
signal controls_changed
## The tutorial was switched on: it starts from the first card.
signal hints_restarted

const FILE := "user://preferences.cfg"
const Controls := preload("res://scripts/controls.gd")
const BUSES := ["Music", "Grannies", "Effects", "Voices"]
const SIZES := [Vector2i(960,540),Vector2i(1280,720),Vector2i(1366,768),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
## The first is automatic (limit_fps), the last has no limit. The saved value is the index: add new ones at the end.
const CAPS := [0,30,60,75,90,120,144,165,240,0]
var values := {"Music":75,"Grannies":75,"Effects":75,"Voices":75,
	"mouse":100,"fov":80,"size":3,"cap":0,"full":0,"fps":0,"vsync":1,"hints":1}
var counter := Label.new()
var config := ConfigFile.new()

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for bus in BUSES:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
	var overlay := CanvasLayer.new()
	overlay.layer = 120
	add_child(overlay)
	overlay.add_child(counter)
	counter.position = Vector2(10,6)
	counter.add_theme_constant_override("outline_size",6)
	counter.add_theme_font_size_override("font_size",22)
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	config.load(FILE)
	Controls.setup(config)
	for key in values:
		values[key] = int(config.get_value("settings",key,values[key]))
	apply()
	display()
	get_window().focus_entered.connect(limit_fps)   # the refresh rate can change: another screen, battery power

func change(key:String, value:int) -> void:
	values[key] = value
	config.set_value("settings",key,value)
	if key == "hints":   # on: the whole tutorial again
		config.set_value("tutorial","seen",[])
	if config.save(FILE) != OK:
		push_warning("Не удалось записать настройки")
	apply()
	if key == "hints" and value == 1:
		hints_restarted.emit()
	if key in ["size","full","vsync"]:
		display()

func save_controls() -> void:
	Controls.save(config)
	if config.save(FILE) != OK:
		push_warning("Не удалось записать настройки")
	controls_changed.emit()

## Cards of the tutorial (tutorial.gd) he knows already: a death does not bring them back.
func hints_seen() -> Array:
	var seen = config.get_value("tutorial","seen",[])
	return seen.duplicate() if seen is Array else []

func save_hints_seen(seen: Array) -> void:
	config.set_value("tutorial","seen",seen)
	if config.save(FILE) != OK:
		push_warning("Не удалось сохранить настройки")

func apply() -> void:
	for bus in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_mute(idx,values[bus] == 0)
		AudioServer.set_bus_volume_db(idx,linear_to_db(maxf(0.001,values[bus]/100.0)))
	Game.mouse_sensitivity = 0.0022 * values.mouse / 100.0
	limit_fps()
	counter.visible = values.fps == 1
	if is_instance_valid(Game.player):
		Game.player.set("_fov_base",float(values.fov))

func limit_fps() -> void:
	Engine.max_fps = CAPS[clampi(values.cap,0,CAPS.size()-1)]
	# Automatic: the screen's refresh rate. Vertical synchronisation holds it by itself.
	if values.cap == 0 and not values.vsync and DisplayServer.get_name() != "headless":
		var refresh := DisplayServer.screen_get_refresh_rate(get_window().current_screen)
		Engine.max_fps = roundi(refresh) if refresh > 1.0 else 60   # -1: unknown

func display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	var target:Vector2i = SIZES[clampi(values.size,0,SIZES.size()-1)]
	# A frame per screen refresh. Adaptive: a late frame is shown at once instead of dropping the rate to a half.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE if values.vsync else DisplayServer.VSYNC_DISABLED)
	if values.full:
		win.mode = Window.MODE_FULLSCREEN
		# Fullscreen stays at native output size. Scale the 3D render target.
		win.scaling_3d_scale = clampf(float(target.y)/DisplayServer.screen_get_size(win.current_screen).y,0.25,2.0)
	else:
		win.mode = Window.MODE_WINDOWED
		win.scaling_3d_scale = 1.0
		var area := DisplayServer.screen_get_usable_rect(win.current_screen)
		win.size = target.min(area.size - Vector2i(16,48))
		win.position = area.position + (area.size-win.size)/2

func _process(_delta:float) -> void:
	if counter.visible:
		counter.text = "%d FPS" % Engine.get_frames_per_second()
