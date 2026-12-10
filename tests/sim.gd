extends SceneTree
## ヘッドレスで自動プレイして、ルールが最後まで回るか・何日でクリアできるかを見る。
## godot --headless -s res://tests/sim.gd

func _init() -> void:
	var results := {"clear": 0, "gameover": 0}
	var clear_days: Array = []
	for s in range(200):
		var g := Game.new(s)
		g.new_run()
		var verbose := s < 2
		var guard := 0
		while g.phase != Game.Phase.CLEAR and g.phase != Game.Phase.GAMEOVER and guard < 2000:
			guard += 1
			match g.phase:
				Game.Phase.MORNING:
					_morning(g)
					g.depart()
				Game.Phase.DUNGEON:
					# 最深部までの残りを見積もって、間に合いそうなら進む
					var remaining_areas := P.DEPTH - g.area
					var est := remaining_areas * 60 + 200 + P.DEPTH * P.WINCH_MIN
					if g.minutes + est > P.DAY_MINUTES + 120 and g.area > 0 and g.master_damage == 0:
						g.retreat()
					else:
						var r := g.advance(_pick_path(g))
						if r.event == "trap_choice":
							g.resolve_trap(_low_hp(g))
							g.after_battle()
						elif r.event == "battle":
							while not g.battle_over():
								g.combat_round()
							g.after_battle()
						elif g.alive_party().is_empty():
							g.after_battle()
				Game.Phase.MASTER:
					while not g.master_fight_over():
						g.combat_round()
					g.after_battle()
				Game.Phase.HARPOON:
					g.start_winch()
				Game.Phase.WINCH:
					g.winch_step()
				Game.Phase.EVENING:
					_evening(g)
					g.run_night()
					g.finish_night()
		if g.phase == Game.Phase.CLEAR:
			results.clear += 1
			clear_days.append(g.day)
		else:
			results.gameover += 1
		if verbose:
			print("\n".join(g.log_lines))
			print("=== seed %d: %s day %d %s" % [s, Game.Phase.keys()[g.phase], g.day, g.gameover_reason])
	var hist := {}
	for d in clear_days:
		hist[d] = hist.get(d, 0) + 1
	print("RESULT ", results, " clear_day_hist ", hist)
	quit()


func _morning(g: Game) -> void:
	# プリーストがいなければ雇う、隊員が2人未満なら無料を雇う
	var has_priest := false
	for u in g.roster:
		if u.cls == "priest":
			has_priest = true
	for i in range(g.tavern.size() - 1, -1, -1):
		var t: Dictionary = g.tavern[i]
		if (t.unit.cls == "priest" and not has_priest) or (t.cost == 0 and g.roster.size() < 3):
			if g.hire(i) == "":
				if t.unit.cls == "priest":
					has_priest = true
	# 強い順に2人
	g.party.clear()
	var sorted := g.roster.duplicate()
	sorted.sort_custom(func(a, b): return a.level > b.level)
	for u in sorted:
		if g.party.size() < g.party_size():
			g.party.append(u)
	for c in ["attacker", "shooter", "priest"]:
		for u in g.party:
			if u.cls == c and g.money - g.class_up_cost(c) >= 40:
				g.class_up(c)
				break


func _evening(g: Game) -> void:
	g.repair()
	var best := "wall"
	var bv := 0.0
	for t in g.forecast:
		if g.forecast[t] > bv:
			bv = g.forecast[t]
			best = t
	for f in P.FACILITIES:
		if P.FACILITIES[f].counter == best and g.money >= g.fac_cost(f) + 20:
			g.fac_up(f)
	g.repair()


func _low_hp(g: Game) -> bool:
	for u in g.alive_party():
		if u.hp <= u.max_hp / 2:
			return true
	return false


## 道の選び方：弱っていれば休憩所／戦闘なし、元気なら宝箱か戦闘
func _pick_path(g: Game) -> int:
	var ps := g.get_paths()
	if ps.is_empty():
		return 0
	var best := 0
	var best_v := -999.0
	for k in ps.size():
		var v := 0.0
		match ps[k].kind:
			"rest":
				v = 3.0 if _low_hp(g) else -1.0
			"quiet", "trap":
				v = 1.0 if _low_hp(g) else -0.5
			"treasure":
				v = 0.5 if _low_hp(g) else 2.0
			"battle":
				v = -1.0 if _low_hp(g) else 1.0
			"elite":
				v = -2.0 if _low_hp(g) else 0.8
		if v > best_v:
			best_v = v
			best = k
	return best
