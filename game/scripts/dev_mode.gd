extends RefCounted
## Developer mode (secret: see menu.gd). Game.dev holds it; null in the ordinary game, so nothing here changes it.
## The switches are set from dev_menu.gd (pause). Nothing is written to the route file while it is on.

var god := false           # player.kill() does nothing and grannies cannot catch him
var fly := false           # WASD along the view, Space up, Ctrl down, Shift faster, no gravity
var noclip := false        # flight through walls too
var endless_dash := false  # dash charges are always full
var endless_ammo := false  # no gun spends ammo or reloads, the raid's weapons too; the light sword's throw and choke need no rest
var random_spawns := true  # ambient, avenue and scooter grannies come
var checkpoints := true    # the route is remembered (Game.respawn), a death returns there
