class_name Director
extends Node
## Story flow: phone call -> route through the district (arenas) -> red button in "Ярче!" ->
## run to the car -> drive out along the highway before the timer ends -> ending.

enum Phase { INTRO, ROUTE, BUTTON, ESCAPE_FOOT, DRIVE, ENDED }

const ESCAPE_TIME := 120.0
const FOREST_WARN := 2.0
const FOREST_DEATH := 6.5
const FOREST_AMBUSH_BACK := 1.3    # she appears this far behind his back
const FOREST_AMBUSH_DELAY := 0.2   # and kills him this soon
const OBJECTIVE_CLEAR := "Зачистить точку от бабок"
# grannies' meeting (a route point with "meeting": N): N grannies stand in a circle and talk
const MEETING_RADIUS := 3.6
const MEETING_NOTICE := 18.0     # they notice him this close
const MEETING_SHOT_DIST := 130.0 # a shot fired in sight of the meeting from this close starts the fight
const ARENA_ADOPT_DIST := 70.0   # grannies this close join an arena when it starts, the rest vanish
const FAIR_DIST := 34.0          # on a level with fair spawns nobody appears behind him closer than this
const DESPAWN_DIST := 80.0       # stray grannies this far and out of sight quietly vanish
const Raid := preload("res://scripts/yarche_raid.gd")
const STORE_APPROACH_RADIUS := 55.0   # the store's dialogue starts this close
const MISSION_REACH := 55.0           # closer than this to a route point, its fixed checkpoint takes over
const STORE_CAPTURE_RADIUS := 5.0
const STORE_DEFENSE_RADIUS := 2.5
const AVENUE_GROUPS := [4, 3, 5, 3]
const AVENUE_FIRST_DISTANCE := 22.0
const AVENUE_GROUP_DISTANCE := 24.0
const AVENUE_DEPTH := Vector2(28.0, 52.0)   # they come from behind the houses this far up the road
const AVENUE_WAY := 0.75         # her run out onto his way, at most this share of its distance from him
const CROWD_SIZE := 12           # waiting outside when the player leaves the store
const TRICKLE_R := 60.0         # those left behind on the way to the store count as the crowd at the car within this
const CROWD_MORE := 4            # reinforcements stop at CROWD_SIZE + this
# the drive out: groups come out on the road ahead of the car, to be run over
const DRIVE_FIRST := 60.0        # the first group, metres along the road
const DRIVE_GAP := 30.0          # between groups
const DRIVE_AHEAD := 80.0        # a group appears once the car is this close to its place
const DRIVE_GROUP := Vector2i(3, 5)
const DRIVE_HALF_WIDTH := 2.5    # spread across the road
const DRIVE_BEHIND := 45.0       # left this far behind the car, a granny is gone
const MARK_PASSED := 8.0         # a mark of the drive goes this far past its corner
const MARK_ARROW_HEIGHT := 3.0   # over the roof of the Niva
const MARK_SCALE := 1.5          # a mark of the drive is wider, its arrow is read at speed
# the ride along улица Ильича (route points with "ride"): grannies wait by the road ahead and pounce
const RIDE_CAP := 6              # alive at once
const RIDE_WAVE := Vector2(2.3, 3.6)   # seconds between them: every one reaches him unless he dodges
const RIDE_AHEAD := Vector2(38.0, 62.0)   # ahead of him at ~16 m/s: 2.5-4 s to reach them
const RIDE_SIDE := Vector2(7.0, 16.0)     # off his line: they come at him from the side
const RIDE_LEASH := 45.0
const RIDE_BEHIND := 28.0           # a granny this far behind him on the scooter is gone (room for new ones ahead)
const SCOOTER_R := 2.3           # E gets on from this close
const SCOOTER_FETCH := 45.0      # left further than this (and out of sight), it is brought to him
# new kinds in the arenas: route point id -> its kinds in turn; most of each kind alive at once
const VARIANT_PLACES := {
	"tsvetnoy_stop": [GrannyKind.BASIN],
	"tsvetnoy": [GrannyKind.JAR, GrannyKind.BASIN],
	"ngu_new": [GrannyKind.BASIN, GrannyKind.JAR],
	"dorm4": [GrannyKind.MOON, GrannyKind.BASIN],
	"comein": [GrannyKind.BASIN, GrannyKind.MOON],
	"yarche": [GrannyKind.ELDER, GrannyKind.MOON, GrannyKind.BASIN, GrannyKind.JAR],
}
const VARIANT_EVERY := {"tsvetnoy_stop": 4, "tsvetnoy": 4}   # one arena granny in so many is a new kind; elsewhere one in 5
const VARIANT_STREET := 8        # between the fights one in so many, of the kinds he has already met
const VARIANT_LIMIT := {GrannyKind.ELDER: 1, GrannyKind.JAR: 2, GrannyKind.MOON: 3, GrannyKind.BASIN: 3}

var map: MapBuilder
var player: Player
var car: GetawayCar
var phase := Phase.INTRO
var grannies: Array = []
# Corpses remain in grannies until they sink. Only live targets need a neighbourhood.
const CROWD_CELL := 4.0
var _living: Array[Granny] = []
var _cells: Dictionary[Vector2i, Array] = {}
var _spawn_order := 0
var wp_index := 0
var _mission_reached := false
var arena_active := false
var arena_kills := 0
var arena_target := 0
var arena_center := Vector3.ZERO
var arena_budget := 0           # arena grannies still to spawn
# a story stage may tune its arena (start_arena): 0 / empty = the usual
var arena_cap := 0              # alive at once
var arena_pack := Vector2i(2, 4)
var arena_wave := Vector2(1.8, 3.2)
var arena_first := 5            # the pack that comes at once when the arena starts
var arena_hurry := 2            # this few alive or fewer: the next pack comes soon
var arena_hold := 0.0           # seconds before the packs start coming (INF: until the stage says so)
var arena_spawner := Callable() # (angle: float) -> bool: puts one granny of the arena on that side
var mission: Node = null        # MissionAltar / MissionDorm / MissionBar while the route point is a story stage
var scooter: Scooter = null     # the yellow scooter, once the bar stage has given it to him
var _arena_wave_t := 0.0
var _front_stage := false       # the running arena is the one in front of the store
var raid: Raid
var _store_seen := false
var _front_cleared := false
var _crowd_spawned := false
var _despawn_t := 1.0
var timer_left := ESCAPE_TIME
var elapsed := 0.0          # time since the call ended
var _spawn_t := 3.0
var _avenue_anchor := Vector3.ZERO
var _avenue_distance := AVENUE_FIRST_DISTANCE
var _avenue_group := 0
var _avenue_group_start := 0
var _avenue_heading := Vector3.ZERO
var _avenue_next_side := -1.0
var _avenue_retry := 0.0
var _outside_t := 0.0
var _ambush_done := false
var _marker: MeshInstance3D
var _arrow: MeshInstance3D       # inside the marker during the drive: which way to turn
var _drive_marks: Array = []     # the turns still ahead: {"point", "dir", "until" (metres along the road)}
var _drive_next := DRIVE_FIRST
var _intro_lines: Array = []
var _intro_i := -1
var _intro_t := 0.0
var _intro_sound := "phone_ring"
var _beep_t := 0.0
var _mutter: AudioStreamPlayer
var _spot_used := {}        # bench spot index -> msec when grannies were last seated there
var _meeting: Array = []    # grannies of the meeting at the current route point, until the fight starts
var _hunters: Array = []    # [x, z] of those who chased him at the last checkpoint, until they are put back
var _meeting_wp := -1       # route point whose meeting has been placed
var _meeting_shot := false  # he fired in sight of the meeting
var _ride_t := 2.0
var _variant_wp := -1        # the route point the count of new kinds below is for
var _variant_n := 0          # its arena grannies asked for so far: one in VARIANT_EVERY, the second first, is a new kind
var _variant_turn := 0       # the next kind of that point to try
var _street_n := 0           # the same for the grannies in the streets
var order: Order67          # the locked-in stage in SUNC, when he walks in there between the fights


func setup(m: MapBuilder, p: Player, c: GetawayCar) -> void:
	map = m
	player = p
	car = c


func _record_death(cause: String) -> void:
	Game.deaths += 1
	Achievements.died(cause)
	if not Game.respawn.is_empty():
		Game.respawn["deaths"] = Game.deaths
		_write_route()   # he may leave for the menu from the death screen
	if phase == Phase.INTRO:
		Audio.stop_sound(_intro_sound)


func _ready() -> void:
	player.died.connect(_record_death)
	_marker = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.9
	cm.height = 80.0
	cm.radial_segments = 12
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.albedo_color = Color(1.0, 0.8, 0.15, 0.35)
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = mm
	_marker.mesh = cm
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.visible = false
	add_child(_marker)
	_arrow = _make_arrow()
	add_child(_arrow)
	Audio.start_loop("wind_loop", -20.0)
	_mutter = Audio.start_loop("granny_mutter_loop", -80.0)
	if map is AkademMap and map.world.sunc:
		order = Order67.new()
		order.setup(self, map.world.sunc)
		add_child(order)
	_load_intro()
	var saved := {}
	if Game.continuing:
		saved = Game.checkpoint() if Game.respawn.is_empty() else Game.respawn
	Game.continuing = false
	var died := saved == Game.respawn   # not "Continue" from the menu
	if not Game.has_checkpoints():
		Game.respawn = {}   # a developer's mission start is forgotten here: a death starts the game again
	if saved.is_empty() or saved.wp > map.waypoints.size():
		_start_intro()
	else:
		player.global_position = Vector3(saved.x,saved.y,saved.z)
		player.set_look(saved.yaw)
		player.controls_enabled = true
		Game.deaths = int(saved.get("deaths", 0))
		Game.spared = int(saved.get("spared", -1 if Game.dev == null else 0))
		Game.kills = int(saved.kills)
		Game.kills_changed.emit(Game.kills)
		Game.play_time = saved.time
		_front_cleared = saved.front
		_hunters = saved.get("hunters", []).duplicate()
		_mission_reached = saved.get("reached", false) == true
		if order and saved.get("order", false) == true:
			order.skip()
		if died and (saved.has("rage") or saved.has("escape")):
			_come_back(saved)
		else:
			_end_intro(int(saved.wp), saved.get("riding", false) == true)


## Resume the two late-game sequences that have their own restart points.
func _come_back(saved: Dictionary) -> void:
	var wp := int(saved.wp)
	set_process(false)
	for i in 2:   # the new map has to be in the physics space before a free spot can be looked for
		await get_tree().physics_frame
	set_process(true)
	if saved.has("rage"):
		StoryStart.rage(self)
		return
	StoryStart.at_escape(self)
	_end_intro(wp)
	_press_button()


# ------------------------------------------------------------------ intro phone call

func _load_intro() -> void:
	var path := "res://data/agent_lines.json"
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Array:
			_intro_lines = d
	if _intro_lines.is_empty():
		_intro_lines = [{"file": "", "text": "Антон, прорвись к «Ярче!», нажми красную кнопку и уезжай из города.", "duration": 5.0}]


func _start_intro() -> void:
	phase = Phase.INTRO
	Game.set_state(Game.State.INTRO)
	player.controls_enabled = true
	_intro_i = -1
	_intro_t = 0.0
	Game.hud.show_phone_ringing()
	if Game.loading:
		await Game.loading.tree_exited
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
	if phase == Phase.INTRO and _intro_i == -1:
		Audio.play("phone_ring", -2.0, 0.0)


func _process_intro(delta: float) -> void:
	_intro_t += delta
	if _intro_i == -1:
		if _intro_t > 3.2 or Input.is_action_just_pressed("interact"):
			Audio.play("phone_pickup", -4.0, 0.0)
			_next_line()
		return
	if Input.is_action_just_pressed("skip"):
		skip_intro()
		return
	var line: Dictionary = _intro_lines[_intro_i]
	if _intro_t > float(line.get("duration", 4.0)) + float(line.get("pause", 0.35)):
		_next_line()


func _next_line() -> void:
	_intro_i += 1
	_intro_t = 0.0
	if _intro_i >= _intro_lines.size():
		_end_intro()
		return
	var line: Dictionary = _intro_lines[_intro_i]
	var f := String(line.get("file", ""))
	if f != "":
		var snd := f.trim_prefix("res://assets/audio/").trim_suffix(".wav")
		Audio.play(snd, 0.0, 0.0)
		_intro_sound = snd
	Game.hud.show_phone_line(String(line.get("text", "")), String(line.get("speaker", "СПЕЦАГЕНТ")))


## Ends the phone call at once (skip key, debug launch); stop_all kills the ambient loops, so they restart.
func skip_intro(start_index := 0) -> void:
	Audio.stop_all()
	Audio.start_loop("wind_loop", -20.0)
	_mutter = Audio.start_loop("granny_mutter_loop", -80.0)
	_end_intro(start_index)


func _end_intro(start_index := 0, resume_ride := false) -> void:
	Audio.play("phone_hangup", -6.0, 0.0)
	Game.hud.hide_phone()
	phase = Phase.ROUTE
	Game.set_state(Game.State.PLAY)
	Audio.play_music("music_combat_loop", true, -11.0)
	wp_index = start_index
	if resume_ride and _is_ride_wp() and map.mission_props.has("bar"):
		scooter = map.mission_props["bar"]["scooter"]
		# ride() moves the rider 5 cm above the deck. Undo that offset on every retry.
		scooter.follow(player.global_position - Vector3.UP * 0.05, player.rotation.y, 0.0, 0.0, 0.0)
		player.ride(scooter)
	_show_waypoint()


# ------------------------------------------------------------------ main loop

# The player and car move before the director, the crowd after it. Dispatch searches
# now so they can run alongside each other and the earlier enemies' movement.
func _physics_process(delta: float) -> void:
	if map.is_nav_ready and phase != Phase.ENDED:
		for g in _living:
			if g.state == Granny.S.CHASE and g._repath_t <= delta and g._flank_t > delta:
				g.prepare_path()


# Only pristine models are kept off-tree. Never recycle a character with missing
# limbs, hitboxes or external references. Refill at most one slot per frame.
var _models := [[], [], [], [], [], [], []]
@onready var _model_limits := _model_stock_limits()


func _model_stock_limits() -> Array[int]:
	var limits: Array[int] = [6, 6, 6]
	for variant in range(GrannyKind.JAR, GrannyKind.BASIN + 1):
		limits.append(3 if Models.exists("granny_%d" % variant) else 0)
	return limits


func _prepare_model() -> void:
	for i in _models.size():
		if _models[i].size() < _model_limits[i]:
			_models[i].append(Granny.prepare_rig(i + 1))
			break


func _exit_tree() -> void:
	for bucket in _models:
		for rig: Granny.Rig in bucket:
			rig.dispose()
		bucket.clear()


func _process(delta: float) -> void:
	if player == null or Game.hud == null or Game.director != self:
		return   # scene is being reloaded
	if player.is_dead:
		Game.hud.set_arrow(false, 0.0, 0.0)
		return
	_prepare_model()
	if phase == Phase.INTRO:
		_process_intro(delta)
		_forest_check(delta)
		return
	if phase == Phase.ENDED:
		return
	elapsed += delta
	_update_mutter()

	match phase:
		Phase.ROUTE:
			if order and order.tick(delta):
				return   # locked in SUNC: the route, its arrow and its grannies wait
			if mission:
				mission.tick(delta)
			if _front_stage:
				raid.tick(delta)
			elif arena_active:
				_arena_spawn(delta)
			elif _is_store_wp() and not _front_cleared:
				if raid.guards_alerted:
					raid.tick(delta)
				else:
					_avenue_spawn(delta)
			elif player.vehicle and mission == null and _is_ride_wp():
				_ride_spawn(delta)
				_despawn_strays(delta)
			elif mission == null or mission.wants_ambient():
				_ambient_spawn(delta)
				_despawn_strays(delta)
			_route_logic()
			_forest_check(delta)
		Phase.BUTTON:
			# the store is quiet: nobody spawns until the button is pressed and he is back outside
			if not _hunters.is_empty() and map.is_nav_ready:
				_return_hunters()
			var near := _at_button()
			var prompt := raid.prompt() if raid else ""
			Game.hud.set_prompt("[{interact}] Нажать красную кнопку" if near else prompt)
			_forest_check(delta)
		Phase.ESCAPE_FOOT, Phase.DRIVE:
			_escape_logic(delta)
			if phase == Phase.ESCAPE_FOOT:
				_forest_check(delta)
	_update_hud_arrow()


func _update_mutter() -> void:
	if _mutter:
		# the hundreds standing in SUNC's other classrooms are not heard
		var alive := order.awake if order and order.is_running() else alive_count()
		_mutter.volume_db = lerpf(_mutter.volume_db, -40.0 + clampf(alive / 30.0, 0.0, 1.0) * 26.0 if alive > 0 else -80.0, 0.02)


func _route_logic() -> void:
	if wp_index >= map.waypoints.size():
		return
	var wp: Dictionary = map.waypoints[wp_index]
	if not _mission_reached and _flat_dist(player.global_position, _mission_point()) < MISSION_REACH:
		reach_mission()
	if arena_active:
		# no granny counter: the point is clear when every one of them is dead
		if arena_budget <= 0 and _arena_alive_count() == 0:
			arena_active = false
			_reset_arena_tuning()
			Audio.play("hint", -2.0, 0.0)
			if mission:
				mission.arena_cleared()
			elif _front_stage:
				_front_stage = false
				_front_cleared = true
				Achievements.unlock(&"store")
				Game.hud.set_prompt("")
				# He may already be inside, even standing at the button.
				_advance()
			else:
				Game.hud.flash_message("Точка зачищена!")
				_advance()
		return
	if mission:
		return   # the story stage runs the point itself
	if _is_store_wp() and not _front_cleared:
		if not _store_seen and _flat_dist(player.global_position, map.yarche_door) < STORE_APPROACH_RADIUS:
			_store_seen = true
			Dialogue.play(self, ["store_seen"])
		if raid.alive_count() == 0:
			var door_distance := _flat_dist(player.global_position, map.yarche_door)
			if door_distance > STORE_DEFENSE_RADIUS:
				if not _marker.visible:
					_marker.global_position = map.yarche_door + Vector3.UP * 40.0
					_marker.show()
					Game.hud.set_objective("Подойдите ко входу в «Ярче!»")
				Game.hud.set_objective_sub("%d м" % int(door_distance))
				return
			player.fury = 0.0
			Game.hud.end_rage()
			_start_arena(_front_point(), raid.total, true)
			Game.hud.set_objective("Защитите «Ярче!»")
			Game.hud.set_objective_sub("Спецоружие на кассе слева от входа")
		elif not raid.guards_alerted:
			var distance := _flat_dist(player.global_position, store_capture_point())
			if distance < STORE_CAPTURE_RADIUS or raid.guard_near(player.global_position):
				alert_store_guards()
			else:
				Game.hud.set_objective_sub("%d м" % int(distance))
		return
	if bool(wp.get("ride", false)):
		_ride_prompt()
	var pos := MapBuilder.v3(wp["pos"])
	var radius := float(wp.get("radius", 12.0))
	var d := Vector2(player.global_position.x - pos.x, player.global_position.z - pos.z).length()
	Game.hud.set_objective_sub("%d м" % int(d))
	var k := int(wp.get("arena_kills", 0))
	var meet := int(wp.get("meeting", 0))
	if meet > 0:
		if _meeting_wp != wp_index:
			_spawn_meeting(pos, Game.crowd(meet))
		if _meeting_alarmed(pos, d):
			_start_meeting_fight(pos, k)
			return
	if d < radius:
		if wp.get("id") == "dom_uchenyh":
			start_duel()
			return
		if k > 0:
			if player.vehicle:
				player.dismount()   # he jumps off to fight
				Game.hud.set_prompt("")
			_start_arena(pos, k, false)
			_show_clear_objective()
			Game.hud.flash_message("ЗАСАДА!")
		else:
			_advance()


func start_duel(skip_intro_lines := false) -> void:
	if mission:
		return
	reach_mission()
	_marker.visible = false
	for g in grannies:
		if is_instance_valid(g):
			Achievements.let_go(g)
			g.set_physics_process(false)
			g.queue_free()
	if not Game.respawn.is_empty():
		Game.respawn["spared"] = Game.spared   # they do not come back after a death
	player.dismount()
	var wp: Dictionary = map.waypoints[wp_index]
	var center := MapBuilder.v3(wp.pos)
	var toward := center.direction_to(MapBuilder.v3(wp.door))
	if scooter:
		scooter.global_position = center - toward * 8.0
	scooter = null
	mission = preload("res://scripts/mission_duel.gd").new()
	add_child(mission)
	mission.begin(self, center, toward, skip_intro_lines)


func _show_clear_objective() -> void:
	Game.hud.set_objective(OBJECTIVE_CLEAR)
	Game.hud.set_objective_sub("")


# ------------------------------------------------------------------ grannies' meeting

## The meeting: n grannies stand in a circle round the route point, facing each other, and talk.
func _spawn_meeting(center: Vector3, n: int) -> void:
	_meeting_wp = wp_index
	_meeting_shot = false
	for g in _meeting:
		if is_instance_valid(g):
			g.queue_free()
	_meeting.clear()
	var a0 := randf() * TAU
	var ring := MEETING_RADIUS * Game.crowd_scale()
	var kinds: Array = VARIANT_PLACES.get(String(map.waypoints[wp_index].get("id", "")), [])
	var special := kinds.size() * Game.kind_rate()
	for i in n:
		var a := a0 + TAU * i / n
		var s := Vector3.INF
		for r: float in [ring, ring + 1.5, ring - 1.2]:
			s = _snap_nav(center + Vector3(cos(a), 0, sin(a)) * r)
			if s != Vector3.INF:
				break
		if s == Vector3.INF:
			continue
		var turn := i * special   # one of each kind of this point (two on the hardest level), spread round the circle
		var g := spawn_granny(s, kinds[turn / n % kinds.size()] if turn % n < special else 0, Granny.S.WANDER)
		g.standing = true
		g.aggro_radius = 0.0   # the director decides when the meeting notices him (_meeting_alarmed)
		g.leash = INF
		var to := center - s
		g.rotation.y = atan2(to.x, to.z) + PI   # facing the middle of the circle (model front is -Z)
		_meeting.append(g)


## The meeting turns on him when he comes close, when one of them is hit (she screams and the rest
## start the chase), or when he opens fire in sight of them, however far.
func _meeting_alarmed(center: Vector3, d: float) -> bool:
	if d < MEETING_NOTICE or _meeting_shot:
		return true
	for g in _meeting:
		if not is_instance_valid(g) or not g.is_alive() or g.state != Granny.S.WANDER:
			return true
	return false


func on_player_fired() -> void:
	if phase != Phase.ROUTE or arena_active:
		return
	if _is_store_wp() and raid and not raid.guards_alerted:
		var cam := player.camera
		for g in _living:
			if not g.raider:
				continue
			var to_guard := g.global_position + Vector3.UP * 1.2 - cam.global_position
			if to_guard.length() <= MEETING_SHOT_DIST and (-cam.global_basis.z).dot(to_guard.normalized()) > 0.97 \
					and _visible_from_player(g.global_position):
				alert_store_guards()
				break
		return
	if _meeting.is_empty() or _meeting_wp != wp_index:
		return
	var c := MapBuilder.v3(map.waypoints[wp_index]["pos"])
	if player.global_position.distance_to(c) > MEETING_SHOT_DIST:
		return
	for g in _meeting:
		if is_instance_valid(g) and _visible_from_player(g.global_position):
			_meeting_shot = true
			return


## The whole meeting charges, and more grannies (`k`) come out of the doors and off the benches round
## the yard. Same objective as any other point.
func _start_meeting_fight(center: Vector3, k: int) -> void:
	var meeting := _meeting.filter(func(g): return is_instance_valid(g) and g.is_alive())
	_meeting.clear()
	for g in meeting:
		g.arena = true
		g.start_chase(false)
	_start_arena(center, k, false, meeting)
	_show_clear_objective()
	Game.hud.flash_message("БАБКИ ЗАМЕТИЛИ ТЕБЯ!")


func _is_store_wp() -> bool:
	return wp_index == map.waypoints.size() - 1


func alert_store_guards() -> void:
	if raid.guards_alerted:
		return
	raid.alert_guards()
	_marker.hide()
	Game.hud.set_objective_sub("")


func store_capture_point() -> Vector3:
	return _front_point(22.0)


## Where the current route point is: the square in front of the store for the last one.
func _mission_point() -> Vector3:
	return store_capture_point() if _is_store_wp() else MapBuilder.v3(map.waypoints[wp_index]["pos"])


## Square in front of the store entrance, where the last fight happens.
func _front_point(distance := 9.0) -> Vector3:
	var out := map.yarche_door - map.yarche.global_position if map.yarche else Vector3.FORWARD
	out.y = 0.0
	var p := map.yarche_door + out.normalized() * distance
	return Vector3(p.x, 0.0, p.z)


## An arena has a fixed number of grannies: those already chasing nearby join it, the rest
## arrive in packs from different sides. It ends when all of them are dead, so nobody is
## left over to follow the player to the next yard.
## `keep`: grannies that join however far they are (the meeting); with them, `k` more come on top.
func _start_arena(center: Vector3, k: int, front: bool, keep: Array = []) -> void:
	reach_mission()   # a fight begun from afar (a shot from 130 m) makes this point the checkpoint too
	arena_active = true
	arena_center = center
	_front_stage = front
	arena_kills = 0
	_marker.visible = false
	Audio.play("granny_scream_2", 0.0, 0.0)
	if front:
		arena_target = k
		raid.begin()
		return
	k = Game.crowd(k)
	var adopted := 0
	for g in grannies:
		if not is_instance_valid(g) or not g.is_alive():
			continue
		if keep.has(g) or g.global_position.distance_to(player.global_position) < ARENA_ADOPT_DIST:
			g.arena = true
			g.start_chase(false)
			adopted += 1
		else:
			Achievements.let_go(g)
			g.queue_free()
	arena_target = adopted + k if not keep.is_empty() else maxi(k, adopted)
	arena_budget = arena_target - adopted
	_spawn_arena_pack(mini(Game.crowd(arena_first), arena_budget))
	_arena_wave_t = 2.0


## An arena for a story stage. opts: "cap", "pack" (Vector2i), "wave" (Vector2, seconds between packs),
## "spawner" (Callable(angle) -> bool that puts one granny on that side).
func start_arena(center: Vector3, k: int, opts := {}) -> void:
	arena_cap = int(opts.get("cap", 0))
	arena_pack = opts.get("pack", Vector2i(2, 4))
	arena_wave = opts.get("wave", Vector2(1.8, 3.2))
	arena_first = int(opts.get("first", 5))
	arena_hurry = int(opts.get("hurry", 2))
	arena_hold = float(opts.get("hold", 0.0))
	arena_spawner = opts.get("spawner", Callable())
	_start_arena(center, k, false)


func _reset_arena_tuning() -> void:
	arena_cap = 0
	arena_pack = Vector2i(2, 4)
	arena_wave = Vector2(1.8, 3.2)
	arena_first = 5
	arena_hurry = 2
	arena_hold = 0.0
	arena_spawner = Callable()


## The story stage of the current route point is over: on to the next one.
func finish_mission() -> void:
	if mission:
		mission.queue_free()
		mission = null
	Game.hud.set_prompt("")
	if phase == Phase.ROUTE and not player.is_dead:
		_advance()


func _advance() -> void:
	var previous := String(map.waypoints[wp_index].get("id", ""))
	wp_index += 1
	_mission_reached = false
	_show_waypoint()
	match previous:
		"tsvetnoy_stop":
			Achievements.unlock(&"stop")
			Dialogue.call_agent(self, ["call_yard"])
		"tsvetnoy":
			Achievements.unlock(&"yards")
		"ngu_new":
			Dialogue.call_agent(self, ["call_dorm"])


## Keep the last completion point until the player reaches the current mission.
func reach_mission() -> void:
	if _mission_reached:
		return
	_mission_reached = true
	_save_route()


## The checkpoint is a fixed spot (StoryStart.checkpoint), never where he stood at the moment.
func _save_route() -> void:
	if Game.main == null or get_tree().current_scene != Game.main:
		return
	if not Game.has_checkpoints():
		return   # Game.respawn stays empty: a death starts the game again
	var at := StoryStart.checkpoint(self)
	var pos: Vector3 = at.pos
	Game.respawn = {"wp":wp_index,"front":_front_cleared,"reached":_mission_reached,
		"x":pos.x,"y":pos.y,"z":pos.z,"yaw":at.yaw,"kills":Game.kills,"deaths":Game.deaths,"spared":Game.spared,"time":Game.play_time,
		"difficulty":Game.Difficulty.LEVELS[Game.difficulty].id}
	if order and order.is_done():
		Game.respawn["order"] = true   # SUNC stays locked for good
	# story flags come from the state, so that a new save (a level or a checkpoints switch) keeps them:
	# the escape while it runs, the revenge while its tasks are still to do
	if phase == Phase.ESCAPE_FOOT or phase == Phase.DRIVE:
		Game.respawn["escape"] = true
	var rage_task = mission.get("rage") if mission != null else null
	if rage_task != null and rage_task.unfinished():
		Game.respawn["rage"] = true
	if _is_ride_wp():
		Game.respawn["riding"] = true   # the scooter ride to this point (and on from it)
	# at the button nobody new comes: those still chasing him have to come back with the checkpoint
	if wp_index >= map.waypoints.size():
		Game.respawn["hunters"] = _hunter_spots()
	_write_route()


func _hunter_spots() -> Array:
	var spots := _hunters.duplicate()
	for g in _living:
		if g.hunted:
			spots.append([g.global_position.x, g.global_position.z])
	return spots


## The chasers of the checkpoint, about where they were, but not right by him.
func _return_hunters() -> void:
	var pp := player.global_position
	for spot in _hunters:
		var way := (Vector3(spot[0], 0.0, spot[1]) - pp) * Vector3(1, 0, 1)
		if way.length() < FAIR_DIST:
			way = (way if way.length() > 0.5 else Vector3.FORWARD).normalized() * (FAIR_DIST + 1.0)
		for attempt in 24:
			var at := pp * Vector3(1, 0, 1) + way.rotated(Vector3.UP, randf_range(-0.13, 0.13) * attempt)
			if not map.in_town(at) or map.in_yarche(at, 3.0):
				continue
			var s := _snap_nav(at)
			if s == Vector3.INF:
				continue
			var g := spawn_granny(s)
			g.on_avenue = true
			g.hunted = true
			g.leash = INF
			break
	_hunters.clear()


## The checkpoint goes into the file of "Continue".
func _write_route() -> void:
	# Command-line and developer runs have their own in-memory checkpoint, never overwrite Continue.
	if not OS.get_cmdline_user_args().is_empty() or Game.dev != null:
		return
	var file := FileAccess.open(Game.SAVE + ".tmp", FileAccess.WRITE)
	if file == null:
		push_warning("Не удалось сохранить маршрут")
		return
	file.store_string(JSON.stringify(Game.respawn.merged({"version":1})))
	file.close()
	if DirAccess.rename_absolute(Game.SAVE + ".tmp",Game.SAVE) != OK:
		push_warning("Не удалось обновить сохранение")


## Shows the current waypoint; past the last one the button phase starts instead.
func _show_waypoint() -> void:
	_save_route()
	if wp_index >= map.waypoints.size():
		phase = Phase.BUTTON
		_marker.visible = true
		_marker.global_position = map.red_button.global_position + Vector3(0, 40, 0)
		Game.hud.set_objective("Нажми красную кнопку в глубине магазина")
		Game.hud.set_objective_sub("")
		Audio.play("hint", -2.0, 0.0)
		return
	var wp: Dictionary = map.waypoints[wp_index]
	_marker.visible = true
	if bool(wp.get("ride", false)) and scooter == null and map.mission_props.has("bar"):
		scooter = map.mission_props["bar"]["scooter"]   # (continuing from a save past the bar)
	_start_mission(wp)
	if _is_store_wp() and not _front_cleared:
		if not raid:
			raid = Raid.new(self)
		_avenue_anchor = player.global_position
		_avenue_distance = AVENUE_FIRST_DISTANCE
		_avenue_group = 0
		_avenue_group_start = _spawn_order + 1
		_avenue_heading = Vector3.ZERO
		_avenue_next_side = -1.0
		_avenue_retry = 0.0
		Game.hud.end_rage()
		_marker.global_position = store_capture_point() + Vector3.UP * 40.0
		Game.hud.set_objective("Отбейте «Ярче!»")
		Game.hud.set_objective_sub("")
	else:
		var at := objective_position()   # a stage may have its own place: the door of the bar
		if at == Vector3.INF:
			at = MapBuilder.v3(wp["pos"])
		_marker.global_position = Vector3(at.x, 40.0, at.z)
		Game.hud.set_objective(String(wp.get("hint", "Иди к отметке")))
	Audio.play("hint", -4.0, 0.0)


## A route point with "mission" is a story stage: its node (with the set the map built for it) runs the point.
func _start_mission(wp: Dictionary) -> void:
	if mission:
		mission.queue_free()
		mission = null
	var kind := String(wp.get("mission", ""))
	if kind == "" or not map.mission_props.has(kind):
		return
	match kind:
		"altar":
			mission = MissionAltar.new()
		"dorm":
			mission = MissionDorm.new()
		"bar":
			mission = MissionBar.new()
		_:
			return
	mission.setup(self, wp, map.mission_props[kind])
	add_child(mission)


func objective_position() -> Vector3:
	match phase:
		Phase.ROUTE:
			if mission and mission.has_method("goal"):
				var g: Vector3 = mission.goal()
				if g != Vector3.INF:
					return g
			if _is_store_wp() and not _front_cleared:
				if _front_stage or not _marker.visible:
					return Vector3.INF
				return map.yarche_door if raid.guards_alerted else store_capture_point()
			if wp_index < map.waypoints.size():
				return MapBuilder.v3(map.waypoints[wp_index]["pos"])
		Phase.BUTTON:
			return map.red_button.global_position
		Phase.ESCAPE_FOOT:
			return car.global_position
		Phase.DRIVE:
			if not _drive_marks.is_empty():
				return _drive_marks[0].point
			if map.highway.size() > 0:
				var e := map.highway[map.highway.size() - 1]
				return Vector3(e.x, 0, e.y)
	return Vector3.INF


func _update_hud_arrow() -> void:
	var target := objective_position()
	if target == Vector3.INF or (phase == Phase.ROUTE and (arena_active
			or (mission and mission.has_method("arrow_hidden") and mission.arrow_hidden()))):
		Game.hud.set_arrow(false, 0.0, 0.0)
		return
	var from := player.global_position
	var fwd := player.forward()
	if phase == Phase.DRIVE:
		from = car.global_position
		fwd = car.forward()
	var to := target - from
	to.y = 0.0
	fwd.y = 0.0
	var ang := fwd.normalized().signed_angle_to(to.normalized(), Vector3.UP)
	Game.hud.set_arrow(true, -ang, to.length())


# ------------------------------------------------------------------ spawning

func _leave_cell(g: Granny) -> void:
	var bucket := _cells[g.crowd_cell]
	bucket.erase(g)
	if bucket.is_empty():
		_cells.erase(g.crowd_cell)


func track_position(g: Granny) -> void:
	var pos := g.global_position
	var cell := Vector2i(floori(pos.x / CROWD_CELL), floori(pos.z / CROWD_CELL))
	if g.crowd != null:
		if cell == g.crowd_cell:
			return
		_leave_cell(g)
	g.crowd_cell = cell
	g.crowd = self
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append(g)


func untrack_granny(g: Granny) -> void:
	if g.crowd == self:
		g.set_notify_local_transform(false)
		_leave_cell(g)
		g.crowd = null
		_living.erase(g)


func _remove_granny(g: Granny) -> void:
	untrack_granny(g)
	grannies.erase(g)


func nearby_grannies(pos: Vector3, r: float) -> Array:
	var out := []
	var r2 := r * r
	# A short list (or an alarm covering many cells) is cheaper to scan directly.
	if _living.size() < 12 or r > CROWD_CELL:
		for g in _living:
			if g.global_position.distance_squared_to(pos) < r2:
				out.append(g)
		return out
	for x in range(floori((pos.x - r) / CROWD_CELL), floori((pos.x + r) / CROWD_CELL) + 1):
		for z in range(floori((pos.z - r) / CROWD_CELL), floori((pos.z + r) / CROWD_CELL) + 1):
			var cell := Vector2i(x, z)
			if _cells.has(cell):
				for g: Granny in _cells[cell]:
					if g.global_position.distance_squared_to(pos) < r2:
						out.append(g)
	# Preserve the order of floating point sums and random choices for overlapping bodies.
	if out.size() > 1:
		out.sort_custom(func(a: Granny, b: Granny): return a.spawn_order < b.spawn_order)
	return out


func alive_count() -> int:
	return _living.size()


## What grannies run at: the player on foot, the getaway car once he drives.
func chase_target() -> Vector3:
	if phase == Phase.DRIVE and car:
		return car.global_position
	return player.global_position


## Developer button: the random grannies die quietly, without kills. Nothing dies during a story stage, an arena,
## the fight at the store, a meeting or a forest ambush; the store's guards and raiders are left alone.
## Returns the number killed, -1 if it is not the time.
func dev_clear_random() -> int:
	if mission or arena_active or _front_stage or (order and order.is_running()) or phase == Phase.INTRO or phase == Phase.BUTTON or phase == Phase.ENDED:
		return -1
	var n := 0
	for g in _living.duplicate():
		if not is_instance_valid(g) or g.arena or g.raider or g.state == Granny.S.AMBUSH or _meeting.has(g):
			continue
		if g.variant == GrannyKind.MOON:   # her bottle would go off
			_remove_granny(g)
			g.queue_free()
		else:
			g._die(Vector3.ZERO, false, true, false)
		n += 1
	return n


## Between arenas: a few grannies loiter ahead along the route and only chase
## when the player comes close; they give up when he outruns them.
func _ambient_spawn(delta: float) -> void:
	if not Game.random_spawns():
		return
	_spawn_t -= delta
	if _spawn_t > 0.0:
		return
	var t := clampf(elapsed / 540.0, 0.0, 1.0)  # ramps up over ~9 minutes
	var cap := Game.crowd(int(lerpf(5.0, 10.0, t)))
	_spawn_t = lerpf(5.5, 3.0, t) * randf_range(0.7, 1.3)
	var alive := alive_count() - _meeting.size()   # the meeting waits at its point, it is not a stray
	if alive >= cap:
		return
	# keep the next arena (and the store square) for its own wave
	var obj := objective_position()
	if obj != Vector3.INF and player.global_position.distance_to(obj) < 60.0:
		if _is_store_wp() or int(map.waypoints[wp_index].get("arena_kills", 0)) > 0:
			return
	var group := mini(Game.crowd(randi_range(1, 2) + (1 if randf() < t else 0)), cap - alive)
	var spot := _pick_spot(obj)
	if spot >= 0:
		_spawn_at_spot(spot, group, Granny.S.WANDER, false, true)
		return
	var p := _pick_spawn_point(obj)
	if p == Vector3.INF:
		return
	for i in group:
		var s := _snap_nav(p + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0)))
		if s != Vector3.INF:
			spawn_granny(s, street_variant(), Granny.S.WANDER)


## Spawn the next encounter once Anton has made room for it along the route.
func _avenue_spawn(delta: float) -> void:
	if not Game.random_spawns():
		return
	var at := player.global_position
	var travel := player.velocity.slide(Vector3.UP)
	_avenue_retry -= delta
	if not player.controls_enabled or travel.length_squared() < 9.0 or _avenue_retry > 0:
		return
	if _flat_dist(at, _avenue_anchor) < _avenue_distance or _flat_dist(at, _front_point()) < 32:
		return
	# The next group comes once he has reached the previous one. Its original approach
	# direction is used: a sidestep or a camera turn can't make the group count as met.
	for g: Granny in nearby_grannies(at, 40):
		if g.on_avenue and g.spawn_order >= _avenue_group_start and (g.global_position-at).dot(_avenue_heading) > 16:
			return
	_avenue_retry = 0.4
	var ahead := travel.normalized()
	var side := ahead.cross(Vector3.UP) * _avenue_next_side
	var first := _spawn_order + 1
	var count := Game.crowd(AVENUE_GROUPS[_avenue_group % AVENUE_GROUPS.size()])
	if _spawn_avenue_group(at, ahead, side, count):
		_avenue_next_side *= -1.0
	elif _flat_dist(at, _avenue_anchor) < _avenue_distance + 12 or not _spawn_avenue_group(at, ahead, -side, count):
		return
	_avenue_anchor = at
	_avenue_distance = AVENUE_GROUP_DISTANCE
	_avenue_heading = ahead
	_avenue_group_start = first
	_avenue_group += 1


func _spawn_avenue_group(at: Vector3, ahead: Vector3, side: Vector3, size: int) -> bool:
	var spawned := 0
	var entries := _spots_near(at, AVENUE_DEPTH.x, AVENUE_DEPTH.y + 10.0)
	var focus := at + ahead*40.0 + side*13.0
	entries.sort_custom(func(a: int, b: int):
		var left: Vector3 = map.spots[a][0]
		var right: Vector3 = map.spots[b][0]
		return left.distance_squared_to(focus) < right.distance_squared_to(focus))
	for i in entries:
		var entry: Array = map.spots[i]
		var pos: Vector3 = entry[0]
		var depth := (pos-at).dot(ahead)
		var aside := (pos-at).dot(side)
		if depth < AVENUE_DEPTH.x or depth > AVENUE_DEPTH.y or aside < 5 or aside > 30:
			continue
		var yaw: float = entry[1]
		var bench: bool = entry[2] == 1
		var out := Vector3(sin(yaw), 0, cos(yaw))
		var along := Vector3(out.z, 0, -out.x)
		for j in mini(size - spawned, 2 if bench else 3):
			var offset := along * (1.15 if j == 1 else -1.15 if j == 2 else 0.0)
			var seat := pos + out * (-0.7 if bench else 0.8) + offset
			var g := _spawn_avenue_entry(at, ahead, side, seat, true)
			if not g:
				continue
			g.rotation.y = yaw + (0.0 if bench else PI)
			if bench:
				_spot_used[i] = Time.get_ticks_msec()
				g.state = Granny.S.WANDER
				g.seated = true
				g.wake_delay = randf_range(0.28, 0.68)
			spawned += 1
		if spawned == size:
			return true
	# Without a door or bench, use a walkable spot screened by a building or
	# other solid cover. Never fill the missing places in the middle of the road.
	for attempt in 54:
		var pos := at + ahead * randf_range(AVENUE_DEPTH.x, AVENUE_DEPTH.y) + side * randf_range(8, 24)
		pos.y = 0
		if _spawn_avenue_entry(at, ahead, side, pos, false):
			spawned += 1
			if spawned == size:
				break
	return spawned > 0


func _spawn_avenue_entry(at: Vector3, ahead: Vector3, side: Vector3, pos: Vector3, marked: bool) -> Granny:
	var spot := _snap_nav(pos)
	if spot == Vector3.INF or spot.distance_squared_to(pos) > 3.0*3.0:
		return null
	var offset := spot - at
	if offset.dot(ahead) < AVENUE_DEPTH.x - 4.0 or offset.dot(side) < 5 or absf(offset.y) > 2.0:
		return null
	if not map.in_town(spot) or map.in_yarche(spot, 4) or not nearby_grannies(spot, 1.05 if marked else 2.4).is_empty():
		return null
	if not _avenue_entry_hidden(spot, marked):
		return null
	var exit := _avenue_entry_exit(spot, at, ahead, side)
	if exit == Vector3.INF:
		return null
	var g := spawn_granny(spot)
	g.on_avenue = true
	g.hunted = true
	g.look_at(Vector3(at.x, spot.y, at.z))
	g.run_out(exit)
	return g


## The point on his way ahead she runs out to from `spot`, level with it or a little nearer; INF: no short way.
func _avenue_entry_exit(spot: Vector3, at: Vector3, ahead: Vector3, side: Vector3) -> Vector3:
	var depth := (spot-at).dot(ahead)
	var front := _front_point()
	var jitter := side * randf_range(-1.5, 2.5)   # not all to one point
	var way := depth * AVENUE_WAY   # any longer and he would be gone before she is there
	for shift: float in [0, -6, 6, -12]:
		var exit := at + ahead * maxf(16.0, depth + shift) + jitter
		exit.y = spot.y
		if _flat_dist(exit, front) < 24.0:
			continue   # the square by the store belongs to its guards
		if map.is_nav_ready:
			var nav := map.get_world_3d().navigation_map
			var path := NavigationServer3D.map_get_path(nav, spot, exit, true)
			if not path.is_empty() and path[-1].distance_squared_to(exit) <= 3.0*3.0 and _path_length(path) <= way:
				return path[-1]
		# Fast mission starts can reach the street before the navigation bake.
		elif _flat_dist(spot, exit) <= way and _avenue_path_clear(spot, exit):
			return exit
	return Vector3.INF


static func _path_length(path: PackedVector3Array) -> float:
	var length := 0.0
	for i in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
	return length


func _avenue_path_clear(a: Vector3, b: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var edge := (b-a).slide(Vector3.UP).normalized().cross(Vector3.UP) * Granny.BODY_RADIUS
	for shift: Vector3 in [-edge, edge]:
		var lift := Vector3.UP * 0.72 + shift
		var ray := PhysicsRayQueryParameters3D.create(a+lift, b+lift, Game.LAYER_WORLD | Game.LAYER_PROP)
		if not space.intersect_ray(ray).is_empty():
			return false
	return true


func _avenue_entry_hidden(spot: Vector3, marked: bool) -> bool:
	var camera := player.camera
	var space := player.get_world_3d().direct_space_state
	for h: float in [0.42, 1.48]:
		var point := spot + Vector3.UP*h
		if marked and not camera.is_position_in_frustum(point):
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, point, Game.LAYER_NAV)
		if space.intersect_ray(ray).is_empty():
			return false
	return true


## Strays that fell far behind and are out of sight disappear instead of trailing along.
func _despawn_strays(delta: float) -> void:
	_despawn_t -= delta
	if _despawn_t > 0.0:
		return
	_despawn_t = 1.0
	var pp := player.global_position
	for g in grannies:
		if not is_instance_valid(g) or not g.is_alive() or g.arena or _meeting.has(g):
			continue
		if g.on_avenue or g.wreck_target:
			continue
		var d: float = g.global_position.distance_to(pp)
		var far: bool = d > DESPAWN_DIST or (g.state == Granny.S.WANDER and d > 60.0 and _is_behind(g.global_position))
		# on the scooter the street runs straight: those left behind stay in plain sight but he rides away from them
		var left_behind: bool = player.vehicle != null and d > RIDE_BEHIND and _is_behind(g.global_position)
		if left_behind or (far and not _visible_from_player(g.global_position)):
			Achievements.let_go(g)
			_remove_granny(g)
			g.queue_free()
			return   # one per tick is plenty


func _is_behind(p: Vector3) -> bool:
	var obj := objective_position()
	if obj == Vector3.INF:
		return false
	var to_obj := obj - player.global_position
	var to_p := p - player.global_position
	to_obj.y = 0.0
	to_p.y = 0.0
	return to_obj.normalized().dot(to_p.normalized()) < -0.2


## How many grannies are left in the running fight, "" without one. For the casual level (casual_help.gd).
func left_text() -> String:
	if phase != Phase.ROUTE or (order and order.is_running()):   # (the order has its own count)
		return ""
	if arena_active:
		var left := "Осталось бабок: %d" % (arena_budget + _arena_alive_count())
		return "Волна %d из %d\n%s" % [raid.wave + 1, raid.packs.size(), left] if _front_stage else left
	if _is_store_wp() and raid and not _front_cleared and raid.alive_count() > 0:
		return "Осталось охраны: %d" % raid.alive_count()
	return ""


func _arena_alive_count() -> int:
	return raid.alive_count() if _front_stage else alive_count()


func _arena_spawn(delta: float) -> void:
	if arena_budget <= 0:
		return
	if arena_hold > 0.0:
		arena_hold -= delta
		return
	var alive := _arena_alive_count()
	if alive <= arena_hurry:
		_arena_wave_t = minf(_arena_wave_t, 0.8)   # don't leave him standing in an empty yard
	_arena_wave_t -= delta
	if _arena_wave_t > 0.0:
		return
	var cap := Game.crowd(arena_cap if arena_cap > 0 else clampi(6 + int(arena_target / Game.crowd_scale()) / 4, 8, 16))
	if alive >= cap:
		_arena_wave_t = 0.5
		return
	_arena_wave_t = randf_range(arena_wave.x, arena_wave.y)
	_spawn_arena_pack(mini(randi_range(Game.crowd(arena_pack.x), Game.crowd(arena_pack.y)), cap - alive))


## False only on a level with fair spawns: p is close and behind his back.
func fair_spot(p: Vector3) -> bool:
	if not Game.fair_spawns():
		return true
	var to := (p - player.global_position) * Vector3(1, 0, 1)
	var ahead := player.forward() * Vector3(1, 0, 1)
	return to.length() > FAIR_DIST or to.normalized().dot(ahead.normalized()) > 0.1


## A pack runs in from one side; the next pack picks another side.
func _spawn_arena_pack(n: int) -> void:
	var base := randf() * TAU
	if arena_spawner.is_valid():
		for i in n:
			if arena_budget <= 0:
				return
			arena_spawner.call(base)
			arena_budget -= 1   # placed or not: the arena must be able to end
		return
	if Game.fair_spawns():
		var ahead := player.forward()
		base = atan2(ahead.z, ahead.x) + randf_range(-1.0, 1.0)
	for i in n:
		if arena_budget <= 0:
			return
		if _spawn_near_arena(arena_center, base + randf_range(-0.5, 0.5)):
			arena_budget -= 1
		elif _spawn_near_arena(arena_center, randf() * TAU, 14.0):
			arena_budget -= 1
		else:
			arena_budget -= 1   # nowhere to put her: skip, so the arena can still end


func _pick_spawn_point(obj: Vector3) -> Vector3:
	var pp := player.global_position
	var to_obj := (obj - pp) if obj != Vector3.INF else player.forward()
	to_obj.y = 0
	to_obj = to_obj.normalized()
	var best := Vector3.INF
	var best_score := -INF
	var candidates: Array[Vector3] = []
	for z in map.spawn_zones:
		var c := MapBuilder.v3(z["center"])
		var dist := c.distance_to(pp)
		if dist > 32.0 and dist < 80.0:
			var r := float(z.get("radius", 8.0))
			candidates.append(c + Vector3(randf_range(-r, r), 0, randf_range(-r, r)))
	for i in 10:
		var a := randf() * TAU
		var d := randf_range(34.0, 65.0)
		candidates.append(pp + Vector3(cos(a), 0, sin(a)) * d)
	for c in candidates:
		if not map.in_town(c) or map.in_yarche(c, 2.0):
			continue
		var snapped := _snap_nav(c)
		if snapped == Vector3.INF or not fair_spot(snapped):
			continue
		var to := (snapped - pp)
		to.y = 0
		var score := randf() * 0.6
		score += to.normalized().dot(to_obj) * 0.9   # prefer ahead, on the way
		if not _visible_from_player(snapped):
			score += 0.7
		if score > best_score:
			best_score = score
			best = snapped
	return best


## Grannies appear at house doors and on benches. A spot ahead of the player (towards the objective),
## 32-80 m away and out of his sight wins. Returns the spot index or -1.
func _pick_spot(obj: Vector3) -> int:
	if map.spots.is_empty():
		return -1
	var pp := player.global_position
	var to_obj := (obj - pp) if obj != Vector3.INF else player.forward()
	to_obj.y = 0
	to_obj = to_obj.normalized()
	var cands := _spots_near(pp, 32.0, 80.0).filter(func(i: int) -> bool: return fair_spot(map.spots[i][0]))
	cands.shuffle()
	var best := -1
	var best_score := -INF
	for i in cands.slice(0, 14):
		var p: Vector3 = map.spots[i][0]
		var to := p - pp
		to.y = 0
		var score := randf() * 0.6 + to.normalized().dot(to_obj) * 0.9
		if int(map.spots[i][2]) == 1:
			score += 0.25   # a granny on a bench is a nice surprise
		if not _visible_from_player(p):
			score += 0.7
		if score > best_score:
			best_score = score
			best = i
	return best


## Indices of spots from rmin to rmax metres from `center`, inside the district and outside the store;
## benches that were used in the last 20 s are skipped.
func _spots_near(center: Vector3, rmin: float, rmax: float) -> Array[int]:
	var out: Array[int] = []
	var now := Time.get_ticks_msec()
	var c := Vector2(center.x, center.z)
	for i in map.spots.size():
		var sp: Array = map.spots[i]
		var p: Vector3 = sp[0]
		var d := c.distance_to(Vector2(p.x, p.z))
		if d < rmin or d > rmax:
			continue
		if int(sp[2]) == 1 and now - int(_spot_used.get(i, -100000)) < 20000:
			continue
		if map.in_yarche(p, 2.0):   # (all spots are inside the district already)
			continue
		out.append(i)
	return out


## Up to n grannies at a spot: out of a house door one after another, or (WANDER) sitting on a bench
## side by side. Returns how many appeared.
func _spawn_at_spot(i: int, n: int, start_state: int, arena := false, street := false) -> int:
	var sp: Array = map.spots[i]
	var p: Vector3 = sp[0]
	var yaw: float = sp[1]
	var bench := int(sp[2]) == 1
	if bench:
		_spot_used[i] = Time.get_ticks_msec()
		n = mini(n, 2)
	var out := Vector3(sin(yaw), 0, cos(yaw))       # doors: outwards
	var front := Vector3(-sin(yaw), 0, -cos(yaw))   # benches: where the sitter looks
	var along := Vector3(cos(yaw), 0, -sin(yaw))
	var made := 0
	for k in n:
		var pos: Vector3
		if bench:
			pos = p + front * 0.7 + along * ((k - (n - 1) * 0.5) * 0.95)
		else:
			pos = p + out * (k * 1.1) + Vector3(out.z, 0, -out.x) * randf_range(-0.5, 0.5)
		var s := _snap_nav(pos)
		if s == Vector3.INF:
			continue
		var exact := Vector3(pos.x, s.y, pos.z)
		if bench and s.distance_to(exact) < 1.5 and not map.in_building(exact, Granny.BODY_RADIUS):
			s = exact   # keep her exactly in front of the seat (unless that spot is inside a house)
		var g := spawn_granny(s, pick_variant() if arena else street_variant() if street and not bench else 0, start_state)
		g.arena = arena
		if bench and start_state == Granny.S.WANDER:
			g.seated = true
			g.rotation.y = yaw
		else:
			g.rotation.y = yaw + (0.0 if bench else PI)   # coming out of the door, facing the yard
		made += 1
	return made


func _spawn_near_arena(center: Vector3, angle: float, min_r := 24.0) -> bool:
	# out of the nearest doors (or off the benches) on that side of the yard
	var best := -1
	var best_score := -INF
	for i in _spots_near(center, maxf(min_r - 8.0, 10.0), min_r + 26.0):
		var p: Vector3 = map.spots[i][0]
		if p.distance_to(player.global_position) < 16.0 or not fair_spot(p):
			continue
		var a := atan2(p.z - center.z, p.x - center.x)
		var score := cos(a - angle) + randf() * 0.6
		if score > best_score:
			best_score = score
			best = i
	if best >= 0 and best_score > 0.2 and _spawn_at_spot(best, 1, Granny.S.CHASE, true) > 0:
		return true
	for attempt in 18 if Game.fair_spawns() else 6:
		var a := angle + randf_range(-0.35, 0.35) * attempt
		var p := center + Vector3(cos(a), 0, sin(a)) * randf_range(min_r, min_r + 16.0)
		if p.distance_to(player.global_position) < 16.0 or not map.in_town(p) or map.in_yarche(p, 2.0):
			continue
		var s := _snap_nav(p)
		if s != Vector3.INF and fair_spot(s):
			var g := spawn_granny(s, pick_variant())
			g.arena = true
			return true
	return false


# Godot scans every polygon for map_get_closest_point. The city is tiled:
# only regions within sqrt(4² + 1.5²) can win a valid spawn. Keep map order
# for ties, and include closer points even if they later fail the height test.
var _nav_iteration := -1
var _nav_regions: Array[RID] = []
var _nav_bounds: Array[AABB] = []


func _spawn_surface(p: Vector3) -> Vector3:
	var nav := map.get_world_3d().navigation_map
	var iteration := NavigationServer3D.map_get_iteration_id(nav)
	if _nav_iteration != iteration:
		_nav_iteration = iteration
		_nav_regions.clear()
		_nav_bounds.clear()
		for region in NavigationServer3D.map_get_regions(nav):
			var bounds := NavigationServer3D.region_get_bounds(region)
			if bounds.has_surface() and NavigationServer3D.region_get_enabled(region):
				_nav_regions.append(region)
				_nav_bounds.append(bounds.grow(4.3))
	var best := Vector3.INF
	var dist := INF
	for i in _nav_regions.size():
		if _nav_bounds[i].has_point(p):
			var q := NavigationServer3D.region_get_closest_point(_nav_regions[i], p)
			var d := q.distance_squared_to(p)
			if d < dist:
				best = q
				dist = d
	return best


## Nearest walkable point to `p` (the point itself until the navmesh is ready); INF if none or inside a house.
## Only on p's level: a street point does not snap down into the bar's cellar.
func _snap_nav(p: Vector3) -> Vector3:
	var s := Vector3(p.x, 0.1, p.z)
	if map.is_nav_ready:
		var c := _spawn_surface(p)
		if c == Vector3.INF or c.distance_to(Vector3(p.x, c.y, p.z)) > 4.0 or absf(c.y - p.y) > 1.5:
			return Vector3.INF
		s = c + Vector3(0, 0.1, 0)
	if _in_house(s):
		return Vector3.INF
	if _body_fits(s):
		return s
	# In a tree: trunks are not in the navmesh, and a granny put into one never gets out. A step aside, then.
	for k in 8:
		var aside := s + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0) * 1.2
		if map.is_nav_ready:
			var c := _spawn_surface(aside)
			if c == Vector3.INF or Vector2(c.x - aside.x, c.z - aside.z).length() > 0.3 or absf(c.y - p.y) > 1.5:
				continue
			aside.y = c.y + 0.1
		if not _in_house(aside) and _body_fits(aside):
			return aside
	return s if map.is_nav_ready else Vector3.INF   # without the navigation s may be deep inside a porch


## Inside a house or in SUNC's rooms, where only Order67 puts grannies.
func _in_house(p: Vector3) -> bool:
	return map.in_building(p, Granny.BODY_RADIUS) or map.indoors(p)


## Nothing solid where a granny's body would stand. The navmesh lies about half a metre above the ground, so p is at her
## knees: the ground and low snow do not count.
func _body_fits(p: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = Granny.BODY_RADIUS
	shape.height = Granny.BODY_HEIGHT - 0.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Game.LAYER_WORLD
	q.transform.origin = p + Vector3.UP * shape.height * 0.5
	return map.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _visible_from_player(p: Vector3) -> bool:
	var space := map.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(player.eye_position(), p + Vector3(0, 1.2, 0), Game.LAYER_WORLD)
	return space.intersect_ray(q).is_empty()


## g: a body of another class to put in (DwarfGranny).
func spawn_granny(pos: Vector3, variant := 0, start_state := Granny.S.CHASE, g: Granny = null) -> Granny:
	var stock := g == null   # the prepared models are for the ordinary ones
	if stock:
		g = Granny.new()
	g.setup(variant if variant > 0 else randi_range(1, 3), player)
	if stock and g.variant >= 1 and g.variant <= _models.size() and not _models[g.variant - 1].is_empty():
		g.prepared_rig = _models[g.variant - 1].pop_back()
	g.state = start_state
	g.home = pos
	g.entry = pos
	get_parent().add_child(g)
	g.global_position = pos
	g.rotation.y = randf() * TAU
	grannies.append(g)
	_spawn_order += 1
	g.spawn_order = _spawn_order
	_living.append(g)
	track_position(g)
	g.set_notify_local_transform(true)
	g.tree_exiting.connect(_remove_granny.bind(g))
	return g


## One granny of the running arena put where the stage wants her (out of the bus at the dormitory).
func spawn_arena_granny(pos: Vector3, variant := 0) -> Granny:
	var g := spawn_granny(pos, variant)
	g.arena = true
	arena_budget -= 1
	return g


## Kind (variant) of the next arena granny at the current route point; 0 is an ordinary one. Call it only
## once her place is found, so a failed placement does not use up the count. One granny in VARIANT_EVERY is
## a new kind, the second one first. A due kind that finds every kind full stays due for the next granny.
func pick_variant() -> int:
	if phase != Phase.ROUTE or not arena_active or wp_index >= map.waypoints.size():
		return 0
	if wp_index != _variant_wp:
		_variant_wp = wp_index
		_variant_n = 0
		_variant_turn = 0
	var n := _variant_n + 1
	var id := String(map.waypoints[wp_index].get("id", ""))
	var kinds: Array = VARIANT_PLACES.get(id, [])
	if not kinds.is_empty() and _kind_due(n, VARIANT_EVERY.get(id, 5)):
		var v := _free_variant(kinds)
		if v > 0:
			_variant_n = n
		return v
	_variant_n = n
	return 0


## Is the n-th granny a new kind, if one in `every` is on the normal level: the second one first, then evenly.
static func _kind_due(n: int, every: int) -> bool:
	var rate := Game.kind_rate()
	return floori(float((n - 2) * rate) / every) > floori(float((n - 3) * rate) / every)


## Most of a kind alive at once. A bigger crowd has room for more, but there is one elder on any level.
static func variant_limit(v: int) -> int:
	return VARIANT_LIMIT[v] if v == GrannyKind.ELDER else Game.crowd(VARIANT_LIMIT[v])


## The same for a stray in the street between the fights: only kinds from the points behind him.
func street_variant() -> int:
	var met := []
	for i in mini(wp_index, map.waypoints.size()):
		for v: int in VARIANT_PLACES.get(String(map.waypoints[i].get("id", "")), []):
			if not met.has(v):
				met.append(v)
	if met.is_empty():
		return 0
	_street_n += 1
	return _free_variant(met) if _kind_due(_street_n, VARIANT_STREET) else 0


## The next of these kinds, in turn, that has room for one more alive; 0: none.
func _free_variant(kinds: Array) -> int:
	for i in kinds.size():
		var at := (_variant_turn + i) % kinds.size()
		if _alive_variant(kinds[at]) < variant_limit(kinds[at]):
			_variant_turn = at + 1
			return kinds[at]
	return 0


func _alive_variant(v: int) -> int:
	var n := 0
	for g in _living:
		if g.variant == v:
			n += 1
	return n


func on_granny_killed(g: Granny) -> void:
	if arena_active and (not _front_stage or g.raider):
		arena_kills += 1


# ------------------------------------------------------------------ the scooter ride

func _is_ride_wp() -> bool:
	return wp_index < map.waypoints.size() and bool(map.waypoints[wp_index].get("ride", false))


## E: on the scooter (close to it, once the bar has given it to him) or off it (anywhere).
func _scooter_interact() -> bool:
	if player.vehicle:
		player.dismount()
		return true
	if scooter and _flat_dist(player.global_position, scooter.global_position) < SCOOTER_R and player.global_position.y > -0.5:
		player.ride(scooter)
		Game.hud.set_prompt("")
		return true
	return false


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## On a ride point and on foot: the prompt by the scooter; left far behind (a fall, a rescue flight), it is
## brought to his side.
func _ride_prompt() -> void:
	if scooter == null:
		return
	if player.vehicle:   # the prompt set while he walked up must not hang on during the ride
		Game.hud.set_prompt("")
		return
	var d := _flat_dist(player.global_position, scooter.global_position)
	if d > SCOOTER_FETCH and not _visible_from_player(scooter.global_position) and not map.indoors(player.global_position):
		var side := player.global_basis.x
		side.y = 0.0
		var s := _snap_nav(player.global_position + side.normalized() * 2.2)
		if s != Vector3.INF:
			scooter.global_transform = Transform3D(Basis(Vector3.UP, player.rotation.y), s - Vector3(0, 0.1, 0))
			d = _flat_dist(player.global_position, scooter.global_position)
	Game.hud.set_prompt("[{interact}] Сесть на самокат" if d < SCOOTER_R else "")


## While he rides: grannies wait ahead by the road (out of house doors, off benches, out of the yards), one
## every couple of seconds, and pounce at him from further than usual, aiming where he will be.
func _ride_spawn(delta: float) -> void:
	if not Game.random_spawns():
		return
	_ride_t -= delta
	if _ride_t > 0.0:
		return
	_ride_t = randf_range(RIDE_WAVE.x, RIDE_WAVE.y) / Game.crowd_scale()
	if alive_count() >= Game.crowd(RIDE_CAP):
		return
	var pp := player.global_position
	var dir := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if dir.length() < 3.0:
		var obj := objective_position()
		dir = (obj - pp) if obj != Vector3.INF else player.forward()
		dir.y = 0.0
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	var best := Vector3.INF
	# a door or a bench ahead, out of his sight, is best
	for i in _spots_near(pp, RIDE_AHEAD.x, RIDE_AHEAD.y + 10.0):
		var p: Vector3 = map.spots[i][0]
		var to := p - pp
		to.y = 0.0
		if to.normalized().dot(dir) > 0.75 and absf(to.dot(side)) < RIDE_SIDE.y + 6.0 and not _visible_from_player(p) \
				and _clear_to_line(p, pp, dir):
			best = _snap_nav(p)
			if best != Vector3.INF:
				break
	if best == Vector3.INF:
		for attempt in 10:
			var p := pp + dir * randf_range(RIDE_AHEAD.x, RIDE_AHEAD.y) \
				+ side * randf_range(RIDE_SIDE.x, RIDE_SIDE.y) * (1.0 if randf() < 0.5 else -1.0)
			if not map.in_town(p) or map.in_yarche(p, 2.0):
				continue
			var s := _snap_nav(p)
			if s == Vector3.INF or (attempt < 6 and _visible_from_player(s)) or (attempt < 8 and not _clear_to_line(s, pp, dir)):
				continue
			best = s
			break
	if best == Vector3.INF:
		return
	var g := spawn_granny(best, 0, Granny.S.CHASE)
	g.pounce()
	g.leash = RIDE_LEASH
	var to_p := pp - best
	g.rotation.y = atan2(to_p.x, to_p.z) + PI
	Audio.play_at(Audio.pick("granny_cackle", 2), best + Vector3.UP, -2.0, 0.15)


## Nothing solid (a fence, a wall, a trunk) between p and his line of riding straight across from it: a granny
## there can run at him instead of along the fence.
func _clear_to_line(p: Vector3, pp: Vector3, dir: Vector3) -> bool:
	var on := pp + dir * (p - pp).dot(dir)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, Vector3(on.x, p.y + 0.6, on.z), Game.LAYER_WORLD)
	return map.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ forest

func _forest_check(delta: float) -> void:
	if player.is_dead or _ambush_done:
		return
	if Game.flying() or Game.cheat(&"god") or Game.intervention == "rescue":
		_outside_t = 0.0   # flying, immortal or carried out by Arkady: the forest does not count; the count starts from zero afterwards
		return
	if map.in_town(player.global_position):
		if _outside_t > FOREST_WARN:
			Game.hud.flash_message("")
		_outside_t = 0.0
		return
	_outside_t += delta
	if _outside_t > FOREST_WARN and _outside_t - delta <= FOREST_WARN:
		Game.hud.flash_message("Не уходи в лес… там что-то есть")
		Audio.play("heartbeat", -2.0, 0.0)
		Audio.play("crow_1", -6.0)
	if _outside_t > FOREST_WARN + 1.5 and fmod(_outside_t, 1.0) < delta:
		Audio.play("heartbeat", 0.0, 0.0)
	if _outside_t > FOREST_DEATH:
		_forest_ambush()


## She appears right behind him, out of sight, and kills him at once: no time to turn, shoot or dodge.
func _forest_ambush() -> void:
	_ambush_done = true
	var fwd := player.forward()
	fwd.y = 0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	player.controls_enabled = false
	player.velocity = Vector3(0.0, player.velocity.y, 0.0)   # he stops dead: she is on his back
	var p := player.global_position - fwd * FOREST_AMBUSH_BACK
	var g := spawn_granny(p, randi_range(1, 3))
	g.state = Granny.S.AMBUSH
	g.rotation.y = atan2(fwd.x, fwd.z) + PI   # looks where he looks: at his back (model front is -Z)
	Audio.play("granny_jump", 6.0, 0.0)
	Audio.play("granny_scream_1", 4.0, 0.0)
	get_tree().create_timer(FOREST_AMBUSH_DELAY).timeout.connect(func():
		if is_instance_valid(player) and not player.is_dead and phase != Phase.ENDED:
			player.kill("forest", g))


# ------------------------------------------------------------------ button / escape

func on_interact() -> void:
	if phase == Phase.ROUTE and order and order.interact():
		return
	if (_front_stage or phase == Phase.BUTTON) and raid and raid.interact():
		return
	if phase == Phase.ROUTE and mission and mission.interact():
		return
	if phase == Phase.ROUTE and _scooter_interact():
		return
	if phase == Phase.BUTTON and _at_button():
		_press_button()
	elif phase == Phase.ESCAPE_FOOT and player.global_position.distance_to(car.global_position) < 4.2:
		_enter_car()


## Within reach of the red button, on its side of the wall.
func _at_button() -> bool:
	return map.in_yarche(player.global_position) and player.global_position.distance_to(map.red_button.global_position) < 2.8


func _press_button() -> void:
	phase = Phase.ESCAPE_FOOT
	for g in _living:
		Achievements.let_go(g)   # from here on he only runs: the crowd at the car does not count
		g.set_meta("left_behind", true)
	if Game.spared >= 0:
		Game.spared += _hunters.size()
	_hunters.clear()
	if not Game.respawn.is_empty():
		Game.respawn.erase("hunters")
		Game.respawn["escape"] = true
		Game.respawn["spared"] = Game.spared
	Game.hud.set_prompt("")
	Audio.play("button_press", 2.0, 0.0)
	var tw := map.red_button.create_tween()
	tw.tween_property(map.red_button, "position:y", map.red_button.position.y - 0.06, 0.08)
	tw.tween_property(map.red_button, "position:y", map.red_button.position.y, 0.2)
	timer_left = ESCAPE_TIME
	Dialogue.call_agent(self, ["call_escape"])
	if map is AkademMap:
		EndingSequence.request_bake()  # the baked cloud loads in the background while the clock runs
	Audio.start_loop("siren_loop", -14.0)
	Audio.play_music("music_drive_loop", true, -9.0)
	Game.hud.show_timer(true)
	Game.hud.set_objective("Беги к оранжевой «Ниве» у входа!")
	Game.hud.flash_message("ОТСЧЁТ ПОШЁЛ!")
	_marker.visible = true
	_marker.global_position = car.global_position + Vector3(0, 40, 0)
	_crowd_spawned = false
	_spawn_t = 0.0
	# the crowd appears only when he steps outside (see _escape_logic)


## He is out of the store: a crowd pours in from beyond the car. They stand screaming for
## a moment, so he can reach the car first and then mow them down.
func _spawn_escape_crowd() -> void:
	_crowd_spawned = true
	_spawn_t = 5.0   # reinforcements only after the crowd had its moment
	Audio.play("granny_scream_2", 2.0, 0.0)
	Game.hud.flash_message("ТОЛПА! Прыгай в «Ниву» и дави!")
	var car_p := car.global_position
	var away := car_p - map.yarche_door
	away.y = 0.0
	var base := atan2(away.z, away.x)
	var n := 0
	var size := Game.crowd(CROWD_SIZE)
	# they pour out of the doors and get up off the benches around the store's yard
	var near := _spots_near(car_p, 14.0, 48.0)
	near.shuffle()
	for i in near:
		if not fair_spot(map.spots[i][0]):
			continue
		if n >= size:
			break
		var first := grannies.size()
		n += _spawn_at_spot(i, mini(randi_range(1, 2), size - n), Granny.S.WANDER)
		for g in grannies.slice(first):
			g.seated = false
			g.leash = INF
			g.aggro_radius = 8.0
			g.wake_delay = randf_range(1.8, 4.0)
			g.look_at(Vector3(car_p.x, g.global_position.y, car_p.z), Vector3.UP)
	for attempt in size * 3:
		if n >= size:
			break
		var a := base + randf_range(-1.7, 1.7)
		var p := car_p + Vector3(cos(a), 0, sin(a)) * randf_range(16.0, 38.0)
		if p.distance_to(player.global_position) < 18.0 or map.in_yarche(p, 3.0):
			continue
		var s := _snap_nav(p)
		if s == Vector3.INF or not fair_spot(s):
			continue
		var g := spawn_granny(s, 0, Granny.S.WANDER)
		g.leash = INF
		g.aggro_radius = 8.0
		g.wake_delay = randf_range(1.8, 4.0)
		g.look_at(Vector3(car_p.x, g.global_position.y, car_p.z), Vector3.UP)
		n += 1


## Reinforcements keep coming while he is still on foot by the car.
func _escape_trickle(delta: float) -> void:
	_spawn_t -= delta
	if _spawn_t > 0.0:
		return
	_spawn_t = randf_range(3.5, 4.5)
	var car_p := car.global_position
	# the ones he has left behind on the avenue are still alive somewhere: they do not take the places
	var crowd := _living.filter(func(g: Granny) -> bool:
		return not g.has_meta("left_behind") or g.global_position.distance_to(car_p) < TRICKLE_R)
	if crowd.size() >= Game.crowd(CROWD_SIZE + CROWD_MORE):
		return
	var near := _spots_near(car_p, 26.0, 55.0).filter(func(i: int) -> bool: return fair_spot(map.spots[i][0]))
	if not near.is_empty():
		var first := grannies.size()
		_spawn_at_spot(near.pick_random(), Game.crowd(randi_range(1, 2)), Granny.S.CHASE)
		for g in grannies.slice(first):
			g.leash = INF
		return
	for i in Game.crowd(randi_range(1, 2)):
		var a := randf() * TAU
		var p := car_p + Vector3(cos(a), 0, sin(a)) * randf_range(28.0, 45.0)
		if p.distance_to(player.global_position) < 20.0 or map.in_yarche(p, 3.0) or not map.in_town(p):
			continue
		var s := _snap_nav(p)
		if s != Vector3.INF and fair_spot(s):
			var g := spawn_granny(s)
			g.leash = INF


func _enter_car() -> void:
	phase = Phase.DRIVE
	player.weapons.set_holstered(true)
	Game.set_state(Game.State.DRIVE)
	Game.hud.set_prompt("")
	player.controls_enabled = false
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.collision_layer = 0
	car.enter()
	Achievements.drive_started()
	map.open_exit()
	_start_drive()
	Audio.play("car_door", 0.0, 0.0)
	Game.hud.set_objective("Гони по шоссе из города!")
	Game.hud.set_objective_sub("{move_forward}/{move_back} — газ/тормоз · {move_left}/{move_right} — руль · {handbrake} — ручник")


func _escape_logic(delta: float) -> void:
	if not Game.cheat(&"god"):   # immortality stops the clock too: no countdown, no beep, no "too late"
		timer_left -= delta
	Game.hud.set_timer(timer_left)
	_beep_t -= delta
	if _beep_t <= 0.0 and timer_left > 0.0 and not Game.cheat(&"god"):   # no beep on top of the blast
		_beep_t = 1.0 if timer_left > 15.0 else 0.4
		Audio.play("timer_beep", -10.0 if timer_left > 15.0 else -4.0, 0.0)
	if phase == Phase.ESCAPE_FOOT:
		var near := player.global_position.distance_to(car.global_position) < 4.2
		Game.hud.set_prompt("[{interact}] Сесть в машину" if near else "")
		if not _crowd_spawned:
			if not map.in_yarche(player.global_position):
				_spawn_escape_crowd()
		else:
			_escape_trickle(delta)
	elif phase == Phase.DRIVE:
		var progress := _highway_progress(car.global_position)
		Game.hud.set_objective_sub("До безопасной зоны: %d м" % int(progress.y))
		_pass_marks(progress.x)
		_drive_spawn(progress.x, progress.x + progress.y)
		if progress.y < 40.0:
			_finish(true)
			return
	if timer_left <= 0.0:
		_finish(false)


## A point of the highway `along` metres from its start.
func _highway_point(along: float) -> Vector3:
	var hw := map.highway
	var left := maxf(along, 0.0)
	for i in hw.size() - 1:
		var length := hw[i].distance_to(hw[i + 1])
		if left <= length:
			var p := hw[i].lerp(hw[i + 1], left / maxf(length, 0.01))
			return Vector3(p.x, 0.0, p.y)
		left -= length
	var end := hw[hw.size() - 1]
	return Vector3(end.x, 0.0, end.y)


## The marks at the turns of the way out, one at a time.
func _start_drive() -> void:
	_drive_next = DRIVE_FIRST
	_drive_marks.clear()
	for m: Dictionary in map.drive_marks:
		var corner: Vector2 = m.corner
		var along := _highway_progress(Vector3(corner.x, 0.0, corner.y)).x
		var at := along - float(m.get("back", 0.0))
		var heading := (_highway_point(at) - _highway_point(at - 6.0)).normalized()
		_drive_marks.append({"point": _highway_point(at), "dir": heading.cross(Vector3.UP) * float(m.side),
			"until": along + MARK_PASSED})
	_show_mark()


func _show_mark() -> void:
	_marker.visible = not _drive_marks.is_empty()
	_arrow.visible = _marker.visible
	_marker.scale = Vector3.ONE
	if _drive_marks.is_empty():
		return
	var mark: Dictionary = _drive_marks[0]
	var dir: Vector3 = mark.dir
	_marker.scale = Vector3(MARK_SCALE, 1.0, MARK_SCALE)
	_marker.global_position = mark.point + Vector3.UP * 40.0
	_arrow.global_transform = Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)).scaled_local(Vector3.ONE * MARK_SCALE),
		mark.point + Vector3.UP * MARK_ARROW_HEIGHT)


## A mark stays until he has made its turn (one who drives straight on stays at the corner along the road).
func _pass_marks(along: float) -> void:
	var passed := false
	while not _drive_marks.is_empty() and along > float(_drive_marks[0].until):
		_drive_marks.pop_front()
		passed = true
	if passed:
		_show_mark()
		Audio.play("hint", -4.0, 0.0)


## A flat arrow pointing along its +X, standing in the middle of the marker column, seen from both sides.
func _make_arrow() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector2 in [Vector2(-0.75, 0.22), Vector2(0.05, 0.22), Vector2(0.05, -0.22),
			Vector2(-0.75, 0.22), Vector2(0.05, -0.22), Vector2(-0.75, -0.22),
			Vector2(0.05, 0.6), Vector2(0.75, 0.0), Vector2(0.05, -0.6)]:
		st.add_vertex(Vector3(v.x, v.y, 0.0))
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # drawn after the glow of the column, not washed out by it
	mm.render_priority = 1
	mm.albedo_color = Color(0.85, 0.08, 0.03)
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm.disable_fog = true
	st.set_material(mm)
	var arrow := MeshInstance3D.new()
	arrow.mesh = st.commit()
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow.visible = false
	return arrow


## Grannies come out on the road ahead of the car and run at it; those left far behind are gone.
func _drive_spawn(along: float, total: float) -> void:
	var from := car.global_position
	for g: Granny in _living.duplicate():
		var to := g.global_position - from
		if to.length() > DRIVE_BEHIND and to.dot(car.forward()) < 0.0:
			_remove_granny(g)
			g.queue_free()
	_drive_next = maxf(_drive_next, along + 40.0)   # after a short cut: never right by the car
	if _drive_next > along + DRIVE_AHEAD or _drive_next > total - 50.0:
		return
	var at := _highway_point(_drive_next)
	var road := (_highway_point(_drive_next + 3.0) - at).normalized()
	var side := road.cross(Vector3.UP)
	for i in Game.crowd(randi_range(DRIVE_GROUP.x, DRIVE_GROUP.y)):
		var s := _snap_nav(at + side * randf_range(-DRIVE_HALF_WIDTH, DRIVE_HALF_WIDTH) + road * randf_range(-4.0, 4.0))
		if s == Vector3.INF:
			continue
		var g := spawn_granny(s)
		g.rotation.y = atan2(-road.x, -road.z) + PI   # facing the car (model front is -Z)
		g.charge()
	_drive_next += DRIVE_GAP


## x = distance travelled along the highway, y = distance left to its end
func _highway_progress(p: Vector3) -> Vector2:
	var hw := map.highway
	if hw.size() < 2:
		return Vector2(0, 0)
	var q := Vector2(p.x, p.z)
	var best_d := INF
	var best_along := 0.0
	var acc := 0.0
	var total := 0.0
	for i in hw.size() - 1:
		total += hw[i].distance_to(hw[i + 1])
	for i in hw.size() - 1:
		var a := hw[i]
		var b := hw[i + 1]
		var c := Geometry2D.get_closest_point_to_segment(q, a, b)
		var d := c.distance_to(q)
		if d < best_d:
			best_d = d
			best_along = acc + a.distance_to(c)
		acc += a.distance_to(b)
	return Vector2(best_along, total - best_along)


func _finish(won: bool) -> void:
	phase = Phase.ENDED
	_drive_marks.clear()
	_show_mark()
	Audio.stop_loop("siren_loop")
	Game.hud.show_timer(false)
	Game.hud.set_prompt("")
	for g in grannies:
		if is_instance_valid(g):
			g.set_physics_process(false)
	if won:
		Achievements.escaped()
		Game.respawn = {}   # the story is over: a click starts it anew
		Game.set_state(Game.State.ENDING)
		EndingSequence.play(get_parent(), map, car, true)
	else:
		if car.active:
			_record_death("timeout")
		Game.set_state(Game.State.ENDING)
		EndingSequence.play(get_parent(), map, car if car.active else null, false)
