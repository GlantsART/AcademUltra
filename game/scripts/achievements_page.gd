extends Control
## The list of achievements on the card of the menu and of the pause (menu.gd): two columns, drawn once.

const Palette := preload("res://scripts/menu_palette.gd")
const COLUMN := 473.0
const GAP := 14.0
const ROW := 54.5
const PLATE := 50.0

var title_font: Font
var text_font: Font


func _init(headline: Font) -> void:
	title_font = headline
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Segoe UI", "Arial"])
	face.font_weight = 600
	text_font = face
	var rows := ceili(Achievements.LIST.size() / 2.0)
	custom_minimum_size = Vector2(COLUMN * 2.0 + GAP, rows * ROW)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var rows := ceili(Achievements.LIST.size() / 2.0)
	for i in Achievements.LIST.size():
		_row(Achievements.LIST[i], Vector2(floorf(float(i) / rows) * (COLUMN + GAP), (i % rows) * ROW))
	if Achievements.trial:
		draw_string(text_font, Vector2(COLUMN + GAP + 14, rows * ROW - 22), "Режим разработчика: пробный список, не сохраняется",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.ICE)


func _row(a: Dictionary, at: Vector2) -> void:
	var got: bool = Achievements.done.has(a.id)
	var secret: bool = a.get("hidden", false) and not got
	var slant := 10.0
	draw_colored_polygon(PackedVector2Array([at + Vector2(slant, 0), at + Vector2(COLUMN, 0),
		at + Vector2(COLUMN - slant, PLATE), at + Vector2(0, PLATE)]), Color(Palette.DEEP, 0.62) if got else Color(Palette.FIELD, 0.75))
	draw_colored_polygon(PackedVector2Array([at + Vector2(slant, 0), at + Vector2(slant + 5, 0),
		at + Vector2(5, PLATE), at + Vector2(0, PLATE)]), Palette.ICE if got else Palette.PLATE)
	badge(self, at + Vector2(38, PLATE * 0.5), 16.0, got)
	var x := at.x + 66.0
	var ink := Color.WHITE if got else Palette.DIM.lerp(Palette.FROST, 0.6)
	var title: String = "???" if secret else String(a.title).to_upper()
	draw_string(title_font, Vector2(x, at.y + 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
	var text: String = "Скрытое достижение" if secret else a.text
	draw_string(text_font, Vector2(x, at.y + 41), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.FROST if got else Palette.DIM)
	if a.has("count") and not got:
		draw_string(text_font, Vector2(at.x + COLUMN - 134, at.y + 41), "%d / %d" % [Achievements.counts.get(a.id, 0), a.count],
			HORIZONTAL_ALIGNMENT_RIGHT, 118, 16, Palette.ICE)

	if a.id == "genocide" and not got:
		draw_string(text_font, Vector2(at.x + COLUMN - 262, at.y + 22), Achievements.hunt_status(),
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
