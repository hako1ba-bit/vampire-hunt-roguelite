extends Node2D
## コア場面：ボウガンでロープを撃ち込み、マスターを日なたへ引きずり出す。
## mode で遊ばせ方を切り替える（A 狙い撃ち／B 綱引き／C 撃って引く／D コマンド式）。

signal exit_requested

const GROUND := 560.0
const CASTLE_X := 360.0
const CASTLE_TOP := 140.0
const DURATION := 60.0          # A〜Cは秒、Dは分
const SHADOW_START := 580.0
const SHADOW_END := 780.0
const MW := 56.0
const MH := 128.0
const MASTER_START := 255.0
const MASTER_MIN := 200.0
const SHOOTER := Vector2(1160, 512)
const BOLT_SPEED := 1500.0
const KICK := 21.0              # 「せーの」1回でロープの強さ1あたりに加わる勢い
const RELAX := 4.0              # 勢いが抜ける速さ
const TIRED_BONUS := 1.6
const PX_PER_M := 80.0
const PULL_BTN := Rect2(1050, 612, 210, 92)
const HEAVE_WINDOW := 0.4
const NOW_KICK := 130.0         # 息切れした瞬間の「今だ！」
const BEAT_MIN := 0.45          # これより早く押すと息が合わない
const BEAT_MAX := 0.8
const AUTO_BEAT := 0.62

const MODES := {
	"A": {"name": "A 狙い撃ち", "allies": 4, "bolts": 1, "shoot": true, "manual": false, "command": false, "pre": 0, "reload": 7.0, "pull": 0.85,
		"how": "クリック：ハープーンを撃つ（一発勝負。仲間が自動で「せーの」と引く）"},
	"B": {"name": "B 綱引き", "allies": 3, "bolts": 0, "shoot": false, "manual": true, "command": false, "pre": 3, "reload": 0.0, "pull": 0.8,
		"how": "クリック／スペースをリズムよく押す：せーので引く（連打は息が合わない）"},
	"C": {"name": "C 撃って引く", "allies": 4, "bolts": 1, "shoot": true, "manual": true, "command": false, "pre": 0, "reload": 7.0, "pull": 0.75,
		"how": "クリック：ハープーンを撃つ（一発勝負）　スペース／右クリック／右下ボタンをリズムよく：引く"},
	"D": {"name": "D コマンド式", "allies": 4, "bolts": 1, "shoot": true, "manual": true, "command": true, "pre": 0, "reload": 8.0, "pull": 1.5,
		"how": "1〜4キー／ボタン：行動を選ぶ（選んでいる間は時間が止まる）"},
}
const PARTS := {
	"heart": {"label": "心臓！ 深い", "grip": 1.3, "fragile": 0.45},
	"head": {"label": "頭", "grip": 1.2, "fragile": 0.9},
	"body": {"label": "胴", "grip": 1.0, "fragile": 1.0},
	"limb": {"label": "浅い…", "grip": 0.6, "fragile": 1.8},
}
const COMMANDS := [
	{"key": "heart", "label": "心臓を撃つ", "cost": 4.0},
	{"key": "body", "label": "胴を撃つ", "cost": 4.0},
	{"key": "pull", "label": "みんなで引く", "cost": 6.0},
	{"key": "brace", "label": "踏ん張る", "cost": 3.0},
]
const STRANDS := 3.0   # ハープーンのワイヤーは仲間みんなで持つので、胴のロープ3本ぶんの強さ
const TURN_SEC := 1.1
enum St { GUARD, WINDUP, STRUGGLE, TIRED }
const ST_NAMES := ["身構えている", "力をためている！", "暴れている！", "息切れ！ 心臓が見える"]
const DRIFT := [-8.0, -8.0, -55.0, 0.0]

var mode := "C"
var cfg: Dictionary
var bot := Callable()   # テスト用：自動プレイ
var pull_override := 0.0  # テスト用：引く強さの差し替え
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
var now_used := false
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
var mouse := Vector2(640, 360)
var burn_t := 0.0
var tick_sec := -1
var won := false
var out_of_bolts := false
var stats := {}
var last_heave := -9.0
var ally_kick := 0.0
var taut := 0.0
var auto_beat := 0.0
var beat_cd := 0.0
var smoke_cd := 0.0
var dust_cd := 0.0
var press_queued := false
var ratchet_cd := 0.0
# D コマンド式
var busy := 0.0
var busy_cost := 0.0
var busy_start_t := 0.0
var cmd := ""
var cmd_events: Array = []
var guard_turns := 1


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
	burn_t = 0.0
	won = false
	out_of_bolts = false
	tick_sec = -1
	last_heave = -9.0
	busy = 0.0
	cmd = ""
	cmd_events.clear()
	press_queued = false
	stats = {"shots": 0, "heart": 0, "body": 0, "head": 0, "limb": 0, "miss": 0, "snap": 0, "now": 0, "heaves": 0, "turns": 0}
	_set_state(St.GUARD)
	guard_turns = rng.randi_range(1, 2)
	for i in cfg.pre:
		_add_rope("body", rng.randf_range(0.35, 0.65), rng.randf_range(0.54, 0.6))


func begin_play() -> void:
	phase = "play"


# ---------------------------------------------------------------- 進行

func _process(delta: float) -> void:
	mouse = get_local_mouse_position()
	var hide: bool = phase == "play" and cfg.shoot and not cfg.command and not PULL_BTN.has_point(mouse)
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

	if cfg.command:
		_step_command(dt)
	else:
		_step_realtime(dt)
	if phase != "play":
		return

	if t_left < 10.0 and int(ceil(t_left)) != tick_sec:
		tick_sec = int(ceil(t_left))
		sfx.play("tick", 1.0 + (10 - tick_sec) * 0.05)
	_tension_fx(dt)
	for i in ally_stagger.size():
		ally_stagger[i] = maxf(ally_stagger[i] - dt, 0.0)
	_update_bolts(dt)
	_physics(dt)

	var r := _master_rect()
	if r.get_center().x > shadow_x():
		phase = "burn"
		won = true
		shake = 14.0
		flash = 1.0
		hitstop = 0.25
		sfx.play("sizzle")
		sfx.play("roar", 1.4)
		_text(r.get_center() + Vector2(0, -90), "日なたに出た！", Color(1, 0.85, 0.3), 34)
		return
	if t_left <= 0.0 and busy <= 0.0:
		t_left = 0.0
		sfx.play("bell")
		_finish(false)


func _step_realtime(dt: float) -> void:
	t_left = maxf(t_left - dt, 0.0)
	st_t += dt
	if st_t >= st_dur:
		_next_state()
	var press := false
	if bot.is_valid():
		var d: Dictionary = bot.call(self)
		press = d.get("heave", false)
		if d.has("shoot"):
			shoot_at(d.shoot)
	else:
		press = press_queued
	press_queued = false
	if cfg.manual:
		if press:
			heave()
	else:
		auto_beat -= dt
		if auto_beat <= 0.0 and (st == St.GUARD or st == St.TIRED):
			heave()
			auto_beat = AUTO_BEAT
	if cfg.shoot and ropes.is_empty() and flying.is_empty() and bolts <= 0:
		reload = maxf(reload - dt, 0.0)
		ratchet_cd -= dt
		if ratchet_cd <= 0.0:
			ratchet_cd = 0.22
			sfx.play("tick", 0.45, -6.0)
		if reload <= 0.0:
			bolts = 1
			sfx.play("hit", 1.6, -6.0)
			_text(SHOOTER + Vector2(-40, -90), "装填完了", Color(1, 0.9, 0.5), 22)
	for i in range(reattach.size() - 1, -1, -1):
		reattach[i] -= dt
		if reattach[i] <= 0.0:
			reattach.remove_at(i)
			if ropes.size() < cfg.allies:
				_add_rope("body", rng.randf_range(0.35, 0.65), rng.randf_range(0.54, 0.6))
				_text(_anchor_pos(ropes[-1]), "かけ直した", Color(0.8, 0.9, 1))
				sfx.play("hit", 1.2, -4.0)


func _physics(dt: float) -> void:
	var n := ropes.size()
	var drift: float = 0.0 if cfg.command else DRIFT[st]
	if n == 0 and not cfg.command:
		drift = -22.0   # ロープが無いと奥へ逃げる
	if _burning() and not cfg.command:
		drift -= 3.0   # 日に焼かれて必死に抵抗する
	if st == St.STRUGGLE and not cfg.command:
		for rp in ropes:
			rp.stress += dt * maxf(rp.fragile - 0.9, 0.0)
		shake = maxf(shake, 3.0)
	elif not cfg.command:
		for rp in ropes:
			rp.stress = maxf(rp.stress - dt * 0.3, 0.0)
	mvx = lerpf(mvx, drift, 1.0 - exp(-dt * RELAX))
	mx = maxf(mx + mvx * dt, MASTER_MIN)
	dust_cd -= dt
	if absf(mvx) > 25.0 and dust_cd <= 0.0:
		dust_cd = 0.06
		var r := _master_rect()
		fx.append({"pos": Vector2(r.position.x + rng.randf() * MW, GROUND - 2), "vel": Vector2(-signf(mvx) * rng.randf_range(20, 80), -rng.randf_range(30, 90)),
			"life": 0.5, "c": Color(0.6, 0.5, 0.35), "size": rng.randf_range(4, 8), "g": 120.0})
	# 一度に切れるのは1本。切れると残りのロープの負担が少し抜ける
	for i in range(ropes.size() - 1, -1, -1):
		if ropes[i].stress >= 1.0:
			_snap(i)
			for rp in ropes:
				rp.stress *= 0.5
			break


## 「せーの」で1回引く。押す間隔が早すぎると息が合わず弱い。
func heave() -> void:
	ally_kick = 0.25
	if ropes.is_empty():
		sfx.play("thud", 1.6, -10.0)
		return
	var e := clock - last_heave
	last_heave = clock
	var f := 1.0
	if e < 0.25:
		f = 0.08
	elif e < BEAT_MIN:
		f = lerpf(0.08, 1.0, (e - 0.25) / (BEAT_MIN - 0.25))
	elif e > BEAT_MAX:
		f = 0.85
	var grip := 0.0
	for rp in ropes:
		grip += rp.grip * rp.strands
	var kick: float = grip * KICK * (pull_override if pull_override > 0.0 else cfg.pull) * f
	if st == St.TIRED:
		kick *= TIRED_BONUS
		if clock - tired_start <= HEAVE_WINDOW and not now_used:
			now_used = true
			kick += NOW_KICK
			stats.now += 1
			shake = 11.0
			hitstop = 0.05
			sfx.play("heave", 0.8, 4.0)
			_text(_master_rect().get_center() + Vector2(0, -100), "今だ！", Color(1, 0.9, 0.3), 34)
	if st == St.STRUGGLE:
		var load_k := clampf(2.5 / _strand_count(), 0.6, 2.0)
		var worst := 0.0
		for rp in ropes:
			rp.stress += 0.42 * rp.fragile * load_k * f
			worst = maxf(worst, rp.stress)
		kick *= 0.25
		sfx.play("creak", 0.7 + worst * 1.0, 0.0)
	stats.heaves += 1
	mvx += kick
	taut = 0.3
	shake = maxf(shake, 2.0 + kick * 0.04)
	sfx.play("heave", rng.randf_range(0.9, 1.1) * (1.25 if f < 0.6 else 1.0), -2.0 if f > 0.6 else -9.0)
	if kick > 40.0:
		sfx.play("scrape", rng.randf_range(0.8, 1.2), -4.0)
	if f < 0.6 and cfg.manual and not cfg.command:
		_text(_ally_pos(0) + Vector2(60, -90), "バラバラ…", Color(0.7, 0.7, 0.7), 18)
	var r := _master_rect()
	_burst(Vector2(r.get_center().x, GROUND - 4), Color(0.6, 0.5, 0.35), int(3 + kick / 15.0), 120.0)


func _strand_count() -> float:
	var n := 0.0
	for rp in ropes:
		n += rp.strands
	return maxf(n, 1.0)


func _burning() -> bool:
	return _master_rect().end.x > shadow_x()


func _tension_fx(dt: float) -> void:
	# 残り時間が少ない／日なたが近いと心音が速くなる
	var v := _danger()
	beat_cd -= dt
	if (v > 0.0 or distance_m() < 1.0) and beat_cd <= 0.0:
		sfx.play("beat", 1.0, -4.0 + v * 6.0)
		beat_cd = lerpf(1.0, 0.42, maxf(v, 0.5 if distance_m() < 1.0 else 0.0))
	smoke_cd -= dt
	if _burning() and smoke_cd <= 0.0:
		smoke_cd = 0.05
		var r := _master_rect()
		var x0 := maxf(shadow_x(), r.position.x)
		fx.append({"pos": Vector2(rng.randf_range(x0, r.end.x), rng.randf_range(r.position.y, r.end.y)), "vel": Vector2(rng.randf_range(-10, 10), -rng.randf_range(60, 140)),
			"life": 0.7, "c": Color(0.85, 0.8, 0.75), "size": rng.randf_range(5, 10), "g": -40.0})
		if rng.randf() < 0.15:
			sfx.play("sizzle", rng.randf_range(1.2, 1.6), -14.0)


func _danger() -> float:
	return clampf((15.0 - t_left) / 15.0, 0.0, 1.0)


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
			now_used = false
		St.TIRED:
			_set_state(St.GUARD)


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
	mvx -= 40.0
	sfx.play("snap", rng.randf_range(0.9, 1.1))
	if cfg.pre > 0:
		reattach.append(4.0)
	if cfg.shoot:
		# ハープーンが抜けた・切れた：巻き戻して装填し直す
		reload = cfg.reload
		bolts = 0
		_text(SHOOTER + Vector2(-40, -90), "装填し直し！", Color(1, 0.6, 0.4), 22)


func _finish(w: bool) -> void:
	phase = "end"
	won = w
	if w:
		sfx.play("win")


# ---------------------------------------------------------------- D コマンド式

## 行動を1つ実行する。選んでいる間は時間が止まり、実行中に時間が進む。
func do_command(i: int) -> void:
	if phase != "play" or busy > 0.0 or i < 0 or i >= COMMANDS.size():
		return
	var c: Dictionary = command_info(i)
	if not c.ok:
		return
	cmd = c.key
	busy = TURN_SEC
	busy_cost = minf(c.cost, t_left)
	busy_start_t = t_left
	stats.turns += 1
	cmd_events.clear()
	match cmd:
		"heart", "body":
			cmd_events.append({"t": 0.0, "do": "shoot"})
		"pull":
			for k in 3:
				cmd_events.append({"t": 0.1 + k * 0.33, "do": "heave"})
		"brace":
			cmd_events.append({"t": 0.1, "do": "brace"})
		"reload":
			for k in 4:
				cmd_events.append({"t": 0.1 + k * 0.2, "do": "ratchet"})
			cmd_events.append({"t": 0.95, "do": "loaded"})
	if st == St.STRUGGLE and cmd != "brace":
		cmd_events.append({"t": 0.45, "do": "dragback"})
	if ropes.is_empty():
		cmd_events.append({"t": 0.5, "do": "retreat"})


func _step_command(dt: float) -> void:
	if busy <= 0.0:
		if bot.is_valid():
			var d: Dictionary = bot.call(self)
			if d.has("cmd"):
				do_command(d.cmd)
		return
	var elapsed := TURN_SEC - busy
	busy -= dt
	t_left = maxf(busy_start_t - busy_cost * clampf((TURN_SEC - busy) / TURN_SEC, 0.0, 1.0), 0.0)
	for i in range(cmd_events.size() - 1, -1, -1):
		var ev: Dictionary = cmd_events[i]
		if ev.t <= elapsed + dt:
			cmd_events.remove_at(i)
			_command_event(ev.do)
	if busy <= 0.0:
		busy = 0.0
		t_left = busy_start_t - busy_cost
		_end_turn()


func _command_event(what: String) -> void:
	match what:
		"shoot":
			_command_shoot(cmd)
		"heave":
			last_heave = clock - 0.6
			heave()
		"brace":
			ally_kick = 0.25
			if st == St.STRUGGLE:
				_text(_master_rect().get_center() + Vector2(0, -100), "耐えた！", Color(0.6, 0.9, 1), 26)
				sfx.play("thud", 1.0)
				shake = 6.0
			for rp in ropes:
				rp.stress = maxf(rp.stress - 0.4, 0.0)
		"dragback":
			mvx -= 230.0
			shake = 9.0
			sfx.play("thud", 0.8)
			for rp in ropes:
				rp.stress += maxf(rp.fragile - 0.9, 0.0) * 1.1
		"retreat":
			mvx -= 100.0
		"ratchet":
			sfx.play("tick", 0.45, -4.0)
		"loaded":
			bolts = 1
			sfx.play("hit", 1.6, -6.0)
			_text(SHOOTER + Vector2(-40, -90), "装填完了", Color(1, 0.9, 0.5), 22)


func _command_shoot(target: String) -> void:
	var roll := rng.randf()
	var uv := Vector2(1.5, 0.3)   # 外れ
	if target == "heart":
		if st == St.TIRED:
			uv = Vector2(0.5, 0.38) if roll < 0.85 else Vector2(0.5, 0.58)
		else:
			uv = Vector2(0.5, 0.4) if roll < 0.7 else Vector2(1.5, 0.3)
	else:
		if roll < 0.8:
			uv = Vector2(0.5, 0.58)
		elif roll < 0.95:
			uv = Vector2(0.5, 0.85)
	var r := _master_rect()
	shoot_at(r.position + uv * r.size, true, uv)


func _end_turn() -> void:
	match st:
		St.GUARD:
			guard_turns -= 1
			if guard_turns <= 0:
				_next_state()
		St.TIRED:
			_next_state()
			guard_turns = rng.randi_range(1, 2)
		_:
			_next_state()


## コマンド式のボタンの中身。ハープーンが無い時は1番が「装填する」になる。
func command_info(i: int) -> Dictionary:
	var c: Dictionary = COMMANDS[i].duplicate()
	c.ok = busy <= 0.0
	if c.key == "heart" or c.key == "body":
		if not ropes.is_empty():
			c.ok = false
			c.note = "刺さっている"
		elif bolts <= 0:
			if i == 0:
				c = {"key": "reload", "label": "装填する", "cost": cfg.reload, "ok": busy <= 0.0}
			else:
				c.ok = false
				c.note = "装填が先"
	return c


func command_rect(i: int) -> Rect2:
	return Rect2(250 + i * 200, 618, 186, 86)


func _next_state_name() -> String:
	match st:
		St.GUARD:
			return "力をためる" if guard_turns <= 1 else "身構える"
		St.WINDUP:
			return "暴れる"
		St.STRUGGLE:
			return "息切れ"
	return "身構える"


# ---------------------------------------------------------------- 射撃

func shoot_at(target: Vector2, free := false, uv := Vector2(-1, -1)) -> void:
	if phase != "play" or not cfg.shoot or bolts <= 0 or not ropes.is_empty() or not flying.is_empty():
		return
	if not free and cfg.command:
		return
	bolts -= 1
	reload = cfg.reload
	stats.shots += 1
	var dist := SHOOTER.distance_to(target)
	var b := {"from": SHOOTER, "to": target, "t": 0.0, "dur": dist / BOLT_SPEED}
	if uv.x >= 0.0:
		b.uv = uv   # コマンド式：狙った部位に向かって飛ぶ
	flying.append(b)
	shake = maxf(shake, 3.0)
	sfx.play("shoot", rng.randf_range(0.95, 1.05))


func _update_bolts(dt: float) -> void:
	for i in range(flying.size() - 1, -1, -1):
		var b: Dictionary = flying[i]
		b.t += dt
		if b.has("uv"):
			var r := _master_rect()
			b.to = r.position + b.uv * r.size
		if b.t >= b.dur:
			flying.remove_at(i)
			_resolve_hit(b.to)


func _resolve_hit(p: Vector2) -> void:
	var hit := part_at(p)
	if hit.is_empty():
		stats.miss += 1
		_text(p, "外れ… 装填し直し", Color(0.8, 0.7, 0.7), 22)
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
	_add_rope(part, hit.u, hit.v, STRANDS)
	_text(p + Vector2(0, -28), info.label, col, 30 if part == "heart" else 22)


func _add_rope(part: String, u: float, v: float, strands := 1.0) -> void:
	var used := {}
	for rp in ropes:
		used[rp.ally] = true
	var ally := 0
	while used.has(ally):
		ally += 1
	var info: Dictionary = PARTS[part]
	ropes.append({"part": part, "u": u, "v": v, "grip": info.grip, "fragile": info.fragile * rng.randf_range(0.85, 1.15), "stress": 0.0, "ally": ally, "strands": strands})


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
	return sin(clock * 2.6) * 16.0 if st == St.GUARD and not cfg.command else 0.0


func _master_rect() -> Rect2:
	var x := mx + sway()
	var h := MH
	var y := GROUND - h
	if st == St.WINDUP:
		h = MH * 0.88
		y = GROUND - h
		if not cfg.command:
			x -= minf(st_t / 0.8, 1.0) * 10.0
	elif st == St.STRUGGLE and phase == "play" and not cfg.command:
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
	var lean := 14.0 * (ally_kick / 0.25)
	return Vector2(930.0 + i * 52.0 + lean, GROUND)


func distance_m() -> float:
	return maxf(shadow_x() - _master_rect().get_center().x, 0.0) / PX_PER_M


# ---------------------------------------------------------------- 入力

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			exit_requested.emit()
			return
		if phase == "intro" and e.keycode in [KEY_SPACE, KEY_ENTER]:
			begin_play()
		elif phase == "end" and e.keycode in [KEY_R, KEY_SPACE, KEY_ENTER]:
			start()
		elif phase == "play":
			if cfg.command:
				do_command([KEY_1, KEY_2, KEY_3, KEY_4].find(e.keycode))
			elif e.keycode == KEY_SPACE:
				press_queued = true
	elif e is InputEventMouseButton and e.pressed:
		var p := get_local_mouse_position()
		if e.button_index == MOUSE_BUTTON_RIGHT:
			if phase == "play" and cfg.manual and not cfg.command:
				press_queued = true
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if phase == "intro":
			begin_play()
		elif phase == "end":
			if Rect2(470, 470, 160, 50).has_point(p):
				start()
			elif Rect2(650, 470, 160, 50).has_point(p):
				exit_requested.emit()
		elif phase == "play":
			if cfg.command:
				for i in COMMANDS.size():
					if command_rect(i).has_point(p):
						do_command(i)
			elif cfg.manual and (not cfg.shoot or PULL_BTN.has_point(p)):
				press_queued = true
			elif cfg.shoot:
				shoot_at(p)


# ---------------------------------------------------------------- 演出

func _text(p: Vector2, s: String, c: Color, size := 22) -> void:
	texts.append({"pos": p, "s": s, "c": c, "size": size, "life": 1.1})


func _burst(p: Vector2, c: Color, count: int, spd: float) -> void:
	for i in count:
		var a := rng.randf() * TAU
		fx.append({"pos": p, "vel": Vector2(cos(a), sin(a) - 0.6) * rng.randf_range(0.3, 1.0) * spd,
			"life": rng.randf_range(0.3, 0.7), "c": c, "size": rng.randf_range(3.0, 7.0), "g": 600.0})


func _update_fx(dt: float) -> void:
	shake = maxf(shake - dt * 30.0, 0.0)
	flash = maxf(flash - dt * 3.0, 0.0)
	ally_kick = maxf(ally_kick - dt, 0.0)
	taut = maxf(taut - dt, 0.0)
	for i in range(fx.size() - 1, -1, -1):
		var f: Dictionary = fx[i]
		f.life -= dt
		f.vel.y += f.g * dt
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
	_draw_vignette()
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
	# 影の境目と、そこまでの距離の目盛り
	var edge_c := Color(1, 0.9, 0.5)
	if distance_m() < 1.0:
		edge_c = edge_c.lerp(Color(1, 0.3, 0.2), 0.5 + 0.5 * sin(clock * 8.0))
	draw_line(Vector2(sx, GROUND), Vector2(sx, GROUND + 40), edge_c, 4.0)
	for k in range(1, 9):
		var tx := sx - k * PX_PER_M
		if tx < CASTLE_X - 200:
			break
		draw_line(Vector2(tx, GROUND + 4), Vector2(tx, GROUND + 14), Color(1, 1, 1, 0.35), 2.0)
		draw_string(font, Vector2(tx - 12, GROUND + 32), "%dm" % k, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.4))
	# 引きずった跡
	if mx > MASTER_START + 4.0:
		var fc := Color(0.25, 0.18, 0.12, 0.6)
		draw_line(Vector2(MASTER_START - 10, GROUND + 3), Vector2(mx - 10, GROUND + 3), fc, 3.0)
		draw_line(Vector2(MASTER_START + 10, GROUND + 6), Vector2(mx + 10, GROUND + 6), fc, 3.0)
	# マスター
	_draw_master()
	# ロープ
	for rp in ropes:
		var a := _anchor_pos(rp)
		var hand := _ally_pos(rp.ally) + Vector2(-10, -38)
		if ally_stagger[rp.ally] > 0.0:
			hand += Vector2(10, 14)
		if rp.strands > 1.0:
			# ハープーンのワイヤーは仲間全員で持つ
			var hands := PackedVector2Array()
			for k in cfg.allies:
				hands.append(_ally_pos(k) + Vector2(-10, -38))
			draw_polyline(hands, Color(0.95, 0.9, 0.8).lerp(Color(1, 0.15, 0.1), clampf(rp.stress, 0, 1)), 3.0)
		var sag := 4.0 if taut > 0.0 else 22.0
		var vib: float = rp.stress * 6.0 * sin(clock * 70.0 + rp.ally) + (taut * 10.0 * sin(clock * 90.0))
		var c := Color(0.95, 0.9, 0.8).lerp(Color(1, 0.15, 0.1), clampf(rp.stress, 0, 1))
		if taut > 0.0:
			c = c.lightened(0.3)
		var pts := PackedVector2Array()
		for k in 13:
			var t := k / 12.0
			var q := a.lerp(hand, t)
			q.y += sin(t * PI) * (sag + vib)
			pts.append(q)
		draw_polyline(pts, c, 2.0 + rp.stress * 2.0 + (1.0 if taut > 0.0 else 0.0))
		draw_rect(Rect2(a - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.3, 0.25))
	# 仲間
	for i in cfg.allies:
		var ap := _ally_pos(i)
		var holding := false
		for rp in ropes:
			if rp.ally == i or rp.strands > 1.0:
				holding = true
		var c := Color(0.35, 0.55, 0.85) if holding else Color(0.35, 0.45, 0.55)
		var tilt := 0.0
		if ally_stagger[i] > 0.0:
			tilt = 0.5
			c = Color(0.8, 0.4, 0.3)
		elif holding:
			tilt = 0.35 * (ally_kick / 0.25)
		draw_set_transform(ap + Vector2(randf_range(-shake, shake) * 0.3, 0), tilt)
		draw_rect(Rect2(-12, -44, 24, 44), c)
		draw_rect(Rect2(-9, -58, 18, 14), Color(0.9, 0.8, 0.7))
		draw_set_transform(Vector2.ZERO)
	# 射手（あなた）
	if cfg.shoot:
		draw_rect(Rect2(SHOOTER + Vector2(-14, -48), Vector2(28, 48)), Color(0.85, 0.75, 0.3))
		draw_rect(Rect2(SHOOTER + Vector2(-10, -62), Vector2(20, 14)), Color(0.9, 0.8, 0.7))
		var aim_at := mouse if not cfg.command else _master_rect().get_center()
		var aim := (aim_at - SHOOTER - Vector2(0, -30)).normalized()
		var base := SHOOTER + Vector2(0, -30)
		draw_line(base, base + aim * 40.0, Color(0.3, 0.2, 0.1), 6.0)
		draw_line(base + aim * 34.0 + aim.orthogonal() * 14.0, base + aim * 34.0 - aim.orthogonal() * 14.0, Color(0.3, 0.2, 0.1), 3.0)
	if cfg.shoot and ropes.is_empty() and bolts <= 0 and flying.is_empty() and not cfg.command:
		var g := Rect2(SHOOTER + Vector2(-40, -84), Vector2(80, 10))
		draw_rect(g, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(g.position, Vector2(g.size.x * (1.0 - reload / cfg.reload), g.size.y)), Color(1, 0.8, 0.3))
		draw_string(font, g.position + Vector2(-4, -6), "装填中…", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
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
	# 日なたに出た部分は焼ける
	var sx := shadow_x()
	if r.end.x > sx and phase == "play":
		var x0 := maxf(sx, r.position.x)
		draw_rect(Rect2(x0, r.position.y, r.end.x - x0, r.size.y), Color(1, 0.55, 0.15, 0.45 + 0.3 * sin(clock * 30.0)))


func _draw_vignette() -> void:
	var v := _danger()
	if distance_m() < 1.0 and phase == "play":
		v = maxf(v, 0.35)
	if v <= 0.0 or phase == "end":
		return
	var pulse := 0.75 + 0.25 * sin(clock * lerpf(6.0, 14.0, v))
	var c := Color(0.7, 0.0, 0.05, 0.55 * v * pulse)
	var z := Color(0.7, 0.0, 0.05, 0.0)
	var w := 160.0
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1280, 0), Vector2(1280, w), Vector2(0, w)]), PackedColorArray([c, c, z, z]))
	draw_polygon(PackedVector2Array([Vector2(0, 720 - w), Vector2(1280, 720 - w), Vector2(1280, 720), Vector2(0, 720)]), PackedColorArray([z, z, c, c]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 720), Vector2(0, 720)]), PackedColorArray([c, z, z, c]))
	draw_polygon(PackedVector2Array([Vector2(1280 - w, 0), Vector2(1280, 0), Vector2(1280, 720), Vector2(1280 - w, 720)]), PackedColorArray([z, c, c, z]))


func _str(pos: Vector2, s: String, size: int, c: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(font, pos, s, align, width, size, 6, Color(0, 0, 0, c.a * 0.8))
	draw_string(font, pos, s, align, width, size, c)


func _harpoon_state() -> String:
	if not ropes.is_empty():
		return "刺さっている"
	if not flying.is_empty():
		return "飛んでいる"
	if bolts > 0:
		return "装填済み"
	if cfg.command:
		return "空（装填が必要）"
	return "装填中 %.1f秒" % reload


func _time_text() -> String:
	if cfg.command:
		return "日没まで %d分" % int(ceil(t_left))
	var secs := int(ceil(t_left))
	return "日没まで %d:%02d" % [secs / 60, secs % 60]


func _draw_hud(p: float) -> void:
	var tc := Color(1, 1, 1)
	if t_left < 15.0:
		tc = Color(1, 0.35, 0.3) if fmod(clock, 0.5) < 0.3 else Color(1, 0.8, 0.7)
	_str(Vector2(24, 52), _time_text(), 40, tc)
	draw_rect(Rect2(24, 64, 300, 10), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(24, 64, 300 * (1.0 - p), 10), Color(1, 0.8, 0.3))
	var info := "仲間 %d人　ロープ %d本" % [cfg.allies, ropes.size()]
	if cfg.shoot:
		info += "　ハープーン：" + _harpoon_state()
	_str(Vector2(24, 104), info, 22, Color.WHITE)
	var dm := distance_m()
	var dc := Color(1, 0.9, 0.6)
	if dm < 1.0 and fmod(clock, 0.4) < 0.25:
		dc = Color(1, 0.4, 0.3)
	_str(Vector2(0, 40), "日なたまで あと %.1fm" % dm, 26, dc, 1280, HORIZONTAL_ALIGNMENT_CENTER)
	if phase == "play" and dm < 1.0:
		_str(Vector2(0, 76), "あと少し！", 24, Color(1, 0.6, 0.3), 1280, HORIZONTAL_ALIGNMENT_CENTER)
	_str(Vector2(0, 40), MODES[mode].name + "　Esc：もどる", 18, Color(1, 1, 1, 0.8), 1256, HORIZONTAL_ALIGNMENT_RIGHT)
	if phase == "play":
		var r := _master_rect()
		var sc: Color = [Color(0.85, 0.85, 0.9), Color(1, 0.6, 0.3), Color(1, 0.3, 0.3), Color(0.5, 1, 0.6)][st]
		var label: String = ST_NAMES[st]
		if _burning():
			label = "焼けている！ 必死に抵抗"
			sc = Color(1, 0.6, 0.2)
		_str(Vector2(r.get_center().x - 160, r.position.y - 16), label, 20, sc, 320, HORIZONTAL_ALIGNMENT_CENTER)
		if cfg.command:
			_draw_commands()
		else:
			_str(Vector2(24, 700), cfg.how, 20, Color(1, 1, 1, 0.85))
		if cfg.manual and not cfg.command:
			_draw_pull_button()
		if cfg.shoot and not cfg.command:
			var ready := bolts > 0 and ropes.is_empty() and flying.is_empty()
			var cc := Color(1, 0.9, 0.3) if ready else Color(0.6, 0.6, 0.6)
			draw_arc(mouse, 14.0, 0, TAU, 20, cc, 2.0)
			draw_line(mouse - Vector2(20, 0), mouse + Vector2(20, 0), cc, 1.0)
			draw_line(mouse - Vector2(0, 20), mouse + Vector2(0, 20), cc, 1.0)
			if bolts <= 0 and ropes.is_empty() and reload > 0.0:
				draw_arc(mouse, 18.0, -PI / 2, -PI / 2 + TAU * (1.0 - reload / cfg.reload), 20, cc, 3.0)
	elif phase == "intro":
		_panel(Rect2(290, 150, 700, 400))
		_str(Vector2(0, 210), "状況", 30, Color(1, 0.85, 0.4), 1280, HORIZONTAL_ALIGNMENT_CENTER)
		var lines := ["日没まで 残り60分（行動ごとに時間を使う）" if cfg.command else "日没まで 残り1分",
			"仲間 %d人（ロープを持てるのは%d本まで）" % [cfg.allies, cfg.allies]]
		if cfg.shoot:
			lines.append("ハープーンは1本。外れたり抜けたりすると装填に%d%s" % [int(cfg.reload), "分" if cfg.command else "秒"])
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
			var left := ("%d分" % int(t_left)) if cfg.command else ("%.1f秒" % t_left)
			_str(Vector2(0, 275), "日没まで %s 残して焼き尽くした" % left, 22, Color.WHITE, 1280, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			var head := "矢が尽きた…" if out_of_bolts else "日が沈んだ…"
			_str(Vector2(0, 230), head, 40, Color(0.7, 0.6, 1), 1280, HORIZONTAL_ALIGNMENT_CENTER)
			_str(Vector2(0, 275), "日なたまで あと %.1fm 足りなかった" % distance_m(), 22, Color.WHITE, 1280, HORIZONTAL_ALIGNMENT_CENTER)
		var s := "ロープが切れた・抜けた %d回" % stats.snap
		if cfg.shoot:
			s = "撃った %d　心臓 %d　頭 %d　胴 %d　腕脚 %d　外れ %d\n" % [stats.shots, stats.heart, stats.head, stats.body, stats.limb, stats.miss] + s
		if cfg.manual:
			s += "　「今だ！」 %d回" % stats.now
		var y := 330
		for line in s.split("\n"):
			_str(Vector2(0, y), line, 20, Color(0.85, 0.85, 0.9), 1280, HORIZONTAL_ALIGNMENT_CENTER)
			y += 30
		_button(Rect2(470, 470, 160, 50), "もう一度（R）")
		_button(Rect2(650, 470, 160, 50), "えらび直す")


func _draw_pull_button() -> void:
	var on := ally_kick > 0.0
	draw_rect(PULL_BTN, Color(0.9, 0.5, 0.2, 0.9) if on else Color(0.2, 0.2, 0.25, 0.75))
	draw_rect(PULL_BTN, Color(1, 1, 1, 0.6), false, 2.0)
	_str(PULL_BTN.position + Vector2(0, 44), "せーの！" if on else "引く", 30, Color.WHITE, PULL_BTN.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	# リズムの目安：緑の区間で押すと息が合う
	var bar := Rect2(PULL_BTN.position + Vector2(14, 64), Vector2(PULL_BTN.size.x - 28, 12))
	draw_rect(bar, Color(0, 0, 0, 0.5))
	var z0 := bar.position.x + bar.size.x * BEAT_MIN
	var z1 := bar.position.x + bar.size.x * BEAT_MAX
	draw_rect(Rect2(z0, bar.position.y, z1 - z0, bar.size.y), Color(0.3, 0.8, 0.4, 0.6))
	var e := clampf(clock - last_heave, 0.0, 1.0)
	draw_rect(Rect2(bar.position.x + bar.size.x * e - 2, bar.position.y - 3, 4, bar.size.y + 6), Color.WHITE)


func _draw_commands() -> void:
	var nxt := "マスター：%s　→ 次のターン：%s" % [ST_NAMES[st], _next_state_name()]
	_str(Vector2(0, 600), nxt, 22, Color(1, 0.9, 0.7), 1280, HORIZONTAL_ALIGNMENT_CENTER)
	for i in COMMANDS.size():
		var c: Dictionary = command_info(i)
		var r := command_rect(i)
		var ok: bool = c.ok
		var hover := r.has_point(mouse) and ok
		var bg := Color(0.35, 0.25, 0.15) if hover else Color(0.15, 0.12, 0.1, 0.9)
		if busy > 0.0 and cmd == c.key:
			bg = Color(0.8, 0.5, 0.2)
		draw_rect(r, bg)
		draw_rect(r, Color(1, 0.85, 0.4, 0.8 if ok else 0.3), false, 2.0)
		var tc := Color.WHITE if ok else Color(0.5, 0.5, 0.5)
		_str(r.position + Vector2(0, 34), "%d %s" % [i + 1, c.label], 22, tc, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_str(r.position + Vector2(0, 66), c.get("note", "%d分" % int(c.cost)), 18, Color(1, 0.8, 0.4) if ok else Color(0.5, 0.5, 0.5), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _panel(r: Rect2) -> void:
	draw_rect(r, Color(0.05, 0.04, 0.08, 0.88))
	draw_rect(r, Color(1, 0.85, 0.4, 0.6), false, 2.0)


func _button(r: Rect2, s: String) -> void:
	var hover := r.has_point(mouse)
	draw_rect(r, Color(0.35, 0.25, 0.15) if hover else Color(0.2, 0.15, 0.12))
	draw_rect(r, Color(1, 0.85, 0.4, 0.8), false, 2.0)
	_str(r.position + Vector2(0, 33), s, 20, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
