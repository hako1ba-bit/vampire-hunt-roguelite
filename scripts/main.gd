extends Control
## 画面とゲームの流れ。朝の編成 → 昼の討伐 → マスター戦 → ハープーン → 巻き上げ
## → 夕方の拠点強化 → 夜の自動防衛 → 翌朝。

var game: Game
var stage: StageView
var meter: Meter
var day_label: Label
var clock_label: Label
var money_label: Label
var phase_label: Label
var speed_button: Button
var log_box: RichTextLabel
var panel: VBoxContainer
var hint_label: Label
var title: TitleScreen
var speed := 1.0
var log_shown := 0


class Meter:
	extends Control
	## 日没までの残り時間と、巻き上げに必要な時間を並べて見せるメーター
	var game: Game

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.08, 0.10))
		if game == null:
			return
		var day_phase := game.phase in [Game.Phase.DUNGEON, Game.Phase.MASTER, Game.Phase.HARPOON, Game.Phase.WINCH]
		if not day_phase:
			var t := "朝の編成と夕方の拠点強化では時間は進まない"
			if game.phase == Game.Phase.NIGHT:
				t = "夜：拠点のステータスだけで自動防衛。日の出（07:00）まで耐える"
			draw_string(font, Vector2(14, 30), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.8, 0.8, 0.85))
			return
		var w := size.x - 28.0
		var left := maxf(0.0, float(game.time_left()))
		var need := float(game.winch_needed())
		var danger := need > left
		var txt := "日没まで %s　　巻き上げに必要 %s" % [_hm(int(left)), _hm(int(need))]
		if danger:
			txt += "　　間に合わない！"
		draw_string(font, Vector2(14, 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
			Color(1, 0.5, 0.5) if danger else Color.WHITE)
		var y := 28.0
		draw_rect(Rect2(14, y, w, 8), Color(0.22, 0.22, 0.26))
		draw_rect(Rect2(14, y, w * left / P.DAY_MINUTES, 8), Color(0.95, 0.75, 0.30))
		draw_rect(Rect2(14, y + 10, w, 6), Color(0.22, 0.22, 0.26))
		draw_rect(Rect2(14, y + 10, w * minf(1.0, need / P.DAY_MINUTES), 6),
			Color(0.9, 0.25, 0.25) if danger else Color(0.35, 0.6, 0.95))

	func _hm(m: int) -> String:
		return "%d:%02d" % [m / 60, m % 60]


func _ready() -> void:
	_build_ui()
	_new_game()
	title = TitleScreen.new()
	add_child(title)
	title.started.connect(_new_game)


func _new_game() -> void:
	game = Game.new()
	stage.game = game
	meter.game = game
	log_box.clear()
	log_shown = 0
	game.new_run()
	refresh()


# ============================================================
# UI の組み立て
# ============================================================
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.09, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	var top := HBoxContainer.new()
	top.custom_minimum_size = Vector2(0, 44)
	top.add_theme_constant_override("separation", 24)
	root.add_child(top)
	day_label = _label(top, 22)
	clock_label = _label(top, 28)
	phase_label = _label(top, 20)
	money_label = _label(top, 20)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	speed_button = Button.new()
	speed_button.text = "速度 ×1"
	speed_button.tooltip_text = "戦闘や演出の速さを切り替える"
	speed_button.pressed.connect(_on_speed)
	top.add_child(speed_button)
	var help := Button.new()
	help.text = "？ あそびかた"
	help.pressed.connect(func(): title.show_howto(false, true))
	top.add_child(help)
	var to_title := Button.new()
	to_title.text = "タイトル"
	to_title.pressed.connect(func(): title.show_title())
	top.add_child(to_title)

	meter = Meter.new()
	meter.custom_minimum_size = Vector2(0, 50)
	root.add_child(meter)

	stage = StageView.new()
	stage.custom_minimum_size = Vector2(0, 320)
	root.add_child(stage)

	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(bottom)
	log_box = RichTextLabel.new()
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_box.size_flags_stretch_ratio = 1.1
	log_box.scroll_following = true
	log_box.bbcode_enabled = true
	log_box.add_theme_font_size_override("normal_font_size", 16)
	var log_sb := StyleBoxFlat.new()
	log_sb.bg_color = Color(0.07, 0.07, 0.09)
	log_sb.content_margin_left = 8
	log_sb.content_margin_top = 6
	log_box.add_theme_stylebox_override("normal", log_sb)
	bottom.add_child(log_box)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(right)
	var hint_bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.28, 0.20, 0.08)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	hint_bg.add_theme_stylebox_override("panel", sb)
	right.add_child(hint_bg)
	hint_label = Label.new()
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	hint_bg.add_child(hint_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	panel = VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)


func _label(parent: Node, fs: int, text: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _button(text: String, cb: Callable, disabled: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.pressed.connect(cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 34)
	if text.begins_with("▶"):
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	panel.add_child(b)
	return b


func _text(t: String, fs: int = 16, color: Color = Color(0.9, 0.9, 0.9)) -> Label:
	var l := _label(panel, fs, t)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	return l


func _header(t: String) -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	panel.add_child(sp)
	_text(t, 18, Color(1, 0.85, 0.4))
	var line := ColorRect.new()
	line.color = Color(0.5, 0.4, 0.2)
	line.custom_minimum_size = Vector2(0, 1)
	panel.add_child(line)


func _clear_panel() -> void:
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()


func _on_speed() -> void:
	speed = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[speed]
	speed_button.text = "速度 ×%d" % int(speed)


func _wait(t: float) -> void:
	await get_tree().create_timer(t / speed).timeout


func _sync_log() -> void:
	while log_shown < game.log_lines.size():
		var line: String = game.log_lines[log_shown]
		var col := ""
		if line.begins_with("――"):
			col = "#f0c060"
		elif line.contains("倒れた") or line.contains("全滅") or line.contains("突破") or line.contains("取り残") or line.contains("眷属にされ") or line.contains("外れた"):
			col = "#ff7a7a"
		elif line.contains("ゴールド") or line.contains("雇った") or line.contains("強化"):
			col = "#f2d36b"
		elif line.contains("Lv") and line.contains("上がった") or line.contains("救出") or line.contains("燃え尽き") or line.contains("守り切った"):
			col = "#8fe08f"
		elif line.begins_with("※"):
			col = "#ffb070"
		line = line.replace("[", "[lb]")
		if col != "":
			log_box.append_text("[color=%s]%s[/color]\n" % [col, line])
		else:
			log_box.append_text(line + "\n")
		log_shown += 1


func _update_top() -> void:
	day_label.text = "%d日目 / %d日" % [game.day, P.DAY_LIMIT]
	match game.phase:
		Game.Phase.NIGHT:
			clock_label.text = "夜"
		Game.Phase.EVENING:
			clock_label.text = "夕方"
		_:
			clock_label.text = P.clock_text(mini(game.minutes, P.DAY_MINUTES))
	var names := {Game.Phase.MORNING: "朝：編成", Game.Phase.DUNGEON: "昼：討伐", Game.Phase.MASTER: "マスター戦",
		Game.Phase.HARPOON: "ハープーン", Game.Phase.WINCH: "巻き上げ", Game.Phase.EVENING: "夕：拠点強化",
		Game.Phase.NIGHT: "夜：防衛", Game.Phase.CLEAR: "クリア", Game.Phase.GAMEOVER: "ゲームオーバー"}
	phase_label.text = names[game.phase]
	hint_label.text = _hint()
	money_label.text = "所持金 %dG　防壁 %d/%d　突破 %d/%d" % [game.money, game.wall_hp, game.wall_max(),
		game.breaches, P.BREACH_LIMIT]
	_sync_log()


func _hint() -> String:
	match game.phase:
		Game.Phase.MORNING:
			if game.party.is_empty():
				return "次にやること：連れて行く仲間にチェックを入れる。誰もいなければ酒場の無料の傭兵を雇おう"
			return "次にやること：仲間・雇用・クラス強化を整えて「出発する」。今夜の予告も見ておこう"
		Game.Phase.DUNGEON:
			var best := game.minutes + (P.DEPTH - game.area) * P.MOVE_MIN + P.DEPTH * P.WINCH_MIN
			return "次にやること：「進む」か「戻る」か。戦闘なしでも最深部まで行って巻き上げると %s 着（＋マスター戦の時間）" % P.clock_text(best)
		Game.Phase.MASTER:
			return "マスター戦（オート）：HPを30%まで削るとハープーンを撃ち込む"
		Game.Phase.HARPOON, Game.Phase.WINCH:
			return "巻き上げ中（オート）：入口の外まで出せば日光で燃える。19:00に間に合うか"
		Game.Phase.EVENING:
			return "次にやること：防壁を修復し、今夜の予告に合った設備（★）を強化して「夜を迎える」"
		Game.Phase.NIGHT:
			return "夜の防衛（オート）：拠点の強さだけで朝まで耐える"
		Game.Phase.CLEAR:
			return "クリア！　友だちにも遊んでもらおう"
		Game.Phase.GAMEOVER:
			return "ゲームオーバー。編成や拠点強化を変えてもう一度"
	return ""


func refresh() -> void:
	_update_top()
	stage.mode = "night" if game.phase == Game.Phase.NIGHT else "day"
	if game.phase in [Game.Phase.MORNING, Game.Phase.EVENING, Game.Phase.CLEAR, Game.Phase.GAMEOVER]:
		stage.popups.clear()
	_clear_panel()
	match game.phase:
		Game.Phase.MORNING:
			_panel_morning()
		Game.Phase.DUNGEON:
			_panel_dungeon()
		Game.Phase.EVENING:
			_panel_evening()
		Game.Phase.CLEAR:
			_text("ステージクリア！", 26, Color(1, 0.85, 0.4))
			_text("%d日目、%sにマスターを日の光で焼いた。" % [game.day, P.clock_text(game.minutes)])
			_button("▶ もう一度", _new_game)
			_button("タイトルへ", func(): title.show_title())
		Game.Phase.GAMEOVER:
			_text("ゲームオーバー", 26, Color(1, 0.4, 0.4))
			_text(game.gameover_reason)
			_button("▶ もう一度", _new_game)
			_button("タイトルへ", func(): title.show_title())


# ============================================================
# 朝：編成
# ============================================================
func _panel_morning() -> void:
	_button("▶ 出発する（07:00）" if not game.party.is_empty() else "仲間を1人以上選んで（酒場の無料傭兵も使える）",
		_on_depart, game.party.is_empty())
	_text("今夜の予告：%s（夕方に備えよう）" % game.forecast_text(), 16, Color(0.7, 0.8, 1.0))
	_header("連れて行く仲間（チェックした%d人まで）" % P.PARTY_SIZE)
	for u in game.roster:
		var row := HBoxContainer.new()
		panel.add_child(row)
		var cb := CheckBox.new()
		cb.text = u.label()
		cb.button_pressed = game.party.has(u)
		cb.disabled = not game.party.has(u) and game.party.size() >= P.PARTY_SIZE
		cb.toggled.connect(func(_on): game.toggle_party(u); refresh())
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cb)
		var d := Button.new()
		d.text = "解雇"
		d.pressed.connect(func(): game.dismiss(u); refresh())
		row.add_child(d)
	_header("酒場で雇う（宿舎 %d/%d人・顔ぶれは毎朝変わる）" % [game.roster.size(), P.ROSTER_MAX])
	for i in range(game.tavern.size()):
		var t: Dictionary = game.tavern[i]
		var u: Unit = t.unit
		var cost := "無料" if int(t.cost) == 0 else "%dG" % int(t.cost)
		_button("雇う %s ― %s" % [cost, u.label()], func(): _msg(game.hire(i)), game.money < int(t.cost))
	_header("クラス強化（そのクラス全員の攻撃力が上がる）")
	for c in P.CLASSES:
		var lv := int(game.class_lv[c])
		var d: Dictionary = P.CLASSES[c]
		var txt := "%s Lv%d（攻撃 %d・%sに強い）" % [d.name, lv, game.attack_of_class(c), _weak_name(d.weak)]
		if lv < P.CLASS_LV_MAX:
			_button("強化 %dG ― %s" % [game.class_up_cost(c), txt], func(): _msg(game.class_up(c)),
				game.money < game.class_up_cost(c))
		else:
			_text(txt + "（上限）")


func _weak_name(t: String) -> String:
	if t == "master":
		return "マスター"
	return P.ENEMIES[t].name


func _msg(err: String) -> void:
	if err != "":
		game.say("※" + err)
	refresh()


func _on_depart() -> void:
	var err := game.depart()
	if err != "":
		_msg(err)
		return
	refresh()


# ============================================================
# 昼：討伐
# ============================================================
func _panel_dungeon() -> void:
	var next := "最深部（マスター）" if game.area + 1 >= P.DEPTH else "%dエリア目" % (game.area + 1)
	_header("現在地：%s（最深部は%dエリア目）" % ["入口" if game.area == 0 else "%dエリア目" % game.area, P.DEPTH])
	for u in game.alive_party():
		var r := float(u.hp) / u.max_hp
		var col := Color(0.9, 0.9, 0.9) if r > 0.5 else (Color(1, 0.8, 0.4) if r > 0.25 else Color(1, 0.45, 0.45))
		_text("・" + u.label(), 16, col)
	if game.left_unit != null:
		_text("救出待ち：%s（%dエリア目付近）" % [game.left_unit.uname, game.left_area], 16, Color(1, 0.6, 0.6))
	if game.master_damage > 0:
		_text("マスター：前回までのダメージ %d が残っている" % game.master_damage, 16, Color(1, 0.6, 0.6))
	_header("どうする？")
	_button("▶ 進む（%s へ・移動30分＋戦闘）" % next, _on_advance)
	var chance := int(P.LEFT_BEHIND_PER_AREA * game.area * 100)
	_button("◀ 拠点に戻る（今日の討伐はおしまい・取り残し %d%%）" % chance, _on_retreat, game.area == 0)


func _on_retreat() -> void:
	game.retreat()
	refresh()


func _on_advance() -> void:
	_clear_panel()
	_text("進行中……（オート）", 18, Color(0.8, 0.8, 0.85))
	var r := game.advance()
	_update_top()
	var px := stage.area_x(game.area)
	if r.has("rescued"):
		stage.popup("救出！", Vector2(px - 80, 200), Color(0.6, 1, 0.6))
	match r.event:
		"treasure":
			stage.popup("+%dG" % int(r.money), Vector2(px - 80, 220), Color(1, 0.9, 0.3))
		"trap":
			stage.popup("罠！", Vector2(px - 80, 220), Color(1, 0.4, 0.4))
			stage.shake = 6.0
	await _wait(0.4)
	if r.event == "battle":
		await _run_battle()
		var res := game.after_battle()
		await _after_battle_result(res)
		return
	if r.event == "master":
		await _wait(0.4)
		await _run_master()
		return
	if game.alive_party().is_empty():
		await _after_battle_result(game.after_battle())
		return
	refresh()


func _run_battle() -> void:
	while not game.battle_over():
		var acts := game.combat_round()
		_show_acts(acts)
		_update_top()
		await _wait(0.45)


func _show_acts(acts: Array) -> void:
	var px := stage.area_x(game.area)
	var k := 0
	for a in acts:
		k += 1
		var jitter := Vector2((k % 3) * 22.0 - 22.0, (k % 4) * -12.0)
		match a.kind:
			"hit":
				var col := Color(1, 1, 0.6)
				var t := str(a.dmg)
				if a.weak:
					col = Color(1, 0.55, 0.2)
					t = "弱点！" + t
				stage.popup(t, Vector2(px + 20, 235) + jitter * 1.5, col)
			"heal":
				stage.popup("+%d" % int(a.dmg), Vector2(px - 170, 220) + jitter, Color(0.5, 1, 0.5))
			"enemy_hit":
				stage.popup(str(a.dmg), Vector2(px - 150, 255) + jitter * 1.5, Color(1, 0.4, 0.4))
				if a.killed:
					stage.shake = 5.0


func _after_battle_result(res: String) -> void:
	match res:
		"wipe", "sunset":
			stage.shake = 4.0
			await _wait(0.6)
			refresh()
		"harpoon":
			await _harpoon_and_winch()
		_:
			refresh()


# ============================================================
# マスター戦 → ハープーン → 巻き上げ
# ============================================================
func _run_master() -> void:
	_update_top()
	while not game.master_fight_over():
		var acts := game.combat_round()
		_show_acts(acts)
		_update_top()
		await _wait(0.3)
	await _after_battle_result(game.after_battle())


func _harpoon_and_winch() -> void:
	_update_top()
	await _wait(0.4)
	# 必中のハープーン演出
	stage.harpoon_t = 0.0
	while stage.harpoon_t < 1.0:
		stage.harpoon_t = minf(1.0, stage.harpoon_t + 0.08)
		await get_tree().process_frame
	stage.flash_t = 0.8
	stage.shake = 8.0
	stage.popup("ハープーン命中！", Vector2(stage.area_x(game.area) - 60, 180), Color(1, 1, 1))
	await _wait(0.8)
	stage.harpoon_t = -1.0
	game.start_winch()
	_update_top()
	while game.phase == Game.Phase.WINCH:
		await _wait(0.7)
		var r := game.winch_step()
		_update_top()
		match r:
			"clear":
				await _burn()
				refresh()
				return
			"sunset":
				stage.shake = 4.0
				await _wait(0.6)
				refresh()
				return
			"detach":
				stage.shake = 10.0
				stage.popup("ワイヤーが外れた！", Vector2(stage.area_x(game.area) - 60, 180), Color(1, 0.4, 0.4))
				await _wait(0.8)
				await _run_master()
				return
			_:
				stage.popup("巻き上げ", Vector2(stage.area_x(game.area) - 40, 200), Color(0.8, 0.9, 1))


func _burn() -> void:
	stage.burn_t = 0.0
	stage.flash_t = 1.0
	var n := 0
	while stage.burn_t < 1.0:
		stage.burn_t = minf(1.0, stage.burn_t + 0.02)
		n += 1
		if n % 8 == 0:
			stage.popup("燃える！", Vector2(60 + randf() * 80, 200), Color(1, 0.6, 0.1))
		await get_tree().process_frame
	await _wait(0.6)
	stage.burn_t = -1.0
	game.enemies.clear()


# ============================================================
# 夕方：拠点強化
# ============================================================
func _panel_evening() -> void:
	_header("今夜の予告")
	_text(game.forecast_text(), 18, Color(0.7, 0.8, 1.0))
	_text("昼に倒した敵 %d体 → 夜の軍団が %d%% 弱まる" % [game.kills_today,
		int(minf(P.KILL_WEAKEN_MAX, P.KILL_WEAKEN * game.kills_today) * 100)])
	_header("拠点の修復と強化")
	var rc := game.repair_cost()
	if rc > 0:
		_button("防壁を修復 %dG（HP %d/%d）" % [mini(rc, game.money), game.wall_hp, game.wall_max()],
			func(): _msg(game.repair()), game.money <= 0)
	else:
		_text("防壁 HP %d/%d（修復不要）" % [game.wall_hp, game.wall_max()])
	for f in P.FACILITIES:
		var d: Dictionary = P.FACILITIES[f]
		var lv := int(game.fac_lv[f])
		if lv >= 5:
			_text("%s Lv%d（上限）" % [d.name, lv])
			continue
		var star := "★おすすめ " if d.counter == _forecast_top() else ""
		_button("強化 %dG ― %s%s Lv%d→%d：%s" % [game.fac_cost(f), star, d.name, lv, lv + 1, d.desc],
			func(): _msg(game.fac_up(f)), game.money < game.fac_cost(f))
	_button("▶ 夜を迎える", _on_night)


func _forecast_top() -> String:
	var best := ""
	var bv := 0.0
	for k in game.forecast:
		if float(game.forecast[k]) > bv:
			bv = float(game.forecast[k])
			best = k
	return best


# ============================================================
# 夜：自動防衛
# ============================================================
func _on_night() -> void:
	_clear_panel()
	_text("防衛中……（オート）", 18, Color(0.8, 0.8, 0.85))
	var r := game.run_night()
	stage.mode = "night"
	var wall_now := int(r.wall_before)
	game.wall_hp = wall_now  # 演出のため一時的に戻す
	_update_top()
	for w in r.waves:
		stage.night_wave_label = "ウェーブ %s" % w.label
		stage.night_units.clear()
		for t in w.types:
			var n := int(round(float(w.types[t].power) / 4.0))
			for i in range(n):
				stage.night_units.append({"x": stage.size.x + randf() * 300.0, "y": StageView.GROUND_Y - 20.0 - randf() * 30.0,
					"color": P.ENEMIES[t].color, "speed": randf_range(260.0, 360.0) * speed})
		await _wait(1.6)
		wall_now = maxi(0, wall_now - int(w.damage))
		game.wall_hp = wall_now
		stage.popup("-%d" % int(w.damage), Vector2(170, 180), Color(1, 0.4, 0.4))
		stage.shake = 5.0
		_update_top()
		if w.breach:
			stage.night_wave_label = "防壁が破られた！"
			stage.shake = 12.0
			await _wait(1.0)
			break
		await _wait(0.4)
	stage.night_units.clear()
	game.wall_hp = int(r.wall_after)
	stage.night_wave_label = "夜明け"
	_update_top()
	_clear_panel()
	_header("朝が来た")
	_text("防衛結果：防壁 %d → %d、稼いだお金 %dG" % [int(r.wall_before), int(r.wall_after), int(r.earned)])
	if r.breached:
		_text("拠点を突破された（%d/%d回目）" % [game.breaches, P.BREACH_LIMIT], 18, Color(1, 0.4, 0.4))
	_button("▶ 翌朝へ", _on_morning)


func _on_morning() -> void:
	stage.night_wave_label = ""
	game.finish_night()
	refresh()
