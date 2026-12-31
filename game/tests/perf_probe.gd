extends Node
## Замер времени кадра в настоящей игре с графикой: медиана, 95-й и 99-й процентили, худший кадр, время CPU и GPU.
##
##   godot --path game res://tests/perf_probe.tscn -- --skipintro --god --case=walk
##
## Сценарии (--case=): walk (облёт точек маршрута), fight (20 бабок рядом, стрельба), blood (много пятен и частиц),
## drive (машина по дороге побега), play (миссия из --mission=N [--fight]: обзор по кругу, ближайшие бабки гибнут),
## watch (то же, но никто не вмешивается: для бокса, --mission=6 --fight).
## --seconds=N — длительность замера, по умолчанию 20; --warmup=N — сколько секунд в начале не считать.
## --size=1920x1080 — точный размер картинки (без него — окно из настроек).
## Замер идёт без вертикальной синхронизации и ограничения FPS; настройки игрока не меняются.
## Все сценарии подряд с записью в BENCHMARKS.md: tools/bench/bench.ps1 (читает строку PERF_JSON).

var warmup := 4.0
const Main := preload("res://scenes/main.tscn")

var case_name := "walk"
var seconds := 20.0
var t := 0.0
var last := 0
var frames: PackedFloat32Array = []
var cpu: PackedFloat32Array = []
var gpu: PackedFloat32Array = []
var physics: PackedFloat32Array = []
var tick_ms: PackedFloat32Array = []
var tick_start := 0
var load_start := 0
var load_ms := 0.0
var draws := 0
var prims := 0
var spikes: PackedStringArray = []
var stop := -1
var shoot_t := 0.0
var started := false
var alive := 0
var size := Vector2i.ZERO
var vram := 0.0


func _ready() -> void:
	load_start = Time.get_ticks_usec()
	get_tree().physics_frame.connect(_start_tick)
	get_tree().process_frame.connect(_finish_tick)
	process_priority = 100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case_name = a.trim_prefix("--case=")
		elif a.begins_with("--seconds="):
			seconds = float(a.trim_prefix("--seconds="))
		elif a.begins_with("--warmup="):
			warmup = float(a.trim_prefix("--warmup="))
		elif a.begins_with("--size="):
			var wh := a.trim_prefix("--size=").split_floats("x")
			size = Vector2i(int(wh[0]), int(wh[1]))
	get_tree().create_timer(120.0 + warmup + seconds, true, false, true).timeout.connect(func() -> void:
		printerr("Замер не закончился вовремя")
		get_tree().quit(1))
	seed(7)
	add_child(Main.instantiate())
	if size != Vector2i.ZERO:
		var win := get_window()
		win.mode = Window.MODE_WINDOWED
		win.borderless = true   # с рамкой система не даст окну занять весь экран
		win.scaling_3d_scale = 1.0
		win.size = size
		win.position = DisplayServer.screen_get_position(win.current_screen)
	_unlimited()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


## Preferences возвращает своё ограничение, когда окно получает фокус; игра захватывает мышь.
func _unlimited() -> void:
	if Engine.max_fps != 0:
		Engine.max_fps = 0
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# Also sample individual physics intervals. TIME_PHYSICS_PROCESS is a
# periodically refreshed monitor; many frames can see the same value.
func _start_tick() -> void:
	_finish_tick()
	tick_start = Time.get_ticks_usec()


func _finish_tick() -> void:
	if tick_start and started and t >= warmup:
		tick_ms.append((Time.get_ticks_usec() - tick_start) / 1000.0)
	tick_start = 0


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - last) / 1000.0
	last = now
	_unlimited()
	if Game.map == null or not Game.map.is_nav_ready or Game.player == null:
		return
	if t == 0.0:
		load_ms = (now - load_start) / 1000.0
	t += delta
	if t < 1.0:
		return
	if not started:
		started = true
		_begin()
	_step(delta)
	if t < warmup:
		return
	var vp := get_viewport().get_viewport_rid()
	frames.append(ms)
	cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	prims = maxi(prims, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	vram = maxf(vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	if ms > 16.7:
		spikes.append("%.1fs:%.0f(cpu %.1f gpu %.1f)" % [t, ms, cpu[-1], gpu[-1]])
	if t >= warmup + seconds:
		_report()


func _begin() -> void:
	var p: Player = Game.player
	match case_name:
		"fight", "blood":
			for i in 20:
				var a := TAU * i / 20.0
				Game.director.spawn_granny(p.global_position + Vector3(cos(a), 0.05, sin(a)) * randf_range(9.0, 16.0), _variant(i))
		"drive":
			Game.director.phase = Director.Phase.ESCAPE_FOOT
			p.global_position = Game.car.global_position + Vector3(2, 0, 0)
			Game.director.on_interact()


## --kinds: every fifth granny of the fight is a new kind, as in the arenas.
func _variant(i: int) -> int:
	return GrannyKind.JAR + (i / 5) % 4 if i % 5 == 1 and "--kinds" in OS.get_cmdline_user_args() else 0


func _step(delta: float) -> void:
	var p: Player = Game.player
	p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 5.0
	match case_name:
		"walk":
			var pts: Array = Game.map.waypoints
			var i := mini(int(maxf(t - warmup, 0.0) / seconds * pts.size()), pts.size() - 1)
			if i != stop:
				stop = i
				p.global_position = MapBuilder.v3(pts[i]["pos"]) + Vector3(0, 0.3, 0)
			p.set_look(t * 1.2, -0.05)
		"fight", "blood":
			p.set_look(t * 1.6, -0.12)
			shoot_t -= delta
			if shoot_t <= 0.0:
				shoot_t = 0.25
				for g: Granny in Game.director.nearby_grannies(p.global_position, 14.0):
					g.take_hit("Torso", 60.0, p.forward(), g.global_position + Vector3.UP)
					if case_name == "fight":
						break
				if Game.director.alive_count() < 16:
					var a := randf() * TAU
					Game.director.spawn_granny(p.global_position + Vector3(cos(a), 0.05, sin(a)) * 12.0, _variant(Game.kills))
		"play":
			p.set_look(t * 0.9, -0.08)
			alive = maxi(alive, Game.director.alive_count())
			shoot_t -= delta
			if shoot_t <= 0.0:
				shoot_t = 0.3
				var near: Array = Game.director.nearby_grannies(p.global_position, 18.0)
				if not near.is_empty():
					var g: Granny = near.pick_random()
					g.take_hit(["Torso", "Head", "Leg_L"].pick_random(), 120.0, p.forward(), g.global_position + Vector3.UP)
		"drive":
			_steer()
		"watch":
			if p.duel and "duel" in p.duel:   # бой не должен закончиться посреди замера
				p.duel.duel.hero.hp = 100


## Едет по дороге побега: целится в точку впереди на ней, перед крутым поворотом сбрасывает скорость.
func _steer() -> void:
	var c: GetawayCar = Game.car
	var d: Director = Game.director
	var speed := c.linear_velocity.length()
	var along: float = d._highway_progress(c.global_position).x
	var fwd := (c.forward() * Vector3(1, 0, 1)).normalized()
	var turn := func(ahead: float) -> float:
		var to := (d._highway_point(along + ahead) - c.global_position) * Vector3(1, 0, 1)
		return fwd.signed_angle_to(to.normalized(), Vector3.UP)
	var ang: float = turn.call(7.0 + speed * 0.35)
	for action in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(action)
	if absf(turn.call(35.0)) > 0.45 and speed > 14.0:
		Input.action_press("move_back", 0.6)
	else:
		Input.action_press("move_forward", 0.8 if absf(ang) < 0.5 else 0.45)
	if absf(ang) > 0.04:
		Input.action_press("move_left" if ang > 0.0 else "move_right", clampf(absf(ang) * 2.0, 0.0, 1.0))


func _pct(a: PackedFloat32Array, q: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(s.size() * q), 0, s.size() - 1)]


func _report() -> void:
	set_process(false)
	var sum := 0.0
	for f in frames:
		sum += f
	print("PERF case=%s size=%s frames=%d avg_fps=%.0f p50=%.2f p95=%.2f p99=%.2f max=%.1f ms" % [case_name,
		get_viewport().get_visible_rect().size, frames.size(), frames.size() * 1000.0 / sum, _pct(frames, 0.5),
		_pct(frames, 0.95), _pct(frames, 0.99), _pct(frames, 1.0)])
	print("PERF render_cpu p50=%.2f p99=%.2f | gpu p50=%.2f p95=%.2f p99=%.2f | physics p50=%.2f p99=%.2f | draws=%d prims=%d" % [
		_pct(cpu, 0.5), _pct(cpu, 0.99), _pct(gpu, 0.5), _pct(gpu, 0.95), _pct(gpu, 0.99), _pct(physics, 0.5),
		_pct(physics, 0.99), draws, prims])
	print("PERF gpu=%s window=%s spikes(>16.7ms)=%d alive_max=%d %s" % [RenderingServer.get_video_adapter_name(), get_window().size,
		spikes.size(), alive, " ".join(spikes.slice(0, 25))])
	if not tick_ms.is_empty():
		print("PERF load=%.1f ms ticks=%d tick_ms p50=%.2f p99=%.2f max=%.2f" % [
			load_ms, tick_ms.size(), _pct(tick_ms, 0.5), _pct(tick_ms, 0.99), _pct(tick_ms, 1.0)])
	if get_window().size != size and size != Vector2i.ZERO:
		printerr("Окно %s вместо %s: экран меньше заданного размера" % [get_window().size, size])
		get_tree().quit(1)
		return
	if case_name == "drive":
		var way: float = Game.director._highway_progress(Game.car.global_position).x
		print("PERF drive: %.0f m of the road" % way)
		if way < 8.0 * seconds:
			printerr("Замер не засчитан: машина застряла, проехала %.0f м" % way)
			get_tree().quit(1)
			return
	var version := Engine.get_version_info()
	print("PERF_JSON ", JSON.stringify({"case": case_name, "fps": frames.size() * 1000.0 / sum, "p50": _pct(frames, 0.5),
		"p99": _pct(frames, 0.99), "max": _pct(frames, 1.0), "cpu": _pct(cpu, 0.5), "gpu_ms": _pct(gpu, 0.5),
		"tick": 0.0 if tick_ms.is_empty() else _pct(tick_ms, 0.5), "spikes": spikes.size(), "load": load_ms, "vram": vram,
		"size": "%dx%d" % [get_window().size.x, get_window().size.y], "gpu": RenderingServer.get_video_adapter_name(),
		"engine": "%d.%d.%d" % [version.major, version.minor, version.patch],
		"driver": "%s %s" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_current_rendering_method()]}))
	get_tree().quit()
