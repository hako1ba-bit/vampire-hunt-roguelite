class_name Game
extends RefCounted
## ゲームの状態とルール。画面（main.gd）はここを呼んで結果を表示するだけ。

enum Phase { MORNING, DUNGEON, MASTER, HARPOON, WINCH, EVENING, NIGHT, CLEAR, GAMEOVER }

var rng := RandomNumberGenerator.new()
var meta: Meta                 # ゲームオーバー後も残るもの（名声・永続強化）
var fame_run := 0              # このランで得た名声
var phase := Phase.MORNING
var day := 1
var minutes := 0               # 07:00からの経過分
var money := P.START_MONEY
var roster: Array[Unit] = []   # 拠点にいる隊員（控え含む）
var party: Array[Unit] = []    # 今日連れて行く仲間
var growth_queue: Array[Unit] = []   # 成長を選ぶ順番待ち
var growth_opts: Array = []          # いま選んでいる成長の候補
var tavern: Array = []         # [{unit, cost}]
var area := 0                  # 0 = 入口、DEPTH = マスターの部屋
var enemies: Array = []        # 戦闘中の敵 [{type,name,hp,max_hp,atk,def}]
var master_damage := 0         # マスターに与えたダメージ（翌日は半分回復）
var master: Dictionary = {}
var kills_today := 0
var fallen_today := 0          # その日に倒れた仲間の数（執念）
var battle_round := 0          # 戦闘の何ラウンド目か（早撃ち）
var log_lines: Array[String] = []
var gameover_reason := ""

# 取り残された隊員
var left_unit: Unit = null
var left_area := 0
var left_day := 0

# 拠点
var fac_lv := {"wall": 1, "tower": 1, "ward": 1}   # 防衛設備は最初から全部Lv1
var wall_hp := P.WALL_HP
var breaches := 0
var forecast := {}             # 今夜の軍団の内訳 {type: 割合}
var night_report: Dictionary = {}


func _init(seed_value: int = -1, meta_data: Meta = null) -> void:
	meta = meta_data if meta_data != null else Meta.new()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func say(t: String) -> void:
	log_lines.append(t)


# ============================================================
# ラン開始・朝
# ============================================================
func new_run() -> void:
	meta.runs += 1
	meta.save()
	growth_queue.clear()
	growth_opts.clear()
	wall_hp = wall_max()
	roster.clear()
	roster.append(Unit.create(_pick_name(), "attacker", 1))
	roster.append(Unit.create(_pick_name(), "shooter", 1))
	start_morning()


func start_morning() -> void:
	phase = Phase.MORNING
	minutes = 0
	area = 0
	kills_today = 0
	fallen_today = 0
	for u in roster:
		u.hp = u.max_hp
		u.iron_used = false
	# マスター：前日に削った分は半分回復＋毎日HP増加
	master_damage = int(master_damage * (1.0 - P.HEAL_BACK))
	_roll_tavern()
	_roll_forecast()
	party.clear()
	for u in roster:
		if party.size() < party_size():
			party.append(u)
	say("―― %d日目の朝（規定日数 %d日）――" % [day, P.DAY_LIMIT])
	if left_unit != null:
		say("%sが根城の%dエリア目付近に取り残されている。今日のうちに救出しよう。" % [left_unit.uname, left_area])


func master_max_hp() -> int:
	return P.MASTER_HP + P.MASTER_HP_PER_DAY * (day - 1)


func _pick_name() -> String:
	var used := {}
	for u in roster:
		used[u.uname] = true
	var pool: Array = []
	for n in P.NAMES:
		if not used.has(n):
			pool.append(n)
	if pool.is_empty():
		return "名無し%d" % rng.randi_range(1, 99)
	return pool[rng.randi_range(0, pool.size() - 1)]


func _roll_tavern() -> void:
	tavern.clear()
	var keys: Array = P.CLASSES.keys()
	for i in range(3):
		var c: String = keys[rng.randi_range(0, keys.size() - 1)]
		var lv := 1 if rng.randf() < 0.7 else 2
		tavern.append({"unit": Unit.create(_pick_name(), c, lv), "cost": int(P.CLASSES[c].cost) * lv})
	# 無料の傭兵は毎朝1人、Lv1・クラスはランダム
	var fc: String = keys[rng.randi_range(0, keys.size() - 1)]
	tavern.append({"unit": Unit.create(_pick_name(), fc, 1 + meta.level("tavern")), "cost": 0})


func hire(i: int) -> String:
	if i < 0 or i >= tavern.size():
		return ""
	var t: Dictionary = tavern[i]
	if roster.size() + (1 if left_unit != null else 0) >= roster_max():
		return "宿舎がいっぱい（上限%d人）" % roster_max()
	if money < int(t.cost):
		return "お金が足りない"
	money -= int(t.cost)
	var u: Unit = t.unit
	roster.append(u)
	tavern.remove_at(i)
	if party.size() < party_size():
		party.append(u)
	say("%sを雇った。" % u.label())
	return ""


## 連れて行ける仲間の人数
func party_size() -> int:
	return mini(P.PARTY_MAX, P.PARTY_SIZE + meta.level("party"))


## 宿舎に置ける控えの人数
func reserve_max() -> int:
	return P.RESERVE_MAX + meta.level("lodging")


## 隊員の上限（出撃枠＋控え）
func roster_max() -> int:
	return party_size() + reserve_max()


func reserves() -> Array[Unit]:
	var a: Array[Unit] = []
	for u in roster:
		if not party.has(u):
			a.append(u)
	return a


func winch_min() -> int:
	return P.WINCH_MIN - 5 * meta.level("winch")


func add_fame(n: int) -> void:
	fame_run += n
	meta.fame += n


## 永続強化を買う（効果はすぐ反映。クラス強化の初期Lvだけは次のランから）
func buy_meta(k: String) -> String:
	var before := wall_max()
	var err := meta.buy(k)
	if err == "":
		if k == "wall":
			wall_hp += wall_max() - before
		say("永続強化：%s Lv%d" % [Meta.UPGRADES[k].name, meta.level(k)])
	return err


func dismiss(u: Unit) -> void:
	roster.erase(u)
	party.erase(u)
	say("%sを解雇した。" % u.uname)


func toggle_party(u: Unit) -> void:
	if party.has(u):
		party.erase(u)
	elif party.size() < party_size():
		party.append(u)


## 隊員1人の攻撃力（本人の成長＋特性）
func attack_of(u: Unit) -> int:
	var a := u.base_attack()
	if u.has_trait("reckless"):
		a += 3
	if u.has_trait("grudge") and fallen_today > 0:
		a += 4
	return a


# ============================================================
# 成長（Lvが上がった隊員が、成長を2択で選ぶ）
# ============================================================
func _queue_growth(u: Unit, ups: int) -> void:
	u.pending_ups += ups
	if not growth_queue.has(u):
		growth_queue.append(u)


## 今成長を選ぶ隊員（いなければ null）。候補は growth_opts。
func current_growth() -> Unit:
	while not growth_queue.is_empty():
		var u: Unit = growth_queue[0]
		if u.alive and u.pending_ups > 0:
			if growth_opts.is_empty():
				# 候補は「そのLvに上がった時点」のもの。何段も上がったら1段ずつ選ぶ
				var keep := u.level
				u.level = keep - u.pending_ups + 1
				growth_opts = u.growth_options()
				u.level = keep
			return u
		growth_queue.pop_front()
		growth_opts.clear()
	return null


func choose_growth(i: int) -> void:
	var u := current_growth()
	if u == null:
		return
	var o: Dictionary = growth_opts[clampi(i, 0, growth_opts.size() - 1)]
	u.apply_growth(o)
	u.pending_ups -= 1
	growth_opts.clear()
	say("%sの成長：%s（%s）" % [u.uname, o.name, o.desc])
	if u.pending_ups <= 0:
		growth_queue.erase(u)


func _roll_forecast() -> void:
	var w := {"bat": rng.randf_range(0.5, 1.5), "werewolf": rng.randf_range(0.5, 1.5),
		"servant": rng.randf_range(0.5, 1.5)}
	# 1種類を目立たせて予告を読みやすくする
	var keys: Array = w.keys()
	var big: String = keys[rng.randi_range(0, keys.size() - 1)]
	w[big] = float(w[big]) + 1.2
	var total := 0.0
	for k in w:
		total += float(w[k])
	forecast.clear()
	for k in w:
		forecast[k] = float(w[k]) / total


func forecast_text() -> String:
	var best := ""
	var bv := 0.0
	for k in forecast:
		if float(forecast[k]) > bv:
			bv = float(forecast[k])
			best = k
	return "今夜は%sが多い（%d%%）" % [P.ENEMIES[best].name, int(bv * 100)]


# ============================================================
# 昼の討伐
# ============================================================
func alive_party() -> Array[Unit]:
	var a: Array[Unit] = []
	for u in party:
		if u.alive:
			a.append(u)
	return a


func depart() -> String:
	if party.is_empty():
		return "仲間を1人以上選んで"
	phase = Phase.DUNGEON
	minutes = 0
	area = 0
	paths_key = ""
	pending_trap = false
	say("07:00 根城に侵入した。")
	return ""


func time_left() -> int:
	return P.DAY_MINUTES - minutes


## 今マスターを巻き上げ始めたら必要な時間
func winch_needed() -> int:
	var d := area if phase in [Phase.WINCH, Phase.HARPOON, Phase.MASTER] else P.DEPTH
	return d * winch_min()


func is_sunset() -> bool:
	return minutes >= P.DAY_MINUTES


## 次のエリアへの道（2本）。最深部の手前では空。
var paths: Array = []
var paths_key := ""
var pending_trap := false      # 罠の前で「解除／強行」を選ぶ途中


func get_paths() -> Array:
	if phase != Phase.DUNGEON or area + 1 >= P.DEPTH:
		return []
	var key := "%d-%d" % [day, area]
	if key == paths_key:
		return paths
	paths_key = key
	paths = [_make_path("battle")]
	var w := P.PATH_B_WEIGHTS.duplicate()
	var hurt := false
	for u in alive_party():
		if u.hp < u.max_hp:
			hurt = true
	if not hurt:
		w.erase("rest")
	var total := 0
	for k in w:
		total += int(w[k])
	var r := rng.randi_range(1, total)
	var pick := "quiet"
	for k in w:
		r -= int(w[k])
		if r <= 0:
			pick = k
			break
	paths.append(_make_path(pick))
	# 左右はランダム
	if rng.randf() < 0.5:
		paths.reverse()
	return paths


func _make_path(kind: String) -> Dictionary:
	var p := {"kind": kind, "enemies": [], "money": 0, "extra": 0}
	match kind:
		"battle":
			p.enemies = _make_enemies()
		"elite":
			p.enemies = _make_enemies(P.ELITE_MULT)
			p.money = P.ELITE_MONEY
		"treasure":
			p.money = rng.randi_range(25, 45)
			p.cursed = rng.randf() < P.CURSE_CHANCE
			var keys: Array = P.ENEMIES.keys()
			for i in rng.randi_range(1, 2):
				p.enemies.append(_enemy(keys[rng.randi_range(0, keys.size() - 1)]))
		"quiet":
			p.extra = P.QUIET_EXTRA_MIN
		"rest":
			p.extra = P.REST_EXTRA_MIN
	return p


func enemy_names(list: Array) -> String:
	var count := {}
	var order: Array = []
	for e in list:
		if not count.has(e.name):
			count[e.name] = 0
			order.append(e.name)
		count[e.name] += 1
	var out: Array = []
	for n in order:
		out.append(n if count[n] == 1 else "%s×%d" % [n, count[n]])
	return "・".join(out)


## 道の短い説明（ボタン用）
func path_text(p: Dictionary) -> String:
	match p.kind:
		"battle":
			return "敵：%s" % enemy_names(p.enemies)
		"elite":
			return "強敵の群れ +%dG（%s）" % [p.money, enemy_names(p.enemies)]
		"treasure":
			return "%s %dG（見張り：%s）" % ["呪いの宝箱" if p.get("cursed", false) else "宝箱", p.money, enemy_names(p.enemies)]
		"quiet":
			return "回り道（戦闘なし・+%d分）" % p.extra
		"rest":
			return "休憩所（回復%d%%・+%d分）" % [int(P.REST_HEAL * 100), p.extra]
		"trap":
			return "近道（移動%d分・罠あり）" % P.TRAP_MOVE_MIN
	return "?"


func has_class(c: String) -> bool:
	for u in alive_party():
		if u.cls == c:
			return true
	return false


func trap_disarm_min() -> int:
	return P.TRAP_DISARM_SHOOTER_MIN if has_class("shooter") else P.TRAP_DISARM_MIN


func trap_damage() -> int:
	return P.TRAP_DAMAGE_ATTACKER if has_class("attacker") else P.TRAP_DAMAGE


## 道ごとのクラス判定。[[文字, 効くか]]（効く＝今の仲間にそのクラスがいる）
func path_notes(p: Dictionary) -> Array:
	var n: Array = []
	match p.kind:
		"treasure":
			n.append(["シューター：見張りを1体先に倒す", has_class("shooter")])
			n.append(["アタッカー：箱をこじ開けて+%dG" % P.PRY_MONEY, has_class("attacker")])
			if p.get("cursed", false):
				if has_class("priest"):
					n.append(["プリースト：呪いを祓って+%dG" % P.CURSE_PURIFY_MONEY, true])
				else:
					n.append(["プリースト不在：呪いで全員-%d" % P.CURSE_DAMAGE, false])
		"trap":
			n.append(["シューター：解除が%d分で済む" % P.TRAP_DISARM_SHOOTER_MIN, has_class("shooter")])
			n.append(["アタッカー：強行のダメージ%d→%d" % [P.TRAP_DAMAGE, P.TRAP_DAMAGE_ATTACKER], has_class("attacker")])
			n.append(["プリースト：強行のあと全員+%d回復" % P.TRAP_HEAL_PRIEST, has_class("priest")])
		"elite":
			n.append(["勝てば上乗せ+%dG・経験値も多い" % p.money, true])
		"rest":
			n.append(["生きている仲間のHPが%d%%回復" % int(P.REST_HEAL * 100), true])
	return n


## 1エリア進む。path_index は get_paths() の番号。結果 {event, ...}
func advance(path_index: int = 0) -> Dictionary:
	var ps := get_paths()
	var p: Dictionary = ps[clampi(path_index, 0, ps.size() - 1)] if not ps.is_empty() else {}
	paths_key = ""
	area += 1
	minutes += P.TRAP_MOVE_MIN if p.get("kind", "") == "trap" else P.MOVE_MIN
	var res := {"event": "nothing"}
	if left_unit != null and area >= left_area:
		left_unit.hp = max(1, left_unit.max_hp / 2)
		left_unit.alive = true
		roster.append(left_unit)
		say("%sを救出した！（拠点に戻る）" % left_unit.uname)
		add_fame(Meta.FAME_RESCUE)
		res["rescued"] = left_unit.uname
		left_unit = null
	if area >= P.DEPTH:
		phase = Phase.MASTER
		master = {"type": "master", "name": "マスター", "max_hp": master_max_hp(),
			"hp": master_max_hp() - master_damage, "atk": P.MASTER_ATK + day, "def": 0}
		enemies = [master]
		battle_round = 0
		say("%s 最深部。マスターがいる！（HP %d/%d）" % [P.clock_text(minutes), master.hp, master.max_hp])
		res["event"] = "master"
		return res
	var head := "%s %dエリア目：" % [P.clock_text(minutes), area]
	match p.get("kind", "quiet"):
		"battle":
			enemies = p.enemies
			battle_round = 0
			res["event"] = "battle"
			say(head + "敵だ！（%s）" % enemy_names(enemies))
		"treasure", "elite":
			enemies = p.enemies
			battle_round = 0
			money += int(p.money)
			res["event"] = "battle"
			res["money"] = p.money
			if p.kind == "elite":
				say(head + "強敵の群れだ！（%s）稼ぎ%dゴールド" % [enemy_names(enemies), p.money])
			else:
				say(head + "宝箱で%dゴールド！見張りが来る（%s）" % [p.money, enemy_names(enemies)])
				_treasure_checks(p, res)
		"rest":
			minutes += int(p.extra)
			for u in alive_party():
				u.hp = mini(u.max_hp, u.hp + int(ceil(u.max_hp * P.REST_HEAL)))
			res["event"] = "rest"
			say(head + "休憩所でひと息。全員が回復した。")
		"trap":
			pending_trap = true
			res["event"] = "trap_choice"
			say(head + "罠が仕掛けてある。解除する？強行する？")
		_:
			minutes += int(p.get("extra", 0))
			say(head + "回り道を静かに抜けた。")
	return res


func _treasure_checks(p: Dictionary, res: Dictionary) -> void:
	if has_class("attacker"):
		money += P.PRY_MONEY
		res["money"] = int(res.get("money", 0)) + P.PRY_MONEY
		say("アタッカーが箱をこじ開けた。+%dG" % P.PRY_MONEY)
	if p.get("cursed", false):
		if has_class("priest"):
			money += P.CURSE_PURIFY_MONEY
			res["money"] = int(res.get("money", 0)) + P.CURSE_PURIFY_MONEY
			say("プリーストが呪いを祓った。+%dG" % P.CURSE_PURIFY_MONEY)
		else:
			for u in alive_party():
				u.hp -= P.CURSE_DAMAGE
				if u.hp <= 0:
					_kill(u)
			res["cursed"] = true
			say("宝箱の呪い！全員に%dダメージ。" % P.CURSE_DAMAGE)
	if has_class("shooter") and enemies.size() > 0 and not alive_party().is_empty():
		var e: Dictionary = enemies[0]
		say("シューターが見張りの%sを先に撃ち倒した。" % e.name)
		e.hp = 0
		_on_enemy_killed(e)
		res["sniped"] = e.name


## 罠の選択。disarm=true なら時間を使って解除、false なら全員がダメージ。
func resolve_trap(disarm: bool) -> void:
	pending_trap = false
	if disarm:
		var m := trap_disarm_min()
		minutes += m
		say("罠を解除した（+%d分）%s" % [m, "。シューターが仕掛けを見抜いた。" if has_class("shooter") else "。"])
		return
	var d := trap_damage()
	for u in alive_party():
		u.hp -= d
		if u.hp <= 0:
			_kill(u)
	say("強行突破！全員に%dダメージ%s" % [d, "（アタッカーが盾になった）" if has_class("attacker") else "。"])
	if has_class("priest"):
		for u in alive_party():
			u.hp = mini(u.max_hp, u.hp + P.TRAP_HEAL_PRIEST)
		say("プリーストが全員を%d回復した。" % P.TRAP_HEAL_PRIEST)


func _enemy(t: String) -> Dictionary:
	var d: Dictionary = P.ENEMIES[t]
	return {"type": t, "name": d.name, "hp": int(d.hp), "max_hp": int(d.hp),
		"atk": int(d.atk), "def": int(d.def)}


func _make_enemies(mult: float = 1.0) -> Array:
	# 1エリアの敵HP合計（日ごとに10%減る）に届くまで敵を足す
	var target := P.AREA_ENEMY_HP * pow(1.0 - P.ENEMY_DECAY, day - 1) * mult
	var list: Array = []
	var sum := 0.0
	var keys: Array = P.ENEMIES.keys()
	while sum < target - 5.0 and list.size() < (4 if mult <= 1.0 else 5):
		var t: String = keys[rng.randi_range(0, keys.size() - 1)]
		list.append(_enemy(t))
		sum += float(P.ENEMIES[t].hp)
	return list


func alive_enemies() -> Array:
	var a: Array = []
	for e in enemies:
		if int(e.hp) > 0:
			a.append(e)
	return a


## 戦闘を1ラウンド進める。行動のリストを返す。
func combat_round() -> Array:
	var acts: Array = []
	minutes += P.ROUND_MIN
	for u in alive_party():
		var tgt = _pick_target(u)
		if tgt == null:
			break
		var weak: bool = P.CLASSES[u.cls].weak == tgt.type
		var dmg := maxf(1.0, attack_of(u) - float(tgt.def) * 0.5)
		if weak:
			dmg *= u.weak_mult()
		if battle_round == 0 and u.has_trait("quick"):
			dmg *= 1.5
		var di := int(round(dmg))
		if tgt.type == "master":
			# マスターは日光でしか倒せない
			di = mini(di, int(tgt.hp) - 1)
		tgt.hp = int(tgt.hp) - di
		var act := {"kind": "hit", "from": u, "to": tgt, "dmg": di, "weak": weak, "killed": false}
		if tgt.type != "master" and int(tgt.hp) <= 0:
			act.killed = true
			_on_enemy_killed(tgt)
		acts.append(act)
	# プリーストの回復
	for u in alive_party():
		var heal := u.heal_power()
		if heal <= 0:
			continue
		var low: Unit = null
		for v in alive_party():
			if v.hp < v.max_hp and (low == null or float(v.hp) / v.max_hp < float(low.hp) / low.max_hp):
				low = v
		if low != null:
			low.hp = mini(low.max_hp, low.hp + heal)
			acts.append({"kind": "heal", "from": u, "to": low, "dmg": heal})
	# 敵の攻撃
	for e in alive_enemies():
		var ap := alive_party()
		if ap.is_empty():
			break
		var t: Unit = ap[rng.randi_range(0, ap.size() - 1)]
		var d := int(round(maxf(1.0, float(e.atk) - t.defense * 0.5)))
		t.hp -= d
		var act := {"kind": "enemy_hit", "from": e, "to": t, "dmg": d, "killed": false}
		if t.hp <= 0 and t.has_trait("iron") and not t.iron_used:
			t.iron_used = true
			t.hp = 1
			say("%sは鉄の意志で踏みとどまった！" % t.uname)
		if t.hp <= 0:
			act.killed = true
			_kill(t)
		acts.append(act)
	if phase == Phase.MASTER:
		master_damage = int(master.max_hp) - int(master.hp)
	battle_round += 1
	_say_round(acts)
	return acts


## 1ラウンドの結果を1行にまとめてログへ
func _say_round(acts: Array) -> void:
	var ours: Array = []
	var theirs: Array = []
	for a in acts:
		match a.kind:
			"hit":
				ours.append("%s→%s %d%s%s" % [a.from.uname, a.to.name, a.dmg,
					"弱点" if a.weak else "", "撃破" if a.killed else ""])
			"heal":
				ours.append("%s回復+%d" % [a.to.uname, a.dmg])
			"enemy_hit":
				theirs.append("%s-%d" % [a.to.uname, a.dmg])
	var line := "R%d %s" % [battle_round, " / ".join(ours)]
	if not theirs.is_empty():
		line += " ｜被弾 " + " ".join(theirs)
	say(line)


func _pick_target(u: Unit):
	var weak_type: String = P.CLASSES[u.cls].weak
	var best = null
	for e in alive_enemies():
		if e.type == weak_type:
			return e
		if best == null or int(e.hp) < int(best.hp):
			best = e
	return best


func _on_enemy_killed(e: Dictionary) -> void:
	var d: Dictionary = P.ENEMIES[e.type]
	money += int(d.money)
	kills_today += 1
	add_fame(Meta.FAME_PER_KILL)
	for u in alive_party():
		var ups := u.gain_xp(int(d.xp), 1.0 + P.XP_MANUAL * meta.level("manual"))
		if ups > 0:
			_queue_growth(u, ups)
			say("%sがLv%dに上がった！成長を選ぼう" % [u.uname, u.level])


func _kill(u: Unit) -> void:
	u.hp = 0
	u.alive = false
	fallen_today += 1
	roster.erase(u)
	say("%sが倒れた……（死亡）" % u.uname)


func battle_over() -> bool:
	return alive_enemies().is_empty() or alive_party().is_empty() or is_sunset()


func master_weakened() -> bool:
	return int(master.hp) <= int(floor(float(master.max_hp) * P.WEAK_LINE))


func master_fight_over() -> bool:
	return master_weakened() or alive_party().is_empty() or is_sunset()


## 戦闘後の後片付け。全滅や日没ならその日の討伐は終わり。
func after_battle() -> String:
	if alive_party().is_empty():
		say("仲間が全滅した。隊長だけが拠点に帰還する。")
		_end_day_in_dungeon(false)
		return "wipe"
	if is_sunset():
		_sunset()
		return "sunset"
	if phase == Phase.MASTER and master_weakened():
		phase = Phase.HARPOON
		say("%s マスターが弱った！ハープーンを撃ち込む！" % P.clock_text(minutes))
		return "harpoon"
	enemies.clear()
	return ""


func start_winch() -> void:
	phase = Phase.WINCH
	say("命中！ウィンチで巻き上げ開始（入口まで%dエリア、%d分）" % [area, winch_needed()])


## 巻き上げを1エリア進める。"clear" / "detach" / "sunset" / ""
func winch_step() -> String:
	minutes += winch_min()
	area -= 1
	if is_sunset() and area > 0:
		_sunset()
		return "sunset"
	if area <= 0:
		phase = Phase.CLEAR
		say("%s 入口の外へ引きずり出した！マスターは日光で燃え尽きた。" % P.clock_text(minutes))
		var bonus := Meta.FAME_CLEAR + (P.DAY_LIMIT - day) * 10
		add_fame(bonus)
		meta.clears += 1
		meta.save()
		say("名声 +%d（このランで合計 %d）" % [bonus, fame_run])
		return "clear"
	var chance := maxf(0.05, P.DETACH_BASE - P.DETACH_PER_MEMBER * alive_party().size())
	if rng.randf() < chance:
		master.hp = int(float(master.max_hp) * P.DETACH_RECOVER)
		master_damage = int(master.max_hp) - int(master.hp)
		phase = Phase.MASTER
		enemies = [master]
		say("%s %dエリア目でマスターが暴れてワイヤーが外れた！弱らせ直しだ。" % [P.clock_text(minutes), area])
		return "detach"
	say("%s %dエリア目まで巻き上げた。" % [P.clock_text(minutes), area])
	return ""


func retreat() -> void:
	say("%s 拠点に戻る。" % P.clock_text(minutes))
	_end_day_in_dungeon(true)


func _sunset() -> void:
	say("19:00 日が沈んだ！急いで撤退する。")
	if phase in [Phase.MASTER, Phase.WINCH, Phase.HARPOON]:
		say("マスターを取り逃がした。削ったダメージは明日半分回復する。")
	_end_day_in_dungeon(true)


func _end_day_in_dungeon(can_leave_behind: bool) -> void:
	if can_leave_behind and left_unit == null:
		var ap := alive_party()
		var chance := P.LEFT_BEHIND_PER_AREA * area
		if ap.size() > 0 and rng.randf() < chance:
			var u: Unit = ap[rng.randi_range(0, ap.size() - 1)]
			if u.has_trait("timid") and rng.randf() < 0.7:
				# 臆病：真っ先に逃げ帰るので、ほかの誰かが残るか、誰も残らない
				var others: Array = ap.filter(func(v): return not v.has_trait("timid"))
				if others.is_empty():
					say("%sは臆病なおかげで真っ先に逃げ帰った。" % u.uname)
					u = null
				else:
					u = others[rng.randi_range(0, others.size() - 1)]
			if u != null:
				left_unit = u
				left_area = maxi(1, area)
				left_day = day
				roster.erase(u)
				say("撤退の混乱で%sが%dエリア目に取り残された！明日救出に行ける。" % [u.uname, left_area])
	area = 0
	enemies.clear()
	for u in party.duplicate():
		if not u.alive:
			party.erase(u)
	start_evening()


# ============================================================
# 夕方・夜
# ============================================================
func start_evening() -> void:
	phase = Phase.EVENING
	say("―― 夕方：拠点を強化する ――")


func wall_max() -> int:
	return P.WALL_HP + P.WALL_HP_PER_LV * (int(fac_lv.wall) - 1) + 20 * meta.level("wall")


func repair_cost() -> int:
	return int(ceil(float(wall_max() - wall_hp) / P.REPAIR_HP_PER_MONEY))


func repair() -> String:
	var need := repair_cost()
	if need <= 0:
		return "修復の必要なし"
	var pay := mini(need, money)
	if pay <= 0:
		return "お金が足りない"
	money -= pay
	wall_hp = mini(wall_max(), wall_hp + pay * P.REPAIR_HP_PER_MONEY)
	say("防壁を修復した（HP %d/%d）" % [wall_hp, wall_max()])
	return ""


func fac_cost(f: String) -> int:
	return 30 * (int(fac_lv[f]) + 1)


func fac_up(f: String) -> String:
	if int(fac_lv[f]) >= 5:
		return "上限"
	var cost := fac_cost(f)
	if money < cost:
		return "お金が足りない"
	money -= cost
	fac_lv[f] = int(fac_lv[f]) + 1
	if f == "wall":
		wall_hp += P.WALL_HP_PER_LV
	say("%sを強化した（Lv%d）" % [P.FACILITIES[f].name, fac_lv[f]])
	return ""


func _counter_rate(t: String) -> float:
	for f in P.FACILITIES:
		if P.FACILITIES[f].counter == t:
			return minf(0.9, float(P.FACILITIES[f].per_lv) * int(fac_lv[f]))
	return 0.0


## 夜を計算する。結果はnight_reportに入る。
func run_night() -> Dictionary:
	phase = Phase.NIGHT
	var power := P.NIGHT_POWER + P.NIGHT_POWER_PER_DAY * (day - 1)
	var weaken := minf(P.KILL_WEAKEN_MAX, P.KILL_WEAKEN * kills_today)
	power *= 1.0 - weaken
	var per_type := {}
	for t in forecast:
		per_type[t] = power * float(forecast[t])
	# ウェーブごとの出し方（割合）
	var wave_mix := [
		{"label": "19:00〜23:00", "bat": 0.6, "werewolf": 0.2, "servant": 0.2},
		{"label": "23:00〜03:00", "bat": 0.2, "werewolf": 0.6, "servant": 0.3},
		{"label": "03:00〜07:00", "bat": 0.2, "werewolf": 0.2, "servant": 0.5},
	]
	var waves: Array = []
	var earned := 0
	var breached := false
	var wall_before := wall_hp
	for w in wave_mix:
		var wr := {"label": w.label, "types": {}, "damage": 0, "breach": false}
		for t in per_type:
			var p := float(per_type[t]) * float(w[t])
			var blocked := p * _counter_rate(t)
			var leak := p - blocked
			earned += int(round(blocked * 1.0))
			wr.types[t] = {"power": p, "blocked": blocked, "leak": leak}
			wr.damage = int(wr.damage) + int(round(leak))
		wall_hp -= int(wr.damage)
		if wall_hp <= 0:
			wall_hp = 0
			wr.breach = true
			breached = true
		if not wr.breach:
			earned += 10  # ウェーブを守り切った報酬
		waves.append(wr)
		if breached:
			break
	money += earned
	if breached:
		breaches += 1
	night_report = {"power": power, "weaken": weaken, "waves": waves, "earned": earned,
		"breached": breached, "wall_before": wall_before, "wall_after": wall_hp}
	return night_report


## 夜が明けた後の処理。"gameover" / ""
func finish_night() -> String:
	var r := night_report
	if r.breached:
		say("拠点を突破された！（%d/%d回目）その時点で朝が来て軍団は撤退した。" % [breaches, P.BREACH_LIMIT])
	else:
		say("夜を守り切った。")
		add_fame(Meta.FAME_NIGHT)
	say("防衛で%dゴールド稼いだ。防壁HP %d/%d" % [r.earned, wall_hp, wall_max()])
	meta.save()
	if breaches >= P.BREACH_LIMIT:
		gameover_reason = "同じステージで拠点を%d回突破された" % P.BREACH_LIMIT
		phase = Phase.GAMEOVER
		return "gameover"
	if left_unit != null and left_day < day:
		say("%sは間に合わず、眷属にされてしまった……" % left_unit.uname)
		left_unit = null
	elif left_unit != null:
		pass
	day += 1
	if day > P.DAY_LIMIT:
		gameover_reason = "規定日数（%d日）を過ぎ、マスターが覚醒した" % P.DAY_LIMIT
		phase = Phase.GAMEOVER
		return "gameover"
	start_morning()
	return ""
