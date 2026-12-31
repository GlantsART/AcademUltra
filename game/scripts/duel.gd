extends RefCounted
## Fixed-step rules shared by the two fighters. Distances are metres, times are seconds.
enum Move { IDLE, GUARD, CHARGE, JAB, HEAVY, KICK, DODGE, COUNTER, STUN }
enum Result { MISS, BLOCK, EVADE, HIT, BREAK, RIPOSTE }
const CHARGE_TIME := 0.72
const COUNTER_TIME := 0.34
const REACH := {Move.JAB: 1.97, Move.HEAVY: 2.17, Move.KICK: 2.42, Move.COUNTER: 2.85}
const DAMAGE := {Move.JAB: 4, Move.HEAVY: 16, Move.KICK: 6, Move.COUNTER: 17}
const ANTON_DAMAGE := {Move.JAB: 7, Move.KICK: 11}
const RECOVERY := {Move.JAB: 0.39, Move.HEAVY: 0.72, Move.KICK: 0.62, Move.COUNTER: 0.42}

class Fighter:
	var hp: int
	var action := Move.IDLE
	var age := 0.0
	var windup := 0.0
	var duration := 0.0
	var landed := false
	var counter := 0.0
	var dodge_cd := 0.0
	var push := Vector3.ZERO

	func _init(health: int) -> void:
		hp = health

	func ready() -> bool:
		return action == Move.IDLE or action == Move.GUARD

	func start(move: int, time := 0.0) -> void:
		action = move
		age = 0.0
		landed = false
		windup = time if REACH.has(move) else 0.0
		duration = time + float(RECOVERY.get(move, 0.0))
		if move == Move.DODGE:
			duration = 0.31
			dodge_cd = 0.55
		if move == Move.STUN or REACH.has(move):
			counter = 0.0

	func advance(dt: float) -> void:
		age += dt
		dodge_cd = maxf(0.0, dodge_cd - dt)
		counter = maxf(0.0, counter - dt)
		push = push.move_toward(Vector3.ZERO, dt * 22.0)
		if duration > 0 and age >= duration:
			start(Move.IDLE)

	func strikes() -> bool:
		return windup > 0 and not landed and age >= windup

	func swing() -> float:
		if windup <= 0:
			return 0.0
		return smoothstep(windup - 0.13, windup, age) * (1.0 - smoothstep(windup, windup + 0.29, age))

	func evade() -> bool:
		return action == Move.DODGE and age >= 0.035 and age < 0.195

var hero := Fighter.new(100)
const RIVAL_HP := 300
const CALM_TEMPO := 0.85   # her first phase: everything she does is this much slower
var rival := Fighter.new(RIVAL_HP)
var think := 0.55
var guard_time := 0.0
var sidestep := 0.0
var last_attack := Move.IDLE
var last_choice := Move.IDLE
var release_at := 0.0
var reaction := -1.0
var dash_side := 1.0
var previous := Move.IDLE
var repeats := 0


## The first half of her health: slower and without dashes. Then she fights in earnest.
func phase() -> int:
	return 1 if rival.hp * 2 > RIVAL_HP else 2


## Her clock against the hero's: multiply the time given to rival.advance() and decide().
func tempo() -> float:
	return CALM_TEMPO if phase() == 1 else 1.0


func _can_dodge() -> bool:
	return phase() == 2 and rival.dodge_cd <= 0 and last_choice != Move.DODGE


func command(pressed: bool, held: bool, guard: bool, kick: bool, dash: bool) -> void:
	if hero.counter > 0 and pressed:
		hero.start(Move.COUNTER, 0.075)
		return
	# A dash also breaks off a wind-up and the recovery of a blow that has already landed.
	if dash and hero.dodge_cd <= 0 and (hero.ready() or hero.action == Move.CHARGE or (hero.windup > 0 and hero.landed)):
		hero.start(Move.DODGE)
		return
	if hero.action == Move.CHARGE:
		if not held:
			hero.start(Move.HEAVY if hero.age >= CHARGE_TIME else Move.JAB, 0.14)
		return
	if not hero.ready():
		return
	if kick:
		hero.start(Move.KICK, 0.28)
	# The button is enough while held: a wind-up knocked down by her, or asked for too early, begins as soon as it can.
	elif pressed or (held and not guard and hero.counter <= 0):
		hero.start(Move.CHARGE if held else Move.JAB, 0.0 if held else 0.14)
	elif guard != (hero.action == Move.GUARD):
		hero.start(Move.GUARD if guard else Move.IDLE)


func _choose(move: int) -> void:
	last_choice = move
	think = randf_range(0.16, 0.57)
	sidestep = randf_range(-1.0, 1.0)
	if move == Move.DODGE:
		dash_side = 1.0 if randf() < 0.5 else -1.0
		rival.start(move)
		# Early, late and successful dodges all possible. Sometimes wastes the opening.
		think = randf_range(0.18, 0.42)
	elif move == Move.GUARD:
		rival.start(move, randf_range(0.4, 0.95))
	else:
		last_attack = move
		if move == Move.HEAVY:
			release_at = randf_range(CHARGE_TIME, 1.06)
			rival.start(Move.CHARGE)
		else:
			rival.start(move, randf_range(0.31, 0.47) if move == Move.JAB else randf_range(0.43, 0.64))


func decide(dt: float, distance: float) -> void:
	if rival.ready() or rival.action == Move.DODGE or rival.action == Move.STUN:
		think -= dt
	guard_time = guard_time + dt if hero.action == Move.GUARD else 0.0
	if rival.action == Move.CHARGE and rival.age >= release_at:
		rival.start(Move.HEAVY, 0.15)
	if rival.counter > 0 and think <= 0 and last_attack != Move.COUNTER:
		think = randf_range(0.36, 0.65)
		if randf() < 0.64:
			rival.start(Move.COUNTER, 0.09)
			last_attack = Move.COUNTER
		return
	# React only to a visible wind-up, once per attack, after a fallible delay.
	if hero.action == Move.CHARGE or (hero.windup > 0 and not hero.landed):
		if reaction < 0:
			reaction = randf_range(0.035, 0.16) if repeats >= 2 else randf_range(0.07, 0.32)
		reaction -= dt
		if reaction <= 0:
			reaction = INF
			if rival.ready() and distance < 2.6 and randf() < (0.88 if repeats >= 2 else 0.69):
				if hero.action == Move.CHARGE and hero.age > 0.12 and last_attack != Move.JAB and randf() < 0.55:
					_choose(Move.JAB)
				elif _can_dodge() and (randf() < 0.42 or last_choice == Move.GUARD):
					_choose(Move.DODGE)
				elif last_choice != Move.GUARD:
					_choose(Move.GUARD)
	else:
		reaction = -1
	if rival.action != Move.IDLE or think > 0 or distance > 2.32:
		return
	# When Anton keeps throwing the same punch, anticipate the next one instead
	# of starting a long wind-up in the middle of his flurry.
	if repeats >= 2 and previous in [Move.JAB, Move.KICK] and randf() < 0.78:
		if _can_dodge():
			_choose(Move.DODGE)
			return
		if last_choice != Move.GUARD:
			_choose(Move.GUARD)
			return
	var options := [Move.JAB, Move.JAB, Move.JAB, Move.KICK, Move.KICK, Move.HEAVY, Move.HEAVY]
	if guard_time > 0.25:
		options.append_array([Move.HEAVY, Move.HEAVY, Move.KICK])
	elif last_choice != Move.GUARD and repeats < 2:
		options.append(Move.GUARD)
	if _can_dodge():
		options.append(Move.DODGE)
	options = options.filter(func(m): return m != last_attack)
	_choose(options.pick_random())


## Resolve once at contact. An interrupted charge has no pending damage.
func contact(attacker: Fighter, target: Fighter, distance: float, facing: bool) -> int:
	attacker.landed = true
	var move := attacker.action
	if attacker == hero:
		repeats = repeats + 1 if move == previous else 0
		previous = move
	if not facing or (target.action == Move.COUNTER and not target.landed):
		return Result.MISS
	# A backwards dodge can already have taken her/him out of reach at contact.
	var extra := 0.7 if target.evade() else 0.0
	if distance > float(REACH[move]) + extra:
		return Result.MISS
	if move != Move.COUNTER:
		if target.evade():
			target.counter = COUNTER_TIME
			return Result.EVADE
		if target.action == Move.GUARD and move != Move.HEAVY:
			return Result.BLOCK
	var broken := target.action == Move.GUARD
	var damage := int(DAMAGE[move])
	if attacker == hero:
		damage = int(ANTON_DAMAGE.get(move, damage))
	else:
		damage = roundi(damage * 0.46)
	# developer immortality: the hero's health does not go below 1
	target.hp = maxi(1 if target == hero and Game.cheat(&"god") else 0, target.hp - damage)
	target.start(Move.STUN, 0.35 if move == Move.HEAVY else 0.18)
	if move == Move.COUNTER:
		return Result.RIPOSTE
	return Result.BREAK if broken else Result.HIT
