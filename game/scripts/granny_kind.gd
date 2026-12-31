class_name GrannyKind
extends RefCounted

const JAR := 4
const MOON := 5
const ELDER := 6
const BASIN := 7
const NAMES := ["jar", "moon", "elder", "basin"]

static var _scripts: Dictionary[int, GDScript] = {}

var g: Granny


static func make(granny: Granny) -> GrannyKind:
	var variant := granny.variant
	if variant < JAR or variant > BASIN:
		return null
	if not _scripts.has(variant):
		var path := "res://scripts/kinds/%s.gd" % NAMES[variant - JAR]
		if not ResourceLoader.exists(path):
			return null
		var script := load(path) as GDScript
		if script == null:
			return null
		_scripts[variant] = script
	var kind: GrannyKind = _scripts[variant].new()
	kind.g = granny
	return kind


func setup() -> void:
	pass


func joined_raid() -> void:
	pass


func chase(_delta: float, _goal: Vector3, _dist: float) -> bool:
	return false


func act(_delta: float, _goal: Vector3, _dist: float) -> float:
	return 0.0


func hit(_part: String, _damage: float, _dir: Vector3, _point: Vector3) -> bool:
	return false


func animate(_delta: float) -> void:
	pass


func blinded() -> void:
	pass


func wet() -> void:
	pass


func died() -> void:
	pass
