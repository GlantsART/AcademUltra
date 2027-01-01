extends RefCounted
## The keys of the game: names for the texts, the changes made on the page "Управление" (menu.gd), their place in
## preferences.cfg. The defaults are those of project.godot. The mouse wheel (other gun, kick) and Esc are fixed.

## [action, its name on the page], in the order of the page: the left column, then the right one.
const ACTIONS := [
	["move_forward", "Вперёд, газ"], ["move_back", "Назад, тормоз"], ["move_left", "Влево"], ["move_right", "Вправо"],
	["jump", "Прыжок"], ["dash", "Рывок, уворот"], ["slide", "Скольжение, присед"], ["handbrake", "Ручник в машине"],
	["interact", "Действие"], ["skip", "Пропустить реплику"],
	["fire", "Огонь, удар"], ["reload", "Перезарядка"], ["weapon_1", "Дробовик"], ["weapon_2", "АК-74"],
	["weapon_3", "Спецоружие"], ["inspect", "Осмотреть оружие"], ["piss", "Струя"], ["block", "Блок в поединке"],
	["kick", "Пинок"], ["saber_throw", "Бросок меча"], ["hide_hints", "Выключить подсказки"],
]
const SECTION := "controls"
const MOUSE := {MOUSE_BUTTON_LEFT: "ЛКМ", MOUSE_BUTTON_RIGHT: "ПКМ", MOUSE_BUTTON_MIDDLE: "Колесо",
	MOUSE_BUTTON_XBUTTON1: "Мышь 4", MOUSE_BUTTON_XBUTTON2: "Мышь 5"}
const KEYS := {KEY_SPACE: "Пробел", KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓", KEY_COMMA: ",", KEY_PERIOD: ".",
	KEY_SLASH: "/", KEY_BACKSLASH: "\\", KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]",
	KEY_MINUS: "-", KEY_EQUAL: "=", KEY_QUOTELEFT: "Ё", KEY_KP_ENTER: "Num Enter"}

static var _defaults := {}   # action -> code


## The saved keys go into the InputMap. Called once, by Prefs.
static func setup(config: ConfigFile) -> void:
	for row in ACTIONS:
		var action: String = row[0]
		_defaults[action] = code_of(_event(action))
		var saved := String(config.get_value(SECTION, action, ""))
		if saved != "" and event_of(saved) != null:
			_put(action, saved)
	for row in ACTIONS:
		if code_of(_event(row[0])) == _defaults[row[0]]:
			_put(row[0], _free_code(row[0]))


## The usual key of an action he has not touched, or, if he gave it to another one before this action was in the game, the
## key that one has left (and so on, if somebody has that too).
static func _free_code(action: String) -> String:
	var code: String = _defaults[action]
	for step in ACTIONS.size():
		var holder := ""
		for row in ACTIONS:
			if row[0] != action and code_of(_event(row[0])) == code and _clash(action, row[0]):
				holder = row[0]
		if holder == "":
			break
		code = _defaults[holder]
	return code


static func save(config: ConfigFile) -> void:
	for row in ACTIONS:
		var code := code_of(_event(row[0]))
		if code != _defaults[row[0]]:
			config.set_value(SECTION, row[0], code)
		elif config.has_section_key(SECTION, row[0]):
			config.erase_section_key(SECTION, row[0])


static func reset() -> void:
	for action in _defaults:
		_put(action, _defaults[action])


## A key or a mouse button as text: "k87", "m1". "" for anything else.
static func code_of(event: InputEvent) -> String:
	if event is InputEventKey:
		return "k%d" % (event.physical_keycode if event.physical_keycode else event.keycode)
	if event is InputEventMouseButton:
		return "m%d" % event.button_index
	return ""


static func event_of(code: String) -> InputEvent:
	var number := code.substr(1).to_int()
	if number <= 0:
		return null
	if code.begins_with("k"):
		var key := InputEventKey.new()
		key.physical_keycode = number as Key
		key.device = -1   # any keyboard
		return key
	if code.begins_with("m"):
		var button := InputEventMouseButton.new()
		button.button_index = number as MouseButton
		button.device = -1
		return button
	return null


## Esc is the pause, the wheel changes the gun, the Windows key belongs to the system.
static func allowed(event: InputEvent) -> bool:
	if event is InputEventKey:
		return not (event.physical_keycode in [KEY_ESCAPE, KEY_META, KEY_NONE])
	return event is InputEventMouseButton and MOUSE.has(event.button_index)


## The hand brake cannot take a key of the driving itself: who holds it, "" if it may.
static func refused(action: String, event: InputEvent) -> String:
	if action == "handbrake":
		for row in ACTIONS:
			if row[0] != action and code_of(_event(row[0])) == code_of(event) and _clash(action, row[0]):
				return row[0]
	return ""


## Gives the action a new key. Those that had it get the old one; returns the ids of all that changed besides it.
static func assign(action: String, event: InputEvent) -> Array[String]:
	var code := code_of(event)
	var old := code_of(_event(action))
	var changed: Array[String] = []
	if code == old:
		return changed
	for row in ACTIONS:
		if row[0] != action and code_of(_event(row[0])) == code and _clash(action, row[0]):
			changed.append(row[0])
	for other in changed:
		_put(other, old)
	_put(action, code)
	# the old key may be the one the hand brake shares with it, and the newcomer drives: the brake goes with the action
	for row in ACTIONS:
		if row[0] != "handbrake" and code_of(_event(row[0])) == code_of(_event("handbrake")) and _clash("handbrake", row[0]):
			_put("handbrake", code)
			changed.append("handbrake")
			break
	return changed


## The hand brake is only for the car: it may share a key with what is done on foot.
static func _clash(a: String, b: String) -> bool:
	if a == "handbrake" or b == "handbrake":
		var other := b if a == "handbrake" else a
		return other.begins_with("move_") or other == "skip"
	return true


static func title(action: String) -> String:
	for row in ACTIONS:
		if row[0] == action:
			return row[1]
	return action


## The name of the action's key for a text: "E", "Пробел", "ЛКМ".
static func key(action: String) -> String:
	var event := _event(action)
	if event is InputEventMouseButton:
		return MOUSE.get(event.button_index, "Мышь %d" % event.button_index)
	if event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		return KEYS.get(code, OS.get_keycode_string(code).replace("Kp ", "Num "))
	return "—"


## Puts the keys into a text: "[{interact}] Открыть дверь".
static func fill(text: String) -> String:
	if not "{" in text:
		return text
	for row in ACTIONS:
		var mark := "{%s}" % row[0]
		if mark in text:
			text = text.replace(mark, key(row[0]))
	return text


static func _event(action: String) -> InputEvent:
	var events := InputMap.action_get_events(action)
	return events[0] if not events.is_empty() else null


static func _put(action: String, code: String) -> void:
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event_of(code))
