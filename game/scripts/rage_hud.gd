extends Control
## The border is drawn once per viewport size. Only its opacity pulses.
const Controls := preload("res://scripts/controls.gd")
const SCARLET := Color("ff5147")
const GOLD := Color("ffcf62")
const DONE := Color("81e8bd")
const TASKS := [
	"Отстрелите обе ноги, затем обе руки",
	"Бросьте в огонь машины  ·  {kick}",
	"Разорвите на части  ·  Рывок {dash}",
]
var panel := Control.new()
var border := Control.new()
var breathing := AudioStreamPlayer.new()
var gesture := Control.new()
var title: Font
var body: Font
var completed := [false, false, false]
var shot_progress := 0
var step := 0
var direction := Vector2.ZERO
var travel := 0.0
var strain := 0.0


func setup(heading: Font, font: Font) -> void:
	title = heading
	body = font
	breathing.stream = Audio.get_stream("rage_breath_loop", true)
	breathing.bus = "Effects"
	add_child(breathing)
	breathing.play()
	Game.player.died.connect(breathing.stop.unbind(1))
	Prefs.controls_changed.connect(panel.queue_redraw)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for c in [border, panel, gesture]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(c)
	border.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	border.draw.connect(_edges)
	border.resized.connect(border.queue_redraw)
	panel.set_anchors_preset(PRESET_TOP_RIGHT)
	panel.offset_left = -501
	panel.offset_top = 25
	panel.offset_right = -27
	panel.offset_bottom = 211
	panel.draw.connect(_tasks)
	gesture.set_anchors_preset(PRESET_CENTER_RIGHT)
	gesture.offset_left = -245
	gesture.offset_top = 6
	gesture.offset_right = -245
	gesture.offset_bottom = 6
	gesture.draw.connect(_circle)
	gesture.hide()


func quiet() -> void:
	var tw := breathing.create_tween()
	tw.tween_property(breathing, "volume_db", -50.0, 0.7)
	tw.tween_callback(breathing.stop)


func _process(_dt: float) -> void:
	if is_instance_valid(Game.player):
		var phase: float = Game.player.breath_clock*5.5
		border.modulate.a = (0.79 + 0.14*sin(phase) + 0.06*sin(phase*2)) * Game.player.fury


func _edges() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424
	var corners := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%4]
		var along := a.direction_to(b)
		var inward := -along.orthogonal()
		var width := 84.0 if i%2 else 60.0
		var red := Color("ad0013")
		for j in 2:
			var v := inward * (width if j == 0 else width * 0.38)
			border.draw_polygon(PackedVector2Array([a, b, b+v, a+v]),
				PackedColorArray([Color(red, 0.66), Color(red, 0.66), Color(red, 0), Color(red, 0)]))
		for j in int(a.distance_to(b)/43):
			var root := a.lerp(b, rng.randf())
			_vein(rng, root, inward.rotated(rng.randf_range(-0.94, 0.94)), rng.randf_range(20, width*1.5), 2)


func _vein(rng: RandomNumberGenerator, at: Vector2, dir: Vector2, length: float, depth: int) -> void:
	for j in 6:
		var end := at + dir.rotated(rng.randf_range(-0.66, 0.66)) * length/6
		var r := (depth+1) * (1.0-j/7.0)
		border.draw_line(at, end, Color(0.53, 0, 0.025, 0.22+0.12*r), maxf(0.6, r), true)
		if depth > 0 and j in [1, 3]:
			var branch := dir.rotated(rng.randf_range(0.48, 1.1) * (-1 if j == 1 else 1))
			_vein(rng, end, branch, length * 0.44, depth-1)
		at = end


func _tasks() -> void:
	panel.draw_rect(Rect2(Vector2.ZERO, panel.size), Color("170e15dc"))
	panel.draw_rect(Rect2(469, 0, 5, 186), SCARLET)
	panel.draw_string(title, Vector2(20, 26), "ЗАДАНИЕ", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, SCARLET)
	panel.draw_string(title, Vector2(408, 26), "%d / 3" % completed.count(true), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)
	panel.draw_string(title, Vector2(20, 58), "УБЕЙТЕ БАБОК ИЗОЩРЁННЕЕ", HORIZONTAL_ALIGNMENT_LEFT, -1, 28)
	panel.draw_line(Vector2(20, 72), Vector2(449, 72), Color(1, 1, 1, 0.23))
	for i in 3:
		var at := Vector2(29, 94 + i*34)
		var ink := DONE if completed[i] else Color.WHITE
		panel.draw_rect(Rect2(at - Vector2.ONE*8, Vector2.ONE*16), ink, false, 1.8)
		if completed[i]:
			panel.draw_polyline(PackedVector2Array([at+Vector2(-5,0), at+Vector2(-1,4), at+Vector2(6,-5)]), ink, 2.5, true)
		var line: String = TASKS[i]
		if i == 0 and not completed[i] and shot_progress > 0:
			line = "Ещё одну ногу, затем обе руки" if shot_progress == 1 else "Теперь отстрелите руки   %d / 2" % (shot_progress-2)
		panel.draw_string(body, at+Vector2(22, 7), Controls.fill(line), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)


func pull(index: int, dir: Vector2, amount: float, effort: float) -> void:
	step = index
	direction = dir
	travel = amount
	strain = effort
	gesture.show()
	gesture.queue_redraw()


func _circle() -> void:
	var tip := direction * 96
	var side := direction.orthogonal() * 10
	var pointer := tip - direction*15
	var knob := tip * travel
	gesture.draw_circle(Vector2.ZERO, 35, Color("1b0b17ad"))
	gesture.draw_arc(Vector2.ZERO, 35, 0, TAU, 48, Color(1, 1, 1, 0.68), 2, true)
	gesture.draw_arc(Vector2.ZERO, 35, -PI/2, -PI/2+TAU*strain, 48, SCARLET, 5, true)
	gesture.draw_line(direction*18, tip, Color.BLACK, 8, true)
	gesture.draw_line(direction*18, tip, GOLD, 4, true)
	gesture.draw_polyline(PackedVector2Array([pointer+side, tip, pointer-side]), GOLD, 5, true)
	gesture.draw_circle(knob, 16, Color(1, 0.96, 0.89, 0.68))
	gesture.draw_circle(knob, 16, SCARLET, false, 2, true)
	var caption := Controls.fill("Тяните с {fire}" if travel < 0.9 else "Держите {fire}")
	gesture.draw_rect(Rect2(-105, 119, 210, 38), Color("190d15d9"))
	gesture.draw_string(body, Vector2(-105, 145), "%s    %d/5" % [caption, step+1], HORIZONTAL_ALIGNMENT_CENTER, 210, 19)
