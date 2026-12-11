extends SceneTree
## 成長の2択で、同じステータスを上げる候補が並ばないかを全パターン確かめる。
## godot --headless -s res://tests/growth_pairs.gd

# 候補ごとに「良くなるもの」。2択でこれが重なったら失敗。
const STATS := {
	"atk": ["攻撃"], "hp": ["最大HP"], "def": ["防御"], "heal": ["回復"], "weak": ["弱点ダメージ"],
	"reckless_up": ["攻撃"],
	"trait:tough": ["最大HP"], "trait:iron": ["倒れにくさ"], "trait:timid": ["取り残されにくさ"],
	"trait:hunter": ["弱点ダメージ"], "trait:quick": ["攻撃"], "trait:grudge": ["攻撃"],
	"trait:veteran": ["経験値"], "trait:reckless": ["攻撃"],
}
# 「倒れにくさ」系はまとめて1つとみなす（HPも防御も鉄の意志も同じ方向）
const SAME := {"最大HP": "守り", "防御": "守り", "倒れにくさ": "守り", "取り残されにくさ": "守り"}


func _norm(a: Array) -> Array:
	var out: Array = []
	for x in a:
		out.append(SAME.get(x, x))
	return out


func _init() -> void:
	var bad := 0
	var total := 0
	for c in P.CLASSES:
		var u := Unit.create("テスト", c, 1)
		u.traits.clear()
		var pool := u.growth_pool()
		var lines: Array = []
		for i in pool.size():
			for j in range(i + 1, pool.size()):
				var a: Dictionary = pool[i]
				var b: Dictionary = pool[j]
				if a.grp == b.grp:
					continue  # この組み合わせは出ない
				total += 1
				var sa := _norm(STATS[a.id])
				var overlap := false
				for x in _norm(STATS[b.id]):
					if sa.has(x):
						overlap = true
				if overlap:
					bad += 1
					print("NG ", c, ": ", a.name, " / ", b.name)
				lines.append("%s / %s" % [a.name, b.name])
		print("== %s（%d通り）" % [P.CLASSES[c].name, lines.size()])
		for l in lines:
			print("  ", l)
	# 実際の抽選でも、同じ系統が並ばないか
	for n in 3000:
		var u := Unit.create("テスト", P.CLASSES.keys()[n % 3], 1)
		var o := u.growth_options()
		if o.size() == 2 and o[0].grp == o[1].grp:
			bad += 1
			print("NG 抽選: ", o[0].name, " / ", o[1].name)
	print("PAIRS ", total, " NG ", bad)
	quit()
