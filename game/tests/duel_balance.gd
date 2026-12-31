extends SceneTree
## Headless combat sample at boxing distance. No perfect play or frame-by-frame lookahead.
## godot --headless --path game --script res://tests/duel_balance.gd
## The rules use the Game autoload: they are loaded at run time, --script mode cannot compile them earlier.
var Duel: GDScript
var M: Dictionary
const DT := 1.0 / 60.0
const RUNS := 100


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Duel = load("res://scripts/duel.gd")
	M = Duel.Move
	for style in ["mixed", "mash", "idle"]:
		var total := 0.0
		var wins := 0
		var won_time := 0.0
		for i in RUNS:
			seed(1200 + i)
			var t := sample(style)
			if t > 0:
				wins += 1
				won_time += t
			total += absf(t)
		print(style, " mean=%.1fs wins=%d/%d win time=%.1fs" % [total / RUNS, wins, RUNS, won_time / maxi(wins, 1)])
	quit()


func sample(style: String) -> float:
	var d = Duel.new()
	var h = d.hero
	var b = d.rival
	var think := 0.4
	var hold := 0.0
	var guard := false
	var responded := false
	for tick in 10800:
		h.advance(DT)
		b.advance(DT * d.tempo())
		think -= DT
		hold -= DT
		var press := false
		var dash := false
		var kick := false
		if style == "mixed":
			if h.counter > 0.0 and h.counter < 0.16:
				press = true
			elif h.ready() and think <= 0:
				think = randf_range(0.12, 0.28)
				if (b.action == M.CHARGE or (b.windup > 0 and not b.landed)) and b.age > 0.14:
					if not responded:
						responded = true
						var r := randf()
						dash = r < 0.35
						guard = not dash and r < 0.86
						press = not dash and not guard
						think = 0.34
				else:
					responded = false
					guard = false
					kick = randf() < 0.24
					press = not kick
					if press:
						hold = 0.8 if randf() < (0.64 if b.action == M.GUARD else 0.19) else 0.08
		elif style == "mash":
			press = tick % 10 == 0
		d.command(press, hold > 0, guard, kick, dash)
		d.decide(DT * d.tempo(), 1.65)
		if h.strikes():
			d.contact(h, b, 1.65, randf() < 0.95)
		if b.strikes():
			d.contact(b, h, 1.65, true)
		if h.hp == 0 or b.hp == 0:
			return tick * DT * (1 if b.hp == 0 else -1)
	return -180.0
