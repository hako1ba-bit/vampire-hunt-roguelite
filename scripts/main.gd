extends Control
## 画面とゲームの流れ。朝の編成 → 昼の討伐 → マスター戦 → ハープーン → 巻き上げ
## → 夕方の拠点強化 → 夜の自動防衛 → 翌朝。

const PERM_COL := Color(0.78, 0.55, 1.0)   # 永続（名声）の色
const RUN_COL := Color(0.62, 0.66, 0.72)   # このランだけの色

var game: Game
var meta: Meta
var fame_label: Label
var stage: StageView
var meter: Meter
var day_label: Label
var clock_label: Label
var money_label: Label
var phase_label: Label
var speed_buttons: Array[Button] = []
const SPEEDS := [["ゆっくり", 0.5], ["ふつう", 1.0], ["はやい", 2.0], ["最速", 4.0]]
var log_box: RichTextLabel
var panel: BoxContainer
var hint_label: Label
var hunt_area: VBoxContainer     # 討伐・防衛の画面
var prep_area: VBoxContainer     # 準備（朝・夕方）の画面
var prep_title: Label
var prep_hint: Label
var prep_cols: Array[VBoxContainer] = []
var prep_cols_box: HBoxContainer   # 夕方・ラン終了の3列
var prep_tabbar: HBoxContainer     # 朝のタブ
var prep_tab_body: PanelContainer
var tab_box: VBoxContainer
var morning_tab := "party"
var evening_tab := "defense"
var prep_action: HBoxContainer
var hunt_panel: HBoxContainer      # 討伐・防衛画面の下の操作ボタン列
var cards: VBoxContainer          # 討伐画面の左：傭兵カード
var ticker: RichTextLabel          # 画面下の1〜2行のログ
var growth_overlay: Control
var growth_box: VBoxContainer
var log_overlay: Control           # 過去ログ
var title: TitleScreen
var speed := 1.0
var log_shown := 0
var busy := false                  # オートで進行中（戦闘・演出）
var recent: Array = []             # 画面下に出す直近2行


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
			draw_string(font, Vector2(14, 30), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.8, 0.8, 0.85))
			return
		var left := maxf(0.0, float(game.time_left()))
		var need := float(game.winch_needed())
		var danger := need > left
		# 左に文字、右に 07:00〜19:00 の空の帯と太陽
		var txt := "日没まで %s\n巻き上げに必要 %s" % [_hm(int(left)), _hm(int(need))]
		draw_multiline_string(font, Vector2(14, 22), txt, HORIZONTAL_ALIGNMENT_LEFT, 230, 16, -1,
			Color(1, 0.5, 0.5) if danger else Color.WHITE)
		var x0 := 250.0
		var w := size.x - x0 - 70.0
		var y := 8.0
		var h := size.y - 16.0
		var steps := 48
		for i in range(steps):
			var m := float(i) / steps
			var c := Color(0.55, 0.70, 0.85).lerp(Color(0.45, 0.65, 0.95), minf(1.0, m * 2.0))
			if m > 0.5:
				c = Color(0.45, 0.65, 0.95).lerp(Color(0.90, 0.45, 0.30), (m - 0.5) * 2.0)
			draw_rect(Rect2(x0 + w * m, y, w / steps + 1.0, h), c)
		draw_string(font, Vector2(x0 + 4, y + h - 4), "07:00", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(x0 + w + 6, y + h - 4), "19:00\n日没", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.7, 0.5))
		# 巻き上げを始めないと間に合わない時刻の線
		var limit := clampf((P.DAY_MINUTES - need) / P.DAY_MINUTES, 0.0, 1.0)
		var lx := x0 + w * limit
		draw_rect(Rect2(lx, y, x0 + w - lx, h), Color(0.6, 0.0, 0.1, 0.35))
		draw_line(Vector2(lx, y), Vector2(lx, y + h), Color(0.9, 0.15, 0.2), 2)
		draw_string(font, Vector2(lx - 160, y + 13), "巻き上げ開始の限界 →", HORIZONTAL_ALIGNMENT_RIGHT, 156, 12, Color(0.5, 0.0, 0.05))
		# 太陽：時刻に合わせて左から右へ、弧を描いて動く
		var t := clampf(float(game.minutes) / P.DAY_MINUTES, 0.0, 1.0)
		var sx := x0 + w * t
		var sy := y + h - 8.0 - sin(t * PI) * (h - 20.0)
		var sun_col := Color(1.0, 0.85, 0.3).lerp(Color(1.0, 0.5, 0.2), t)
		draw_circle(Vector2(sx, sy), 11.0, Color(1, 0.9, 0.5, 0.35))
		draw_circle(Vector2(sx, sy), 8.0, sun_col)
		if danger:
			draw_string(font, Vector2(sx + 14, sy + 5), "間に合わない！", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0, 0.05))

	func _hm(m: int) -> String:
		return "%d:%02d" % [m / 60, m % 60]


func _ready() -> void:
	meta = Meta.load_or_new()
	_build_ui()
	_new_game()
	title = TitleScreen.new()
	add_child(title)
	title.started.connect(_new_game)


func _new_game() -> void:
	game = Game.new(-1, meta)
	stage.game = game
	meter.game = game
	log_box.clear()
	log_shown = 0
	recent.clear()
	ticker.text = ""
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
	fame_label = _label(top, 20)
	fame_label.add_theme_color_override("font_color", PERM_COL)
	fame_label.tooltip_text = "名声はゲームオーバー後も残る。永続強化に使う"
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var help := Button.new()
	help.text = "？ あそびかた"
	help.pressed.connect(func(): title.show_howto(false, true))
	top.add_child(help)
	var to_title := Button.new()
	to_title.text = "タイトル"
	to_title.pressed.connect(func(): title.show_title())
	top.add_child(to_title)

	hunt_area = VBoxContainer.new()
	hunt_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hunt_area.add_theme_constant_override("separation", 0)
	root.add_child(hunt_area)
	_build_prep(root)

	meter = Meter.new()
	meter.custom_minimum_size = Vector2(0, 56)
	hunt_area.add_child(meter)

	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	hunt_area.add_child(mid)
	var card_bg := PanelContainer.new()
	card_bg.custom_minimum_size = Vector2(300, 0)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.08, 0.07, 0.10)
	csb.content_margin_left = 8
	csb.content_margin_right = 8
	csb.content_margin_top = 8
	card_bg.add_theme_stylebox_override("panel", csb)
	mid.add_child(card_bg)
	var card_scroll := ScrollContainer.new()
	card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card_bg.add_child(card_scroll)
	cards = VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 8)
	card_scroll.add_child(cards)
	stage = StageView.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(stage)

	var tick_bg := PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.05, 0.05, 0.07)
	tsb.content_margin_left = 14
	tsb.content_margin_right = 14
	tsb.content_margin_top = 6
	tsb.content_margin_bottom = 6
	tick_bg.add_theme_stylebox_override("panel", tsb)
	hunt_area.add_child(tick_bg)
	ticker = RichTextLabel.new()
	ticker.bbcode_enabled = true
	ticker.fit_content = true
	ticker.scroll_active = false
	ticker.custom_minimum_size = Vector2(0, 52)
	ticker.add_theme_font_size_override("normal_font_size", 18)
	ticker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tick_row := HBoxContainer.new()
	tick_row.add_theme_constant_override("separation", 6)
	tick_bg.add_child(tick_row)
	tick_row.add_child(ticker)
	# 戦闘の速さ（いつでも切り替えられる）
	var sp_label := Label.new()
	sp_label.text = "戦闘の速さ"
	sp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sp_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	tick_row.add_child(sp_label)
	for opt in SPEEDS:
		var b := Button.new()
		b.text = opt[0]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(64, 40)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_set_speed.bind(float(opt[1])))
		tick_row.add_child(b)
		speed_buttons.append(b)
	_set_speed(speed)

	var bar_bg := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.13, 0.11, 0.09)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 12
	bsb.content_margin_top = 6
	bsb.content_margin_bottom = 6
	bar_bg.add_theme_stylebox_override("panel", bsb)
	hunt_area.add_child(bar_bg)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	bar.custom_minimum_size = Vector2(0, 50)
	bar_bg.add_child(bar)
	hint_label = Label.new()
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	bar.add_child(hint_label)
	hunt_panel = HBoxContainer.new()
	hunt_panel.add_theme_constant_override("separation", 10)
	bar.add_child(hunt_panel)
	panel = hunt_panel
	_build_log_overlay()
	_build_growth_overlay()


## 成長を選ぶ画面（Lvが上がった隊員ごとに出る）
func _build_growth_overlay() -> void:
	growth_overlay = Control.new()
	growth_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	growth_overlay.visible = false
	add_child(growth_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	growth_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	growth_overlay.add_child(center)
	growth_box = VBoxContainer.new()
	growth_box.add_theme_constant_override("separation", 14)
	growth_box.custom_minimum_size = Vector2(720, 0)
	center.add_child(growth_box)


func _show_growth() -> bool:
	var u := game.current_growth()
	if u == null:
		growth_overlay.visible = false
		return false
	for c in growth_box.get_children():
		c.queue_free()
	var promote: bool = game.growth_opts.size() == 1 and game.growth_opts[0].id == "promote"
	var head := "%s が Lv%d に上がった！" % [u.uname, u.level - u.pending_ups + 1]
	var t := _label(growth_box, 30, head)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	var sub := _label(growth_box, 18, "上位クラスに転職できる！" if promote else "どう成長させる？（この隊員だけの成長。死ぬと失われる）")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	growth_box.add_child(row)
	var card := _card(u)
	card.custom_minimum_size = Vector2(300, 0)
	row.add_child(card)
	var opts := VBoxContainer.new()
	opts.add_theme_constant_override("separation", 12)
	opts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(opts)
	for i in game.growth_opts.size():
		var o: Dictionary = game.growth_opts[i]
		var b := Button.new()
		b.text = "%s\n%s" % [o.name, o.desc]
		b.custom_minimum_size = Vector2(360, 84)
		b.add_theme_font_size_override("font_size", 20)
		b.add_theme_color_override("font_color", Color(1, 0.9, 0.5) if promote else Color(0.9, 1, 0.9))
		b.pressed.connect(_on_growth.bind(i))
		opts.add_child(b)
	growth_overlay.visible = true
	growth_overlay.move_to_front()
	return true


func _on_growth(i: int) -> void:
	game.choose_growth(i)
	refresh()


## 過去ログ（戦闘が終わったあとにボタンで開く）
func _build_log_overlay() -> void:
	log_overlay = Control.new()
	log_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	log_overlay.visible = false
	add_child(log_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	log_overlay.add_child(dim)
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.09, 0.12)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	box.add_theme_stylebox_override("panel", sb)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 140
	box.offset_right = -140
	box.offset_top = 60
	box.offset_bottom = -60
	log_overlay.add_child(box)
	var v := VBoxContainer.new()
	box.add_child(v)
	var t := _label(v, 22, "これまでのログ")
	t.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	log_box = RichTextLabel.new()
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	log_box.bbcode_enabled = true
	log_box.add_theme_font_size_override("normal_font_size", 17)
	v.add_child(log_box)
	var close := Button.new()
	close.text = "閉じる"
	close.custom_minimum_size = Vector2(200, 44)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): log_overlay.visible = false)
	v.add_child(close)


func _open_log() -> void:
	log_overlay.visible = true


## 準備画面：見出し＋3列＋下に大きな決定ボタン
func _build_prep(root: Control) -> void:
	prep_area = VBoxContainer.new()
	prep_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prep_area.add_theme_constant_override("separation", 8)
	prep_area.visible = false
	root.add_child(prep_area)
	var band := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.20, 0.15, 0.10)
	bsb.content_margin_left = 16
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	band.add_theme_stylebox_override("panel", bsb)
	prep_area.add_child(band)
	var bv := VBoxContainer.new()
	band.add_child(bv)
	prep_title = _label(bv, 30)
	prep_title.add_theme_color_override("font_color", Color(1, 0.85, 0.45))
	prep_hint = _label(bv, 17)
	prep_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prep_hint.add_theme_color_override("font_color", Color(0.95, 0.88, 0.7))
	prep_tabbar = HBoxContainer.new()
	prep_tabbar.add_theme_constant_override("separation", 6)
	prep_area.add_child(prep_tabbar)
	prep_tab_body = PanelContainer.new()
	prep_tab_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.13, 0.12, 0.16)
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 8
	tsb.content_margin_bottom = 8
	prep_tab_body.add_theme_stylebox_override("panel", tsb)
	prep_area.add_child(prep_tab_body)
	var tsc := ScrollContainer.new()
	tsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	prep_tab_body.add_child(tsc)
	tab_box = VBoxContainer.new()
	tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_box.add_theme_constant_override("separation", 6)
	tsc.add_child(tab_box)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 8)
	prep_area.add_child(cols)
	prep_cols_box = cols
	for i in range(3):
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.12, 0.16) if i < 2 else Color(0.14, 0.10, 0.20)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		pc.add_theme_stylebox_override("panel", sb)
		cols.add_child(pc)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		pc.add_child(sc)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(v)
		prep_cols.append(v)
	prep_action = HBoxContainer.new()
	prep_action.alignment = BoxContainer.ALIGNMENT_END
	prep_action.custom_minimum_size = Vector2(0, 56)
	prep_area.add_child(prep_action)


func _use(c: Container) -> void:
	panel = c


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
	if panel == hunt_panel:
		b.custom_minimum_size = Vector2(0, 46)
		b.add_theme_font_size_override("font_size", 18)
	else:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(0, 34)
	if text.begins_with("▶"):
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	panel.add_child(b)
	return b


func _text(t: String, fs: int = 16, color: Color = Color(0.9, 0.9, 0.9)) -> Label:
	var l := _label(panel, fs, t)
	if panel != hunt_panel:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	return l


## kind: "run" = このランだけ、"perm" = 永続（ゲームオーバー後も残る）
func _header(t: String, kind: String = "") -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	panel.add_child(sp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	if kind != "":
		row.add_child(_tag(kind))
	var l := _label(row, 18, t)
	l.add_theme_color_override("font_color", PERM_COL if kind == "perm" else Color(1, 0.85, 0.4))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := ColorRect.new()
	line.color = Color(0.5, 0.4, 0.2)
	line.custom_minimum_size = Vector2(0, 1)
	panel.add_child(line)


func _tag(kind: String) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.40, 0.22, 0.60) if kind == "perm" else Color(0.26, 0.28, 0.32)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	pc.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "永続" if kind == "perm" else "このランだけ"
	l.add_theme_font_size_override("font_size", 14)
	l.tooltip_text = "ゲームオーバー後も残る" if kind == "perm" else "ゲームオーバーやクリアで失われる"
	pc.tooltip_text = l.tooltip_text
	pc.add_child(l)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pc


func _panel_meta() -> void:
	_header("永続強化（名声 %d）" % meta.fame, "perm")
	_text("名声で買う。ゲームオーバーになっても残る。名声は敵を倒す・夜を守る・救出・クリアで貯まる", 14, PERM_COL)
	for k in Meta.UPGRADES:
		var d: Dictionary = Meta.UPGRADES[k]
		var lv := meta.level(k)
		if lv >= int(d.max):
			_text("%s Lv%d（上限）：%s" % [d.name, lv, d.desc], 16, PERM_COL)
			continue
		var c := meta.cost(k)
		var b := _button("名声%d：%s Lv%d→%d　%s" % [c, d.name, lv, lv + 1, d.desc],
			func(): _msg(game.buy_meta(k)), meta.fame < c)
		b.add_theme_color_override("font_color", PERM_COL)


func _clear_panel() -> void:
	var targets: Array = [hunt_panel, prep_action]
	targets.append_array(prep_cols)
	targets.append(tab_box)
	targets.append(prep_tabbar)
	for t in targets:
		for c in t.get_children():
			t.remove_child(c)
			c.queue_free()
	prep_title.remove_theme_color_override("font_color")
	prep_title.add_theme_color_override("font_color", Color(1, 0.85, 0.45))
	_use(hunt_panel)


func _set_speed(v: float) -> void:
	speed = v
	for i in SPEEDS.size():
		speed_buttons[i].button_pressed = is_equal_approx(float(SPEEDS[i][1]), v)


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
		var bb := ("[color=%s]%s[/color]" % [col, line]) if col != "" else line
		log_box.append_text(bb + "\n")
		recent.append(bb)
		log_shown += 1
	if recent.size() > 0:
		while recent.size() > 2:
			recent.pop_front()
		ticker.text = "\n".join(recent)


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
	fame_label.text = "名声 %d" % meta.fame
	money_label.text = "所持金 %dG　防壁 %d/%d　突破 %d/%d" % [game.money, game.wall_hp, game.wall_max(),
		game.breaches, P.BREACH_LIMIT]
	_sync_log()
	meter.visible = game.phase != Game.Phase.NIGHT
	if hunt_area.visible:
		_update_cards()


## 討伐画面の左に並べる傭兵カード
func _update_cards() -> void:
	for c in cards.get_children():
		cards.remove_child(c)
		c.queue_free()
	if game.phase == Game.Phase.NIGHT:
		_night_cards()
		return
	for u in game.party:
		cards.add_child(_card(u))
	var cap := _card_box(Color(0.9, 0.9, 0.9))
	var cv := cap.get_child(0)
	_label(cv, 16, "隊長（あなた）")
	var cl := _label(cv, 13, "指揮のみ。HPなし・必ず帰還する")
	cl.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	cards.add_child(cap)
	if game.left_unit != null:
		var l := _label(cards, 14, "救出待ち：%s（%dエリア目付近）" % [game.left_unit.uname, game.left_area])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", Color(1, 0.6, 0.6))


## 夜の画面の左：拠点の強化の内容
func _night_cards() -> void:
	var t := _label(cards, 17, "拠点の強化")
	t.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	var cols := {"wall": Color(0.6, 0.6, 0.65), "tower": Color(0.75, 0.6, 0.4), "ward": Color(0.6, 0.8, 1.0)}
	for f in P.FACILITIES:
		var d: Dictionary = P.FACILITIES[f]
		var lv := int(game.fac_lv[f])
		var pc := _card_box(cols[f] if lv > 0 else Color(0.3, 0.3, 0.3))
		var v := pc.get_child(0)
		_label(v, 18, "%s　Lv%d" % [d.name, lv])
		var cut := int(minf(0.9, float(d.per_lv) * lv) * 100)
		var el := _label(v, 14, "%sを%d%%防ぐ" % [P.ENEMIES[d.counter].name, cut] if lv > 0 else "未強化（%sを防げない）" % P.ENEMIES[d.counter].name)
		el.add_theme_color_override("font_color", Color(1, 0.7, 0.4) if lv > 0 else Color(0.6, 0.6, 0.65))
		if f == "wall":
			var bar := ProgressBar.new()
			bar.max_value = game.wall_max()
			bar.value = game.wall_hp
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 12)
			var r := float(game.wall_hp) / game.wall_max()
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(0.3, 0.85, 0.3) if r > 0.5 else (Color(0.95, 0.75, 0.25) if r > 0.25 else Color(0.95, 0.3, 0.3))
			bar.add_theme_stylebox_override("fill", fill)
			var bgs := StyleBoxFlat.new()
			bgs.bg_color = Color(0.25, 0.08, 0.08)
			bar.add_theme_stylebox_override("background", bgs)
			v.add_child(bar)
			_label(v, 15, "HP %d/%d（0で突破される）" % [game.wall_hp, game.wall_max()])
		cards.add_child(pc)
	var info := _card_box(Color(0.8, 0.55, 0.9))
	var iv := info.get_child(0)
	_label(iv, 16, "今夜の軍団")
	var fl := _label(iv, 14, game.forecast_text())
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(iv, 14, "昼に倒した敵%d体 → %d%%弱体" % [game.kills_today,
		int(minf(P.KILL_WEAKEN_MAX, P.KILL_WEAKEN * game.kills_today) * 100)])
	_label(iv, 14, "突破された回数 %d/%d" % [game.breaches, P.BREACH_LIMIT])
	if meta.level("wall") > 0:
		var pl := _label(iv, 14, "永続：拠点の初期耐久 Lv%d（防壁HP+%d）" % [meta.level("wall"), 20 * meta.level("wall")])
		pl.add_theme_color_override("font_color", PERM_COL)
	cards.add_child(info)


func _card_box(col: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.14, 0.18)
	sb.border_width_left = 6
	sb.border_color = col
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	pc.add_child(v)
	return pc


func _card(u: Unit) -> PanelContainer:
	var pc := _card_box(u.color() if u.alive else Color(0.3, 0.3, 0.3))
	var v := pc.get_child(0)
	var name_l := _label(v, 18, "%s　%s Lv%d" % [u.uname, u.class_name_ja(), u.level])
	if not u.alive:
		name_l.text += "（死亡）"
		name_l.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		return pc
	var bar := ProgressBar.new()
	bar.max_value = u.max_hp
	bar.value = u.hp
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	var r := float(u.hp) / u.max_hp
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.85, 0.3) if r > 0.5 else (Color(0.95, 0.75, 0.25) if r > 0.25 else Color(0.95, 0.3, 0.3))
	bar.add_theme_stylebox_override("fill", fill)
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(0.25, 0.08, 0.08)
	bar.add_theme_stylebox_override("background", bgs)
	v.add_child(bar)
	_label(v, 15, "HP %d/%d　攻撃%d　防御%d" % [u.hp, u.max_hp, game.attack_of(u), u.defense])
	var w := _label(v, 14, "%sに強い%s" % [_weak_name(P.CLASSES[u.cls].weak),
		"" if u.level >= Unit.LEVEL_MAX else "　次のLvまで %d" % (u.xp_to_next() - u.xp)])
	w.add_theme_color_override("font_color", Color(1, 0.7, 0.4))
	if not u.growth_log.is_empty():
		var gl := _label(v, 13, "成長：" + "・".join(u.growth_log))
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gl.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	for t in u.traits:
		var d: Dictionary = P.TRAITS[t]
		var tl := _label(v, 14, "特性：%s（%s）" % [d.name, d.desc])
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	return pc


func _hint() -> String:
	match game.phase:
		Game.Phase.MORNING:
			if game.party.is_empty():
				return "次にやること：連れて行く仲間にチェックを入れる。誰もいなければ酒場の無料の傭兵を雇おう"
			return "次にやること：連れて行く仲間を選び、酒場で雇って「出発する」。今夜の予告も見ておこう"
		Game.Phase.DUNGEON:
			if busy:
				return "オートで戦闘中"
			if game.pending_trap:
				return "罠だ。時間をかけて解除するか、強行するか"
			return "左右どちらの道へ進むか、戻るか"
		Game.Phase.MASTER:
			return "マスター戦（オート）：HPを30%まで削るとハープーンを撃ち込む"
		Game.Phase.HARPOON, Game.Phase.WINCH:
			return "巻き上げ中（オート）：入口の外まで出せば日光で燃える。19:00に間に合うか"
		Game.Phase.EVENING:
			return "次にやること：防壁を修復し、今夜の予告に合った設備（★）を強化して「夜を迎える」"
		Game.Phase.NIGHT:
			return ""
		Game.Phase.CLEAR:
			return "クリア！　友だちにも遊んでもらおう"
		Game.Phase.GAMEOVER:
			return "ゲームオーバー。編成や拠点強化を変えてもう一度"
	return ""


func refresh() -> void:
	busy = false
	_update_top()
	var prep := game.phase in [Game.Phase.MORNING, Game.Phase.EVENING, Game.Phase.CLEAR, Game.Phase.GAMEOVER]
	prep_area.visible = prep
	hunt_area.visible = not prep
	stage.mode = "night" if game.phase == Game.Phase.NIGHT else "day"
	if not prep:
		_update_cards()
	if prep:
		stage.popups.clear()
	_clear_panel()
	var tabs := game.phase in [Game.Phase.MORNING, Game.Phase.EVENING]
	prep_tabbar.visible = tabs
	prep_tab_body.visible = tabs
	prep_cols_box.visible = prep and not tabs
	match game.phase:
		Game.Phase.MORNING:
			_panel_morning()
		Game.Phase.DUNGEON:
			_use(hunt_panel)
			_panel_dungeon()
		Game.Phase.EVENING:
			_panel_evening()
		Game.Phase.CLEAR, Game.Phase.GAMEOVER:
			_panel_end()
	_use(hunt_panel)
	_show_growth()


func _main_action(text: String, cb: Callable, disabled: bool = false) -> void:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(320, 50)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	b.pressed.connect(cb)
	prep_action.add_child(b)


func _sub_action(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(160, 50)
	b.pressed.connect(cb)
	prep_action.add_child(b)


# ============================================================
# 準備：朝
# ============================================================
func _panel_morning() -> void:
	prep_title.text = "%d日目　朝の準備（拠点）" % game.day
	prep_hint.text = _hint() + "\n今夜の予告：%s" % game.forecast_text()
	_tab_bar([["party", "仲間（出撃 %d/%d）" % [game.party.size(), game.party_size()]],
		["tavern", "酒場（%d人）" % game.tavern.size()],
		["fame", "名声・永続強化（%d）" % meta.fame]], morning_tab, func(k): morning_tab = k)
	_use(tab_box)
	match morning_tab:
		"party":
			_tab_party()
		"tavern":
			_tab_tavern()
		"fame":
			_panel_meta()
	_main_action("▶ 出発する（07:00）" if not game.party.is_empty() else "仲間を選んでください",
		_on_depart, game.party.is_empty())


## タブの列。current は今のタブ、set_tab(key) で切り替える
func _tab_bar(tabs: Array, current: String, set_tab: Callable) -> void:
	for t in tabs:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.button_pressed = current == t[0]
		b.custom_minimum_size = Vector2(200, 42)
		b.add_theme_font_size_override("font_size", 18)
		if current == t[0]:
			b.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
			b.add_theme_color_override("font_pressed_color", Color(1, 0.85, 0.4))
		elif t[0] == "fame":
			b.add_theme_color_override("font_color", PERM_COL)
		var key: String = t[0]
		b.pressed.connect(func(): set_tab.call(key); refresh())
		prep_tabbar.add_child(b)


func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	tab_box.add_child(g)
	return g


func _card_button(card: PanelContainer, text: String, cb: Callable, disabled: bool = false) -> void:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.pressed.connect(cb)
	card.get_child(0).add_child(b)


func _tab_party() -> void:
	_header("出撃メンバー（%d/%d人）" % [game.party.size(), game.party_size()], "run")
	var g := _grid()
	for u in game.party:
		var c := _card(u)
		c.custom_minimum_size = Vector2(295, 0)
		_card_button(c, "宿舎に戻す", func(): game.toggle_party(u); refresh())
		g.add_child(c)
	for i in range(game.party.size(), P.PARTY_MAX):
		var locked := i >= game.party_size()
		var c := _card_box(Color(0.3, 0.3, 0.3))
		c.custom_minimum_size = Vector2(295, 110)
		var v := c.get_child(0)
		var l := _label(v, 16, "🔒 ロック中" if locked else "空き枠")
		l.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
		var d := _label(v, 13, "名声の永続強化「出撃枠の拡大」で解放" if locked else "宿舎か酒場から選ぶ")
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.add_theme_color_override("font_color", PERM_COL if locked else Color(0.6, 0.6, 0.65))
		g.add_child(c)
	var res := game.reserves()
	_header("宿舎（控え %d/%d人）" % [res.size(), game.reserve_max()], "run")
	if res.is_empty():
		_text("控えはいない。酒場で雇うと宿舎に入る", 15, RUN_COL)
	var g2 := _grid()
	for u in res:
		var c := _card(u)
		c.custom_minimum_size = Vector2(295, 0)
		_card_button(c, "出撃させる", func(): game.toggle_party(u); refresh(), game.party.size() >= game.party_size())
		_card_button(c, "解雇", func(): game.dismiss(u); refresh())
		g2.add_child(c)
	if game.left_unit != null:
		_text("救出待ち：%s（%dエリア目付近）。今日そのエリアまで行けば救出できる" % [game.left_unit.uname, game.left_area],
			16, Color(1, 0.6, 0.6))


func _tab_tavern() -> void:
	_header("酒場（隊員 %d/%d人）" % [game.roster.size(), game.roster_max()], "run")
	_text("顔ぶれは毎朝変わる。1人は無料。Lv2以上の傭兵は、成長を選び済みの状態でやって来る", 14, RUN_COL)
	var g := _grid()
	for i in range(game.tavern.size()):
		var t: Dictionary = game.tavern[i]
		var u: Unit = t.unit
		var c := _card(u)
		c.custom_minimum_size = Vector2(295, 0)
		var cost := "無料" if int(t.cost) == 0 else "%dG" % int(t.cost)
		_card_button(c, "雇う（%s）" % cost, func(): _msg(game.hire(i)), game.money < int(t.cost))
		g.add_child(c)
	if game.tavern.is_empty():
		_text("今日の候補はもういない", 15, RUN_COL)


## 隊員の表示（攻撃力は本人の成長と特性から）
func _ulabel(u: Unit) -> String:
	return "%s（%s Lv%d）HP%d/%d 攻撃%d 特性:%s" % [u.uname, u.class_name_ja(), u.level, u.hp, u.max_hp,
		game.attack_of(u), u.traits_text()]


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
	if game.pending_trap:
		_button("▶ 解除する（+%d分）" % game.trap_disarm_min(), _on_trap.bind(true))
		_button("▶ 強行する（全員%dダメージ%s）" % [game.trap_damage(),
			"・あと回復+%d" % P.TRAP_HEAL_PRIEST if game.has_class("priest") else ""], _on_trap.bind(false))
		return
	var chance := int(P.LEFT_BEHIND_PER_AREA * game.area * 100)
	if game.area > 0:
		_button("◀ 戻る（取り残し%d%%）" % chance, _on_retreat)
	_button("ログ", _open_log)
	var ps := game.get_paths()
	if ps.is_empty():
		_button("▶ 進む（最深部へ）", _on_advance)
		return
	for k in ps.size():
		_button("▶ %s：%s" % [["左", "右"][k], game.path_text(ps[k])], _on_advance.bind(k))


func _on_trap(disarm: bool) -> void:
	game.resolve_trap(disarm)
	if not disarm:
		stage.popup("-%d" % game.trap_damage(), stage.party_anchor(), Color(1, 0.4, 0.4))
		stage.shake = 6.0
	await _after_battle_result(game.after_battle())


func _on_retreat() -> void:
	game.retreat()
	refresh()


func _on_advance(path_index: int = 0) -> void:
	_clear_panel()
	_text("オートで進行中……", 18, Color(0.8, 0.8, 0.85))
	busy = true
	var r := game.advance(path_index)
	_update_top()
	if r.has("rescued"):
		stage.popup("救出！", stage.party_anchor(), Color(0.6, 1, 0.6))
	match r.event:
		"rest":
			stage.popup("回復", stage.party_anchor(), Color(0.5, 1, 0.5))
		"trap_choice":
			stage.popup("罠！", stage.party_anchor(), Color(1, 0.4, 0.4))
	if r.has("cursed"):
		stage.popup("呪い！", stage.party_anchor() + Vector2(0, -80), Color(0.8, 0.5, 1))
		stage.shake = 5.0
	if r.has("sniped"):
		stage.popup("先制！", stage.enemy_anchor(), Color(0.5, 0.8, 1))
	if r.has("money"):
		stage.popup("+%dG" % int(r.money), stage.party_anchor() + Vector2(0, -40), Color(1, 0.9, 0.3))
	await _wait(0.5)
	if r.event == "battle":
		await _run_battle()
		var res := game.after_battle()
		await _after_battle_result(res)
		return
	if r.event == "master":
		await _wait(0.4)
		await _run_master()
		return
	if r.event == "trap_choice":
		refresh()
		return
	await _after_battle_result(game.after_battle())


func _run_battle() -> void:
	while not game.battle_over():
		var acts := game.combat_round()
		_show_acts(acts)
		_update_top()
		await _wait(0.9)


func _show_acts(acts: Array) -> void:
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
				stage.popup(t, stage.enemy_anchor() + jitter * 1.5, col)
			"heal":
				stage.popup("+%d" % int(a.dmg), stage.party_anchor() + Vector2(-60, -20) + jitter, Color(0.5, 1, 0.5))
			"enemy_hit":
				stage.popup(str(a.dmg), stage.party_anchor() + jitter * 1.5, Color(1, 0.4, 0.4))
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
		await _wait(0.6)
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
	stage.popup("ハープーン命中！", stage.enemy_anchor() + Vector2(0, -40), Color(1, 1, 1))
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
				stage.popup("ワイヤーが外れた！", stage.enemy_anchor() + Vector2(0, -40), Color(1, 0.4, 0.4))
				await _wait(0.8)
				await _run_master()
				return
			_:
				stage.popup("巻き上げ！", stage.enemy_anchor() + Vector2(0, -70), Color(0.8, 0.9, 1))


func _burn() -> void:
	stage.burn_t = 0.0
	stage.flash_t = 1.0
	var n := 0
	while stage.burn_t < 1.0:
		stage.burn_t = minf(1.0, stage.burn_t + 0.02)
		n += 1
		if n % 8 == 0:
			stage.popup("燃える！", stage.enemy_anchor() + Vector2(randf_range(-60, 60), -30), Color(1, 0.6, 0.1))
		await get_tree().process_frame
	await _wait(0.6)
	stage.burn_t = -1.0
	game.enemies.clear()


# ============================================================
# 夕方：拠点強化
# ============================================================
func _panel_evening() -> void:
	prep_title.text = "%d日目　夕方の準備（拠点）" % game.day
	prep_hint.text = _hint() + "\n今夜の予告：%s" % game.forecast_text()
	_tab_bar([["defense", "防衛設備（防壁 %d/%d）" % [game.wall_hp, game.wall_max()]], ["forecast", "今夜の予告"],
		["party", "隊員（%d人）" % game.roster.size()], ["fame", "名声・永続強化（%d）" % meta.fame]],
		evening_tab, func(k): evening_tab = k)
	_use(tab_box)
	match evening_tab:
		"defense":
			_tab_defense()
		"forecast":
			_tab_forecast()
		"party":
			_tab_roster_view()
		"fame":
			_panel_meta()
	_main_action("▶ 夜を迎える", _on_night)


func _tab_defense() -> void:
	_header("防衛設備の強化", "run")
	var g := _grid()
	var cols := {"wall": Color(0.6, 0.6, 0.65), "tower": Color(0.75, 0.6, 0.4), "ward": Color(0.6, 0.8, 1.0)}
	for f in P.FACILITIES:
		var d: Dictionary = P.FACILITIES[f]
		var lv := int(game.fac_lv[f])
		var c := _card_box(cols[f] if lv > 0 else Color(0.3, 0.3, 0.3))
		c.custom_minimum_size = Vector2(295, 0)
		var v := c.get_child(0)
		var star := "　★おすすめ" if d.counter == _forecast_top() else ""
		var tl := _label(v, 18, "%s　Lv%d%s" % [d.name, lv, star])
		if star != "":
			tl.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
		var dl := _label(v, 14, d.desc)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var cut := int(minf(0.9, float(d.per_lv) * lv) * 100)
		var el := _label(v, 14, "いま：%sを%d%%防ぐ" % [P.ENEMIES[d.counter].name, cut])
		el.add_theme_color_override("font_color", Color(1, 0.7, 0.4))
		if f == "wall":
			_label(v, 15, "HP %d/%d" % [game.wall_hp, game.wall_max()])
			var rc := game.repair_cost()
			if rc > 0:
				_card_button(c, "修復する（%dG）" % mini(rc, game.money), func(): _msg(game.repair()), game.money <= 0)
		if lv < 5:
			_card_button(c, "強化する（%dG）" % game.fac_cost(f), func(): _msg(game.fac_up(f)), game.money < game.fac_cost(f))
		else:
			_label(v, 14, "上限")
		g.add_child(c)


func _tab_forecast() -> void:
	_header("今夜の予告")
	_text(game.forecast_text(), 20, Color(0.7, 0.8, 1.0))
	var g := _grid()
	for t in game.forecast:
		var c := _card_box(P.ENEMIES[t].color)
		c.custom_minimum_size = Vector2(295, 0)
		var v := c.get_child(0)
		_label(v, 18, "%s　%d%%" % [P.ENEMIES[t].name, int(float(game.forecast[t]) * 100)])
		for f in P.FACILITIES:
			if P.FACILITIES[f].counter == t:
				_label(v, 14, "対策：%s（いまLv%d）" % [P.FACILITIES[f].name, int(game.fac_lv[f])])
		g.add_child(c)
	_text("昼に倒した敵 %d体 → 夜の軍団が %d%% 弱まる" % [game.kills_today,
		int(minf(P.KILL_WEAKEN_MAX, P.KILL_WEAKEN * game.kills_today) * 100)], 16)
	_text("拠点を突破された回数 %d/%d（%d回でゲームオーバー）" % [game.breaches, P.BREACH_LIMIT, P.BREACH_LIMIT], 16,
		Color(1, 0.6, 0.6) if game.breaches > 0 else Color(0.85, 0.85, 0.9))


func _tab_roster_view() -> void:
	_header("隊員（%d/%d人）" % [game.roster.size(), game.roster_max()], "run")
	_text("夜の防衛に隊員は関わらない。明日の朝に全回復する", 14, RUN_COL)
	var g := _grid()
	for u in game.roster:
		var c := _card(u)
		c.custom_minimum_size = Vector2(295, 0)
		g.add_child(c)
	if game.left_unit != null:
		_text("救出待ち：%s（%dエリア目付近）。明日そのエリアまで行けば救出できる" % [game.left_unit.uname, game.left_area],
			16, Color(1, 0.6, 0.6))


# ============================================================
# クリア／ゲームオーバー
# ============================================================
func _panel_end() -> void:
	var cleared := game.phase == Game.Phase.CLEAR
	prep_title.text = "ステージクリア！" if cleared else "ゲームオーバー"
	prep_title.add_theme_color_override("font_color", Color(1, 0.85, 0.45) if cleared else Color(1, 0.45, 0.45))
	if cleared:
		prep_hint.text = "%d日目、%sにマスターを日の光で焼いた。" % [game.day, P.clock_text(game.minutes)]
	else:
		prep_hint.text = game.gameover_reason
	_use(prep_cols[0])
	_header("残るもの", "perm")
	_text("名声：このランで +%d（合計 %d）" % [game.fame_run, meta.fame], 18, PERM_COL)
	_text("永続強化はそのまま次のランに持ち越す", 16, PERM_COL)
	_text("これまで %d回挑戦、%d回クリア" % [meta.runs, meta.clears], 15, Color(0.8, 0.8, 0.85))
	_use(prep_cols[1])
	_header("失うもの", "run")
	for t in ["お金（%dG）" % game.money, "隊員とその成長（%d人）" % game.roster.size(),
			"防衛設備（防壁・射撃台・結界）"]:
		_text("・" + t, 16, RUN_COL)
	_use(prep_cols[2])
	_panel_meta()
	_sub_action("タイトルへ", func(): title.show_title())
	_main_action("▶ 新しいランを始める", _new_game)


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
	_text("オートで防衛中……", 18, Color(0.8, 0.8, 0.85))
	var r := game.run_night()
	prep_area.visible = false
	hunt_area.visible = true
	_update_cards()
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
				stage.night_units.append({"x": stage.size.x + randf() * 300.0, "y": stage.ground_y() - 26.0 - randf() * 40.0,
					"color": P.ENEMIES[t].color, "speed": randf_range(260.0, 360.0) * speed})
		await _wait(1.6)
		wall_now = maxi(0, wall_now - int(w.damage))
		game.wall_hp = wall_now
		stage.popup("-%d" % int(w.damage), Vector2(255, stage.ground_y() - 160), Color(1, 0.4, 0.4))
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
	var lines: Array = ["[color=#f0c060]朝が来た[/color]　防壁 %d → %d、稼いだお金 %dG" % [int(r.wall_before), int(r.wall_after), int(r.earned)]]
	for w in r.waves:
		var parts: Array = []
		for t in w.types:
			parts.append("%s%d" % [P.ENEMIES[t].name, int(round(float(w.types[t].power)))])
		var l := "%s　%s → 防壁に%dダメージ" % [w.label, "・".join(parts), int(w.damage)]
		lines.append(("[color=#ff7a7a]%s（突破された！ %d/%d回目）[/color]" % [l, game.breaches, P.BREACH_LIMIT]) if w.breach else l)
	ticker.text = "\n".join(lines)
	_button("ログ", _open_log)
	_button("▶ 翌朝へ", _on_morning)


func _on_morning() -> void:
	stage.night_wave_label = ""
	game.finish_night()
	refresh()
