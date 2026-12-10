class_name Meta
extends RefCounted
## ゲームオーバー後も残るもの：名声と永続強化。user://meta.json に保存する
## （ブラウザ版ではブラウザ内に保存される）。

const PATH := "user://meta.json"

## 永続強化の一覧。cost は Lv ごとの名声。
const UPGRADES := {
	"party": {"name": "出撃枠の拡大", "desc": "連れて行ける仲間が1人増える（最大6人）", "max": 4, "cost": [30, 60, 90, 120]},
	"winch": {"name": "ウィンチ強化", "desc": "巻き上げが1エリアあたり5分速くなる", "max": 3, "cost": [20, 40, 70]},
	"wall": {"name": "拠点の初期耐久", "desc": "防壁の最大HPが20増える", "max": 3, "cost": [15, 30, 50]},
	"class_start": {"name": "クラス強化の初期Lv", "desc": "次のランからクラス強化がLv+1で始まる", "max": 2, "cost": [40, 80]},
	"lodging": {"name": "宿泊施設", "desc": "宿舎に置ける控えが1人増える", "max": 2, "cost": [25, 50]},
	"tavern": {"name": "酒場の顔なじみ", "desc": "無料の傭兵がLv2で来る", "max": 1, "cost": [35]},
}

# 名声の入り方
const FAME_PER_KILL := 1
const FAME_NIGHT := 3
const FAME_RESCUE := 5
const FAME_CLEAR := 50

var fame := 0
var lv := {}
var runs := 0
var clears := 0


func _init() -> void:
	for k in UPGRADES:
		lv[k] = 0


static func load_or_new() -> Meta:
	var m := Meta.new()
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				m.fame = int(d.get("fame", 0))
				m.runs = int(d.get("runs", 0))
				m.clears = int(d.get("clears", 0))
				var l = d.get("lv", {})
				if l is Dictionary:
					for k in UPGRADES:
						m.lv[k] = clampi(int(l.get(k, 0)), 0, int(UPGRADES[k].max))
	return m


func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"fame": fame, "lv": lv, "runs": runs, "clears": clears}))


func level(k: String) -> int:
	return int(lv.get(k, 0))


func cost(k: String) -> int:
	var l := level(k)
	var c: Array = UPGRADES[k].cost
	return int(c[l]) if l < c.size() else -1


func buy(k: String) -> String:
	var c := cost(k)
	if c < 0:
		return "上限"
	if fame < c:
		return "名声が足りない"
	fame -= c
	lv[k] = level(k) + 1
	save()
	return ""


func reset() -> void:
	fame = 0
	runs = 0
	clears = 0
	for k in UPGRADES:
		lv[k] = 0
	save()
