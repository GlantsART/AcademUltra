extends Node
## Renders the ending blast cloud once for EndingSequence.BAKED_ATLAS, at EndingSequence.BAKE_SIZE and 60 fps (BAKE_FRAMES frames, 0 .. 450, i.e. 7.5 s).
## Needs a GPU (Forward+, not --headless). Run through tools/blast/bake_blast.py, which builds the atlas:
##   godot --path game --fixed-fps 60 --disable-vsync --quit-after 600 res://tools/bake_blast.tscn -- --pass=1 --out=<dir>
## --quit-after 600 is only a safety cap; the bake quits itself after the last frame (BAKE_FRAMES - 1).
## Pass 1 writes the cloud colour (c / (1 + c)), pass 2 its opacity.

const MAIN := "res://scenes/main.tscn"
const TIMEOUT_MS := 600000

var _pass := 0
var _out := ""
var _main: Node
var _vp: SubViewport
var _ending: EndingSequence
var _next := 0
var _t0 := 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pass="):
			_pass = int(a.substr(7))
		elif a.begins_with("--out="):
			_out = a.substr(6).replace("\\", "/")
	if not _pass in [1, 2] or _out == "" or not _out.is_absolute_path():
		_fail("нужно «-- --pass=1|2 --out=<абсолютная папка>»")
		return
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		_fail("запекание идёт только на GPU в Forward+, без --headless")
		return
	DirAccess.make_dir_recursive_absolute(_out)
	# The game renders into a fixed-size viewport, independent of the window and display scaling.
	# Exact pixels: no anti-aliasing, dithering or resolution scaling on top of the shader output.
	_vp = SubViewport.new()
	_vp.size = EndingSequence.BAKE_SIZE
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var vp := _vp
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.use_debanding = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	seed(1)
	EndingSequence.bake_pass = _pass
	_main = (load(MAIN) as PackedScene).instantiate()
	_vp.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	for i in 3:
		await get_tree().physics_frame
	var d := Game.director as Director
	d._spawn_t = 1.0e9
	d._ambush_done = true
	d.skip_intro()
	d._finish(true)                          # same path as debug_tools --win
	_ending = _main.get_node_or_null("Ending") as EndingSequence
	if _ending == null or _ending.cam == null:
		_fail("финал не начался")
		return
	Game.hud.visible = false
	var env := _ending.cam.environment
	if env:
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
		env.tonemap_white = 1.0
		env.glow_enabled = false
		env.adjustment_enabled = false
	_ending.cam.attributes = null
	_ending.t = EndingSequence.COUNTDOWN - 1.0 / EndingSequence.BAKE_FPS  # skip the countdown
	RenderingServer.frame_post_draw.connect(_grab)


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		_fail("лимит времени")


## Called after each drawn frame; the ending advanced by exactly 1/60 s before it (--fixed-fps 60).
## k = roundi(age * 60): rounding absorbs float error in _ending.t, so frame k is never shifted by 1/60.
func _grab() -> void:
	if _ending == null or not is_instance_valid(_ending):
		return
	var age := _ending.t - EndingSequence.COUNTDOWN
	var k := roundi(age * EndingSequence.BAKE_FPS)
	if k < _next:
		return
	if k > _next:
		_fail("пропущен кадр: ждали %d, пришёл %d (нужен --fixed-fps 60)" % [_next, k])
		return
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if _save(img, k) != OK:
		_fail("не записался PNG кадра %d в %s" % [k, _out])
		return
	_next += 1
	if _next >= EndingSequence.BAKE_FRAMES:
		RenderingServer.frame_post_draw.disconnect(_grab)
		print("BAKE_DONE pass=%d frames=%d out=%s" % [_pass, _next, _out])
		_quit(0)


## Writes frame k (color_%03d.png in pass 1, opacity_%03d.png in pass 2); returns save_png's Error.
func _save(img: Image, k: int) -> Error:
	var prefix := "color" if _pass == 1 else "opacity"
	return img.save_png(_out.path_join("%s_%03d.png" % [prefix, k]))


func _fail(msg: String) -> void:
	push_error("bake_blast: " + msg)
	print("BAKE_FAIL " + msg)
	_quit(1)


func _quit(code: int) -> void:
	EndingSequence.bake_pass = 0
	Audio.stop_all()
	get_tree().quit(code)
