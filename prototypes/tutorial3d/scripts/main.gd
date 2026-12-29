extends Node3D
## チュートリアル戦（負けイベント）の3D試作。
## 撃つ → 外れる → 回収と装填（その間マスターが煽り、コウモリが噛む）→ 撃つ → 当たる
## → ウィンチで巻く → 矢を引き抜かれて殺される → 謎の神父。

const BUILD := "dev"   # 公開時に版（コミット）に置き換わる
const WORLD := preload("res://scripts/world.gd")
const VIEW := preload("res://scripts/viewmodel.gd")
const BAT := preload("res://scripts/bat.gd")
const HUD := preload("res://scripts/hud.gd")
const HEART := Vector3(0.09, 0.13, 0.15)   # 胸の骨から心臓（左胸の表面）まで。マスターのモデル単位
const SFX := preload("res://scripts/sfx.gd")
const CUTIN := preload("res://scripts/cutin.gd")

enum St { TITLE, INTRO, AIM1, FLIGHT1, MISSED, RETRIEVE, SPAN, SEAT, CLIP, AIM2, FLIGHT2, HITREACT, WINCH, RISE, BETRAY, DEATH, PRIEST, END }

# ---- 数値（仮） ----
const EYE := 1.6
const MOUSE_SENS := 0.0022
const FOV_HIP := 74.0
const FOV_ADS := 46.0
const SWAY_HIP := 0.15       # 一発目のエイムの揺れ（ラジアン）。手負いで支えきれず、まず当たらない
const SWAY_ADS := 0.12
const SWAY2_HIP := 0.035     # 二発目（息が整った）
const SWAY2_ADS := 0.025
const BAT_COUNT := 2         # 一度に出るコウモリ
const BAT_RESPAWN := 20.0    # 全滅させてから次が来るまでの秒数
const BITE_PAUSE := 1.2      # 噛まれると回収・装填がこの秒数止まる
const DROOP := 0.012         # 構えていると重さで銃口が下がる（ラジアン/秒）
const BREATH_HOLD := 2.5     # 息を止められる秒数
const BOLT_SPEED := 38.0
const RETRIEVE_SPEED := 2.0  # 外した矢を巻き戻す速さ m/秒
const SPAN_TIME := 4.5       # R長押しで弦を引き切るまでの秒数
const SEAT_TIME := 1.3
const CLIP_TIME := 0.9
const BITE_DAMAGE := 6.0
const GUN_MAG := 8
const INPUT_BUFFER := 0.35   # 少し早く押したボタンを覚えておく秒数
const BITE_GAP := 1.5        # 噛まれてから次に噛まれるまでの最短秒数
const RESIST_WARN := 0.55    # マスターが暴れる前ぶれの秒数
const RESIST_GRACE := 0.25   # 暴れ始めてから、離すのが遅れても許される秒数

static var replay := false   # 一度最後まで見た（やり直しは前置きなしで一発目から）

var st := St.TITLE
var st_t := 0.0
var bot := false
var debug_fov := 0.0          # テストの撮影用               # テストから操作するとき true
var inp := {"ads": false, "fire": false, "r": false, "r_pressed": false, "breath": false, "drag": 0.0, "lmb": false, "move": Vector2.ZERO}

var world: Node3D
var player: Node3D
var pitch_node: Node3D
var cam: Camera3D
var view: Node3D
var hud: Control
var sfx: Node
var title: Control
var pause_box: Control
var cutin: Control
var _cut_hold := 0.0
var lamp: OmniLight3D
var face_light: OmniLight3D
var _hitstop_until := 0

var yaw := 0.0
var pitch := 0.12
var sway_t := 0.0
var sway := Vector2.ZERO
var breath_left := BREATH_HOLD
var breath_tired := 0.0
var holding_breath := false
var ads_v := 0.0
var shake := 0.0
var recoil := 0.0
var hp := 55.0
var focus := 0.0           # 二発目：構え続けると揺れが収まり時間がゆっくりになる
var jerk := Vector2.ZERO
var jerk_to := Vector2.ZERO
var jerk_t := 0.0
var reload_pause := 0.0
var bats_on := false
var bat_wipe := -999.0
var beat_t := 0.0

# 矢とワイヤー
var bolt: Node3D
var bolt_dir := Vector3.FORWARD
var bolt_flying := false
var bolt_stuck := false
var bolt_on_master := false
var bolt_ground := false
var wire: MeshInstance3D
var wire_mesh: ImmediateMesh
var wire_sag := 0.0
var wire_vib := 0.0
var chest_att: BoneAttachment3D
var _near_miss := false
var _fly_dist := 0.0
var bolt_target := Vector3.ZERO

# 装填
var span := 0.0
var seat := 0.0
var clip := 0.0
var gun_ammo := GUN_MAG
var gun_reload := 0.0
var r_buf := 0.0
var fire_buf := 0.0
var _last_bite := -999.0

# ウィンチ
var pull := 0.0           # 引きずった距離
var tension := 0.0
var strain := 0.0
var resist := false
var resist_t := 0.0
var resist_warn := false
var resist_el := 0.0       # 暴れ始めてからの秒数
var thrash_n := 0          # 何度目の暴れか（1=練習 2=本番 3=フェイント）
var feint := false
var _ratchet_t := 0.0
var writhe := 0.0          # のたうち回る強さ
var lying := 0.0           # 0=立っている 1=仰向けに倒れている
var _writhe_t := 0.0
var _tumble := 0.0
var _master_glow: OmniLight3D
var winch_base_z := 0.0
const FALL_EDGE := Vector3(0, 3.0, -16.3)   # 玉座から転げ落ちて、段のふちへ
const FALL_TO := Vector3(0, 0, -11.4)       # 階段を転がり落ちた先（床）
var _creak_t := 0.0

var bats: Array = []
var _lines_done := {}
var _drip_t := 2.0
var _growl_cd := 0.0
var _gun_master_said := false

# 振り返り用
var stats := {"shots": 0, "reload": 0.0, "bites": 0, "bats": 0, "pulled": 0.0, "gun": 0}
var _reload_start := 0.0
var _clock := 0.0


class Pauser extends Node:
	var main: Node
	func _input(e: InputEvent) -> void:
		if get_tree().paused and e is InputEventMouseButton and e.pressed:
			get_tree().paused = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			main.pause_box.visible = false
			get_viewport().set_input_as_handled()


func _ready() -> void:
	world = WORLD.new()
	add_child(world)
	world.build()
	world.master.play("Sit_Chair_Idle")
	world.master.set_loop("Sit_Chair_Idle", true)
	player = Node3D.new()
	add_child(player)
	pitch_node = Node3D.new()
	pitch_node.position.y = EYE
	player.add_child(pitch_node)
	cam = Camera3D.new()
	cam.fov = FOV_HIP
	cam.near = 0.03
	cam.far = 80.0
	pitch_node.add_child(cam)
	cam.current = true
	view = VIEW.new()
	cam.add_child(view)
	# 腰のランタン（手元と足もとだけ照らす）
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.75, 0.45)
	lamp.light_energy = 0.9
	lamp.omni_range = 4.5
	lamp.omni_attenuation = 1.6
	lamp.position = Vector3(0.3, -0.5, 0.1)
	cam.add_child(lamp)
	sfx = SFX.new()
	add_child(sfx)
	_build_bolt()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HUD.new()
	layer.add_child(hud)
	cutin = CUTIN.new()
	layer.add_child(cutin)
	cutin.position = Vector2(846, 296)
	_build_title(layer)
	var p := Pauser.new()
	p.main = self
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	chest_att = BoneAttachment3D.new()
	chest_att.bone_name = "chest"
	world.master.skel.add_child(chest_att)
	hud.hp = hp
	hud.hp_ghost = hp
	Engine.time_scale = 1.0
	_update_status()
	if replay:
		_quick_start()


# ------------------------------------------------------------ 画面の部品

func _build_bolt() -> void:
	bolt = Node3D.new()
	add_child(bolt)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.4, 0.4, 0.44)
	iron.metallic = 0.8
	iron.roughness = 0.4
	var shaft := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.03
	c.bottom_radius = 0.03
	c.height = 1.3
	shaft.mesh = c
	shaft.material_override = iron
	shaft.rotation.x = PI * 0.5
	bolt.add_child(shaft)
	var head := MeshInstance3D.new()
	var h := CylinderMesh.new()
	h.top_radius = 0.0
	h.bottom_radius = 0.08
	h.height = 0.26
	h.radial_segments = 4
	head.mesh = h
	head.material_override = iron
	head.rotation.x = -PI * 0.5
	head.position.z = -0.75
	bolt.add_child(head)
	bolt.visible = false
	wire_mesh = ImmediateMesh.new()
	wire = MeshInstance3D.new()
	wire.mesh = wire_mesh
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.albedo_color = Color(0.75, 0.75, 0.8)
	wire.material_override = wm
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wire)


func _build_title(layer: CanvasLayer) -> void:
	title = ColorRect.new()
	(title as ColorRect).color = Color(0.02, 0.01, 0.02, 0.92)
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(title)
	var box := VBoxContainer.new()
	box.position = Vector2(240, 120)
	box.custom_minimum_size = Vector2(800, 0)
	box.add_theme_constant_override("separation", 14)
	title.add_child(box)
	_tl(box, "チュートリアル戦（3D試作）", 40, Color(0.95, 0.3, 0.3))
	_tl(box, "ここへ来るまでの激闘で仲間は全員倒れ、自分も深手を負った。\nそれでも、マスター・ヴァンパイアの玉座の間に、ひとりでたどり着いた。\n手にあるのは、巨大で重いボウガンと鉄の大矢が一本。矢のワイヤーは城の外、ジープ番に残った仲間が電動ウィンチで巻く。", 20, Color(0.85, 0.85, 0.9))
	_tl(box, "マウス：見回す　　右クリック長押し：構える　　左クリック：撃つ\nShift長押し：息を止める（揺れが収まる。長くは続かない）\nR：ウィンチ／装填　　WASD：少し動ける　　Esc：一時停止", 18, Color(1.0, 0.85, 0.5))
	_tl(box, "\nクリックで始める", 28, Color(1, 1, 1))
	_tl(box, "版 %s ・ 3Dモデル：KayKit (Kay Lousberg, CC0)" % BUILD, 14, Color(0.5, 0.5, 0.55))
	pause_box = ColorRect.new()
	(pause_box as ColorRect).color = Color(0, 0, 0, 0.6)
	pause_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_box.visible = false
	layer.add_child(pause_box)
	var pl := Label.new()
	pl.text = "一時停止中　クリックで再開"
	pl.add_theme_font_size_override("font_size", 30)
	pl.position = Vector2(440, 330)
	pause_box.add_child(pl)


func _tl(box: Control, text: String, size: int, c: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(800, 0)
	box.add_child(l)


# ------------------------------------------------------------ 入力

func _input(e: InputEvent) -> void:
	if bot:
		return
	if e is InputEventMouseButton and e.pressed:
		if st == St.TITLE:
			start()
			return
		if st == St.END:
			_retry()
			return
		if st in [St.DEATH, St.PRIEST] and replay:
			_finish()
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			inp.fire = true
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * lerpf(1.0, 0.55, ads_v)
		if _look_free():
			yaw -= e.relative.x * sens
			pitch = clampf(pitch - e.relative.y * sens, -1.3, 1.3)
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and e.relative.y > 0.0:
			inp.drag += e.relative.y
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_R:
			inp.r_pressed = true
		if e.keycode == KEY_ESCAPE and st != St.TITLE and st != St.END:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			pause_box.visible = true
			get_tree().paused = true
		if e.keycode == KEY_ENTER and st == St.END:
			_retry()


func _poll_input() -> void:
	if bot:
		return
	inp.ads = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	inp.lmb = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	inp.r = Input.is_key_pressed(KEY_R)
	inp.breath = Input.is_key_pressed(KEY_SHIFT)
	var mv := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): mv.y -= 1
	if Input.is_key_pressed(KEY_S): mv.y += 1
	if Input.is_key_pressed(KEY_A): mv.x -= 1
	if Input.is_key_pressed(KEY_D): mv.x += 1
	inp.move = mv


func _consume() -> void:
	inp.fire = false
	inp.r_pressed = false
	inp.drag = 0.0


func _look_free() -> bool:
	return st not in [St.BETRAY, St.DEATH, St.PRIEST, St.END, St.TITLE]


# ------------------------------------------------------------ 進行

func start() -> void:
	title.visible = false
	if not bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	sfx.wind.play()
	_go(St.INTRO)


## やり直し：前置きを飛ばして、すぐ一発目を構えるところから
func _quick_start() -> void:
	title.visible = false
	if not bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	sfx.wind.play()
	_go(St.AIM1)
	hud.prompt("右クリック：構える　左クリック：撃つ　（Shift：息を止める）")
	hud.say("マスター", "……また来たか。何度でも同じことだ。", 3.0)


func _retry() -> void:
	replay = true
	get_tree().reload_current_scene()


func _finish() -> void:
	replay = true
	hud.fade = 1.0
	hud.hurt = 0.0
	hud.say("", "", 0.0)
	_go(St.END)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.center("チュートリアル終了\n\n撃った矢 %d本　回収と装填 %.1f秒　噛まれた %d回\nコウモリ撃墜 %d匹　引きずった距離 %.1fm" % [stats.shots, stats.reload, stats.bites, stats.bats, stats.pulled], -1)
	hud.prompt("クリック または Enter で、すぐもう一度")


## 当たった瞬間だけ時間をほぼ止める（実時間ミリ秒）
func _hitstop(ms: int) -> void:
	Engine.time_scale = 0.04
	_hitstop_until = Time.get_ticks_msec() + ms


## 画面左に出す操作説明。出てきた操作を足していき、今使うものを明るくする
func _controls(s: St) -> void:
	var now: Array = []
	match s:
		St.INTRO, St.AIM1, St.AIM2:
			for k in ["look", "ads", "fire", "breath", "move"]:
				hud.add_control(k)
			now = ["look", "ads", "fire", "breath", "move"]
		St.RETRIEVE:
			hud.add_control("reel")
			hud.add_control("gun")
			now = ["look", "reel", "gun", "move"]
		St.SPAN:
			hud.add_control("span")
			now = ["span"]
		St.SEAT:
			hud.add_control("seat")
			now = ["seat"]
		St.CLIP:
			hud.add_control("clip")
			now = ["clip"]
		St.WINCH:
			hud.add_control("winch")
			now = ["look", "winch"]
		St.FLIGHT1, St.FLIGHT2, St.MISSED, St.HITREACT:
			now = ["look"]
		St.BETRAY, St.DEATH, St.PRIEST, St.END:
			hud.controls_on = false
	hud.active = now


func _go(s: St) -> void:
	st = s
	st_t = 0.0
	_controls(s)
	match s:
		St.RETRIEVE:
			_reload_start = _clock
			hud.prompt("R長押し：無線で合図して、外のジープのウィンチで矢を回収　／　左クリック：ハンドガン")
		St.SPAN:
			hud.prompt("R長押し：弦を引く")
		St.SEAT:
			hud.prompt("R：鉄の大矢をつがえる")
		St.CLIP:
			hud.prompt("R：ワイヤーを留める")
		St.AIM2:
			hud.prompt("右クリック：構える　左クリック：撃つ")
		St.WINCH:
			hud.prompt("R長押し：ジープのウィンチを巻かせる　（暴れている間は離して耐えろ）")
		_:
			hud.prompt("")
	_update_status()


func _say_once(key: String, who: String, text: String, sec := 3.5) -> void:
	if _lines_done.has(key):
		return
	_lines_done[key] = true
	hud.say(who, text, sec)
	if who == "マスター":
		sfx.play3d("murmur", world.master.global_position + Vector3(0, 3, 0), randf_range(0.85, 1.0), 4.0)


func _at(t: float) -> bool:
	## この状態に入って t 秒を今のフレームでまたいだか
	return st_t >= t and st_t - _dt < t


var _dt := 0.0


func _process(delta: float) -> void:
	_dt = delta
	_clock += delta
	if _hitstop_until > 0 and Time.get_ticks_msec() >= _hitstop_until:
		_hitstop_until = 0
		Engine.time_scale = 1.0
	st_t += delta
	_poll_input()
	_ambient(delta)
	# 早めに押したRを覚えておく。噛まれて手が止まっている間は消えない
	if inp.r_pressed:
		r_buf = INPUT_BUFFER
	elif reload_pause <= 0.0:
		r_buf = maxf(r_buf - delta, 0.0)
	reload_pause = maxf(reload_pause - delta, 0.0)
	_bat_director()
	match st:
		St.TITLE:
			pass
		St.INTRO:
			_intro(delta)
			_aim_phase(delta, false)
		St.AIM1:
			hud.fade = move_toward(hud.fade, 0.0, delta * 2.5)
			_aim_idle_taunts()
			_aim_phase(delta, false)
		St.FLIGHT1, St.FLIGHT2:
			_fly(delta)
		St.MISSED:
			_missed(delta)
		St.RETRIEVE:
			_retrieve(delta)
		St.SPAN:
			_span(delta)
		St.SEAT:
			_seat(delta)
		St.CLIP:
			_clip(delta)
		St.AIM2:
			_aim_phase(delta, true)
		St.HITREACT:
			_hitreact(delta)
		St.WINCH:
			_winch(delta)
		St.RISE:
			_rise(delta)
		St.BETRAY:
			_betray(delta)
		St.DEATH:
			_death(delta)
		St.PRIEST:
			_priest(delta)
		St.END:
			pass
	_move(delta)
	_camera(delta)
	_update_wire()
	_heartbeat(delta)
	_writhe(delta)
	_update_threats()
	hud.hp = hp
	hud.hurt = move_toward(hud.hurt, 0.0, delta * 1.5)
	_consume()


# ------------------------------------------------------------ 各段階

func _intro(_delta: float) -> void:
	hud.fade = clampf(1.0 - st_t / 2.5, 0.0, 1.0)
	if _at(1.2):
		_say_once("i1", "マスター", "……ほう。ここまで辿り着いたか、人間。", 3.8)
	if _at(5.2):
		_say_once("i2", "マスター", "仲間はどうした？ ……ああ、皆ここへ来る途中で死んだのだったな。", 3.8)
		_nobles_laugh()
	if _at(9.2):
		_say_once("i3", "マスター", "そんな手負いの体で、私を倒せると思うか？", 3.8)
	if _at(10.6):
		hud.say("", "（腕に力が入らない……傷が痛んで、ボウガンを支えきれない）", 3.0)
	if _at(11.5):
		_go(St.AIM1)
		hud.prompt("右クリック：構える　左クリック：撃つ　（Shift：息を止める）")


func _aim_idle_taunts() -> void:
	if _at(14.0):
		_say_once("idle1", "マスター", "どうした。手が震えているぞ。")
		_nobles_laugh()
	if _at(28.0):
		_say_once("idle2", "マスター", "日が暮れてしまうぞ、人間。")


func _aim_phase(delta: float, second: bool) -> void:
	view.pose = view.Pose.HIP
	# 息を止める
	if inp.breath and breath_left > 0.0 and breath_tired <= 0.0 and inp.ads:
		if not holding_breath:
			holding_breath = true
		breath_left -= delta
		if breath_left <= 0.0:
			holding_breath = false
			breath_tired = 2.5
			sfx.play("breath", 0.9, -2.0)
	else:
		if holding_breath:
			holding_breath = false
			sfx.play("breath", 1.1, -6.0)
		breath_tired = maxf(breath_tired - delta, 0.0)
		if not inp.breath:
			breath_left = minf(breath_left + delta * 0.6, BREATH_HOLD)
	# 狼男に銃口を向けるとうなる
	_growl_cd -= delta
	if _growl_cd <= 0.0 and inp.ads:
		for w in world.wolves:
			var to: Vector3 = (w.global_position + Vector3(0, 1.5, 0)) - cam.global_position
			if (-cam.global_transform.basis.z).angle_to(to) < 0.08:
				sfx.play3d("growl", w.global_position + Vector3(0, 1.5, 0), randf_range(0.8, 1.0), 2.0)
				_growl_cd = 5.0
				break
	if second and _at(4.4):
		hud.say("", "（……息が整ってきた。構えれば、今なら――）", 3.0)
	if inp.fire:
		_shoot(second)


func _shoot(second: bool) -> void:
	stats.shots += 1
	span = 0.0
	seat = 0.0
	clip = 0.0
	view.fire_bolt()
	sfx.layer([["click", 0.0, 0.6, 0.0], ["twang", 0.0, 1.0, 2.0], ["thud", 0.02, 0.7, -2.0], ["echo", 0.08, 1.0, -8.0]])
	shake = 0.6
	recoil = 0.16
	cam.fov += 9.0
	hud.prompt("")
	hud.fade = 0.0
	holding_breath = false
	var from: Vector3 = view.muzzle_global()
	var aim_dir := -cam.global_transform.basis.z
	# 照準の先（ここに向かって飛ぶ）
	var aim_point := cam.global_position + aim_dir * 60.0
	var hit := _ray(cam.global_position, aim_point)
	if not hit.is_empty():
		aim_point = hit.position
	var dir := (aim_point - from).normalized()
	var body := _master_points()
	var closest := _ray_closest(from, dir, body)
	if not second:
		# 一発目は必ず外れる。体に当たる軌道なら、頬をかすめる位置へずらす
		_near_miss = closest.d < 1.4
		if closest.d < 0.95:
			var head: Vector3 = body[0][0]
			var side := signf((closest.p - head).x)
			if side == 0.0:
				side = 1.0
			var miss_to := head + Vector3(side * 0.95, 0.25, 0)
			dir = (miss_to - from).normalized()
		_go(St.FLIGHT1)
	else:
		# 二発目は必ず心臓の辺りを射抜く
		focus = 0.0
		var heart: Vector3 = world.master.bone_global("chest") + HEART * world.master.model.scale.x
		bolt_target = heart
		dir = (heart - from).normalized()
		_go(St.FLIGHT2)
	bolt.visible = true
	bolt.global_position = from
	bolt_dir = dir
	_face_bolt()
	bolt_flying = true
	bolt_stuck = false
	bolt_ground = false
	bolt_on_master = false
	_fly_dist = 0.0
	wire_sag = 0.0
	_update_status()


func _face_bolt() -> void:
	if absf(bolt_dir.y) < 0.99:
		bolt.look_at(bolt.global_position + bolt_dir, Vector3.UP)


func _fly(delta: float) -> void:
	var to_master: float = bolt.global_position.distance_to(world.master.global_position + Vector3(0, 2.5, 0))
	if st == St.FLIGHT2:
		Engine.time_scale = 0.22 if to_master > 2.0 else 0.4
	else:
		Engine.time_scale = 0.35 if to_master < 7.0 else 1.0
	var step: float = BOLT_SPEED * delta
	var from := bolt.global_position
	var to := from + bolt_dir * step
	_fly_dist += step
	if st == St.FLIGHT2:
		# 心臓の位置へ確実に届かせる（体が動いても追いかける）
		bolt_target = world.master.bone_global("chest") + HEART * world.master.model.scale.x
		bolt_dir = (bolt_target - from).normalized()
		_face_bolt()
		to = from + bolt_dir * step
		if from.distance_to(bolt_target) <= step + 0.05:
			_stick_master(bolt_target)
			return
	# 二発目は必ず当たる：壁や段には刺さらない
	var hit := {} if st == St.FLIGHT2 else _ray(from, to + bolt_dir * 0.6)
	if not hit.is_empty():
		bolt.global_position = hit.position - bolt_dir * 0.55
		_land_miss(hit.position)
		return
	bolt.global_position = to
	if _fly_dist > 70.0:
		_land_miss(to)


func _land_miss(at: Vector3) -> void:
	Engine.time_scale = 1.0
	bolt_flying = false
	bolt_stuck = true
	wire_sag = 0.8
	sfx.play3d("clang", at, randf_range(0.9, 1.05), 6.0)
	sfx.layer([["clang", 0.0, 0.8, -10.0], ["thud", 0.03, 0.8, -4.0], ["echo", 0.1, 1.2, -6.0]])
	shake = maxf(shake, 0.3)
	_hitstop(60)
	_go(St.MISSED)


func _missed(_delta: float) -> void:
	if _at(0.5):
		if _near_miss:
			_say_once("m1", "マスター", "……ふむ。風でも吹いたか？", 3.2)
		else:
			_say_once("m1", "マスター", "どこを狙っている？ 私はここだ。", 3.2)
		_nobles_laugh(true)
	if _at(3.6):
		_say_once("m2", "マスター", "さあ、拾ってこい。待っていてやる。", 3.2)
	if _at(4.0):
		_go(St.RETRIEVE)


func _retrieve(delta: float) -> void:
	view.pose = view.Pose.LOWERED
	view.show_gun = true
	_handgun(delta)
	if _at(3.0):
		_say_once("r1", "マスター", "退屈だな。……遊んでやれ。", 3.0)
		bats_on = true
	if _at(8.0):
		_say_once("r2", "マスター", "ほら、もっと速く巻け。", 3.0)
	if _at(14.0):
		_say_once("r3", "貴族", "くすくす……見て、あの必死な顔。", 3.0)
		_nobles_laugh()
	var winding: bool = inp.r and reload_pause <= 0.0
	cutin.showing = inp.r
	cutin.winding = 1.0 if winding else 0.0
	cutin.straining = false
	cutin.text = "了解、スイッチ入れるぞ！" if st_t < 6.0 else "急げよ……！"
	if winding:
		view.reel_speed = 14.0
		_ratchet_t -= delta
		if _ratchet_t <= 0.0:
			_ratchet_t = 0.085
			sfx.play("ratchet", randf_range(0.95, 1.05), -6.0)
		_drag_bolt_home(delta)
	else:
		view.reel_speed = 0.0
	hud.bar_value = 1.0 - clampf(_bolt_home_dist() / 22.0, 0.0, 1.0)
	hud.bar_label = "矢を回収中　あと %.1f m" % _bolt_home_dist()
	if _bolt_home_dist() < 1.2:
		bolt.visible = false
		bolt_stuck = false
		bolt_ground = false
		view.show_gun = false
		view.reel_speed = 0.0
		view.bolt_slide = 0.0
		cutin.showing = false
		sfx.play("clunk", 0.8)
		hud.bar_value = -1.0
		_go(St.SPAN)
		hud.say("", "（装填中は無防備だ）", 2.5)


func _bolt_home_dist() -> float:
	var p := bolt.global_position
	return Vector2(p.x - player.position.x, p.z - player.position.z).length()


func _ground_y(z: float) -> float:
	if z < world.DAIS_Z:
		return world.DAIS_H
	if z < world.DAIS_Z + 4.0:
		return lerpf(world.DAIS_H, 0.0, (z - world.DAIS_Z) / 4.0)
	return 0.0


func _drag_bolt_home(delta: float) -> void:
	var p := bolt.global_position
	if bolt_stuck and not bolt_ground:
		# 壁から引き抜けて落ちる
		bolt_ground = true
		sfx.play3d("clang", p, 0.7, 2.0)
		p.y = _ground_y(p.z) + 0.06
	var home := Vector3(player.position.x, 0, player.position.z + 0.5)
	var flat := Vector3(home.x - p.x, 0, home.z - p.z)
	var d := flat.length()
	if d > 0.01:
		var mv := flat / d * minf(RETRIEVE_SPEED * delta, d)
		p += mv
		p.y = _ground_y(p.z) + 0.06
		bolt.global_position = p
		bolt_dir = -mv.normalized()
		_face_bolt()
		wire_sag = maxf(wire_sag - delta * 0.3, 0.05)
		_creak_t -= delta
		if _creak_t <= 0.0:
			_creak_t = 0.3
			sfx.play3d("scrape", p, randf_range(0.8, 1.2), 0.0)


func _span(delta: float) -> void:
	view.pose = view.Pose.LOADING
	if inp.r and reload_pause <= 0.0:
		span += delta / SPAN_TIME
		view.strain = 1.0
		_creak_t -= delta
		if _creak_t <= 0.0:
			_creak_t = 0.25
			sfx.play("creak", 0.7 + span * 0.5, -4.0)
	else:
		view.strain = 0.0
	span = clampf(span, 0.0, 1.0)
	view.string_pull = span
	hud.bar_value = span
	hud.bar_label = "弦を引く（重い）"
	if _at(2.0):
		_say_once("s1", "マスター", "その細腕で、その弦が引けるのか？", 3.0)
	if _at(7.0):
		_say_once("s2", "マスター", "急げ急げ。お前の命は短いのだろう？", 3.0)
		_nobles_laugh()
	if span >= 1.0:
		view.strain = 0.0
		sfx.play("clunk", 1.2)
		hud.bar_value = -1.0
		_go(St.SEAT)


func _seat(delta: float) -> void:
	view.pose = view.Pose.LOADING
	if reload_pause > 0.0:
		pass
	elif seat > 0.0 or r_buf > 0.0 or inp.r:
		if seat == 0.0:
			r_buf = 0.0
			sfx.play("scrape", 1.4, -6.0)
		seat = minf(seat + delta / SEAT_TIME, 1.0)
	view.bolt_slide = seat
	hud.bar_value = seat
	hud.bar_label = "矢をつがえる"
	if seat >= 1.0:
		sfx.play("clunk", 0.9, 2.0)
		hud.bar_value = -1.0
		_go(St.CLIP)


func _clip(delta: float) -> void:
	view.pose = view.Pose.LOADING
	if reload_pause > 0.0:
		pass
	elif clip > 0.0 or r_buf > 0.0 or inp.r:
		if clip == 0.0:
			r_buf = 0.0
		clip = minf(clip + delta / CLIP_TIME, 1.0)
	view.wire_clip = clip
	hud.bar_value = clip
	hud.bar_label = "ワイヤーを留める"
	if clip >= 1.0:
		sfx.play("click", 0.8, 2.0)
		sfx.play("click", 1.1, 2.0)
		view.bolt_loaded = true
		hud.bar_value = -1.0
		stats.reload = _clock - _reload_start
		for b in bats:
			if is_instance_valid(b):
				b.scatter(cam.global_position)
		bats.clear()
		bats_on = false
		hud.say("マスター", "下がれ。……さあ、もう一度だ。今度は当ててみせよ。", 4.0)
		sfx.play3d("murmur", world.master.global_position + Vector3(0, 3, 0), 0.9, 4.0)
		_go(St.AIM2)


func _stick_master(at: Vector3) -> void:
	Engine.time_scale = 1.0
	bolt_flying = false
	bolt_on_master = true
	bolt.global_position = at - bolt_dir * 0.3
	var gt := bolt.global_transform
	bolt.get_parent().remove_child(bolt)
	chest_att.add_child(bolt)
	bolt.global_transform = gt
	# 刺さる音・骨に響く低音・広間の残響・悲鳴を少しずつずらして重ねる
	sfx.layer([["snap", 0.0, 0.6, -4.0], ["hit", 0.0, 0.9, 4.0], ["thud", 0.05, 0.6, 4.0], ["echo", 0.12, 0.8, 0.0], ["roar", 0.17, 0.8, -4.0]])
	hud.hitmark = 1.0
	hud.hitmark_big = true
	_hitstop(160)
	hud.hurt = 0.35
	shake = 0.4
	world.master.play("Hit_A", 0.05)
	world.throne_light.light_energy = 3.0
	_go(St.HITREACT)


func _hitreact(_delta: float) -> void:
	view.pose = view.Pose.HIP
	var m: Node3D = world.master
	if _at(0.3):
		hud.say("", "心臓の辺りを射抜いた！", 1.4)
	if _at(0.7):
		# 玉座から転げ落ちる
		m.set_loop("Hit_A", false)
		m.play("Hit_A", 0.1, 1.2)
		sfx.play3d("roar", m.global_position + Vector3(0, 3, 0), 0.7, 6.0)
		for w in world.wolves:
			sfx.play3d("growl", w.global_position + Vector3(0, 1.5, 0), randf_range(0.7, 0.9), 0.0)
	if st_t > 0.7 and st_t < 1.2:
		var k := (st_t - 0.7) / 0.5
		m.global_position = world.THRONE.lerp(FALL_EDGE, k) + Vector3(0, sin(k * PI) * 0.8, 0)
		lying = k
	if _at(1.2):
		sfx.play3d("thud", FALL_EDGE, 0.7, 6.0)
		writhe = 1.0
		lying = 1.0
		m.set_loop("Roar", true)
		m.play("Roar", 0.2, 1.3)
	if st_t > 1.2 and st_t < 1.9:
		# 階段を転がり落ちる
		var k := (st_t - 1.2) / 0.7
		var p := FALL_EDGE.lerp(FALL_TO, k)
		p.y = _ground_y(p.z) + absf(sin(k * PI * 3.0)) * 0.35
		m.global_position = p
		_tumble = k * TAU
	if _at(1.9):
		_tumble = 0.0
		# 床に落ちたマスターを照らす（暗くて見えないので）
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.45, 0.35)
		l.light_energy = 1.6
		l.omni_range = 7.0
		l.position = Vector3(0, 2.5, 1.5)
		m.add_child(l)
		_master_glow = l
		m.global_position = FALL_TO
		sfx.play3d("thud", m.global_position, 0.6, 8.0)
		shake = 0.45
	if _at(2.1):
		hud.say("マスター", "ぐ……ッ！？ がぁぁッ！", 1.6)
	if _at(3.0):
		_say_once("h1", "マスター", "……小賢しい……ッ！", 2.0)
	if st_t > 1.9:
		writhe = move_toward(writhe, 0.45, _dt * 0.4)
	if _at(4.2):
		world.throne_light.light_energy = 1.6
		hud.winch_on = true
		resist_t = 2.6
		winch_base_z = player.position.z
		_go(St.WINCH)


## 床でのたうち回る（体ごと左右に転がり、跳ねる）
func _writhe(delta: float) -> void:
	var md: Node3D = world.master.model
	var sc: float = md.scale.x
	_writhe_t += delta * (6.0 + writhe * 10.0)
	# うつ伏せに倒れた姿勢（頭を入口側＝こちらへ向けて引きずられる）
	var base := Vector3(PI * 0.5 * lying - _tumble, 0, 0)
	var lift := Vector3(0, 0.3 * sc * lying, 0)
	if writhe <= 0.0:
		md.rotation = md.rotation.lerp(base, clampf(delta * 6.0, 0, 1))
		md.position = md.position.lerp(lift, clampf(delta * 6.0, 0, 1))
		return
	md.rotation = base + Vector3(
		sin(_writhe_t * 0.7) * 0.25 * writhe,
		sin(_writhe_t) * 0.7 * writhe + sin(_writhe_t * 2.3) * 0.2 * writhe,
		sin(_writhe_t * 0.45) * 0.5 * writhe)
	md.position = lift + Vector3(sin(_writhe_t * 0.8) * 0.3 * writhe, absf(sin(_writhe_t * 1.7)) * 0.2 * writhe, 0)


func _master_path(m: float) -> Vector3:
	# 玉座 → 段のふち → 階段を下りる
	# 階段の下の床から、入口（日なた）へまっすぐ
	return FALL_TO + Vector3(0, 0, m)


func _winch(delta: float) -> void:
	view.pose = view.Pose.HIP
	var m: Node3D = world.master
	# 暴れる・落ち着くの繰り返し
	# 暴れる前には必ず前ぶれがある。1回目は練習（矢が抜けにくい）、2回目は本番、
	# 3回目は止まったふりをしてすぐもう一度暴れる
	resist_t -= delta
	resist_el += delta
	if resist_t <= 0.0:
		if resist:
			resist = false
			if feint:
				# 止まったふり
				resist_t = 0.25
			else:
				resist_t = randf_range(2.2, 3.2) - RESIST_WARN
				if thrash_n == 3:
					hud.say("", "（止まったふりをした……！ 前ぶれを見て巻け）", 2.2)
		elif not resist_warn:
			resist_warn = true
			resist_t = 0.35 if feint else RESIST_WARN
			sfx.play3d("growl", m.global_position + Vector3(0, 2, 0), 1.3, 6.0)
			sfx.play("strain", 1.4, 0.0)
		else:
			resist_warn = false
			resist = true
			resist_el = 0.0
			if feint:
				feint = false
				resist_t = 1.2
			else:
				thrash_n += 1
				feint = thrash_n == 3
				resist_t = 0.7 if feint else 1.5
			sfx.play3d("roar", m.global_position + Vector3(0, 2, 0), randf_range(0.75, 0.9), 4.0)
			shake = 0.25
	var pulling: bool = inp.r
	if pulling:
		tension = minf(tension + delta * 1.3, 1.0)
		view.reel_speed = 6.0 if not resist else 1.0
		_ratchet_t -= delta
		if _ratchet_t <= 0.0:
			_ratchet_t = 0.16 if not resist else 0.4
			sfx.play("ratchet", randf_range(0.8, 0.9), -3.0)
	else:
		tension = maxf(tension - delta * 1.6, 0.0)
		view.reel_speed = 0.0
	var moving := false
	if resist:
		if pulling and resist_el < RESIST_GRACE:
			pass   # 離すのがわずかに遅れても許す
		elif pulling:
			strain = minf(strain + delta * (0.35 if thrash_n <= 1 else 0.75), 1.0)
			pull = maxf(pull - delta * 0.35, 0.0)
			_creak_t -= delta
			if _creak_t <= 0.0:
				_creak_t = 0.35
				sfx.play("strain", randf_range(0.9, 1.2), -2.0)
				sfx.play("creak", 0.6, 0.0)
			if strain >= 1.0:
				# 本番なら抜ける。チュートリアルでは大きく押し戻されるだけ
				hud.say("", "矢が抜けかけた！ 暴れている間は離せ", 2.5)
				sfx.play("snap", 0.6, -2.0)
				pull = maxf(pull - 0.8, 0.0)
				strain = 0.55
				shake = 0.5
		else:
			pull = maxf(pull - delta * 0.12, 0.0)
	else:
		strain = maxf(strain - delta * 0.25, 0.0)
		if pulling and tension > 0.35:
			pull += delta * 0.42 * tension
			moving = true
			_creak_t -= delta
			if _creak_t <= 0.0:
				_creak_t = 0.45
				sfx.play("creak", 0.55, -6.0)
	m.global_position = _master_path(pull)
	# 暴れている間は激しくのたうち、引かれている間は小さく
	writhe = move_toward(writhe, 1.0 if resist else 0.05 if resist_warn else (0.5 if moving else 0.3), delta * (6.0 if resist_warn else 3.0))
	# 引きずり出すほど、こちらは入口へ後ずさる（画面が後ろへ下がる）
	player.position.z = lerpf(player.position.z, minf(winch_base_z + pull * 0.9, 6.0), clampf(delta * 2.0, 0, 1))
	cutin.showing = pulling or resist
	cutin.winding = tension if pulling else 0.0
	cutin.straining = resist or resist_warn
	cutin.text = "持っていかれる……！" if resist else ("モーターが唸ってる……！ 動け……！" if pulling else "")
	stats.pulled = maxf(stats.pulled, pull)
	view.strain = tension * (1.5 if resist else 0.6)
	wire_vib = 0.09 if resist_warn else tension * (0.05 if resist else 0.015)
	if pulling:
		shake = maxf(shake, 0.06 * tension)
	hud.tension = tension
	hud.strain = strain
	hud.resist = resist
	hud.resist_warn = resist_warn
	hud.sun_dist = maxf(world.SUN_Z - m.global_position.z, 0.0)
	if _at(3.0):
		_say_once("w1", "マスター", "ぐぅ……ッ、こんな、玩具で……！", 3.0)
		_nobles_laugh()
	if _at(9.0):
		_say_once("w2", "マスター", "……調子に……乗るな……ッ！", 3.0)
	if (st_t >= 16.0 and pull >= 2.0) or st_t >= 24.0:
		hud.winch_on = false
		view.reel_speed = 0.0
		cutin.showing = false
		_go(St.RISE)


## のたうっていたマスターが、何事もなかったように立ち上がる
func _rise(_delta: float) -> void:
	var m: Node3D = world.master
	view.pose = view.Pose.HIP
	if _at(0.05):
		writhe = 0.0
		m.set_loop("Unarmed_Idle", true)
		m.play("Unarmed_Idle", 0.4)
		sfx.play3d("laugh_low", m.global_position + Vector3(0, 2, 0), 0.8, 4.0)
		hud.say("マスター", "……ふ、ふふ。少しは本気で痛がってやったぞ。", 2.6)
		wire_vib = 0.03
	lying = maxf(lying - _dt / 1.4, 0.0)
	if _master_glow and lying <= 0.0:
		_master_glow.queue_free()
		_master_glow = null
	if _at(2.4):
		_go(St.BETRAY)


func _betray(delta: float) -> void:
	var m: Node3D = world.master
	if st_t < 3.9:
		view.pose = view.Pose.HIP
	view.strain = 0.0
	hud.prompt("")
	if _at(0.05):
		m.set_loop("Interact", false)
		m.play("Interact", 0.2, 0.8)
		hud.say("マスター", "――遅い。", 2.0)
		sfx.play3d("murmur", m.global_position + Vector3(0, 3, 0), 0.75, 6.0)
		wire_vib = 0.08
	if _at(1.1):
		# 矢を引き抜いて投げ捨てる
		var gt := bolt.global_transform
		chest_att.remove_child(bolt)
		add_child(bolt)
		bolt.global_transform = gt
		bolt_on_master = false
		bolt_dir = Vector3(1.0, 0.6, 0.3).normalized()
		sfx.play3d("stab", m.global_position + Vector3(0, 2.5, 0), 0.8, 6.0)
		sfx.play("snap", 0.7, 0.0)
		m.set_loop("Throw", false)
		m.play("Throw", 0.1)
		wire_vib = 0.0
		wire_sag = 1.5
		cutin.showing = true
		cutin.winding = 1.0
		cutin.straining = false
		cutin.text = "なっ……軽くなった！？"
	if _at(2.4):
		cutin.showing = false
	if st_t > 1.1 and st_t < 2.6:
		bolt.global_position += bolt_dir * 9.0 * delta + Vector3(0, -4.0 * (st_t - 1.1), 0) * delta
		bolt.rotate_x(delta * 14.0)
		if bolt.global_position.y < _ground_y(bolt.global_position.z) + 0.05:
			bolt.global_position.y = _ground_y(bolt.global_position.z) + 0.05
	if _at(2.3):
		_say_once("b1", "マスター", "遊びは終わりだ。", 1.8)
		sfx.play3d("clang", bolt.global_position, 0.8, 2.0)
	if _at(3.2):
		# 霧のようにコウモリになって消える
		sfx.play("whoosh", 0.8, 4.0)
		for i in 10:
			var b := _new_bat(m.global_position + Vector3(randf_range(-1, 1), randf_range(1.5, 3.5), randf_range(-1, 1)))
			b.scatter(m.global_position + Vector3(0, 2, 0) - (cam.global_position - m.global_position).normalized() * 2.0)
		m.visible = false
		bolt.visible = false
		wire.visible = false
	if st_t > 3.2 and st_t < 3.9:
		# 羽ばたきの風でランタンが消える
		lamp.light_energy = 0.9 * (1.0 - (st_t - 3.2) / 0.7) * (0.5 + 0.5 * randf())
	if _at(3.9):
		# 目の前に現れる
		var fwd := -player.global_transform.basis.z
		fwd.y = 0
		fwd = fwd.normalized()
		m.global_position = player.global_position + fwd * 2.3
		m.look_at(player.global_position, Vector3.UP)
		m.rotate_y(PI)
		m.visible = true
		lamp.light_energy = 0.0
		view.pose = view.Pose.LOWERED
		face_light = OmniLight3D.new()
		face_light.light_color = Color(1.0, 0.1, 0.08)
		face_light.light_energy = 1.2
		face_light.omni_range = 3.5
		add_child(face_light)
		face_light.global_position = m.global_position + (player.global_position - m.global_position).normalized() * 1.0 + Vector3(0, 1.2, 0)
		m.set_loop("Unarmed_Idle", true)
		m.play("Unarmed_Idle", 0.0)
		sfx.play("whoosh", 1.3, 6.0)
		sfx.play("beat", 0.9, 6.0)
		shake = 0.5
		hud.hurt = 0.5
	if st_t > 3.9:
		# 顔を見上げさせる
		var face: Vector3 = m.bone_global("head") + Vector3(0, 0.13 * m.model.scale.x, 0)
		var dir := (face - cam.global_position).normalized()
		var want_pitch := asin(clampf(dir.y, -1, 1))
		var want_yaw := atan2(-dir.x, -dir.z)
		yaw = lerp_angle(yaw, want_yaw, clampf(delta * 6.0, 0, 1))
		pitch = lerpf(pitch, want_pitch, clampf(delta * 6.0, 0, 1))
	if _at(4.4):
		hud.say("マスター", "陽の下へ、か。……百年早い。", 2.6)
		sfx.play("laugh_low", 0.9, 4.0)
	if _at(6.6):
		m.set_loop("1H_Melee_Attack_Stab", false)
		m.play("1H_Melee_Attack_Stab", 0.05, 1.2)
	if _at(7.0):
		sfx.play("stab", 1.0, 6.0)
		sfx.play("hit", 0.7, 4.0)
		hud.hurt = 1.0
		shake = 1.2
		hp = 0.0
		_go(St.DEATH)


func _death(delta: float) -> void:
	view.visible = false
	hud.show_cross = false
	var k := clampf(st_t / 1.4, 0.0, 1.0)
	pitch_node.position.y = lerpf(EYE, 0.25, k * k)
	cam.rotation.z = lerpf(0.0, 1.25, k)
	hud.dread = 1.0
	hud.hurt = maxf(hud.hurt, 0.6)
	if _at(1.4):
		sfx.play("thud", 0.6, 6.0)
	for t in [1.9, 3.2, 5.0]:
		if _at(t):
			sfx.play("beat", 0.7, 2.0 - t)
	if _at(2.0):
		_nobles_laugh(true)
	hud.fade = clampf((st_t - 2.0) / 3.5, 0.0, 1.0)
	if _at(5.2):
		hud.center("あなたは死んだ", 2.6)
	if _at(8.5):
		sfx.wind.volume_db = -24.0
		_go(St.PRIEST)


func _priest(_delta: float) -> void:
	hud.fade = 1.0
	var lines := [
		[1.0, "……まだだ。"],
		[4.0, "目を開けなさい、狩人よ。"],
		[7.4, "お前は一度死んだ。だが、主はまだお前を手放してはおられぬ。"],
		[11.6, "あの者を陽の下へ。――それができるのは、お前だけだ。"],
	]
	for l in lines:
		if _at(l[0]):
			hud.say("神父", l[1], 3.4 if l[0] < 11.0 else 4.2)
			sfx.play("drip", 0.6, -4.0)
	if _at(17.0):
		_finish()


# ------------------------------------------------------------ ハンドガンとコウモリ

func _handgun(delta: float) -> void:
	fire_buf = INPUT_BUFFER if inp.fire else maxf(fire_buf - delta, 0.0)
	if gun_reload > 0.0:
		gun_reload -= delta
		if gun_reload <= 0.0:
			gun_ammo = GUN_MAG
			sfx.play("click", 0.7)
			_update_status()
		return
	if fire_buf > 0.0:
		fire_buf = 0.0
		if gun_ammo <= 0:
			sfx.play("click", 1.3)
			return
		gun_ammo -= 1
		stats.gun += 1
		view.fire_gun()
		sfx.play("gun", randf_range(0.95, 1.05), -2.0)
		shake = maxf(shake, 0.12)
		recoil += 0.025
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var best: Node3D = null
		var best_d := 0.45
		for b in bats:
			if not is_instance_valid(b) or b.state == b.S.DEAD:
				continue
			var t: float = (b.global_position - from).dot(dir)
			if t < 0.0:
				continue
			var d: float = (from + dir * t).distance_to(b.global_position)
			if d < best_d:
				best_d = d
				best = b
		if best:
			best.shoot()
			stats.bats += 1
			sfx.play3d("squeak", best.global_position, 0.8, 4.0)
			sfx.layer([["snap", 0.0, 1.3, -6.0], ["hit", 0.02, 1.3, -2.0], ["flap", 0.09, 0.8, 0.0]])
			hud.hitmark = 1.0
			hud.hitmark_big = false
			_hitstop(50)
		else:
			var pts := _master_points()
			if _ray_closest(from, dir, pts).d < 0.6 and not _gun_master_said:
				_gun_master_said = true
				hud.say("マスター", "くすぐったいな。", 2.0)
		if gun_ammo <= 0:
			gun_reload = 1.6
		_update_status()


## コウモリは2匹だけ。全滅させるとしばらく来ない
func _bat_director() -> void:
	if not bats_on or st not in [St.RETRIEVE, St.SPAN, St.SEAT, St.CLIP]:
		return
	var alive := 0
	for b in bats:
		if is_instance_valid(b) and b.state != b.S.DEAD:
			alive += 1
	if alive > 0:
		return
	if bats.size() > 0:
		# いま全滅した
		bats.clear()
		bat_wipe = _clock
		hud.say("", "（コウモリを追い払った。しばらくは来ない）", 2.2)
		return
	if _clock - bat_wipe >= BAT_RESPAWN:
		_spawn_bats(BAT_COUNT)


func _new_bat(pos: Vector3) -> Node3D:
	var b: Node3D = BAT.new()
	add_child(b)
	b.global_position = pos
	b.target_fn = func(): return cam.global_position
	b.bit.connect(_on_bit)
	b.warned.connect(func(x): sfx.play3d("squeak", x.global_position, 1.5, 8.0))
	b.can_attack = _bat_may_attack
	return b


## 噛みに来るのは一度に1匹だけ。噛まれた直後もすぐには来ない
func _bat_may_attack() -> bool:
	if _clock - _last_bite < BITE_GAP:
		return false
	for b in bats:
		if is_instance_valid(b) and b.state in [b.S.WARN, b.S.BITE]:
			return false
	return true


## 画面の外から噛みに来るコウモリの向きを矢印で出す
func _update_threats() -> void:
	hud.threats.clear()
	if st not in [St.RETRIEVE, St.SPAN, St.SEAT, St.CLIP]:
		return
	for b in bats:
		if not is_instance_valid(b) or b.state not in [b.S.WARN, b.S.BITE]:
			continue
		if cam.is_position_in_frustum(b.global_position):
			continue
		var l: Vector3 = cam.to_local(b.global_position)
		hud.threats.append(atan2(l.x, -l.z))


func _spawn_bats(n: int) -> void:
	var m: Vector3 = world.master.global_position
	for i in n:
		var b := _new_bat(m + Vector3(randf_range(-1.5, 1.5), randf_range(2.5, 4.0), randf_range(0.5, 1.5)))
		b._wait = randf_range(2.0, 4.0) + i * 1.2
		bats.append(b)
	sfx.play3d("flap", m + Vector3(0, 3, 0), 1.0, 4.0)
	sfx.play3d("squeak", m + Vector3(0, 3, 0), 1.0, 2.0)


func _on_bit(b: Node3D) -> void:
	if st in [St.AIM2, St.FLIGHT2, St.HITREACT, St.WINCH, St.BETRAY, St.DEATH, St.PRIEST, St.END]:
		return
	stats.bites += 1
	_last_bite = _clock
	hp = maxf(hp - BITE_DAMAGE, 18.0)
	if st in [St.RETRIEVE, St.SPAN, St.SEAT, St.CLIP]:
		reload_pause = BITE_PAUSE
		hud.say("", "噛まれて手が止まった！", 1.4)
	hud.hurt = 1.0
	shake = maxf(shake, 0.35)
	yaw += randf_range(-0.05, 0.05)
	pitch += randf_range(-0.04, 0.04)
	sfx.play("bite", randf_range(0.9, 1.1), 2.0)
	sfx.play("squeak", randf_range(1.1, 1.3), -2.0)
	if bats.size() > 0 and randf() < 0.4:
		_nobles_laugh()


# ------------------------------------------------------------ 共通

func _nobles_laugh(cheer := false) -> void:
	var n: Node3D = world.nobles[randi() % world.nobles.size()]
	sfx.play3d("laugh", n.global_position + Vector3(0, 1.6, 0), randf_range(0.9, 1.15), 4.0)
	if cheer:
		for x in world.nobles:
			if randf() < 0.6:
				x.set_loop("Cheer", false)
				x.play("Cheer", 0.2)
				x.anim.queue("Idle")


func _master_points() -> Array:
	## マスターの当たり判定（[中心, 半径]）。0番は頭
	var a: Node3D = world.master
	var s: float = a.model.scale.x
	return [
		[a.bone_global("head") + Vector3(0, 0.13 * s, 0), 0.15 * s],
		[a.bone_global("chest") + Vector3(0, 0.1 * s, 0), 0.24 * s],
		[a.bone_global("hips") + Vector3(0, 0.05 * s, 0), 0.22 * s],
	]


func _ray_closest(from: Vector3, dir: Vector3, pts: Array) -> Dictionary:
	## 撃った線にいちばん近い体の点と、その距離（体の表面から）
	var best := {"d": 999.0, "p": pts[1][0]}
	for b in pts:
		var c: Vector3 = b[0]
		var t := maxf((c - from).dot(dir), 0.0)
		var on := from + dir * t
		var d := on.distance_to(c) - float(b[1])
		if d < best.d:
			best.d = d
			# 体の表面の、線にいちばん近い点
			var toward := (on - c)
			best.p = c + (toward.normalized() * float(b[1]) * 0.6 if toward.length() > 0.001 else Vector3.ZERO)
	return best


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	return get_world_3d().direct_space_state.intersect_ray(q)


func _move(delta: float) -> void:
	if st in [St.TITLE, St.WINCH, St.BETRAY, St.DEATH, St.PRIEST, St.END, St.SPAN, St.SEAT, St.CLIP]:
		view.bob = lerpf(view.bob, 0.0, delta * 5.0)
		return
	var mv: Vector2 = inp.move
	if mv.length() > 0.0:
		var spd := lerpf(2.0, 0.9, ads_v)
		var basis := Basis(Vector3.UP, yaw)
		var d := basis * Vector3(mv.x, 0, mv.y).normalized() * spd * delta
		player.position += d
		player.position.x = clampf(player.position.x, -4.0, 4.0)
		player.position.z = clampf(player.position.z, -3.0, 3.0)
		view.bob = sin(_clock * 8.0) * 0.012
	else:
		view.bob = lerpf(view.bob, 0.0, delta * 5.0)


func _camera(delta: float) -> void:
	var aiming: bool = inp.ads and st in [St.INTRO, St.AIM1, St.AIM2]
	ads_v = move_toward(ads_v, 1.0 if aiming else 0.0, delta * (3.2 if aiming else 5.0))
	view.ads = ads_v
	var fov := lerpf(FOV_HIP, FOV_ADS, ads_v)
	if st == St.FLIGHT2:
		fov = lerpf(cam.fov, 38.0, clampf(delta * 2.0, 0, 1))
	if debug_fov > 0.0:
		fov = debug_fov
	cam.fov = lerpf(cam.fov, fov, clampf(delta * 10.0, 0, 1))
	# 揺れ：ゆっくり大きく8の字。息を止めると小さく、止めすぎると震える
	sway_t += delta
	var second := st in [St.AIM2, St.FLIGHT2]
	var amp := lerpf(SWAY2_HIP, SWAY2_ADS, ads_v) if second else lerpf(SWAY_HIP, SWAY_ADS, ads_v)
	if holding_breath:
		amp *= 0.25 if second else 0.6
	elif breath_tired > 0.0:
		amp *= 1.5
	# 二発目：構え続けると揺れが静まり、時間がゆっくりになる（演出）
	if st == St.AIM2:
		if aiming and ads_v > 0.9:
			focus = minf(focus + delta / 1.2, 1.0)
		else:
			focus = maxf(focus - delta * 2.0, 0.0)
		amp *= lerpf(1.0, 0.04, focus)
		Engine.time_scale = lerpf(1.0, 0.4, focus)
	# 一発目：傷で腕が震え、ときどきガクッと落ちる
	jerk_t -= delta
	if jerk_t <= 0.0:
		jerk_t = randf_range(0.25, 0.7)
		jerk_to = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	jerk = jerk.lerp(jerk_to, clampf(delta * 6.0, 0, 1))
	if st in [St.AIM1, St.AIM2, St.INTRO]:
		var target := Vector2(
			sin(sway_t * 1.7) * 0.45 + sin(sway_t * 3.3 + 1.3) * 0.25,
			sin(sway_t * 2.1 + 0.4) * 0.45 + sin(sway_t * 0.9) * 0.25) * amp
		if not second:
			target += jerk * amp * 0.45
			target += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amp * 0.06
		if breath_tired > 0.0:
			target += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 0.004
		sway = sway.lerp(target, clampf(delta * 4.0, 0, 1))
		if aiming:
			pitch -= DROOP * delta
	else:
		sway = sway.lerp(Vector2.ZERO, clampf(delta * 3.0, 0, 1))
	recoil = move_toward(recoil, 0.0, delta * 0.35)
	shake = move_toward(shake, 0.0, delta * 1.6)
	var sh := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * shake * 0.03
	player.rotation.y = yaw + sway.x + sh.x
	pitch_node.rotation.x = pitch + sway.y + recoil + sh.y
	hud.ads = ads_v
	hud.crosshair = 1.0 + amp * 12.0
	hud.show_cross = not (st == St.BETRAY and st_t > 3.2) and st not in [St.DEATH, St.PRIEST, St.END, St.SPAN, St.SEAT, St.CLIP, St.TITLE]


func _heartbeat(delta: float) -> void:
	var bpm := 0.0
	if st in [St.AIM1, St.AIM2] and ads_v > 0.5:
		bpm = 96.0 if not holding_breath else 120.0
		if st == St.AIM2:
			bpm += 14.0
	elif st == St.FLIGHT2:
		bpm = 140.0 * Engine.time_scale / 0.22
	elif st == St.WINCH:
		bpm = 100.0 + 30.0 * tension
	elif st in [St.SPAN, St.SEAT, St.CLIP]:
		bpm = 110.0
	hud.dread = move_toward(hud.dread, clampf((bpm - 80.0) / 60.0, 0.0, 1.0), delta)
	if bpm <= 0.0:
		return
	beat_t -= delta
	if beat_t <= 0.0:
		beat_t = 60.0 / bpm
		sfx.play("beat", 1.0, -10.0 + (bpm - 90.0) * 0.08)


func _ambient(delta: float) -> void:
	_drip_t -= delta
	if _drip_t <= 0.0 and st != St.TITLE:
		_drip_t = randf_range(3.0, 7.0)
		var p := Vector3(randf_range(-9, 9), 6.0, randf_range(-25, 6))
		sfx.play3d("drip", p, randf_range(0.8, 1.3), -2.0)
	# たいまつのゆらぎ
	for t in world.torches:
		var l: OmniLight3D = t[0]
		t[2] += delta * 9.0
		l.light_energy = t[1] * (0.85 + 0.1 * sin(t[2]) + 0.05 * sin(t[2] * 2.7))
	if st == St.WINCH and resist:
		world.throne_light.light_energy = 1.6 + 1.5 * absf(sin(_clock * 12.0))


func _update_wire() -> void:
	wire_mesh.clear_surfaces()
	if st in [St.TITLE, St.DEATH, St.PRIEST, St.END]:
		return
	var a: Vector3 = view.muzzle_global()
	# 後ろ側：ボウガンのガイドから床を這って入口へ、外のジープのウィンチまで
	var guide: Vector3 = view.cb.global_transform * Vector3(0, -0.14, -0.28)
	wire_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	wire_mesh.surface_add_vertex(guide)
	wire_mesh.surface_add_vertex(Vector3(player.position.x, 0.03, player.position.z + 0.8))
	wire_mesh.surface_add_vertex(Vector3(0, 0.03, world.HALL_FRONT + 0.5))
	wire_mesh.surface_add_vertex(Vector3(0, 0.03, world.HALL_FRONT + 6.0))
	wire_mesh.surface_end()
	var show: bool = bolt.visible and st not in [St.SPAN, St.SEAT, St.CLIP, St.AIM1, St.AIM2, St.INTRO]
	if st == St.BETRAY and st_t > 3.2:
		show = false
	if not show:
		return
	var b: Vector3 = bolt.global_transform * Vector3(0, 0, 0.6)
	var segs := 24
	wire_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in segs + 1:
		var t := float(i) / segs
		var p := a.lerp(b, t)
		var sag := 4.0 * t * (1.0 - t) * wire_sag * a.distance_to(b) * 0.08
		p.y -= sag
		if p.y < _ground_y(p.z) + 0.02:
			p.y = _ground_y(p.z) + 0.02
		if wire_vib > 0.0:
			p += Vector3(0, sin(t * PI) * sin(_clock * 70.0 + t * 20.0) * wire_vib, 0)
		wire_mesh.surface_add_vertex(p)
	wire_mesh.surface_end()


func _update_status() -> void:
	if hud == null:
		return
	match st:
		St.INTRO, St.AIM1, St.AIM2, St.TITLE:
			hud.status_text = "ボウガン：装填済み（矢 1本）"
		St.FLIGHT1, St.FLIGHT2, St.MISSED:
			hud.status_text = "ボウガン：発射"
		St.RETRIEVE:
			hud.status_text = "ボウガン：ワイヤーで回収中"
		St.SPAN, St.SEAT, St.CLIP:
			hud.status_text = "ボウガン：手元で装填中（無防備）"
		St.HITREACT, St.WINCH:
			hud.status_text = "ボウガン：命中　ウィンチ接続"
		_:
			hud.status_text = ""
	hud.ammo_text = ("ハンドガン %d / %d" % [gun_ammo, GUN_MAG]) if st == St.RETRIEVE else ""
	if gun_reload > 0.0 and st == St.RETRIEVE:
		hud.ammo_text = "ハンドガン 再装填中…"
