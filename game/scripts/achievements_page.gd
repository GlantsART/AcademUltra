extends Control
## The list of achievements for the menu and the pause (menu.gd): two columns, drawn once, longer than the card and
## therefore inside a ScrollContainer. New ones go into Achievements.LIST, the page grows by itself.

const Palette := preload("res://scripts/menu_palette.gd")
const COLUMN := 463.0
const GAP := 14.0
const ROW := 66.0
const PLATE := 59.0
const TITLE_PX := 20
const TEXT_PX := 17

var title_font: Font
var text_font: Font


func _init(headline: Font) -> void:
	title_font = headline
	text_font = make_text_font()
	custom_minimum_size = Vector2(COLUMN * 2.0 + GAP, ceili(Achievements.LIST.size() / 2.0) * ROW - ROW + PLATE)
	mouse_filter = MOUSE_FILTER_IGNORE


static func make_text_font() -> Font:
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Segoe UI", "Arial"])
	face.font_weight = 600
	return face


func _draw() -> void:
	var rows := ceili(Achievements.LIST.size() / 2.0)
	for i in Achievements.LIST.size():
		_row(Achievements.LIST[i], Vector2(floorf(float(i) / rows) * (COLUMN + GAP), (i % rows) * ROW))


func _row(a: Dictionary, at: Vector2) -> void:
	var got: bool = Achievements.done.has(a.id)
	var secret: bool = a.get("hidden", false) and not got
	var slant := 10.0
	draw_colored_polygon(PackedVector2Array([at + Vector2(slant, 0), at + Vector2(COLUMN, 0),
		at + Vector2(COLUMN - slant, PLATE), at + Vector2(0, PLATE)]), Color(Palette.DEEP, 0.62) if got else Color(Palette.FIELD, 0.75))
	draw_colored_polygon(PackedVector2Array([at + Vector2(slant, 0), at + Vector2(slant + 5, 0),
		at + Vector2(5, PLATE), at + Vector2(0, PLATE)]), Palette.ICE if got else Palette.PLATE)
	badge(self, at + Vector2(39, PLATE * 0.5), 18.0, got)
	var x := at.x + 68.0
	var ink := Color.WHITE if got else Palette.DIM.lerp(Palette.FROST, 0.6)
	var title: String = "???" if secret else String(a.title).to_upper()
	draw_string(title_font, Vector2(x, at.y + 26), title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_PX, ink)
	var text: String = "Скрытое достижение" if secret else a.text
	draw_string(text_font, Vector2(x, at.y + 48), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX, Palette.FROST if got else Palette.DIM)
	if a.has("count") and not got:
		draw_string(text_font, Vector2(at.x + COLUMN - 134, at.y + 48), "%d / %d" % [Achievements.counts.get(a.id, 0), a.count],
			HORIZONTAL_ALIGNMENT_RIGHT, 118, TEXT_PX, Palette.ICE)
	if a.id == "genocide" and not got:
		draw_string(text_font, Vector2(at.x + COLUMN - 262, at.y + 25), Achievements.hunt_status(),
			HORIZONTAL_ALIGNMENT_RIGHT, 250, 16, Palette.ICE if Game.spared == 0 else Palette.DIM)


## A round of ice with a snowflake; not done yet: only its dark place. Also on the card of achievement_toast.gd.
static func badge(canvas: CanvasItem, at: Vector2, r: float, got: bool) -> void:
	canvas.draw_circle(at, r, Palette.DEEP if got else Palette.INK, true, -1.0, true)
	canvas.draw_arc(at, r, 0.0, TAU, 40, Palette.FROST if got else Palette.PLATE, r * 0.1, true)
	var ink := Palette.SNOW if got else Palette.PLATE
	var width := r * 0.11
	for i in 6:
		var dir := Vector2.UP.rotated(i * TAU / 6.0)
		canvas.draw_line(at, at + dir * r * 0.72, ink, width, true)
		for side: float in [-1.0, 1.0]:
			canvas.draw_line(at + dir * r * 0.4, at + dir * r * 0.4 + dir.rotated(side * PI / 3.6) * r * 0.27, ink, width, true)


## The line over the list: how many are done and a bar of ice. Hidden ones are counted apart (Achievements.summary).
class Summary extends Control:
	var font: Font

	func _init(text: Font) -> void:
		font = text
		custom_minimum_size = Vector2(COLUMN * 2.0 + GAP, 44)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := Achievements.summary()
		draw_string(font, Vector2(4, 19), "Получено: %d из %d" % [s.open, s.open_total], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		draw_string(font, Vector2(262, 19), "Скрытых: %d из %d" % [s.hidden, s.hidden_total], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Palette.DIM)
		var note := ""
		if is_instance_valid(Game.main) and not Game.gives_achievements():   # in the menu the last level means nothing
			note = "На «Казуале» достижения не выдаются"
		elif Achievements.trial:
			note = "Режим разработчика: не сохраняется"
		draw_string(font, Vector2(size.x - 420, 19), note, HORIZONTAL_ALIGNMENT_RIGHT, 416, 17, Palette.ICE)
		var bar := Rect2(0, 30, size.x, 11)
		draw_rect(bar, Palette.PLATE)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(s.percent / 100.0, 1.0), bar.size.y)), Palette.FROST if s.percent > 100 else Palette.ICE)
