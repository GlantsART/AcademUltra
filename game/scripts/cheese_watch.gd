class_name CheeseWatch
extends Node
## Punishment for "cheese": shooting grannies from a roof / a height. Kills made while the player is elevated
## (the last floor he stood on was outdoors and above HEIGHT) are counted; at KILLS of them an FPV drone is sent.
## The counter is cleared after RESET_TIME seconds clearly away from high ground: on an indoor floor, on a floor
## at or below HEIGHT, or in the air with the feet below HEIGHT (ground hops, dashes, a jump off a roof).
## The clock stands still while the feet are above HEIGHT without a high floor under them (jumping towards a roof)
## and restarts from zero on every touch of a high floor.

const Bottle := preload("res://scripts/kinds/moon_bottle.gd")
const HEIGHT := 2.5       # feet above this on the floor = high ground (porch canopies start at 2.8: grannies cannot reach him there)
const KILLS := 5          # kills from a height that call the drone
const RESET_TIME := 5.0   # seconds away from high ground that clear the counter

var cheese_kills := 0
var elevated := false
var _low_t := 0.0


func _ready() -> void:
	# after the player's own physics step, so is_on_floor() and the position are those of this tick
	process_physics_priority = 100
	Game.kills_changed.connect(_on_kills_changed)


func _physics_process(delta: float) -> void:
	if _exempt():
		cheese_kills = 0
		_low_t = 0.0
		return
	var p := _player()
	if p == null or Game.state != Game.State.PLAY:
		return  # dead, in the car, intro, scene being reloaded: nothing is tracked
	_refresh_floor(p)
	var feet := p.global_position.y
	if p.is_on_floor():
		if elevated:
			_low_t = 0.0
		else:
			_tick_reset(delta)
	elif feet <= HEIGHT:
		_tick_reset(delta)
	# airborne above HEIGHT: the clock waits
	# the drone could not start earlier (a rescue was under way): it follows once the way is free
	if cheese_kills >= KILLS:
		_try_launch()


## The elevation follows the floor touched in the current tick; in the air the last touch stays.
func _refresh_floor(p: Player) -> void:
	if p.is_on_floor() or p.mount:   # behind a gun nothing moves the body: is_on_floor() keeps its old answer
		# Upstairs in the school, enemies can reach the same floor by the stairs.
		var map := Game.map as MapBuilder
		elevated = p.global_position.y > HEIGHT and not (map and map.indoors(p.global_position))


func _tick_reset(delta: float) -> void:
	if cheese_kills <= 0:
		_low_t = 0.0
		return
	_low_t += delta
	if _low_t >= RESET_TIME:
		cheese_kills = 0
		_low_t = 0.0


func _on_kills_changed(_kills: int) -> void:
	if _exempt() or Bottle.self_lit:   # a moonshiner that blew herself up is not his doing
		return
	var p := _player()
	if Game.state != Game.State.PLAY or p == null:
		return
	# Weapons / grannies act after Player.move_and_slide() but before our own tick: take this tick's floor now
	_refresh_floor(p)
	if not elevated:
		return
	cheese_kills += 1
	if cheese_kills >= KILLS:
		_try_launch()


## Developer cheats (god mode, flight) switch the drone off.
func _exempt() -> bool:
	return Game.cheat(&"god") or Game.flying()


## The player while he can be judged: alive, on foot (the car disables him).
func _player() -> Player:
	var p := Game.player as Player
	if p == null or not is_instance_valid(p) or p.is_dead or p.process_mode == Node.PROCESS_MODE_DISABLED:
		return null
	return p


func _try_launch() -> void:
	if Game.intervention == "" and _player() != null:
		launch_drone()


## Sends the drone at the player right now (also used by --drone in debug_tools). Does nothing if another
## intervention is under way or the player cannot be hit.
func launch_drone() -> void:
	var p := _player()
	if p == null or Game.intervention != "" or Game.main == null:
		return
	Game.intervention = "drone"
	cheese_kills = 0  # the count is spent: no second drone if this one is cancelled (car)
	var drone := FpvDrone.new()
	drone.name = "FpvDrone"
	Game.main.add_child(drone)
	drone.start(p)
