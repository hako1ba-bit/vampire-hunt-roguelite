class_name StageView
extends Control
## 横から見た画面。左が入口／拠点、右へエリアが続く。絵は仮の四角。

var game: Game
var mode := "day"            # "day" / "night"
var harpoon_t := -1.0        # 0〜1 でハープーンが飛ぶ
var burn_t := -1.0           # 0〜1 で日光に焼かれる
var flash_t := 0.0
var shake := 0.0
var popups: Array = []       # {pos, text, color, t}
var night_units: Array = []  # {x, y, color, speed, t}
var night_wave_label := ""

const ENTRANCE_X := 110.0
const AREA_W := 205.0
const GROUND_Y := 290.0


func area_x(a: float) -> float:
	return ENTRANCE_X + 60.0 + a * AREA_W


func popup(text: String, pos: Vector2, color: Color = Color.WHITE) -> void:
	popups.append({"pos": pos, "text": text, "color": color, "t": 0.0})


func _process(delta: float) -> void:
	for p in popups:
		p.t = float(p.t) + delta
	popups = popups.filter(func(p): return float(p.t) < 1.2)
	for u in night_units:
		u.x = float(u.x) - float(u.speed) * delta
	flash_t = maxf(0.0, flash_t - delta)
	shake = maxf(0.0, shake - delta * 20.0)
	queue_redraw()


func sky_color() -> Color:
	if mode == "night":
		return Color(0.06, 0.06, 0.14)
	var m := float(game.minutes) / P.DAY_MINUTES
	var morning := Color(0.55, 0.70, 0.85)
	var noon := Color(0.45, 0.65, 0.95)
	var dusk := Color(0.90, 0.45, 0.30)
	if m < 0.5:
		return morning.lerp(noon, m * 2.0)
	if m < 0.85:
		return noon.lerp(dusk, (m - 0.5) / 0.35)
	return dusk.lerp(Color(0.25, 0.15, 0.30), clampf((m - 0.85) / 0.15, 0.0, 1.0))


func _draw() -> void:
	var font := get_theme_default_font()
	var off := Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	draw_rect(Rect2(Vector2.ZERO, size), sky_color())
	if mode == "night":
		_draw_night(font, off)
	else:
		_draw_day(font, off)
	for p in popups:
		var a := 1.0 - float(p.t) / 1.2
		var c: Color = p.color
		c.a = a
		draw_string(font, p.pos + Vector2(0, -40.0 * float(p.t)) + off, p.text,
			HORIZONTAL_ALIGNMENT_CENTER, 160, 22, c)
	if flash_t > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.95, 0.7, flash_t))


func _draw_day(font: Font, off: Vector2) -> void:
	# 太陽
	var m := clampf(float(game.minutes) / P.DAY_MINUTES, 0.0, 1.0)
	var sun := Vector2(lerpf(60.0, size.x - 60.0, m), 70.0 - sin(m * PI) * 40.0 + 30.0)
	draw_circle(sun, 18.0, Color(1.0, 0.85, 0.3))
	_draw_legend(font)
	# 地上（入口の外）と根城の中
	draw_rect(Rect2(0, GROUND_Y, ENTRANCE_X, size.y - GROUND_Y), Color(0.35, 0.50, 0.25))
	draw_rect(Rect2(ENTRANCE_X, 110, size.x - ENTRANCE_X, size.y - 110), Color(0.16, 0.12, 0.16))
	# 入口の光
	var light := Color(1.0, 0.9, 0.6, 0.25 * (1.0 - m))
	draw_rect(Rect2(ENTRANCE_X, 110, 40, GROUND_Y - 110), light)
	# 車とウィンチ
	draw_rect(Rect2(Vector2(12, GROUND_Y - 34) + off, Vector2(70, 26)), Color(0.75, 0.75, 0.80))
	draw_rect(Rect2(Vector2(26, GROUND_Y - 50) + off, Vector2(38, 18)), Color(0.60, 0.65, 0.75))
	draw_circle(Vector2(28, GROUND_Y - 6) + off, 8, Color(0.1, 0.1, 0.1))
	draw_circle(Vector2(68, GROUND_Y - 6) + off, 8, Color(0.1, 0.1, 0.1))
	draw_rect(Rect2(Vector2(80, GROUND_Y - 28) + off, Vector2(12, 12)), Color(0.85, 0.65, 0.2))
	draw_string(font, Vector2(10, GROUND_Y + 22), "入口", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	# エリア
	for a in range(1, P.DEPTH + 1):
		var x := area_x(a)
		draw_line(Vector2(x - AREA_W / 2.0, 120), Vector2(x - AREA_W / 2.0, GROUND_Y), Color(0.3, 0.25, 0.3), 2)
		var label := "最深部" if a == P.DEPTH else "%dエリア" % a
		var col := Color(1, 1, 1, 0.9) if a <= game.area else Color(1, 1, 1, 0.35)
		draw_string(font, Vector2(x - 50, 140), label, HORIZONTAL_ALIGNMENT_CENTER, 100, 16, col)
		if game.left_unit != null and a == game.left_area:
			draw_string(font, Vector2(x - 60, 162), "※取り残し", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 0.6, 0.6))
	draw_line(Vector2(ENTRANCE_X, GROUND_Y), Vector2(size.x, GROUND_Y), Color(0.4, 0.35, 0.35), 3)

	if game.phase == Game.Phase.MORNING or game.phase == Game.Phase.EVENING:
		return
	var px := area_x(game.area) if game.area > 0 else ENTRANCE_X - 40.0
	# 隊員
	var i := 0
	for u in game.party:
		if not u.alive:
			continue
		var pos := Vector2(px - 30.0 - (i % 2) * 34.0, GROUND_Y - 34.0 - (i / 2) * 36.0) + off
		draw_rect(Rect2(pos, Vector2(26, 30)), u.color())
		var r := float(u.hp) / u.max_hp
		draw_rect(Rect2(pos + Vector2(0, -6), Vector2(26, 4)), Color(0.2, 0, 0))
		draw_rect(Rect2(pos + Vector2(0, -6), Vector2(26 * r, 4)), Color(0.3, 0.9, 0.3))
		draw_string(font, pos + Vector2(13, 20), u.class_name_ja().substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(0, 0, 0))
		draw_string(font, pos + Vector2(-12, -10 - (i % 2) * 14), u.uname, HORIZONTAL_ALIGNMENT_CENTER, 50, 12, Color(1, 1, 1, 0.9))
		i += 1
	# 隊長（HPなし）
	var cpos := Vector2(px - 30.0 - 2 * 34.0, GROUND_Y - 30.0) + off
	draw_rect(Rect2(cpos, Vector2(20, 26)), Color(0.9, 0.9, 0.9))
	draw_string(font, cpos + Vector2(-10, -6), "隊長", HORIZONTAL_ALIGNMENT_CENTER, 40, 12, Color(1, 1, 1, 0.9))
	# 敵
	var j := 0
	for e in game.enemies:
		if int(e.hp) <= 0:
			continue
		if e.type == "master":
			var mpos := Vector2(px + 30.0, GROUND_Y - 70.0) + off
			if game.phase == Game.Phase.WINCH:
				mpos = Vector2(px + 20.0, GROUND_Y - 70.0) + off
			var mc := Color(0.75, 0.10, 0.15)
			if burn_t >= 0.0:
				mc = mc.lerp(Color(1.0, 0.6, 0.1), burn_t)
			draw_rect(Rect2(mpos, Vector2(46, 70)), mc)
			var mr := float(e.hp) / float(e.max_hp)
			draw_rect(Rect2(mpos + Vector2(-10, -12), Vector2(66, 6)), Color(0.2, 0, 0))
			draw_rect(Rect2(mpos + Vector2(-10, -12), Vector2(66 * mr, 6)), Color(0.9, 0.2, 0.2))
			var wl := 66.0 * P.WEAK_LINE
			draw_line(mpos + Vector2(-10 + wl, -14), mpos + Vector2(-10 + wl, -4), Color.WHITE, 1)
			draw_string(font, mpos + Vector2(-17, -18), "マスター %d/%d" % [int(e.hp), int(e.max_hp)], HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 0.8, 0.8))
			continue
		var d: Dictionary = P.ENEMIES[e.type]
		var epos := Vector2(px + 20.0 + (j % 3) * 30.0, GROUND_Y - 28.0 - (j / 3) * 34.0) + off
		draw_rect(Rect2(epos, Vector2(22, 24)), d.color)
		var er := float(e.hp) / float(e.max_hp)
		draw_rect(Rect2(epos + Vector2(0, -6), Vector2(22 * er, 3)), Color(0.9, 0.3, 0.3))
		var short := {"bat": "蝠", "werewolf": "狼", "servant": "眷"}
		draw_string(font, epos + Vector2(11, 18), short[e.type], HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(1, 1, 1))
		j += 1
	# ハープーンとワイヤー
	if harpoon_t >= 0.0:
		var from := Vector2(px - 30.0, GROUND_Y - 30.0)
		var to := Vector2(px + 40.0, GROUND_Y - 40.0)
		var tip := from.lerp(to, harpoon_t)
		draw_line(from, tip, Color(0.9, 0.9, 0.9), 3)
		draw_rect(Rect2(tip - Vector2(4, 4), Vector2(8, 8)), Color(1, 1, 1))
	if game.phase == Game.Phase.WINCH or burn_t >= 0.0:
		draw_line(Vector2(86, GROUND_Y - 22), Vector2(px + 30.0, GROUND_Y - 40.0) + off, Color(0.85, 0.85, 0.85), 2)


func _draw_legend(font: Font) -> void:
	var x := size.x - 560.0
	var items := [["ア", "アタッカー", P.CLASSES.attacker.color], ["シ", "シューター", P.CLASSES.shooter.color],
		["プ", "プリースト", P.CLASSES.priest.color], ["蝠", "コウモリ", P.ENEMIES.bat.color],
		["狼", "狼男", P.ENEMIES.werewolf.color], ["眷", "眷属", P.ENEMIES.servant.color]]
	for it in items:
		draw_rect(Rect2(x, 12, 16, 16), it[2])
		draw_string(font, Vector2(x + 20, 26), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.85))
		x += 92.0


func _draw_night(font: Font, off: Vector2) -> void:
	for k in range(40):
		var sx := fmod(k * 137.0, size.x)
		var sy := fmod(k * 59.0, 120.0) + 10.0
		draw_rect(Rect2(sx, sy, 2, 2), Color(1, 1, 1, 0.6))
	draw_circle(Vector2(size.x - 120, 60), 22, Color(0.9, 0.9, 0.8))
	draw_rect(Rect2(0, GROUND_Y, size.x, size.y - GROUND_Y), Color(0.12, 0.16, 0.12))
	# 拠点
	draw_rect(Rect2(Vector2(20, GROUND_Y - 90) + off, Vector2(120, 90)), Color(0.40, 0.35, 0.30))
	draw_string(font, Vector2(30, GROUND_Y - 100), "拠点", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	var wall_col := Color(0.6, 0.6, 0.65) if game.wall_hp > 0 else Color(0.3, 0.2, 0.2)
	draw_rect(Rect2(Vector2(160, GROUND_Y - 70) + off, Vector2(18, 70)), wall_col)
	var r := float(game.wall_hp) / game.wall_max()
	draw_rect(Rect2(150, GROUND_Y - 86, 40, 6), Color(0.2, 0, 0))
	draw_rect(Rect2(150, GROUND_Y - 86, 40 * r, 6), Color(0.3, 0.9, 0.3))
	if int(game.fac_lv.tower) > 0:
		draw_rect(Rect2(Vector2(100, GROUND_Y - 140) + off, Vector2(20, 50)), Color(0.5, 0.45, 0.4))
	if int(game.fac_lv.ward) > 0:
		draw_arc(Vector2(170, GROUND_Y - 30), 70, -PI / 2, PI / 2, 24, Color(0.6, 0.8, 1.0, 0.4), 2)
	for u in night_units:
		if float(u.x) > 185.0:
			draw_rect(Rect2(Vector2(u.x, u.y) + off, Vector2(16, 18)), u.color)
	draw_string(font, Vector2(size.x / 2 - 200, 160), night_wave_label, HORIZONTAL_ALIGNMENT_CENTER, 400, 22)
