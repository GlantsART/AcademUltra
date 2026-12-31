extends Control
## The duel on the screen: her big red health bar at the top, the moves on blue cards at the left. A card goes once
## its move has been made, like in the tutorial.

const HintCard := preload("res://scripts/hint_card.gd")
const M := preload("res://scripts/duel.gd").Move
const DONE_TIME := 0.55   # the card stays as ice, then fades
const BAR := Vector2(720, 38)   # clear of the cards and of an achievement in the right corner
const TOP := 58.0
const PAD := 5.0
const MOVES := [
	[M.JAB, "{fire}", "удар", ""],
	[M.HEAVY, "{fire}", "держать: тяжёлый удар", "Отпусти на «ПРОБИТИЕ!»:\nпробивает блок"],
	[M.GUARD, "{block}", "блок", "Не спасает от тяжёлого удара"],
	[M.KICK, "{kick}", "пинок", "Отталкивает бабку"],
	[M.DODGE, "{dash}", "уклонение", "Увернулся от удара — сразу {fire}:\nконтрудар"],
]

var title: Label
var amount: Label
var cards := VBoxContainer.new()
var _left := {}                # move -> its card, still to be done
var _fill := ColorRect.new()
var _lost := ColorRect.new()   # the part just knocked off, drains after the blow


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.09, 0.02, 0.03, 0.85)
	look.border_color = Color(0.02, 0.02, 0.04, 0.9)
	look.set_border_width_all(3)
	look.set_corner_radius_all(5)
	frame.add_theme_stylebox_override("panel", look)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_preset(Control.PRESET_CENTER_TOP)
	frame.offset_left = -BAR.x * 0.5
	frame.offset_right = BAR.x * 0.5
	frame.offset_top = TOP
	frame.offset_bottom = TOP + BAR.y
	add_child(frame)
	_lost.color = Color("ffd0b0")
	_fill.color = Color("d81f26")
	for part: ColorRect in [_lost, _fill]:
		part.position = Vector2(PAD, PAD)
		part.size = BAR - Vector2(PAD, PAD) * 2.0
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(part)
	var shine := ColorRect.new()   # a lighter upper edge, over the fill only
	shine.color = Color(1, 1, 1, 0.16)
	shine.set_anchors_preset(Control.PRESET_TOP_WIDE)
	shine.offset_bottom = 9
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.add_child(shine)
	var half := ColorRect.new()   # the second phase begins here
	half.color = Color(0.02, 0.02, 0.04, 0.9)
	half.position = Vector2(BAR.x * 0.5 - 2, PAD)
	half.size = Vector2(4, BAR.y - PAD * 2.0)
	half.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(half)
	title = _caption("БАБКА", 34, Game.hud._font_title)
	title.position = Vector2(2, -45)
	frame.add_child(title)
	amount = _caption("", 24, Game.hud._font_text)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.position = Vector2(BAR.x - 242, -37)
	amount.size.x = 240
	frame.add_child(amount)

	cards.position = Vector2(24, 24)
	cards.add_theme_constant_override("separation", 10)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cards)
	for move: Array in MOVES:
		var card := HintCard.new()
		cards.add_child(card)
		card.fill([[move[1], move[2]]], move[3])
		_left[move[0]] = card


func _caption(text: String, font_size: int, font: Font) -> Label:
	var l: Label = Game.hud._label(text, font_size, Color.WHITE, font)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	return l


func health(hp: int, full: int) -> void:
	amount.text = "%d / %d" % [hp, full]
	_fill.size.x = (BAR.x - PAD * 2.0) * hp / full


## Anton has made this move: its card turns to ice and goes, those below slide up.
func done(move: int) -> void:
	if not _left.has(move):
		return
	var card: HintCard = _left[move]
	_left.erase(move)
	card.freeze()
	var tw := card.create_tween()
	tw.tween_interval(DONE_TIME)
	tw.tween_property(card, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func() -> void:
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size.y = card.size.y
		cards.add_child(gap)
		cards.move_child(gap, card.get_index())
		card.hide()
		card.queue_free()
		var close := gap.create_tween()
		close.tween_property(gap, "custom_minimum_size:y", 0.0, 0.2)
		close.tween_callback(gap.queue_free))


## Her second half: she is angry, the bar burns brighter.
func rage() -> void:
	title.text = "БАБКА В ЯРОСТИ"
	_fill.color = Color("ff2a1c")


func _process(delta: float) -> void:
	_lost.size.x = maxf(_fill.size.x, _lost.size.x - delta * 130.0)
