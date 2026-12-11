class_name Unit
extends RefCounted
## 隊員1人。成長はこの隊員だけのもの：Lvが上がるたびに成長を2択で選び、Lv5で上位クラスに転職する。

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
# 成長で選んだぶん
var atk_bonus := 0
var hp_bonus := 0
var def_bonus := 0
var heal_bonus := 0
var weak_bonus := 0.0      # 弱点ダメージ倍率の上乗せ
var promoted := false      # 上位クラスに転職済み
var growth_log: Array[String] = []   # 選んだ成長の履歴（カード表示用）
var pending_ups := 0       # まだ選んでいない成長の回数


static func create(n: String, c: String, lv: int) -> Unit:
	var u := Unit.new()
	u.uname = n
	u.cls = c
	u.level = 1
	var keys: Array = P.TRAITS.keys()
	u.traits.append(keys[randi() % keys.size()])
	# 最初からLvが高い傭兵は、成長をランダムに選び済み
	for i in range(lv - 1):
		u.level += 1
		var opts := u.growth_options()
		u.apply_growth(opts[randi() % opts.size()])
	u._recalc()
	u.hp = u.max_hp
	return u


func _recalc() -> void:
	var base: Dictionary = P.CLASSES[cls]
	max_hp = int(base.hp) + (level - 1) * P.LV_HP + hp_bonus
	defense = maxi(0, int(base.def) + def_bonus)
	if promoted:
		max_hp += int(P.PROMOTIONS[cls].hp)
	if has_trait("tough"):
		max_hp = int(round(max_hp * 1.1))
	if has_trait("reckless"):
		defense = maxi(0, defense - 2)


## 素の攻撃力（特性の条件つきの分は Game.attack_of で足す）
func base_attack() -> int:
	var a := int(P.CLASSES[cls].atk) + (level - 1) * P.LV_ATK + atk_bonus
	if promoted:
		a += int(P.PROMOTIONS[cls].atk)
	return a


func heal_power() -> int:
	var h := int(P.CLASSES[cls].get("heal", 0))
	if h <= 0:
		return 0
	h += heal_bonus
	if promoted:
		h *= 2
	return h


func weak_mult() -> float:
	var m := 2.0 if has_trait("hunter") else P.WEAK_MULT
	if promoted and cls == "shooter":
		m += 0.5
	return m + weak_bonus


func has_trait(t: String) -> bool:
	return traits.has(t)


func traits_text() -> String:
	var a: Array = []
	for t in traits:
		a.append(P.TRAITS[t].name)
	return "・".join(a) if a.size() > 0 else "なし"


## 次のLvアップで選べる成長。Lv5で転職できる。[{id, name, desc}]
func growth_options() -> Array:
	if level == P.PROMOTE_LV and not promoted:
		var pr: Dictionary = P.PROMOTIONS[cls]
		return [{"id": "promote", "name": "転職：%s" % pr.name, "desc": pr.desc}]
	# 候補は「攻め」「守り」「クラス専用」「特性」の系統に分け、2択は必ず別の系統から出す。
	# 同じ系統（例：最大HPと最大HP＋防御）が並ぶと、片方が上位互換になって選ぶ意味がないため。
	var groups := {
		"attack": [{"id": "atk", "name": "腕を磨く", "desc": "攻撃+%d" % P.GROW_ATK}],
		"guard": [{"id": "hp", "name": "体を鍛える", "desc": "最大HP+%d" % P.GROW_HP},
			{"id": "def", "name": "身のこなし", "desc": "防御+%d" % P.GROW_DEF}],
	}
	match cls:
		"priest":
			groups["class"] = [{"id": "heal", "name": "祈りを深める", "desc": "回復量+%d" % P.GROW_HEAL}]
		"shooter":
			groups["class"] = [{"id": "weak", "name": "急所を見抜く", "desc": "弱点ダメージ+%d%%" % int(P.GROW_WEAK * 100)}]
		"attacker":
			groups["class"] = [{"id": "reckless_up", "name": "捨て身", "desc": "攻撃+%d・防御-%d" % [P.GROW_RECKLESS_ATK, P.GROW_RECKLESS_DEF]}]
	var free: Array = []
	for t in P.TRAITS:
		if not has_trait(t):
			free.append(t)
	if not free.is_empty() and traits.size() < 3:
		var t: String = free[randi() % free.size()]
		groups["trait"] = [{"id": "trait:" + t, "name": "特性「%s」" % P.TRAITS[t].name, "desc": P.TRAITS[t].desc}]
	var keys: Array = groups.keys()
	keys.shuffle()
	var out: Array = []
	for k in keys.slice(0, 2):
		var g: Array = groups[k]
		out.append(g[randi() % g.size()])
	return out


func apply_growth(o: Dictionary) -> void:
	var id: String = o.id
	match id:
		"atk":
			atk_bonus += P.GROW_ATK
		"hp":
			hp_bonus += P.GROW_HP
		"def":
			def_bonus += P.GROW_DEF
		"heal":
			heal_bonus += P.GROW_HEAL
		"weak":
			weak_bonus += P.GROW_WEAK
		"reckless_up":
			atk_bonus += P.GROW_RECKLESS_ATK
			def_bonus -= P.GROW_RECKLESS_DEF
		"promote":
			promoted = true
		_:
			if id.begins_with("trait:"):
				traits.append(id.substr(6))
	growth_log.append(o.name)
	var old_max := max_hp
	_recalc()
	hp = mini(max_hp, hp + maxi(0, max_hp - old_max))


func xp_to_next() -> int:
	return P.XP_BASE * level


## 経験値を得る。上がったLvの数を返す（成長はあとで選ぶ）。
func gain_xp(v: int, mult: float = 1.0) -> int:
	if level >= LEVEL_MAX:
		return 0
	if has_trait("veteran"):
		v = int(ceil(v * 1.3))
	v = int(ceil(v * mult))
	xp += v
	var ups := 0
	while level < LEVEL_MAX and xp >= xp_to_next():
		xp -= xp_to_next()
		var old_max := max_hp
		level += 1
		_recalc()
		hp += max_hp - old_max
		ups += 1
	return ups


func class_name_ja() -> String:
	if promoted:
		return P.PROMOTIONS[cls].name
	return P.CLASSES[cls].name


func color() -> Color:
	return P.CLASSES[cls].color


func label() -> String:
	return "%s（%s Lv%d）HP %d/%d" % [uname, class_name_ja(), level, hp, max_hp]
