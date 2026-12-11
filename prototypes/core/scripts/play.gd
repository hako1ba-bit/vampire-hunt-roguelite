extends Node2D
## コア場面：ボウガンでロープを撃ち込み、マスターを日なたへ引きずり出す。
## mode で遊ばせ方を切り替える（A 狙い撃ち／B 綱引き／C 撃って引く）。

signal exit_requested

const GROUND := 560.0
const CASTLE_X := 360.0
const CASTLE_TOP := 140.0
const DURATION := 60.0
const SHADOW_START := 500.0
const SHADOW_END := 880.0
const MW := 56.0
const MH := 128.0
const MASTER_START := 255.0
const MASTER_MIN := 200.0
const SHOOTER := Vector2(1160, 512)
const BOLT_SPEED := 1500.0
const PULL_PER_GRIP := 10.0
const TIRED_BONUS := 1.6
const PX_PER_M := 80.0
const PULL_BTN := Rect2(1050, 612, 210, 92)
const HEAVE_WINDOW := 0.4
const HEAVE_JUMP := 34.0

const MODES := {
	"A": {"name": "A 狙い撃ち", "allies": 4, "bolts": 10, "shoot": true, "manual": false, "pre": 0, "reload": 0.6, "pull": 1.0,
		"how": "クリック：ボウガンを撃つ（仲間が自動で引く）"},
	"B": {"name": "B 綱引き", "allies": 3, "bolts": 0, "shoot": false, "manual": true, "pre": 3, "reload": 0.0, "pull": 0.75,
		"how": "長押し（クリック／スペース）：引く　放す：緩める"},
	"C": {"name": "C 撃って引く", "allies": 4, "bolts": 8, "shoot": true, "manual": true, "pre": 0, "reload": 0.7, "pull": 0.6,
		"how": "クリック：撃つ　スペース／右クリック／右下ボタン長押し：引く"},
}
const PARTS := {
	"heart": {"label": "心臓！", "grip": 1.8, "fragile": 0.45},
	"head": {"label": "頭", "grip": 1.2, "fragile": 0.9},
	"body": {"label": "胴", "grip": 1.0, "fragile": 1.0},
	"limb": {"label": "浅い…", "grip": 0.6, "fragile": 1.8},
}
enum St { GUARD, WINDUP, STRUGGLE, TIRED }
const ST_NAMES := ["身構えている", "力をためている！", "暴れている！", "息切れ！ 心臓が見える"]
const RESIST := [12.0, 12.0, 62.0, 0.0]
const AUTO_PULL := [0.85, 0.35, 0.0, 0.85]

var mode := "C"
var cfg: Dictionary
var bot := Callable()   # テスト用：自動プレイ
var rng := RandomNumberGenerator.new()
var sfx: Node
var font: Font

var phase := "intro"   # intro / play / burn / end
var t_left := DURATION
var clock := 0.0
var mx := MASTER_START
var mvx := 0.0
var st := St.GUARD
var st_t := 0.0
var st_dur := 2.5
var tired_start := -9.0
var ropes: Array = []      # {part, u, v, grip, fragile, stress, ally}
var ally_stagger: Array = []
var reattach: Array = []
var bolts := 0
var reload := 0.0
var flying: Array = []
var fx: Array = []
var texts: Array = []
var shake := 0.0
var hitstop := 0.0
var flash := 0.0
var pulling := false
var pull_amount := 0.0
var mouse := Vector2(640, 360)
var burn_t := 0.0
var creak_cd := 0.0
var tick_sec := -1
var won := false
var out_of_bolts := false
var stats := {}


func _ready() -> void:
	font = load("res://fonts/DotGothic16-Regular.ttf")
	if sfx == null:
		sfx = preload("res://scripts/sfx.gd").new()
		add_child(sfx)
	start()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func start() -> void:
	cfg = MODES[mode]
	phase = "intro"
	t_left = DURATION
	clock = 0.0
	mx = MASTER_START
	mvx = 0.0
	ropes.clear()
	flying.clear()
	fx.clear()
	texts.clear()
	reattach.clear()
	ally_stagger.clear()
	for i in cfg.allies:
		ally_stagger.append(0.0)
	bolts = cfg.bolts
	reload = 0.0
	shake = 0.0
	hitstop = 0.0
	pulling = false
	burn_t = 0.0
	won = false
	out_of_bolts = false
	tick_sec = -1
	stats = {"shots": 0, "heart": 0, "body": 0, "head": 0, "limb": 0, "miss": 0, "snap": 0, "heave": 0}
	_set_state(St.GUARD)
	for i in cfg.pre:
		_add_rope("body", rng.randf_range(0.35, 0.65), rng.randf_range(0.54, 0.6))


func begin_play() -> void:
	phase = "play"


# ---------------------------------------------------------------- 進行

func _process(delta: float) -> void:
	mouse = get_local_mouse_position()
	var hide: bool = phase == "play" and cfg.shoot and not PULL_BTN.has_point(mouse)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hide else Input.MOUSE_MODE_VISIBLE
	step(minf(delta, 0.05))
	queue_redraw()


func step(dt: float) -> void:
	clock += dt
	_update_fx(dt)
	if phase == "burn":
		burn_t += dt
		mvx = 0.0
		if fmod(burn_t, 0.12) < dt:
			_burst(_master_rect().get_center(), Color(1, 0.6, 0.2), 4, 180.0)
		if burn_t > 1.9:
			_finish(true)
		return
	if phase != "play":
		return
	if hitstop > 0.0:
		hitstop -= dt
		return

	t_left -= dt
	if t_left <= 0.0:
		t_left = 0.0
		sfx.play("bell")
		_finish(false)
		return
	if t_left < 10.0 and int(ceil(t_left)) != tick_sec:
		tick_sec = int(ceil(t_left))
		sfx.play("tick", 1.0 + (10 - tick_sec) * 0.05)

	st_t += dt
	if st_t >= st_dur:
		_next_state()

	# 入力（人 or テスト用の自動プレイ）
	var want_pull := false
	if bot.is_valid():
		var d: Dictionary = bot.call(self)
		want_pull = d.get("pull", false)
		if d.has("shoot"):
			shoot_at(d.shoot)
	else:
		want_pull = _human_pull()
	if not cfg.manual:
		want_pull = false
	if want_pull and not pulling:
		_on_pull_press()
	pulling = want_pull

	reload = maxf(reload - dt, 0.0)
	for i in range(reattach.size() - 1, -1, -1):
		reattach[i] -= dt
		if reattach[i] <= 0.0:
			reattach.remove_at(i)
			if ropes.size() < cfg.allies:
				_add_rope("body", rng.randf_range(0.35, 0.65), rng.randf_range(0.54, 0.6))
				_text(_anchor_pos(ropes[-1]), "かけ直した", Color(0.8, 0.9, 1))
				sfx.play("hit", 1.2, -4.0)
	for i in ally_stagger.size():
		ally_stagger[i] = maxf(ally_stagger[i] - dt, 0.0)
	_update_bolts(dt)
	_physics(dt)
	if cfg.shoot and bolts <= 0 and ropes.is_empty() and flying.is_empty():
		out_of_bolts = true
		sfx.play("roar", 0.8)
		_finish(false)
		return

	var r := _master_rect()
	if r.position.x > shadow_x():
		phase = "burn"
		won = true
		shake = 14.0
		flash = 1.0
		sfx.play("sizzle")
		sfx.play("roar", 1.4)
		_text(r.get_center() + Vector2(0, -90), "日なたに出た！", Color(1, 0.85, 0.3), 34)


func _physics(dt: float) -> void:
	var n := ropes.size()
	if cfg.manual:
		pull_amount = 1.0 if pulling else 0.0
	else:
		pull_amount = AUTO_PULL[st]
	var grip := 0.0
	for rp in ropes:
		grip += rp.grip
	var pull_f: float = pull_amount * grip * PULL_PER_GRIP * cfg.pull
	if st == St.TIRED:
		pull_f *= TIRED_BONUS
	var v := 0.0
	if n == 0:
		v = -22.0   # ロープが無いと奥へ逃げる
	elif st == St.STRUGGLE:
		var load_k := clampf(2.5 / n, 0.6, 2.0)
		for rp in ropes:
			if pull_amount > 0.5:
				rp.stress += dt * rp.fragile * load_k
			else:
				rp.stress += dt * maxf(rp.fragile - 0.9, 0.0)
		if pull_amount > 0.5:
			v = maxf((pull_f - RESIST[st]) * 0.2, -12.0)
			creak_cd -= dt
			if creak_cd <= 0.0:
				var worst := 0.0
				for rp in ropes:
					worst = maxf(worst, rp.stress)
				sfx.play("creak", 0.8 + worst * 0.9, -2.0)
				creak_cd = 0.2
		else:
			v = -RESIST[st] * 0.9 + pull_f * 0.3
		shake = maxf(shake, 3.0)
	else:
		v = pull_f - RESIST[st]
		for rp in ropes:
			rp.stress = maxf(rp.stress - dt * 0.3, 0.0)
	mvx = lerpf(mvx, v, 1.0 - exp(-dt * 8.0))
	mx = maxf(mx + mvx * dt, MASTER_MIN)
	# 一度に切れるのは1本。切れると残りのロープの負担が少し抜ける
	for i in range(ropes.size() - 1, -1, -1):
		if ropes[i].stress >= 1.0:
			_snap(i)
			for rp in ropes:
				rp.stress *= 0.5
			break


func _set_state(s: int) -> void:
	st = s
	st_t = 0.0
	match s:
		St.GUARD:
			st_dur = rng.randf_range(1.8, 3.2)
		St.WINDUP:
			st_dur = 0.8
		St.STRUGGLE:
			st_dur = rng.randf_range(1.1, 1.4)
		St.TIRED:
			st_dur = 1.6


func _next_state() -> void:
	match st:
		St.GUARD:
			_set_state(St.WINDUP)
			sfx.play("roar", 1.0, -2.0)
		St.WINDUP:
			_set_state(St.STRUGGLE)
			shake = 9.0
			sfx.play("thud", 0.8)
		St.STRUGGLE:
			_set_state(St.TIRED)
			tired_start = clock
		St.TIRED:
			_set_state(St.GUARD)


func _on_pull_press() -> void:
	if st == St.TIRED and clock - tired_start <= HEAVE_WINDOW and not ropes.is_empty():
		mx += HEAVE_JUMP
		mvx = 60.0
		shake = 10.0
		stats.heave += 1
		sfx.play("heave", 1.0, 2.0)
		_text(_master_rect().get_center() + Vector2(0, -100), "今だ！", Color(1, 0.9, 0.3), 32)
	elif not ropes.is_empty():
		sfx.play("heave", 1.4, -8.0)


func _snap(i: int) -> void:
	var rp: Dictionary = ropes[i]
	var p := _anchor_pos(rp)
	var torn: bool = rp.part == "limb"
	_text(p + Vector2(0, -30), "抜けた！" if torn else "千切れた！", Color(1, 0.4, 0.3), 26)
	_burst(p, Color(0.6, 0.1, 0.1) if torn else Color(0.9, 0.85, 0.7), 10, 260.0)
	if rp.ally < ally_stagger.size():
		ally_stagger[rp.ally] = 0.7
	ropes.remove_at(i)
	stats.snap += 1
	shake = 12.0
	hitstop = 0.06
	mx -= 10.0
	sfx.play("snap", rng.randf_range(0.9, 1.1))
	if cfg.pre > 0:
		reattach.append(4.0)


func _finish(w: bool) -> void:
	phase = "end"
	won = w
	if w:
		sfx.play("win")


# ---------------------------------------------------------------- 射撃

func shoot_at(target: Vector2) -> void:
	if phase != "play" or not cfg.shoot or reload > 0.0 or bolts <= 0:
		return
	bolts -= 1
	reload = cfg.reload
	stats.shots += 1
	var dist := SHOOTER.distance_to(target)
	flying.append({"from": SHOOTER, "to": target, "t": 0.0, "dur": dist / BOLT_SPEED})
	shake = maxf(shake, 3.0)
	sfx.play("shoot", rng.randf_range(0.95, 1.05))


func _update_bolts(dt: float) -> void:
	for i in range(flying.size() - 1, -1, -1):
		var b: Dictionary = flying[i]
		b.t += dt
		if b.t >= b.dur:
			flying.remove_at(i)
			_resolve_hit(b.to)


func _resolve_hit(p: Vector2) -> void:
	var hit := part_at(p)
	if hit.is_empty():
		stats.miss += 1
		_text(p, "外れ", Color(0.7, 0.7, 0.7))
		_burst(p, Color(0.5, 0.45, 0.4), 5, 120.0)
		sfx.play("miss")
		return
	var part: String = hit.part
	stats[part] += 1
	var info: Dictionary = PARTS[part]
	var col := Color(1, 1, 1)
	if part == "heart":
		col = Color(1, 0.3, 0.3)
		hitstop = 0.09
		shake = 10.0
		flash = 0.6
		sfx.play("heart")
		_burst(p, Color(0.8, 0.05, 0.1), 16, 300.0)
	else:
		shake = maxf(shake, 5.0)
		flash = 0.25
		sfx.play("hit", rng.randf_range(0.9, 1.1))
		_burst(p, Color(0.6, 0.05, 0.1), 7, 180.0)
		if part == "limb":
			col = Color(0.75, 0.75, 0.75)
	# 仲間の手が空いていなければ、一番弱いロープと持ち替える
	if ropes.size() >= cfg.allies:
		var weakest := -1
		for i in ropes.size():
			if weakest < 0 or ropes[i].grip < ropes[weakest].grip:
				weakest = i
		if ropes[weakest].grip >= info.grip:
			_text(p + Vector2(0, -28), info.label + "（手が足りない）", Color(0.8, 0.8, 0.8))
			return
		ropes.remove_at(weakest)
		_text(p + Vector2(0, -50), "持ち替え", Color(0.8, 0.9, 1), 18)
	_add_rope(part, hit.u, hit.v)
	_text(p + Vector2(0, -28), info.label, col, 30 if part == "heart" else 22)


func _add_rope(part: String, u: float, v: float) -> void:
	var used := {}
	for rp in ropes:
		used[rp.ally] = true
	var ally := 0
	while used.has(ally):
		ally += 1
	var info: Dictionary = PARTS[part]
	ropes.append({"part": part, "u": u, "v": v, "grip": info.grip, "fragile": info.fragile * rng.randf_range(0.85, 1.15), "stress": 0.0, "ally": ally})


## 撃った場所がマスターのどこか。外れなら空の辞書。
func part_at(p: Vector2) -> Dictionary:
	var r := _master_rect()
	if not r.grow(3.0).has_point(p):
		return {}
	var u := clampf((p.x - r.position.x) / r.size.x, 0.0, 1.0)
	var v := clampf((p.y - r.position.y) / r.size.y, 0.0, 1.0)
	var part := "body"
	if v < 0.2:
		if u < 0.22 or u > 0.78:
			return {}
		part = "head"
	elif v < 0.64:
		if st == St.TIRED:
			if u > 0.28 and u < 0.72 and v > 0.27 and v < 0.5:
				part = "heart"
			elif u < 0.16 or u > 0.84:
				part = "limb"
		elif v > 0.25 and v < 0.52:
			part = "limb"   # 腕で胸を守っている
	else:
		part = "limb"
	return {"part": part, "u": u, "v": v}


# ---------------------------------------------------------------- 形と位置

func shadow_x() -> float:
	var p := 1.0 - t_left / DURATION
	return lerpf(SHADOW_START, SHADOW_END, pow(p, 1.4))


func sway() -> float:
	return sin(clock * 2.6) * 16.0 if st == St.GUARD else 0.0


func _master_rect() -> Rect2:
	var x := mx + sway()
	var h := MH
	var y := GROUND - h
	if st == St.WINDUP:
		h = MH * 0.88
		y = GROUND - h
		x -= minf(st_t / 0.8, 1.0) * 10.0
	elif st == St.STRUGGLE and phase == "play":
		x += sin(clock * 47.0) * 7.0
		y += cos(clock * 39.0) * 4.0
	elif st == St.TIRED:
		h = MH * 0.95
		y = GROUND - h
	return Rect2(x - MW / 2.0, y, MW, h)


func master_rect() -> Rect2:
	return _master_rect()


func _anchor_pos(rp: Dictionary) -> Vector2:
	var r := _master_rect()
	return r.position + Vector2(rp.u, rp.v) * r.size


func _ally_pos(i: int) -> Vector2:
	var lean := 10.0 if pull_amount > 0.5 else 0.0
	var x := 930.0 + i * 52.0 + lean
	return Vector2(x, GROUND)


func distance_m() -> float:
	return maxf(shadow_x() - _master_rect().position.x, 0.0) / PX_PER_M


# ---------------------------------------------------------------- 入力

func _human_pull() -> bool:
	if Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return true
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if not cfg.shoot:
			return true
		return PULL_BTN.has_point(mouse)
	return false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			exit_requested.emit()
			return
		if phase == "intro" and e.keycode in [KEY_SPACE, KEY_ENTER]:
			begin_play()
		elif phase == "end" and e.keycode in [KEY_R, KEY_SPACE, KEY_ENTER]:
			start()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var p := get_local_mouse_position()
		if phase == "intro":
			begin_play()
		elif phase == "end":
			if Rect2(470, 470, 160, 50).has_point(p):
				start()
			elif Rect2(650, 470, 160, 50).has_point(p):
				exit_requested.emit()
		elif phase == "play" and cfg.shoot and not PULL_BTN.has_point(p):
			shoot_at(p)


# ---------------------------------------------------------------- 演出

func _text(p: Vector2, s: String, c: Color, size := 22) -> void:
	texts.append({"pos": p, "s": s, "c": c, "size": size, "life": 1.1})


func _burst(p: Vector2, c: Color, count: int, spd: float) -> void:
	for i in count:
		var a := rng.randf() * TAU
		fx.append({"pos": p, "vel": Vector2(cos(a), sin(a) - 0.6) * rng.randf_range(0.3, 1.0) * spd,
			"life": rng.randf_range(0.3, 0.7), "c": c, "size": rng.randf_range(3.0, 7.0)})


func _update_fx(dt: float) -> void:
	shake = maxf(shake - dt * 30.0, 0.0)
	flash = maxf(flash - dt * 3.0, 0.0)
	for i in range(fx.size() - 1, -1, -1):
		var f: Dictionary = fx[i]
		f.life -= dt
		f.vel.y += 600.0 * dt
		f.pos += f.vel * dt
		if f.life <= 0.0:
			fx.remove_at(i)
	for i in range(texts.size() - 1, -1, -1):
		var t: Dictionary = texts[i]
		t.life -= dt
		t.pos.y -= 30.0 * dt
		if t.life <= 0.0:
			texts.remove_at(i)


# ---------------------------------------------------------------- 描画

func _draw() -> void:
	var p := 1.0 - t_left / DURATION
	var off := Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	draw_set_transform(off)
	_draw_world(p)
	draw_set_transform(Vector2.ZERO)
	_draw_hud(p)


func _draw_world(p: float) -> void:
	var top := Color(0.35, 0.55, 0.85).lerp(Color(0.95, 0.5, 0.25), clampf(p * 1.3, 0, 1)).lerp(Color(0.2, 0.08, 0.18), clampf((p - 0.75) * 4.0, 0, 1))
	var bot_c := Color(0.75, 0.85, 0.95).lerp(Color(1.0, 0.75, 0.4), clampf(p * 1.3, 0, 1)).lerp(Color(0.6, 0.2, 0.15), clampf((p - 0.75) * 4.0, 0, 1))
	draw_polygon(PackedVector2Array([Vector2(-40, -40), Vector2(1320, -40), Vector2(1320, GROUND), Vector2(-40, GROUND)]),
		PackedColorArray([top, top, bot_c, bot_c]))
	# 太陽
	var sun := Vector2(lerpf(820, 1180, p), lerpf(70, GROUND + 10, pow(p, 1.2)))
	var sun_c := Color(1, 0.95, 0.6).lerp(Color(1, 0.4, 0.15), p)
	draw_circle(sun, 46.0, Color(sun_c, 0.25))
	draw_rect(Rect2(sun - Vector2(30, 30), Vector2(60, 60)), sun_c)
	# 地面（日なた）
	var ground_c := Color(0.75, 0.62, 0.4).lerp(Color(0.6, 0.35, 0.25), p)
	draw_rect(Rect2(-40, GROUND, 1360, 200), ground_c)
	# 城と、城が落とす影
	var sx := shadow_x()
	draw_colored_polygon(PackedVector2Array([Vector2(CASTLE_X, CASTLE_TOP), Vector2(sx, GROUND), Vector2(sx, GROUND + 200), Vector2(CASTLE_X, GROUND + 200)]),
		Color(0.05, 0.03, 0.1, 0.55))
	draw_rect(Rect2(-40, CASTLE_TOP, CASTLE_X + 40, GROUND - CASTLE_TOP + 200), Color(0.16, 0.13, 0.18))
	for i in 5:
		draw_rect(Rect2(-20 + i * 80, CASTLE_TOP - 30, 44, 30), Color(0.16, 0.13, 0.18))
	draw_rect(Rect2(150, 360, CASTLE_X - 150, GROUND - 360), Color(0.05, 0.03, 0.07))  # 入口の闇
	draw_line(Vector2(sx, GROUND), Vector2(sx, GROUND + 30), Color(1, 0.9, 0.5), 3.0)
	# マスター
	_draw_master()
	# ロープ
	for rp in ropes:
		var a := _anchor_pos(rp)
		var hand := _ally_pos(rp.ally) + Vector2(-10, -38)
		if ally_stagger[rp.ally] > 0.0:
			hand += Vector2(10, 14)
		var tension := 0.95 if pull_amount > 0.5 else 0.35
		var sag := (1.0 - tension) * 40.0
		var vib: float = rp.stress * 6.0 * sin(clock * 70.0 + rp.ally)
		var c := Color(0.95, 0.9, 0.8).lerp(Color(1, 0.15, 0.1), clampf(rp.stress, 0, 1))
		var pts := PackedVector2Array()
		for k in 13:
			var t := k / 12.0
			var q := a.lerp(hand, t)
			q.y += sin(t * PI) * (sag + vib)
			pts.append(q)
		draw_polyline(pts, c, 2.0 + rp.stress * 2.0)
		draw_rect(Rect2(a - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.3, 0.25))
	# 仲間
	for i in cfg.allies:
		var ap := _ally_pos(i)
		var holding := false
		for rp in ropes:
			if rp.ally == i:
				holding = true
		var c := Color(0.35, 0.55, 0.85) if holding else Color(0.35, 0.45, 0.55)
		var tilt := 0.0
		if ally_stagger[i] > 0.0:
			tilt = 0.5
			c = Color(0.8, 0.4, 0.3)
		elif holding and pull_amount > 0.5:
			tilt = 0.3
		draw_set_transform(ap + Vector2(randf_range(-shake, shake) * 0.3, 0), tilt)
		draw_rect(Rect2(-12, -44, 24, 44), c)
		draw_rect(Rect2(-9, -58, 18, 14), Color(0.9, 0.8, 0.7))
		draw_set_transform(Vector2.ZERO)
	# 射手（あなた）
	if cfg.shoot:
		draw_rect(Rect2(SHOOTER + Vector2(-14, -48), Vector2(28, 48)), Color(0.85, 0.75, 0.3))
		draw_rect(Rect2(SHOOTER + Vector2(-10, -62), Vector2(20, 14)), Color(0.9, 0.8, 0.7))
		var aim := (mouse - SHOOTER - Vector2(0, -30)).normalized()
		var base := SHOOTER + Vector2(0, -30)
		draw_line(base, base + aim * 40.0, Color(0.3, 0.2, 0.1), 6.0)
		draw_line(base + aim * 34.0 + aim.orthogonal() * 14.0, base + aim * 34.0 - aim.orthogonal() * 14.0, Color(0.3, 0.2, 0.1), 3.0)
	for b in flying:
		var t: float = b.t / b.dur
		var pos: Vector2 = b.from.lerp(b.to, t)
		var dir: Vector2 = (b.to - b.from).normalized()
		draw_line(pos - dir * 26.0, pos, Color(0.2, 0.15, 0.1), 3.0)
		draw_line(pos - dir * 26.0, b.from, Color(0.95, 0.9, 0.8, 0.5), 1.0)
	for f in fx:
		draw_rect(Rect2(f.pos - Vector2.ONE * f.size / 2.0, Vector2.ONE * f.size), Color(f.c, clampf(f.life * 2.0, 0, 1)))
	for t in texts:
		var a := clampf(t.life * 2.0, 0, 1)
		_str(t.pos + Vector2(-200, 0), t.s, t.size, Color(t.c, a), 400, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_master() -> void:
	var r := _master_rect()
	var c := Color(0.25, 0.1, 0.3)
	if st == St.WINDUP:
		c = c.lerp(Color(0.7, 0.1, 0.1), 0.5 + 0.5 * sin(clock * 30.0))
	elif st == St.STRUGGLE:
		c = Color(0.6, 0.08, 0.12)
	if phase == "burn":
		c = Color(1, 0.5, 0.2).lerp(Color(1, 1, 0.9), 0.5 + 0.5 * sin(burn_t * 25.0))
	c = c.lerp(Color.WHITE, flash * 0.6)
	# 赤いマント
	draw_rect(Rect2(r.position + Vector2(-6, r.size.y * 0.2), Vector2(r.size.x + 12, r.size.y * 0.8)), Color(0.45, 0.02, 0.05))
	draw_rect(r, c)
	# 頭と目
	var head := Rect2(r.position + Vector2(r.size.x * 0.22, 0), Vector2(r.size.x * 0.56, r.size.y * 0.2))
	draw_rect(head, Color(0.85, 0.82, 0.9).lerp(c, 0.2))
	var eye_c := Color(1, 0.1, 0.1) if st != St.TIRED else Color(0.6, 0.3, 0.3)
	draw_rect(Rect2(head.position + Vector2(6, 9), Vector2(6, 4)), eye_c)
	draw_rect(Rect2(head.position + Vector2(head.size.x - 12, 9), Vector2(6, 4)), eye_c)
	if st == St.TIRED:
		# 腕は下がり、胸の心臓が見える
		var heart := Rect2(r.position + Vector2(r.size.x * 0.3, r.size.y * 0.29), Vector2(r.size.x * 0.4, r.size.y * 0.19))
		var glow := 0.5 + 0.5 * sin(clock * 12.0)
		draw_rect(heart.grow(4.0 * glow), Color(1, 0.2, 0.2, 0.35))
		draw_rect(heart, Color(0.9, 0.1, 0.15))
		draw_rect(Rect2(r.position + Vector2(-2, r.size.y * 0.22), Vector2(9, r.size.y * 0.45)), c.darkened(0.3))
		draw_rect(Rect2(r.position + Vector2(r.size.x - 7, r.size.y * 0.22), Vector2(9, r.size.y * 0.45)), c.darkened(0.3))
	else:
		# 腕を組んで胸を守る
		draw_rect(Rect2(r.position + Vector2(-4, r.size.y * 0.26), Vector2(r.size.x + 8, r.size.y * 0.26)), c.darkened(0.35))
	# 脚
	draw_line(r.position + Vector2(r.size.x / 2, r.size.y * 0.66), r.position + Vector2(r.size.x / 2, r.size.y), Color(0, 0, 0, 0.5), 2.0)


func _str(pos: Vector2, s: String, size: int, c: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(font, pos, s, align, width, size, 6, Color(0, 0, 0, c.a * 0.8))
	draw_string(font, pos, s, align, width, size, c)


func _draw_hud(p: float) -> void:
	# 日没までの時間
	var secs := int(ceil(t_left))
	var tc := Color(1, 1, 1)
	if t_left < 15.0:
		tc = Color(1, 0.35, 0.3) if fmod(clock, 0.5) < 0.3 else Color(1, 0.8, 0.7)
	_str(Vector2(24, 52), "日没まで %d:%02d" % [secs / 60, secs % 60], 40, tc)
	draw_rect(Rect2(24, 64, 300, 10), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(24, 64, 300 * (1.0 - p), 10), Color(1, 0.8, 0.3))
	var info := "仲間 %d人　ロープ %d本" % [cfg.allies, ropes.size()]
	if cfg.shoot:
		info += "　矢 %d本" % bolts
	_str(Vector2(24, 104), info, 22, Color.WHITE)
	_str(Vector2(0, 40), "日なたまで あと %.1fm" % distance_m(), 26, Color(1, 0.9, 0.6), 1280, HORIZONTAL_ALIGNMENT_CENTER)
	_str(Vector2(0, 40), MODES[mode].name + "　Esc：もどる", 18, Color(1, 1, 1, 0.8), 1256, HORIZONTAL_ALIGNMENT_RIGHT)
	if phase == "play":
		var r := _master_rect()
		var sc: Color = [Color(0.85, 0.85, 0.9), Color(1, 0.6, 0.3), Color(1, 0.3, 0.3), Color(0.5, 1, 0.6)][st]
		_str(Vector2(r.get_center().x - 150, r.position.y - 16), ST_NAMES[st], 20, sc, 300, HORIZONTAL_ALIGNMENT_CENTER)
		_str(Vector2(24, 700), cfg.how, 20, Color(1, 1, 1, 0.85))
		if cfg.manual:
			var bc := Color(0.9, 0.5, 0.2, 0.9) if pulling else Color(0.2, 0.2, 0.25, 0.75)
			draw_rect(PULL_BTN, bc)
			draw_rect(PULL_BTN, Color(1, 1, 1, 0.6), false, 2.0)
			_str(PULL_BTN.position + Vector2(0, 52), "引く！" if pulling else "引く", 30, Color.WHITE, PULL_BTN.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if cfg.shoot:
			var ready := reload <= 0.0 and bolts > 0
			var cc := Color(1, 0.9, 0.3) if ready else Color(0.6, 0.6, 0.6)
			draw_arc(mouse, 14.0, 0, TAU, 20, cc, 2.0)
			draw_line(mouse - Vector2(20, 0), mouse + Vector2(20, 0), cc, 1.0)
			draw_line(mouse - Vector2(0, 20), mouse + Vector2(0, 20), cc, 1.0)
			if reload > 0.0:
				draw_arc(mouse, 18.0, -PI / 2, -PI / 2 + TAU * (1.0 - reload / cfg.reload), 20, cc, 3.0)
	elif phase == "intro":
		_panel(Rect2(290, 150, 700, 400))
		_str(Vector2(0, 210), "状況", 30, Color(1, 0.85, 0.4), 1280, HORIZONTAL_ALIGNMENT_CENTER)
		var lines := ["日没まで 残り1分", "仲間 %d人（ロープを持てるのは%d本まで）" % [cfg.allies, cfg.allies]]
		if cfg.shoot:
			lines.append("ボウガンの矢 %d本" % cfg.bolts)
		else:
			lines.append("ロープは%d本、もう撃ち込んである" % cfg.pre)
		lines.append("城の影からマスターを日なたへ引きずり出せ")
		for i in lines.size():
			_str(Vector2(0, 262 + i * 40), lines[i], 24, Color.WHITE, 1280, HORIZONTAL_ALIGNMENT_CENTER)
		_str(Vector2(0, 450), cfg.how, 20, Color(0.8, 0.9, 1), 1280, HORIZONTAL_ALIGNMENT_CENTER)
		_str(Vector2(0, 515), "クリック／スペースで開始", 22, Color(1, 0.9, 0.5), 1280, HORIZONTAL_ALIGNMENT_CENTER)
	elif phase == "end":
		_panel(Rect2(340, 170, 600, 370))
		if won:
			_str(Vector2(0, 230), "討伐成功！", 40, Color(1, 0.85, 0.3), 1280, HORIZONTAL_ALIGNMENT_CENTER)
			_str(Vector2(0, 275), "日没まで %.1f秒 残して焼き尽くした" % t_left, 22, Color.WHITE, 1280, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			var head := "矢が尽きた…" if out_of_bolts else "日が沈んだ…"
			_str(Vector2(0, 230), head, 40, Color(0.7, 0.6, 1), 1280, HORIZONTAL_ALIGNMENT_CENTER)
			_str(Vector2(0, 275), "日なたまで あと %.1fm 足りなかった" % distance_m(), 22, Color.WHITE, 1280, HORIZONTAL_ALIGNMENT_CENTER)
		var s := "ロープが切れた・抜けた %d回" % stats.snap
		if cfg.shoot:
			s = "撃った %d　心臓 %d　頭 %d　胴 %d　腕脚 %d　外れ %d\n" % [stats.shots, stats.heart, stats.head, stats.body, stats.limb, stats.miss] + s
		if cfg.manual:
			s += "　「今だ！」の引き %d回" % stats.heave
		var y := 330
		for line in s.split("\n"):
			_str(Vector2(0, y), line, 20, Color(0.85, 0.85, 0.9), 1280, HORIZONTAL_ALIGNMENT_CENTER)
			y += 30
		_button(Rect2(470, 470, 160, 50), "もう一度（R）")
		_button(Rect2(650, 470, 160, 50), "えらび直す")


func _panel(r: Rect2) -> void:
	draw_rect(r, Color(0.05, 0.04, 0.08, 0.88))
	draw_rect(r, Color(1, 0.85, 0.4, 0.6), false, 2.0)


func _button(r: Rect2, s: String) -> void:
	var hover := r.has_point(mouse)
	draw_rect(r, Color(0.35, 0.25, 0.15) if hover else Color(0.2, 0.15, 0.12))
	draw_rect(r, Color(1, 0.85, 0.4, 0.8), false, 2.0)
	_str(r.position + Vector2(0, 33), s, 20, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
