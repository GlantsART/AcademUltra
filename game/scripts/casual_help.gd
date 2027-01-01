extends Control
## The help of the casual level (difficulty.gd, "help"), a layer of the HUD: a red mark over every granny, seen
## through walls too, how many are left in a fight (Hud.set_left) and a warning about one close behind his back.

const RANGE := 60.0            # m, the marks fade out towards it
const FADE := 45.0
const OVER_HEAD := 1.95        # m above the feet of a granny of scale 1
const RED := Color("ff2a24")
const EDGE := Color(0.08, 0.0, 0.0, 0.85)
const BEHIND_DIST := 5.0
const BEHIND_DOT := -0.17      # behind: more than 100 degrees away from where he looks
const HOLD := 0.35             # s, the warning does not flicker

var hud: Hud
var marks: Array[Vector3] = []  # on the screen: x, y, and the distance
var warning: Label
var _look_t := 0.0
var _warn_t := 0.0
var _clock := 0.0


func _init(owner_hud: Hud) -> void:
	hud = owner_hud


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning = hud._label("СЗАДИ", 60, RED, hud._font_title)
	hud._center(warning, 0.365)
	warning.add_theme_constant_override("outline_size", 12)
	warning.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	warning.hide()
	add_child(warning)


## Not in the scenes that play by themselves and not in the boxing ring: its spectators are no threat.
func _on_duty() -> bool:
	var p := Game.player as Player
	if p == null or p.is_dead or p.duel or not Game.has_help() or not is_instance_valid(Game.director):
		return false
	return Game.state == Game.State.DRIVE or ((Game.state == Game.State.PLAY or Game.state == Game.State.INTRO) and p.controls_enabled)


func _process(delta: float) -> void:
	var on := _on_duty()
	var had := marks.size()
	marks.clear()
	if on:
		_mark()
	if had or marks.size():
		queue_redraw()
	hud.set_left(Game.director.left_text() if on else "")
	_clock += delta
	_warn_t -= delta
	_look_t -= delta
	if not on or Game.state == Game.State.DRIVE:
		_warn_t = 0.0
	elif _look_t <= 0.0:
		_look_t = 0.1
		if _behind():
			_warn_t = HOLD
	warning.visible = _warn_t > 0.0
	warning.modulate.a = minf(1.0, _warn_t / 0.15) * (0.8 + 0.2 * sin(_clock * 16.0))


func _mark() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.global_position
	var feet: Vector3 = Game.player.global_position
	var indoors: bool = Game.map.indoors(feet)
	var screen := get_viewport_rect().grow(20.0)   # a mark half over the edge still shows
	for g: Granny in Game.director._living:
		if g.size < 1.0:
			continue   # a dwarf is harmless
		var at := g.get_global_transform_interpolated().origin
		var dist := at.distance_to(from)
		# passers-by in the street are not over the bar's guests, those of the raid are: they come down to him
		if dist > RANGE or (Game.map.indoors(at) != indoors and not g.arena):
			continue
		if g.lone and absf(at.y - feet.y) > 2.0:   # on another floor of SUNC
			continue
		at.y += OVER_HEAD * g.model.scale.y
		if not cam.is_position_behind(at):
			var spot := cam.unproject_position(at)
			if screen.has_point(spot):   # beside the camera it is so far off that the triangle collapses
				marks.append(Vector3(spot.x, spot.y, dist))


func _draw() -> void:
	for m in marks:
		var r := lerpf(15.0, 7.0, clampf(m.z / 35.0, 0.0, 1.0))
		var alpha := 1.0 - smoothstep(FADE, RANGE, m.z)
		var at := Vector2(m.x, m.y)
		for part in [[r + 3.0, EDGE], [r, RED]]:
			var s: float = part[0]
			draw_colored_polygon(PackedVector2Array([at + Vector2(-s, -s * 0.8), at + Vector2(s, -s * 0.8), at + Vector2(0, s * 0.95)]),
				Color(part[1], part[1].a * alpha))


func _behind() -> bool:
	var p := Game.player as Player
	var ahead := -p.global_basis.z
	for g: Granny in Game.director.nearby_grannies(p.global_position, BEHIND_DIST):
		if g.blinded or g.state == Granny.S.WANDER or g.state == Granny.S.AMBUSH \
				or g.state == Granny.S.CHOKED or g.size < 1.0:   # does not see him, or is no threat
			continue
		var to := (g.global_position - p.global_position) * Vector3(1, 0, 1)
		if to.normalized().dot(ahead) < BEHIND_DOT and not g._wall_between():
			return true
	return false
