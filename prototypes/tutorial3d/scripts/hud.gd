extends Control
## 画面表示：照準、字幕、操作の指示、体力、装填のようす、巻き上げのゲージ、暗転。

var crosshair := 1.0       # 照準の広がり（0で一点）
var show_cross := true
var ads := 0.0
var hurt := 0.0            # 赤いふち
var dread := 0.0           # 心拍の暗いふち
var fade := 1.0            # 1=真っ黒
var hp := 100.0
var hp_ghost := 100.0      # 減った分をあとから追いかける白い帯
var _ghost_wait := 0.0
var _hp_prev := 100.0
var hitmark := 0.0         # 当たった印（1から消えていく）
var hitmark_big := false
var threats: Array = []    # 画面の外から来る攻撃の向き（ラジアン。0=正面、右が正）
var resist_warn := false   # マスターが暴れる直前
var bar_value := -1.0      # 中央下の進み具合（-1で非表示）
var bar_label := ""
var bar_warn := 0.0
var winch_on := false
var tension := 0.0
var strain := 0.0
var resist := false
var sun_dist := 0.0
var status_text := ""
var controls_on := true
var shown: Array = []      # 出てきた操作の順
var active: Array = []     # 今使う操作

const CONTROLS := {
	"look": ["マウス", "見回す"],
	"ads": ["右クリック長押し", "構える"],
	"fire": ["左クリック", "撃つ"],
	"breath": ["Shift長押し", "息を止める（揺れが収まる・長くは続かない）"],
	"move": ["WASD", "少し動ける"],
	"reel": ["R長押し", "無線で合図、ジープのウィンチで矢を回収"],
	"gun": ["左クリック", "ハンドガン（回収中だけ）"],
	"span": ["R長押し", "弦を引く"],
	"seat": ["R", "矢をつがえる"],
	"clip": ["R", "ワイヤーを留める"],
	"winch": ["R長押し", "ジープのウィンチを巻かせる（暴れたら離す）"],
}
var _new_t := {}


func add_control(k: String) -> void:
	if k in shown:
		return
	shown.append(k)
	_new_t[k] = 2.0
var ammo_text := ""

var _sub: Label
var _sub_t := 0.0
var _prompt: Label
var _center: Label
var _center_t := -1.0
var _vig: ColorRect
var _vig_mat: ShaderMaterial
var _t := 0.0

const VIG_SHADER := """
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float dread = 0.0;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d * vec2(1.6, 1.0));
	float edge = smoothstep(0.35, 0.95, r);
	vec3 col = mix(vec3(0.0), vec3(0.55, 0.0, 0.0), clamp(hurt, 0.0, 1.0));
	float a = edge * clamp(0.35 + dread * 0.45 + hurt * 0.6, 0.0, 1.0);
	COLOR = vec4(col, a);
}
"""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig = ColorRect.new()
	add_child(_vig)
	_vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIG_SHADER
	_vig_mat = ShaderMaterial.new()
	_vig_mat.shader = sh
	_vig.material = _vig_mat
	_sub = _label(26, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER)
	_sub.position = Vector2(140, 600)
	_sub.size = Vector2(1000, 80)
	_prompt = _label(22, Color(1.0, 0.88, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.position = Vector2(140, 70)
	_prompt.size = Vector2(1000, 60)
	_center = _label(40, Color(0.92, 0.9, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
	_center.position = Vector2(80, 200)
	_center.size = Vector2(1120, 320)


func _label(size: int, c: Color, align: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func say(who: String, text: String, sec := 3.5) -> void:
	var c := Color(1.0, 0.55, 0.55)
	if who == "貴族":
		c = Color(0.8, 0.75, 0.9)
	elif who == "神父":
		c = Color(0.95, 0.9, 0.7)
	elif who == "":
		c = Color(0.85, 0.85, 0.85)
	_sub.add_theme_color_override("font_color", c)
	_sub.text = ("%s「%s」" % [who, text]) if who != "" else text
	_sub_t = sec
	_sub.modulate.a = 1.0


func prompt(text: String) -> void:
	_prompt.text = text


func center(text: String, sec := -1.0) -> void:
	_center.text = text
	_center_t = sec
	_center.modulate.a = 1.0


func _process(delta: float) -> void:
	_t += delta
	for k in _new_t.keys():
		_new_t[k] = maxf(_new_t[k] - delta, 0.0)
	if _sub_t > 0.0:
		_sub_t -= delta
		_sub.modulate.a = clampf(_sub_t / 0.5, 0.0, 1.0)
	if _center_t > 0.0:
		_center_t -= delta
		_center.modulate.a = clampf(_center_t / 0.8, 0.0, 1.0)
	_prompt.modulate.a = 0.75 + 0.25 * sin(_t * 4.0)
	hitmark = maxf(hitmark - delta * (1.6 if hitmark_big else 4.0), 0.0)
	if hp < _hp_prev:
		_ghost_wait = 0.6
	_hp_prev = hp
	_ghost_wait -= delta
	if hp_ghost < hp:
		hp_ghost = hp
	elif _ghost_wait <= 0.0:
		hp_ghost = move_toward(hp_ghost, hp, delta * 22.0)
	_vig_mat.set_shader_parameter("hurt", hurt)
	_vig_mat.set_shader_parameter("dread", dread)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	if show_cross:
		var col := Color(1, 1, 1, 0.75)
		var gap := lerpf(16.0, 4.0, ads) * crosshair + 3.0
		var len := lerpf(10.0, 6.0, ads)
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * gap, c + d * (gap + len), col, 2.0)
		draw_circle(c, 1.6, col)
	if hitmark > 0.0:
		var r0 := 12.0 if not hitmark_big else 20.0
		var r1 := r0 + (10.0 if not hitmark_big else 22.0)
		var spread := (1.0 - hitmark) * 8.0
		var hc := Color(1.0, 0.95, 0.85, hitmark) if not hitmark_big else Color(1.0, 0.3, 0.2, hitmark)
		for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var n: Vector2 = d.normalized()
			draw_line(c + n * (r0 + spread), c + n * (r1 + spread), hc, 3.0 if not hitmark_big else 5.0)
	# 画面の外から来る攻撃の向き
	for a in threats:
		var dir := Vector2(sin(a), -cos(a))
		var side := Vector2(-dir.y, dir.x)
		var at := c + dir * 170.0
		draw_colored_polygon(PackedVector2Array([at + dir * 26.0, at + side * 20.0, at - side * 20.0]),
			Color(1.0, 0.25, 0.2, 0.65 + 0.35 * sin(_t * 24.0)))
	# 操作説明（左端）
	if controls_on and shown.size() > 0:
		var f0 := get_theme_default_font()
		var y := 150.0
		draw_rect(Rect2(16, y - 26, 400, 26 * shown.size() + 18), Color(0, 0, 0, 0.42))
		draw_string(f0, Vector2(28, y - 6), "操作", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.7, 0.7, 0.75))
		for k in shown:
			y += 26.0
			var on: bool = k in active
			var a := 1.0 if on else 0.4
			var nt: float = _new_t.get(k, 0.0)
			var kc := Color(1.0, 0.85, 0.4, a)
			if nt > 0.0:
				kc = kc.lerp(Color(1, 1, 1, 1), 0.5 + 0.5 * sin(_t * 12.0))
			draw_string(f0, Vector2(28, y), CONTROLS[k][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, kc)
			draw_string(f0, Vector2(170, y), CONTROLS[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.92, 0.92, 0.95, a))
	# 体力（左下）
	var x0 := 40.0
	var y0 := size.y - 60.0
	draw_rect(Rect2(x0, y0, 220, 10), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(x0, y0, 220 * hp_ghost / 100.0, 10), Color(0.95, 0.85, 0.75, 0.9))
	draw_rect(Rect2(x0, y0, 220 * hp / 100.0, 10), Color(0.75, 0.12, 0.12))
	var f := get_theme_default_font()
	draw_string(f, Vector2(x0, y0 - 8), "体力", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.8, 0.8))
	draw_string(f, Vector2(x0, y0 + 34), status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.9, 0.8))
	if ammo_text != "":
		draw_string(f, Vector2(size.x - 260, y0 + 34), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.9, 0.8))
	# 進み具合
	if bar_value >= 0.0:
		var w := 360.0
		var bx := c.x - w * 0.5
		var by := c.y + 70.0
		var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 3.0 * bar_warn
		draw_rect(Rect2(Vector2(bx, by) + shake, Vector2(w, 12)), Color(0, 0, 0, 0.65))
		var bc := Color(0.85, 0.75, 0.45).lerp(Color(1, 0.2, 0.2), bar_warn)
		draw_rect(Rect2(Vector2(bx, by) + shake, Vector2(w * clampf(bar_value, 0, 1), 12)), bc)
		draw_string(f, Vector2(bx, by - 8) + shake, bar_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.92, 0.85))
	# ウィンチ
	if winch_on:
		var gx := size.x - 330.0
		var gy := 120.0
		draw_rect(Rect2(gx - 16, gy - 46, 300, 190), Color(0, 0, 0, 0.45))
		draw_string(f, Vector2(gx, gy - 18), "日なたまで  %.1f m" % sun_dist, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.82, 0.5))
		draw_string(f, Vector2(gx, gy + 18), "ワイヤーの張り", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.85, 0.85))
		draw_rect(Rect2(gx, gy + 26, 260, 14), Color(0.1, 0.1, 0.1, 0.8))
		var tc := Color(0.6, 0.85, 1.0) if tension < 0.85 else Color(1, 0.3, 0.2)
		draw_rect(Rect2(gx, gy + 26, 260 * tension, 14), tc)
		draw_string(f, Vector2(gx, gy + 68), "矢の食い込み", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.85, 0.85))
		draw_rect(Rect2(gx, gy + 76, 260, 14), Color(0.1, 0.1, 0.1, 0.8))
		var hold := 1.0 - strain
		draw_rect(Rect2(gx, gy + 76, 260 * hold, 14), Color(0.9, 0.75, 0.3).lerp(Color(1, 0.15, 0.1), strain))
		if resist:
			var a := 0.6 + 0.4 * sin(_t * 18.0)
			draw_string(f, Vector2(gx, gy + 124), "暴れている！ 緩めろ", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.3, 0.25, a))
		elif resist_warn:
			draw_string(f, Vector2(gx, gy + 124), "身をよじった……来る！", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.8, 0.3))
	# 暗転
	if fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(fade, 0, 1)))
