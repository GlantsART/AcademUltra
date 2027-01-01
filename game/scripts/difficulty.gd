extends RefCounted
## The difficulty levels: every number that differs between them is here. Game.difficulty holds the chosen one,
## the rest of the game asks Game (granny_pace, crowd, has_checkpoints, fair_spawns).

enum { CASUAL, NORMAL, NIGHTMARE, ALEKSEI }

## id           goes into the save file and into --difficulty=<id>: do not rename (old saves say "aleskey", see find())
## pace         how fast grannies run, against the normal level
## crowd        how many grannies there are: in every wave, at once and in total
## kinds        how often the new kinds of grannies come, against the normal level (Director.pick_variant)
## checkpoints  false: nothing is saved, a death starts the whole game again
## fair         true: no granny appears close behind his back
## achievements false: none are given and the counters stand still (achievements.gd)
## help         true: marks over grannies, how many are left, a warning about one behind (casual_help.gd)
## info         [caption, value, good for the player] rows of the choice screen; no numbers there
const LEVELS := [
	{
		"id": "casual", "title": "Казуал",
		"pace": 0.75, "crowd": 1.0, "kinds": 1, "checkpoints": true, "fair": true, "achievements": false, "help": true,
		"info": [["Чекпоинты", "есть", true], ["Бабки", "медленные", true],
			["Толпа", "обычная", true], ["За спиной", "чисто", true],
			["Достижения", "нет", false]],
	},
	{
		"id": "normal", "title": "Нормисня",
		"pace": 1.0, "crowd": 1.0, "kinds": 1, "checkpoints": true, "fair": false, "achievements": true, "help": false,
		"info": [["Чекпоинты", "есть", true], ["Бабки", "нормальные", true],
			["Толпа", "обычная", true], ["За спиной", "опасно", false],
			["Достижения", "есть", true]],
	},
	{
		"id": "nightmare", "title": "Ночной Кошмар",
		"pace": 1.0, "crowd": 1.0, "kinds": 1, "checkpoints": false, "fair": false, "achievements": true, "help": false,
		"info": [["Чекпоинты", "нет", false], ["Бабки", "нормальные", true],
			["Толпа", "обычная", true], ["За спиной", "опасно", false],
			["Достижения", "есть", true]],
	},
	{
		"id": "aleksei", "title": "Alexey must die",
		"pace": 1.25, "crowd": 1.5, "kinds": 2, "checkpoints": false, "fair": false, "achievements": true, "help": false,
		"info": [["Чекпоинты", "нет", false], ["Бабки", "быстрые", false],
			["Толпа", "огромная", false], ["За спиной", "опасно", false],
			["Достижения", "есть", true]],
	},
]


## Level number by its id, -1 if there is no such level. The old id "aleskey" is the same level.
static func find(id: String) -> int:
	if id == "aleskey":
		id = "aleksei"
	return LEVELS.find_custom(func(level: Dictionary) -> bool: return level.id == id)
