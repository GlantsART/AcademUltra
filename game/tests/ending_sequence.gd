extends Node
## Интеграционный тест финала: кнопка → «Нива» → Director._finish(won), одна петля до результата.
## Проверяет отсчёт 3/2/1, детонацию (3 с), эпилог и статистику, надпись, камеру, шейдер взрыва, лес, дороги, снег и route.json.
## Коды: 0 — PASS, 1 — провалы, 2 — лимит времени. Режим обязателен (иначе Director._save_route пишет route.json):
##   godot --headless --fixed-fps 60 --path game res://tests/ending_sequence.tscn -- --escape-win
##   godot --headless --fixed-fps 60 --path game res://tests/ending_sequence.tscn -- --timeout-loss
##   godot --headless --fixed-fps 60 --path game res://tests/ending_sequence.tscn -- --foot-loss
##   godot --headless --fixed-fps 60 --path game res://tests/ending_sequence.tscn -- --foot-win   (победа пешком: во время катсцены игрок заморожен, выстрел не проходит)
##   godot --fixed-fps 60 --path game res://tests/ending_sequence.tscn -- --escape-win --capture-dir=D:/shots/ending
## Снимки (JPG, качество 0.96) делаются только с --capture-dir, через frame_post_draw: тогда без --headless.

const TestExit := preload("res://tests/test_exit.gd")
const Menu := preload("res://scripts/menu.gd")
const MENU_PATH := "res://scenes/menu.tscn"
const MENU_FRAMES := 30       # the press after the victory must show the menu within this many frames
const MAX_WALL_MS := 180000
const TOL := 0.25
const BOOM_AT := 3.0
const BLAST_AT := 7.5
const BAKE_LAST := 450       # последний кадр облака: 7.5 с × 60 fps
const CAPTURE_TIMES := [0.08, 0.32, 0.75, 1.3, 2.2, 3.4, 4.8, 6.3, 7.35]
const RESULT_DELAY := 2.0
const CLOUD_TOP := 1.95
const MIN_TREES := 120000  # всего деревьев в лесу (сейчас ~200k)
const MAX_TREES := 300000
const MIN_SECTOR := 3000   # деревьев за картой в каждом из 4 секторов
const BLAST_PATH := "res://assets/audio/explosion_finale.wav"
const JPG_QUALITY := 0.96
const COUNTDOWN := ["3…", "2…", "1…"]
const EPILOGUE_TIMES := [0.2, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0]  # s after the road appears

var _main: Node3D
var _side: Camera3D
var _p: Player
var _win := true
var _text := ""
var _capture_dir := ""
var _t0 := 0
var _done := false
var _failed := PackedStringArray()
var _route_stamp := 0
var _foot := false
var _foot_win := false
var _frozen_checked := false
var _death := ""


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	_route_stamp = _route_mtime()          # до любых выходов: _finish сравнивает с ним
	var args := OS.get_cmdline_user_args()
	_win = not args.has("--timeout-loss")   # --escape-win: победа; debug_tools реагирует только на ключ "win"
	for a in args:
		if a.begins_with("--capture-dir="):
			_capture_dir = a.substr(14).replace("\\", "/").simplify_path()
	var repo := ProjectSettings.globalize_path("res://").replace("\\", "/").path_join("..").simplify_path().to_lower()
	var cap := _capture_dir.to_lower()
	_foot = args.has("--foot-loss")
	_foot_win = args.has("--foot-win")
	if not (args.has("--escape-win") or args.has("--timeout-loss") or _foot or _foot_win) or (_capture_dir != "" and (not _capture_dir.is_absolute_path() or cap == repo or cap.begins_with(repo + "/"))):
		_failed.append("нужен «-- --escape-win», «--timeout-loss», «--foot-loss» или «--foot-win»; --capture-dir — абсолютный путь вне репозитория")
		_finish(1)
		return
	if _capture_dir != "":
		DirAccess.make_dir_recursive_absolute(_capture_dir)
	_text = Game.TEXT_WIN if _win else Game.TEXT_TIMEOUT
	# the level starts here, not from the menu: the menu's launch redirect is spent for this run
	Menu._launch_level_done = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	_run.call_deferred()


func _process(_delta: float) -> void:
	if not _done and Time.get_ticks_msec() - _t0 > MAX_WALL_MS:
		_failed.append("лимит времени %d мс" % MAX_WALL_MS)
		_finish(2)


func _run() -> void:
	var d := Game.director as Director
	var map := Game.map as MapBuilder
	var car := Game.car as GetawayCar
	_p = Game.player as Player
	_p.died.connect(func(c: String): _death = c)
	d._spawn_t = 1.0e9          # никаких случайных бабок и подкреплений
	d._ambush_done = true
	for i in 3:
		await get_tree().physics_frame
	d._front_cleared = true
	d.skip_intro(map.waypoints.size())                 # без вступления и маршрута: фаза кнопки
	_p.global_position = map.red_button.global_position + Vector3(0, -1.0, 0.8)
	d.on_interact()                                    # кнопка
	var world := (map as AkademMap).world                # старый мир до финала: снег и лес по контуру ещё видны
	_expect(world.is_visible_in_tree() and _vis(world, "GroundOuter", true) and _vis(world, "Treeline", true), "до посадки GroundOuter и Treeline видимы, мир не скрыт")
	d._crowd_spawned = true                            # после нажатия: без толпы
	d._spawn_t = 1.0e9
	if _foot:
		await _foot_loss(d)
		return
	if _foot_win:
		await _foot_win_run(d, map)
		return
	_p.global_position = car.global_position + car.global_basis.x * 2.0
	d.on_interact()                                    # в «Ниву»
	if d.phase != Director.Phase.DRIVE or not car.active:
		_failed.append("не удалось сесть в «Ниву» (фаза %d)" % d.phase)
		_finish(1)
		return
	for i in 2:
		await get_tree().physics_frame
	if _win:
		d._finish(true)                                # Director._finish(true)
	else:
		d.timer_left = 0.5                             # истечёт таймер в машине: Director сам вызовет _finish(false)
	await _loop(map)


## --foot-loss: таймер истекает на ногах → Director._finish(false) без машины → EndingSequence убивает взрывом, без камеры.
func _foot_loss(d: Director) -> void:
	var cam := get_viewport().get_camera_3d()
	d.timer_left = 0.5
	for i in 120:                  # 0.5 с игрового времени ≈ 30 кадров при --fixed-fps 60
		if _p.is_dead:
			break
		await get_tree().process_frame
	var ending := _main.get_node_or_null("Ending") as EndingSequence
	_expect(_p.is_dead and _death == "explosion", "игрок погиб от взрыва: «%s»" % _death)
	_check_blast_sound()
	_check_cue(Audio.get_stream("player_death"), -21.0, -12.0)   # взрыв: 2 - 17 = -15 dB
	_expect(ending != null and ending.cam == null and ending.get_node_or_null("Landscape") == null, "пешком нет камеры и панорамы финала")
	_expect(get_viewport().get_camera_3d() == cam, "камера не сменилась")
	# музыка смерти и надпись выходят через 2.8 с после смерти
	await get_tree().create_timer(3.1).timeout
	_check_cue(Audio.get_stream("music_death"), -12.0, -5.0)   # взрыв: -7 dB
	_expect(String(Game.hud._big.text) == Game.TEXT_TIMEOUT, "надпись смерти: «%s»" % String(Game.hud._big.text))
	# атлас облака грузится в фоне с нажатия кнопки, сам, без load_threaded_get (в тесте до смерти проходят
	# считаные мс реального времени, в игре — десятки секунд); незабранный запрос на выходе Godot считает утечкой.
	# Ждём без кадров: иначе игра успеет сама перезапуститься после экрана смерти.
	var waited := Time.get_ticks_msec()
	while ResourceLoader.load_threaded_get_status(EndingSequence.BAKED_ATLAS) == ResourceLoader.THREAD_LOAD_IN_PROGRESS \
			and Time.get_ticks_msec() - waited < 10000:
		OS.delay_msec(10)
	_expect(ResourceLoader.load_threaded_get_status(EndingSequence.BAKED_ATLAS) == ResourceLoader.THREAD_LOAD_LOADED,
		"атлас облака догрузился в фоне за %d мс" % (Time.get_ticks_msec() - waited))
	_finish(0)


## --foot-win: победа без машины, как debug_tools --win (Director._finish(true) с игроком на ногах).
## Сначала тот же ввод в обычной игре должен менять патроны (иначе проверка заморозки пуста). Затем финал:
## _check_frozen идёт параллельно _loop и не сдвигает её отсчёт времени; _loop проверяет финал как --escape-win.
func _foot_win_run(d: Director, map: MapBuilder) -> void:
	var w := _p.weapons
	await _wait_weapon_ready(w)
	_expect(_p.controls_enabled and not _p.is_dead and d.phase == Director.Phase.ESCAPE_FOOT, "до финала игрок пешком и управляем (фаза %d)" % d.phase)
	var before: int = w.mags[w.current]
	await _press_fire()
	_expect(w.mags[w.current] == before - 1, "контроль в обычной игре: выстрел меняет патроны %d -> %d" % [before, w.mags[w.current]])
	await _wait_weapon_ready(w)                      # кулдаун после контрольного выстрела не должен закрыть проверку ниже
	d._finish(true)                                  # Director._finish(true) без машины, как debug_tools
	_check_frozen(w)                                 # не ждём: идёт параллельно _loop
	await _loop(map)


## Во время катсцены: игрок жив, заморожен, невидим, и выстрел не меняет патроны. Вызывать без await.
func _check_frozen(w: Weapons) -> void:
	var ending := _main.get_node_or_null("Ending") as EndingSequence
	_expect(ending != null and Game.state == Game.State.ENDING, "катсцена идёт: есть EndingSequence, состояние ENDING")
	_expect(Game.intervention == "", "до катсцены не было спасения StuckWatch: «%s»" % Game.intervention)
	_expect(not _p._slide_loop.playing, "во время катсцены нет звука скольжения")
	_expect(not _p.is_dead and not _p.controls_enabled and not _p.visible and _p.process_mode == Node.PROCESS_MODE_DISABLED,
		"во время катсцены игрок жив, controls_enabled=false, visible=false, process_mode=DISABLED: dead=%s controls=%s visible=%s mode=%d" % [_p.is_dead, _p.controls_enabled, _p.visible, _p.process_mode])
	# без этого условия «выстрела нет» ничего не доказывает: оружие должно быть готово к выстрелу
	_expect(w._cooldown <= 0.0 and w._switch_t <= 0.0 and w._reload_t < 0.0, "к моменту катсцены дробовик готов: кулдаун %.2f" % w._cooldown)
	var mag: int = w.mags[w.current]
	await _press_fire()
	_expect(w.mags[w.current] == mag, "во время катсцены выстрела нет: патроны %d -> %d" % [mag, w.mags[w.current]])
	_expect(ending != null and ending.t < EndingSequence.COUNTDOWN, "проверка уложилась в отсчёт: t=%.2f" % (ending.t if ending else -1.0))
	_frozen_checked = true


## Ждём, пока дробовик снова готов (кулдаун, смена, перезарядка), но не дольше 120 физических кадров.
func _wait_weapon_ready(w: Weapons) -> void:
	for i in 120:
		if w._cooldown <= 0.0 and w._switch_t <= 0.0 and w._reload_t < 0.0:
			return
		await get_tree().physics_frame


## Клик «огонь» на 20 физических кадров; Input.action_release идёт сразу после цикла, он ограничен и не может прерваться.
func _press_fire() -> void:
	Input.action_press("fire")
	for i in 20:
		await get_tree().physics_frame
	Input.action_release("fire")


## Одна петля до результата: отсчёт, время по кадрам, кадры назначаются по событиям.
func _loop(map: MapBuilder) -> void:
	var seq: Array = []
	var clock := 0.0
	var boom := -1.0
	var driving := false
	var phone_seen := false
	var vow_seen := false
	var braking := false
	var won_at := -1.0
	var cap_at := -1.0
	var ending: EndingSequence = null
	var cam_start := Vector3.INF
	var pending: Array = []        # [имя кадра, время, вбок]; пусто без --capture-dir
	var mid := -1                  # сколько зданий снесено через 1 с после взрыва
	var epilogue_planned := false
	while not _done:
		await get_tree().process_frame
		if ending == null:
			if Game.state == Game.State.ENDING:
				ending = _main.get_node_or_null("Ending") as EndingSequence
				if ending == null or ending.cam == null:
					break
				cam_start = ending.cam.global_position
			continue
		clock += get_process_delta_time()
		# the epilogue road appears: the car's view forward and turned to the side, during the talk
		if not epilogue_planned and ending.get_node_or_null("EpilogueRoad") != null:
			epilogue_planned = true
			for at: float in EPILOGUE_TIMES:
				_plan(pending, "epi_%04.1fs_fwd" % at, clock + at)
				_plan(pending, "epi_%04.1fs_side" % at, clock + at, true)
		var m := String(Game.hud._msg.text)
		if m != "" and (seq.is_empty() or seq.back() != m):
			seq.append(m)
			if m == "1…":
				_plan(pending, "00_before_detonation", clock)
		if boom < 0.0 and ending._boomed:
			boom = clock
			_check_blast_sound()   # сразу после _boom
			for i in CAPTURE_TIMES.size():
				_plan(pending, "%02d_detonation_plus_%.2fs" % [i + 1, CAPTURE_TIMES[i]], clock + CAPTURE_TIMES[i])
		if mid < 0 and boom >= 0.0 and clock - boom >= 1.0:
			mid = ending.destroyed_count
		if _win and ending.car.active and ending.car.cam.current:
			if not driving:
				_expect(Game.state == Game.State.ENDING and Game.hud._big.text.is_empty(), "статистика скрыта до финала")
				Input.action_press("move_back")
				driving = true
			if ending.car.linear_velocity.length() < 12.0:
				braking = true
				Input.action_release("move_back")
			phone_seen = phone_seen or Game.hud._phone_text.text.contains("НГТУ")
			vow_seen = vow_seen or Game.hud.subtitle_text().contains("отомщу")
		if won_at < 0.0 and Game.state == Game.State.WON:
			won_at = clock
		if cap_at < 0.0 and String(Game.hud._big.text) == _text:
			cap_at = clock
			_plan(pending, "99_result", clock + RESULT_DELAY)
		while not pending.is_empty() and clock >= float((pending[0] as Array)[1]):
			var shot: Array = pending.pop_front()
			var side := bool(shot[2])   # only the sideways shots leave the car's own camera
			if side:
				_use_side(ending, true)
			await RenderingServer.frame_post_draw
			_save_shot(String(shot[0]))
			if side:
				_use_side(ending, false)
		if (clock > 60.0 or (won_at > 0 and clock > won_at + 4.0)) and pending.is_empty():
			break
	if _done:
		return
	if ending == null or ending.cam == null:
		_failed.append("финал не начался или у него нет камеры")
		_finish(1)
		return
	var cam := ending.cam
	var endings := 0
	for n in _main.find_children("*", "Node", true, false):
		if n is EndingSequence:
			endings += 1   # включая автопереименованные Godot'ом (Ending2 и т.п.)
	_expect(endings == 1, "ровно один EndingSequence в сцене: %d" % endings)
	_expect(seq == COUNTDOWN, "отсчёт 3/2/1: %s" % str(seq))
	_expect(absf(boom - BOOM_AT) <= TOL, "детонация через 3 с после старта: %.3f" % boom)
	if _win:
		Input.action_release("move_back")
		_expect(driving and braking and absf(ending.car.global_position.y - AkademTerrain.at(ending.car.global_position)) < 1.0, "машина на трассе, тормоза работают")
		_expect(phone_seen and vow_seen and won_at > boom + BLAST_AT + 25, "звонок и обещание мести до статистики")
		_expect(Game.hud._small.text.contains("Смертей:") and cap_at >= won_at, "статистика после затемнения")
		_expect(Game.hud._small.text.contains("выйти в главное меню"), "надпись после победы ведёт в главное меню: «%s»" % Game.hud._small.text)
	else:
		_expect(absf(won_at - boom - BLAST_AT) <= TOL, "поражение после взрыва")
	_expect(cap_at >= boom + BLAST_AT - TOL, "надпись «%s» не раньше результата" % _text)
	_expect(mid > 0 and mid < map.buildings.size(), "через 1 с после взрыва рушатся не все и не ноль: %d из %d" % [mid, map.buildings.size()])
	_expect(ending.destroyed_count == map.buildings.size(), "к результату разрушены все здания: %d из %d" % [ending.destroyed_count, map.buildings.size()])
	_expect(ending.won == _win and ending.map == map and not _p.is_dead, "исход, режим и жизнь игрока согласованы")
	_expect(get_viewport().get_camera_3d() == (ending.car.cam if _win else cam), "камера финала текущая")
	_expect(cam.global_position.distance_to(cam_start) > 1.0, "камера сменила позицию за финал")
	# в финале в кадре основание (эпицентр на земле) и вершина облака
	_expect(cam.is_position_in_frustum(ending.center), "камера видит основание облака (эпицентр)")
	_expect(cam.is_position_in_frustum(ending.center + Vector3.UP * ending.radius * CLOUD_TOP), "камера видит вершину облака")
	# реальные параметры материала к концу: plume.x — высота ядра, plume.y — радиус, wave — фронт
	_expect(ending.blast is ShaderMaterial, "взрыв рисуется ShaderMaterial")
	var plume: Vector3 = ending.blast.get_shader_parameter("plume")
	var wave := float(ending.blast.get_shader_parameter("wave"))
	_expect(plume.x > 1.2 and plume.y > 0.75, "plume в конце: высота %.2f, радиус %.2f" % [plume.x, plume.y])
	_expect(wave > 4.0, "wave в конце: %.2f" % wave)
	_check_bake_frames(ending)
	# лес, снег и дороги — узлы под Landscape (AkademMap — единственная карта, её панорама всегда строится)
	var land := ending.get_node_or_null("Landscape")
	var forest := ending.find_children("EndingForest_*", "MultiMeshInstance3D", true, false)
	_expect(land != null and not forest.is_empty() and forest[0].get_parent() == land, "лес — MultiMeshInstance3D в узле Landscape")
	# один проход по чанкам: всего, сектора за картой, средняя зона 1650–2300 м
	var trees := 0
	var ring := 0
	var sectors := {"E": 0, "W": 0, "N": 0, "S": 0}
	for f in forest:
		var mmi := f as MultiMeshInstance3D
		var c := mmi.position
		var cnt := mmi.multimesh.instance_count
		trees += cnt
		var r := Vector2(c.x, c.z).length()
		if r >= 1650.0 and r <= 2300.0:
			ring += cnt
		if r > 3000.0:
			var key := ("E" if c.x > 0.0 else "W") if absf(c.x) >= absf(c.z) else ("S" if c.z > 0.0 else "N")
			sectors[key] += cnt
	_expect(trees >= MIN_TREES and trees <= MAX_TREES, "экземпляров деревьев всего %d (нужно %d…%d)" % [trees, MIN_TREES, MAX_TREES])
	for k in sectors:
		_expect(sectors[k] >= MIN_SECTOR, "лес за картой, сектор %s: %d деревьев (нужно ≥ %d)" % [k, sectors[k], MIN_SECTOR])
	_expect(ring >= 35000, "средняя зона 1650–2300 м от начала: %d деревьев (нужно ≥ 35000)" % ring)
	_expect(_has_geometry(ending, "EndingSnow"), "MeshInstance3D EndingSnow с непустой геометрией")
	_expect(_has_geometry(ending, "EndingRoads"), "MeshInstance3D EndingRoads с непустой геометрией")
	# после леса: старый снег и горизонт скрыты; новые деревья и TreeFar_* — один ShaderMaterial с тем же wave, что у взрыва
	var world := (map as AkademMap).world
	var tree_mat = (forest[0] as GeometryInstance3D).material_override if not forest.is_empty() else null
	var far := world.find_child("TreeFar_*", true, false) as MultiMeshInstance3D
	var far_mat = far.material_override if far else null
	_expect(_vis(world, "GroundOuter", false) and _vis(world, "Treeline", false), "после леса GroundOuter и Treeline скрыты")
	_expect(tree_mat is ShaderMaterial and tree_mat == ending._trees and far_mat == tree_mat, "новые деревья и TreeFar_* несут один ShaderMaterial леса")
	_expect(tree_mat is ShaderMaterial and is_equal_approx(float(tree_mat.get_shader_parameter("wave")), wave), "wave леса совпадает с wave взрыва")
	for tex in ["turbulence", "billows"]:
		var tx := ending.blast.get_shader_parameter(tex) as ImageTexture3D
		_expect(tx != null and tx.get_depth() > 0, "взрыв получил 3D-текстуру %s с глубиной" % tex)
	_expect(land != null and land.find_children("*", "CollisionObject3D", true, false).is_empty(), "под Landscape нет CollisionObject3D")
	if _win:
		await _press_to_menu()   # the test ends in MenuWatch
		return
	_finish(0)


func _plan(pending: Array, shot_name: String, at: float, side := false) -> void:
	if _capture_dir != "":
		pending.append([shot_name, at, side])


## Shots from the car: its own camera, or the same camera turned a quarter to the side (only for that frame).
func _use_side(ending: EndingSequence, on: bool) -> void:
	if not on:
		ending.car.cam.make_current()
		return
	if _side == null:
		_side = Camera3D.new()
		_side.near = ending.car.cam.near
		_side.far = ending.car.cam.far
		_side.fov = ending.car.cam.fov
		ending.car.cam.add_child(_side)
		_side.transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
	_side.make_current()


func _has_geometry(root: Node, node_name: String) -> bool:
	for mi in root.find_children(node_name, "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		if mesh and mesh.get_surface_count() > 0 and mesh.get_aabb().size != Vector3.ZERO:
			return true
	return false


## Узел мира по имени: visible == want; false, если узла нет (owned = false: узлы созданы кодом).
func _vis(root: Node, node_name: String, want: bool) -> bool:
	var n := root.find_child(node_name, true, false) as Node3D
	return n != null and n.visible == want


## Проверяем реальный последний кадр до вызовов _bake_blend, затем дробные моменты по всей сцене.
func _check_bake_frames(ending: EndingSequence) -> void:
	var mat := ending.blast
	var atlas := mat.get_shader_parameter("bake_atlas") as TextureLayered
	var poses := mat.get_shader_parameter("bake_poses") as ImageTexture
	if mat.get_shader_parameter("use_baked") != true or atlas == null or poses == null:
		_expect(false, "облако должно использовать запечённый атлас")
		return
	_expect(poses.get_width() == BAKE_LAST + 1, "в атласе есть все 451 кадр облака")
	_expect(mat.get_shader_parameter("bake_frames") == Vector2i(BAKE_LAST, BAKE_LAST)
		and mat.get_shader_parameter("bake_mix") == 0.0, "в конце показан последний кадр без смешивания")
	var cases := [
		[1.0 / 120.0, Vector2i(0, 1), 0.5],
		[3.0 + 0.25 / 60.0, Vector2i(180, 181), 0.25],
		[6.0 + 0.5 / 60.0, Vector2i(360, 361), 0.5],
	]
	for c in cases:
		ending._bake_blend(c[0])
		var frames: Variant = mat.get_shader_parameter("bake_frames")
		var mix: Variant = mat.get_shader_parameter("bake_mix")
		_expect(frames == c[1] and mix is float and is_equal_approx(mix, c[2]),
			"при %.4f с нужны кадры %s с долей %.2f" % [c[0], c[1], c[2]])
	ending._bake_blend(BLAST_AT)


## Звук взрыва: WAV грузится независимо от Audio, затем проверяется назначение.
func _check_blast_sound() -> void:
	var want := load(BLAST_PATH) as AudioStreamWAV
	if want == null:
		_expect(false, "нет файла %s: звук взрыва не проверен" % BLAST_PATH)
		return
	_expect(want.stereo and want.format == AudioStreamWAV.FORMAT_16_BITS, "WAV взрыва: стерео, PCM16")
	_expect(absf(want.get_length() - BLAST_AT) <= 0.05 and want.loop_mode == AudioStreamWAV.LOOP_DISABLED, "WAV взрыва: длина 7.5 с ± 0.05, без петли")
	_check_cue(want, -9.0, 0.0)


## Проверяем назначенный звук, а не воспроизведение: в ускоренном тесте микшер работает по своим часам.
func _check_cue(stream: AudioStream, min_db: float, max_db: float) -> void:
	if stream == null:
		_expect(false, "не удалось загрузить звук")
		return
	var label := stream.resource_path
	var matches := 0
	for p: AudioStreamPlayer in Audio._pool2d:
		if p.stream != stream:
			continue
		matches += 1
		_expect(p.pitch_scale == 1.0, "%s: pitch %.3f, нужен 1" % [label, p.pitch_scale])
		_expect(p.volume_db >= min_db and p.volume_db <= max_db, "%s: громкость %.1f dB вне [%.1f, %.1f]" % [label, p.volume_db, min_db, max_db])
	_expect(matches == 1, "%s: найдено проигрывателей: %d, нужен один" % [label, matches])


func _save_shot(shot_name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_failed.append("нет изображения для кадра " + shot_name)   # с --capture-dir недоступный кадр — ошибка
	elif img.save_jpg(_capture_dir.path_join(shot_name + ".jpg"), JPG_QUALITY) != OK:
		_failed.append("не записан кадр " + shot_name)


func _expect(ok: bool, msg: String) -> void:
	if not ok:
		_failed.append(msg)


func _route_mtime() -> int:
	return FileAccess.get_modified_time(Game.SAVE) if FileAccess.file_exists(Game.SAVE) else -1


func _finish(code: int) -> void:
	if _done:
		return
	_done = true
	Input.action_release("fire")   # на случай незавершённого клика
	if _foot_win and not _frozen_checked:
		_failed.append("проверка заморозки во время катсцены не завершилась")
	# route.json не должен меняться: режим задан аргументами, поэтому Director._save_route молчит
	if _route_mtime() != _route_stamp:
		_failed.append("user://route.json изменён тестом")
	var rc := code if code == 2 else (1 if not _failed.is_empty() else 0)
	print("RESULT: %s%s" % ["PASS" if rc == 0 else "TIMEOUT" if rc == 2 else "FAIL", "" if _failed.is_empty() else ": " + ", ".join(_failed)])
	TestExit.quit(get_tree(), rc, _p)


## After the victory a press (allowed after 2.5 s) must open the main menu, not the level again.
## The press replaces this test's scene and frees it, so MenuWatch under the root reports the result.
func _press_to_menu() -> void:
	_done = true
	if _foot_win and not _frozen_checked:
		_failed.append("проверка заморозки во время катсцены не завершилась")
	var waited := 0
	while Game.hud._end_wait < 2.6 and waited < 900:   # the victory screen takes a press only after 2.5 s
		waited += 1
		await get_tree().process_frame
	if Game.hud._end_wait < 2.6:
		_failed.append("экран победы не принимает нажатие: ожидание %.2f с" % Game.hud._end_wait)
	# created only now: MenuWatch counts frames from the press
	var watch := MenuWatch.new()
	watch.failed = _failed
	watch.route_stamp = _route_stamp
	get_tree().root.add_child(watch)
	Input.action_press("fire")
	await get_tree().process_frame
	Input.action_release("fire")


## Lives under the root, so it survives the scene change. Checks the menu the press opens: the scene,
## no level left behind, a visible cursor, the menu theme, time scale 1 and an untouched route.json.
class MenuWatch extends Node:
	var failed := PackedStringArray()
	var route_stamp := 0
	var frames := 0
	var seen := -1  # frame on which the menu appeared
	var done := false

	func _process(_delta: float) -> void:
		if done:
			return
		frames += 1
		var scene := get_tree().current_scene
		var path := scene.scene_file_path if scene else ""
		if path == MENU_PATH:
			if seen < 0:
				seen = frames
				_check_menu()
			elif frames - seen >= 10:   # no redirect to a level a few frames later
				_report()
		elif seen >= 0:
			failed.append("после меню сцена сменилась на «%s»" % path)
			_report()
		elif frames > MENU_FRAMES:
			failed.append("нажатие после победы не открыло menu.tscn за %d кадров: сцена «%s»" % [MENU_FRAMES, path])
			_report()

	func _check_menu() -> void:
		var route := FileAccess.get_modified_time(Game.SAVE) if FileAccess.file_exists(Game.SAVE) else -1
		if Game.state != Game.State.INTRO or Game.main != null or Game.hud != null:
			failed.append("в меню осталось состояние уровня: state %d" % Game.state)
		if get_tree().paused or Engine.time_scale != 1.0:
			failed.append("в меню пауза или time_scale %.2f" % Engine.time_scale)
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			failed.append("в меню курсор не виден")
		if not (Audio._music.playing and Audio._music_track == "menu_theme"):
			failed.append("в меню не играет музыка меню: «%s»" % Audio._music_track)
		if not Audio._loops.is_empty():
			failed.append("в меню остались циклы звука: %s" % str(Audio._loops.keys()))
		if route != route_stamp:
			failed.append("user://route.json изменён тестом")

	func _report() -> void:
		done = true
		print("RESULT: %s%s" % ["PASS" if failed.is_empty() else "FAIL", "" if failed.is_empty() else ": " + ", ".join(failed)])
		TestExit.quit(get_tree(), 0 if failed.is_empty() else 1, null)
