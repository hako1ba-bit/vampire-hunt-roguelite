class_name Unit
extends RefCounted
## 隊員1人。レベルでHPと防御力が上がる（攻撃力はクラス強化で上がる）。

const LEVEL_MAX := 10

var uname := ""
var cls := "attacker"
var level := 1
var xp := 0
var max_hp := 1
var hp := 1
var defense := 0
var alive := true
var traits: Array[String] = []
var iron_used := false     # 鉄の意志をその日に使ったか


static func create(n: String, c: String, lv: int) -> Unit:
	var u := Unit.new()
	u.uname = n
	u.cls = c
	u.level = 1
	var keys: Array = P.TRAITS.keys()
	u.traits.append(keys[randi() % keys.size()])
	for i in range(lv - 1):
		u._level_up()
	u._recalc()
	u.hp = u.max_hp
	return u


func _recalc() -> void:
	var base: Dictionary = P.CLASSES[cls]
	max_hp = int(base.hp) + (level - 1) * 6
	defense = int(base.def) + (level - 1)
	if has_trait("tough"):
		max_hp = int(round(max_hp * 1.1))
	if has_trait("reckless"):
		defense = maxi(0, defense - 2)


func has_trait(t: String) -> bool:
	return traits.has(t)


func traits_text() -> String:
	var a: Array = []
	for t in traits:
		a.append(P.TRAITS[t].name)
	return "・".join(a) if a.size() > 0 else "なし"


func _level_up() -> void:
	level += 1
	_recalc()


func xp_to_next() -> int:
	return 30 * level


## 経験値を得る。レベルが上がったら true。
func gain_xp(v: int) -> bool:
	if level >= LEVEL_MAX:
		return false
	if has_trait("veteran"):
		v = int(ceil(v * 1.3))
	xp += v
	var up := false
	while level < LEVEL_MAX and xp >= xp_to_next():
		xp -= xp_to_next()
		var old_max := max_hp
		_level_up()
		hp += max_hp - old_max
		up = true
	return up


func class_name_ja() -> String:
	return P.CLASSES[cls].name


func color() -> Color:
	return P.CLASSES[cls].color


func label() -> String:
	return "%s（%s Lv%d）HP %d/%d" % [uname, class_name_ja(), level, hp, max_hp]
