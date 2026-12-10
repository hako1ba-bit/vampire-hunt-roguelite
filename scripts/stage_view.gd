class_name StageView
extends Control
## 横から見た画面。今いるエリアと次のエリアの2つを表示する。
## 左が入口側、右が奥。絵は仮の四角。

var game: Game
var mode := "day"            # "day" / "night"
var harpoon_t := -1.0        # 0〜1 でハープーンが飛ぶ
var burn_t := -1.0           # 0〜1 で日光に焼かれる
var flash_t := 0.0
var shake := 0.0
var popups: Array = []       # {pos, text, color, t}
var night_units: Array = []  # {x, y, color, speed}
var night_wave_label := ""

const VIEW_AREAS := 2
const CEIL_Y := 70.0


func ground_y() -> float:
	return size.y - 46.0


func area_w() -> float:
	return size.x / VIEW_AREAS


## 画面の左端に来るエリア（今いるエリア。最深部では1つ手前から）
func view_start() -> int:
	if game == null:
		return 0
	return clampi(game.area, 0, maxi(0, P.DEPTH - (VIEW_AREAS - 1)))


## エリアaの中心のx
func area_x(a: float) -> float:
	return (a - view_start()) * area_w() + area_w() * 0.5


## 隊員と敵が並ぶ基準のx（入口の外では車を避けて右寄りに）
func stand_x() -> float:
	return area_x(game.area) + (110.0 if game.area == 0 else 0.0)


## 仲間の頭上あたり（ポップアップ用）
func party_anchor() -> Vector2:
	return Vector2(stand_x() - 100.0, ground_y() - 110.0)


## 敵の頭上あたり（ポップアップ用）
func enemy_anchor() -> Vector2:
	return Vector2(stand_x() + 90.0, ground_y() - 130.0)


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
	if game == null:
		return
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
		var pp: Vector2 = p.pos + Vector2(-90, -40.0 * float(p.t)) + off
		draw_string_outline(font, pp, p.text, HORIZONTAL_ALIGNMENT_CENTER, 180, 26, 6, Color(0, 0, 0, a * 0.8))
		draw_string(font, pp, p.text, HORIZONTAL_ALIGNMENT_CENTER, 180, 26, c)
	if flash_t > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.95, 0.7, flash_t))


func _draw_day(font: Font, off: Vector2) -> void:
	var gy := ground_y()
	var aw := area_w()
	var m := clampf(float(game.minutes) / P.DAY_MINUTES, 0.0, 1.0)
	var start := view_start()
	for i in range(VIEW_AREAS):
		var a := start + i
		var x0 := i * aw
		if a > P.DEPTH:
			draw_rect(Rect2(x0, CEIL_Y, aw, size.y - CEIL_Y), Color(0.08, 0.06, 0.08))
			continue
		if a == 0:
			# 入口の外：草地・車・ウィンチ・入口の光
			draw_rect(Rect2(x0, gy, aw, size.y - gy), Color(0.35, 0.50, 0.25))
			var sun := Vector2(x0 + lerpf(40.0, aw - 40.0, m), 110.0 - sin(m * PI) * 50.0)
			draw_circle(sun, 22.0, Color(1.0, 0.85, 0.3))
			var cx := x0 + 30.0
			draw_rect(Rect2(Vector2(cx, gy - 44) + off, Vector2(110, 34)), Color(0.75, 0.75, 0.80))
			draw_rect(Rect2(Vector2(cx + 20, gy - 66) + off, Vector2(56, 24)), Color(0.60, 0.65, 0.75))
			draw_circle(Vector2(cx + 22, gy - 8) + off, 11, Color(0.1, 0.1, 0.1))
			draw_circle(Vector2(cx + 88, gy - 8) + off, 11, Color(0.1, 0.1, 0.1))
			draw_rect(Rect2(Vector2(cx + 110, gy - 36) + off, Vector2(16, 16)), Color(0.85, 0.65, 0.2))
			draw_string(font, Vector2(cx, gy + 30), "入口の外（日光）", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			draw_rect(Rect2(x0 + aw - 20, CEIL_Y, 20, gy - CEIL_Y), Color(0.32, 0.27, 0.24))
			draw_rect(Rect2(x0 + aw - 60, CEIL_Y + 40, 40, gy - CEIL_Y - 40), Color(1.0, 0.9, 0.6, 0.25 * (1.0 - m)))
			continue
		draw_rect(Rect2(x0, CEIL_Y, aw, size.y - CEIL_Y), Color(0.16, 0.12, 0.16))
		draw_rect(Rect2(x0, gy, aw, size.y - gy), Color(0.22, 0.17, 0.19))
		draw_line(Vector2(x0, CEIL_Y), Vector2(x0, gy), Color(0.32, 0.26, 0.32), 3)
		var label := "最深部（マスター）" if a == P.DEPTH else "%dエリア目" % a
		var here := a == game.area
		var col := Color(1, 0.9, 0.5) if here else Color(1, 1, 1, 0.55)
		draw_string(font, Vector2(x0, CEIL_Y + 32), label, HORIZONTAL_ALIGNMENT_CENTER, aw, 22, col)
		if a > game.area and game.phase == Game.Phase.DUNGEON:
			var ps: Array = game.get_paths() if a == game.area + 1 and not game.pending_trap else []
			if ps.is_empty():
				draw_string(font, Vector2(x0, CEIL_Y + 58), "？", HORIZONTAL_ALIGNMENT_CENTER, aw, 20, Color(1, 1, 1, 0.35))
			else:
				# 分かれ道：上が左の道、下が右の道
				for k in ps.size():
					_draw_path(font, ps[k], ["左の道", "右の道"][k], Vector2(x0 + 12, CEIL_Y + 50 + k * 150), aw - 24)
		if game.left_unit != null and a == game.left_area:
			draw_string(font, Vector2(x0, CEIL_Y + 80), "※%sが取り残されている" % game.left_unit.uname,
				HORIZONTAL_ALIGNMENT_CENTER, aw, 16, Color(1, 0.6, 0.6))
		if a == P.DEPTH and a != game.area:
			draw_rect(Rect2(Vector2(x0 + aw * 0.5 - 30, gy - 100), Vector2(60, 100)), Color(0.45, 0.08, 0.12, 0.5))
	draw_line(Vector2(0, gy), Vector2(size.x, gy), Color(0.4, 0.35, 0.35), 3)
	_draw_minimap(font)
	_draw_legend(font)

	if game.phase == Game.Phase.MORNING or game.phase == Game.Phase.EVENING:
		return
	var px := stand_x()
	# 隊員
	var i := 0
	for u in game.party:
		if not u.alive:
			continue
		var pos := Vector2(px - 70.0 - i * 58.0, gy - 56.0) + off
		draw_rect(Rect2(pos, Vector2(44, 56)), u.color())
		var r := float(u.hp) / u.max_hp
		draw_rect(Rect2(pos + Vector2(0, -10), Vector2(44, 6)), Color(0.2, 0, 0))
		draw_rect(Rect2(pos + Vector2(0, -10), Vector2(44 * r, 6)), Color(0.3, 0.9, 0.3))
		draw_string(font, pos + Vector2(0, 36), u.class_name_ja().substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, 44, 22, Color(0, 0, 0))
		draw_string(font, pos + Vector2(-20, -16), u.uname, HORIZONTAL_ALIGNMENT_CENTER, 84, 15, Color(1, 1, 1, 0.95))
		i += 1
	# 隊長（HPなし）
	var cpos := Vector2(px - 70.0 - i * 58.0, gy - 50.0) + off
	draw_rect(Rect2(cpos, Vector2(34, 50)), Color(0.9, 0.9, 0.9))
	draw_string(font, cpos + Vector2(-20, -8), "隊長", HORIZONTAL_ALIGNMENT_CENTER, 74, 15, Color(1, 1, 1, 0.95))
	# 敵
	var j := 0
	for e in game.enemies:
		if int(e.hp) <= 0:
			continue
		if e.type == "master":
			var mpos := Vector2(px + 40.0, gy - 110.0) + off
			var mc := Color(0.75, 0.10, 0.15)
			if burn_t >= 0.0:
				mc = mc.lerp(Color(1.0, 0.6, 0.1), burn_t)
			draw_rect(Rect2(mpos, Vector2(70, 110)), mc)
			var mr := float(e.hp) / float(e.max_hp)
			draw_rect(Rect2(mpos + Vector2(-25, -16), Vector2(120, 8)), Color(0.2, 0, 0))
			draw_rect(Rect2(mpos + Vector2(-25, -16), Vector2(120 * mr, 8)), Color(0.9, 0.2, 0.2))
			var wl := 120.0 * P.WEAK_LINE
			draw_line(mpos + Vector2(-25 + wl, -20), mpos + Vector2(-25 + wl, -6), Color.WHITE, 2)
			draw_string(font, mpos + Vector2(-45, -24), "マスター %d/%d" % [int(e.hp), int(e.max_hp)],
				HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color(1, 0.8, 0.8))
			continue
		var d: Dictionary = P.ENEMIES[e.type]
		var epos := Vector2(px + 30.0 + (j % 3) * 50.0, gy - 40.0 - (j / 3) * 56.0) + off
		draw_rect(Rect2(epos, Vector2(38, 40)), d.color)
		var er := float(e.hp) / float(e.max_hp)
		draw_rect(Rect2(epos + Vector2(0, -8), Vector2(38, 5)), Color(0.2, 0, 0))
		draw_rect(Rect2(epos + Vector2(0, -8), Vector2(38 * er, 5)), Color(0.9, 0.3, 0.3))
		var short := {"bat": "蝠", "werewolf": "狼", "servant": "眷"}
		draw_string(font, epos + Vector2(0, 28), short[e.type], HORIZONTAL_ALIGNMENT_CENTER, 38, 20, Color(1, 1, 1))
		j += 1
	# ハープーンとワイヤー
	if harpoon_t >= 0.0:
		var from := Vector2(px - 70.0, gy - 40.0)
		var to := Vector2(px + 60.0, gy - 60.0)
		var tip := from.lerp(to, harpoon_t)
		draw_line(from, tip, Color(0.9, 0.9, 0.9), 4)
		draw_rect(Rect2(tip - Vector2(6, 6), Vector2(12, 12)), Color(1, 1, 1))
	if game.phase == Game.Phase.WINCH or burn_t >= 0.0:
		var anchor := Vector2(area_x(0) - area_w() * 0.5 + 156.0, gy - 28.0)
		if view_start() > 0:
			anchor = Vector2(0, gy - 60.0)
			draw_string(font, Vector2(8, gy - 150), "← 入口まで %dエリア" % game.area, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
				Color(0.9, 0.9, 1))
		draw_line(anchor, Vector2(px + 60.0, gy - 60.0) + off, Color(0.85, 0.85, 0.85), 3)


## 左上の小さな全体図：入口〜最深部のどこにいるか
## 次のエリアの道1本ぶん：名前・敵の四角・クラス判定
func _draw_path(font: Font, p: Dictionary, title: String, pos: Vector2, w: float) -> void:
	var fight: bool = p.kind in ["battle", "treasure", "elite"]
	var bg := Color(0.35, 0.12, 0.12, 0.35) if fight else Color(0.12, 0.25, 0.35, 0.35)
	draw_rect(Rect2(pos, Vector2(w, 140)), bg)
	var tc := Color(1, 0.65, 0.55) if fight else Color(0.6, 0.9, 1)
	draw_string(font, pos + Vector2(8, 24), "%s　%s" % [title, game.path_text(p)], HORIZONTAL_ALIGNMENT_LEFT, w - 16, 16, tc)
	var x := pos.x + 10
	for e in p.enemies:
		var c: Color = P.ENEMIES[e.type].color
		var sz := 14.0 + float(e.max_hp) / 4.0
		draw_rect(Rect2(Vector2(x, pos.y + 34 + 26 - sz * 0.5), Vector2(sz, sz)), c)
		x += sz + 8
	var y := pos.y + (82 if not p.enemies.is_empty() else 56)
	for n in game.path_notes(p):
		var nc := Color(0.6, 1, 0.6) if n[1] else (Color(1, 0.45, 0.45) if "不在" in n[0] else Color(1, 1, 1, 0.4))
		draw_string(font, Vector2(pos.x + 10, y), ("✓ " if n[1] else "・") + n[0], HORIZONTAL_ALIGNMENT_LEFT, w - 20, 14, nc)
		y += 19


func _draw_minimap(font: Font) -> void:
	var x := 10.0
	var y := 10.0
	draw_rect(Rect2(x - 4, y - 4, 26.0 * (P.DEPTH + 1) + 66, 34), Color(0, 0, 0, 0.45))
	draw_string(font, Vector2(x, y + 19), "現在地", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.8))
	x += 56.0
	for a in range(P.DEPTH + 1):
		var col := Color(0.4, 0.4, 0.45)
		if a == 0:
			col = Color(0.45, 0.65, 0.35)
		if a == P.DEPTH:
			col = Color(0.6, 0.15, 0.2)
		var r := Rect2(x + a * 26.0, y + 2, 22, 22)
		draw_rect(r, col)
		if a == game.area:
			draw_rect(r.grow(2), Color(1, 0.9, 0.4), false, 2)
		var t := "入" if a == 0 else ("M" if a == P.DEPTH else str(a))
		draw_string(font, r.position + Vector2(0, 17), t, HORIZONTAL_ALIGNMENT_CENTER, 22, 14, Color.WHITE)


func _draw_legend(font: Font) -> void:
	var items := [["アタッカー", P.CLASSES.attacker.color], ["シューター", P.CLASSES.shooter.color],
		["プリースト", P.CLASSES.priest.color], ["コウモリ", P.ENEMIES.bat.color],
		["狼男", P.ENEMIES.werewolf.color], ["眷属", P.ENEMIES.servant.color]]
	var x := size.x - 560.0
	draw_rect(Rect2(x - 6, 6, 560, 30), Color(0, 0, 0, 0.45))
	for it in items:
		draw_rect(Rect2(x, 13, 16, 16), it[1])
		draw_string(font, Vector2(x + 20, 27), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.9))
		x += 92.0


func _draw_night(font: Font, off: Vector2) -> void:
	var gy := ground_y()
	for k in range(60):
		var sx := fmod(k * 137.0, size.x)
		var sy := fmod(k * 59.0, gy * 0.5) + 10.0
		draw_rect(Rect2(sx, sy, 2, 2), Color(1, 1, 1, 0.6))
	draw_circle(Vector2(size.x - 120, 80), 28, Color(0.9, 0.9, 0.8))
	draw_rect(Rect2(0, gy, size.x, size.y - gy), Color(0.12, 0.16, 0.12))
	# 拠点
	draw_rect(Rect2(Vector2(30, gy - 140) + off, Vector2(180, 140)), Color(0.40, 0.35, 0.30))
	draw_string(font, Vector2(30, gy - 150), "拠点", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	var wall_col := Color(0.6, 0.6, 0.65) if game.wall_hp > 0 else Color(0.3, 0.2, 0.2)
	draw_rect(Rect2(Vector2(240, gy - 110) + off, Vector2(26, 110)), wall_col)
	var r := float(game.wall_hp) / game.wall_max()
	draw_rect(Rect2(220, gy - 132, 70, 8), Color(0.2, 0, 0))
	draw_rect(Rect2(220, gy - 132, 70 * r, 8), Color(0.3, 0.9, 0.3))
	draw_string(font, Vector2(200, gy - 140), "防壁 %d/%d" % [game.wall_hp, game.wall_max()],
		HORIZONTAL_ALIGNMENT_CENTER, 110, 15)
	if int(game.fac_lv.tower) > 0:
		draw_rect(Rect2(Vector2(150, gy - 210) + off, Vector2(28, 70)), Color(0.5, 0.45, 0.4))
		draw_string(font, Vector2(130, gy - 216), "射撃台Lv%d" % int(game.fac_lv.tower), HORIZONTAL_ALIGNMENT_CENTER, 70, 13)
	if int(game.fac_lv.ward) > 0:
		draw_arc(Vector2(255, gy - 50), 110, -PI / 2, PI / 2, 32, Color(0.6, 0.8, 1.0, 0.4), 3)
	for u in night_units:
		if float(u.x) > 275.0:
			draw_rect(Rect2(Vector2(u.x, u.y) + off, Vector2(22, 26)), u.color)
	draw_string(font, Vector2(size.x / 2 - 250, 120), night_wave_label, HORIZONTAL_ALIGNMENT_CENTER, 500, 28)
	_draw_legend(font)
