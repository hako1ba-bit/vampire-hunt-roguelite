extends Node3D
## 玉座の間を組み立てる。床・壁・柱は KayKit Dungeon Remastered（CC0）。
## プレイヤーは z=0 に立ち、-Z の奥に玉座。背後（+Z）の入口から日が差している。

const ACTOR := preload("res://scripts/actor.gd")

const HALL_X := 10.0
const HALL_BACK := -30.0
const HALL_FRONT := 10.0
const DAIS_Z := -16.0      # 段の手前のふち
const DAIS_H := 3.0
const THRONE := Vector3(0, DAIS_H, -20.5)
const MASTER_SCALE := 2.3   # 自作マスター（身長約2m）を約4.6mに
const SUN_Z := 6.5         # ここから先が日なた

var master: Node3D
var nobles: Array = []
var wolves: Array = []
var torches: Array = []   # [OmniLight3D, base_energy, phase]
var throne_light: OmniLight3D
var sun_light: SpotLight3D

var _stone: StandardMaterial3D


func build() -> void:
	_stone = StandardMaterial3D.new()
	_stone.albedo_color = Color(0.22, 0.2, 0.24)
	_stone.roughness = 0.95
	_env()
	_floor_and_walls()
	_dais()
	_props()
	_sun()
	_actors()
	_colliders()


func _piece(name: String, pos: Vector3, rot_y := 0.0, scl := Vector3.ONE) -> Node3D:
	var n: Node3D = load("res://assets/dungeon/%s.glb" % name).instantiate()
	add_child(n)
	n.position = pos
	n.rotation.y = rot_y
	n.scale = scl
	return n


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	add_child(m)
	return m


func _env() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.01, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.32, 0.34, 0.5)
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.1
	e.fog_enabled = true
	e.fog_light_color = Color(0.05, 0.05, 0.08)
	e.fog_density = 0.035
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_bloom = 0.08
	we.environment = e
	add_child(we)


func _floor_and_walls() -> void:
	var x := -HALL_X + 2.0
	while x < HALL_X:
		var z := HALL_FRONT - 2.0
		while z > HALL_BACK:
			var kind := "floor_tile_large_rocks" if (int(x * 7 + z * 3) % 5 == 0) else "floor_tile_large"
			_piece(kind, Vector3(x, 0, z), PI * 0.5 * (int(abs(x + z)) % 4))
			z -= 4.0
		x += 4.0
	# 両側の壁（2段重ね、上段に窓）
	var z2 := HALL_FRONT - 2.0
	while z2 > HALL_BACK:
		for side in [-1, 1]:
			var lower := "wall_cracked" if int(z2) % 12 == 0 else "wall"
			_piece(lower, Vector3(side * HALL_X, 0, z2), PI * 0.5)
			_piece("wall_archedwindow_open" if int(abs(z2)) % 8 == 2 else "wall", Vector3(side * HALL_X, 4, z2), PI * 0.5)
		z2 -= 4.0
	# 奥の壁
	for xx in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		_piece("wall", Vector3(xx, 0, HALL_BACK), 0)
		_piece("wall", Vector3(xx, 4, HALL_BACK), 0)
	# 手前（入口）の壁：中央だけ開いている
	for xx in [-8.0, -4.0, 4.0, 8.0]:
		_piece("wall", Vector3(xx, 0, HALL_FRONT), 0)
		_piece("wall", Vector3(xx, 4, HALL_FRONT), 0)
	_piece("wall_broken", Vector3(0, 4, HALL_FRONT), 0)
	# 天井（暗い板）
	var ceil := StandardMaterial3D.new()
	ceil.albedo_color = Color(0.05, 0.05, 0.07)
	_box(Vector3(HALL_X * 2, 0.4, HALL_FRONT - HALL_BACK), Vector3(0, 8.2, (HALL_FRONT + HALL_BACK) * 0.5), ceil)
	# 柱の列
	var pz := 2.0
	while pz > DAIS_Z:
		for side in [-1, 1]:
			_piece("pillar_decorated" if int(abs(pz)) % 12 == 2 else "pillar", Vector3(side * 6.0, 0, pz), 0)
			_piece("pillar", Vector3(side * 6.0, 4, pz), 0)
		pz -= 6.0


func _dais() -> void:
	# 玉座の段（石の台）と、正面の階段
	var depth := DAIS_Z - HALL_BACK
	_box(Vector3(HALL_X * 2, DAIS_H, depth), Vector3(0, DAIS_H * 0.5, DAIS_Z - depth * 0.5), _stone)
	var top := StandardMaterial3D.new()
	top.albedo_color = Color(0.3, 0.08, 0.1)
	_box(Vector3(3.0, 0.04, depth - 1.0), Vector3(0, DAIS_H + 0.02, DAIS_Z - depth * 0.5 + 0.5), top)
	# 階段：踏み板を1段ずつ
	var steps := 10
	for i in steps:
		var h := DAIS_H * float(i + 1) / steps
		var d := 4.0 * float(steps - i) / steps
		_box(Vector3(8.0, DAIS_H / steps, 0.4), Vector3(0, h - DAIS_H / steps * 0.5, DAIS_Z + 0.2 + 0.4 * (steps - 1 - i)), _stone)
		var carpet := _box(Vector3(3.0, 0.03, 0.4), Vector3(0, h + 0.015, DAIS_Z + 0.2 + 0.4 * (steps - 1 - i)), top)
	# 玉座
	# 自作の玉座（マスターと同じ原点・同じ縮尺で作ってある）
	var throne: Node3D = load("res://assets/master/Throne.glb").instantiate()
	throne.scale = Vector3.ONE * MASTER_SCALE
	throne.position = THRONE
	add_child(throne)


func _props() -> void:
	# 壁のたいまつ
	var tz := 0.0
	while tz > HALL_BACK + 2:
		for side in [-1, 1]:
			var t := _piece("torch_mounted", Vector3(side * (HALL_X - 0.5), 2.6, tz), -side * PI * 0.5)
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.55, 0.25)
			l.omni_range = 7.0
			l.light_energy = 1.6
			l.position = Vector3(side * (HALL_X - 1.2), 3.2, tz)
			add_child(l)
			torches.append([l, 1.6, randf() * 10.0])
		tz -= 10.0
	# 垂れ幕
	for xx in [-5.0, 5.0]:
		_piece("banner_patternA_red", Vector3(xx, 3.4, HALL_BACK + 0.6), 0, Vector3(1.4, 1.4, 1.4))
	for zz in [-4.0, -16.0]:
		for side in [-1, 1]:
			_piece("banner_thin_red", Vector3(side * (HALL_X - 0.6), 3.2, zz), -side * PI * 0.5, Vector3(1.2, 1.2, 1.2))
	# 玉座の左右のろうそく
	for side in [-1, 1]:
		_piece("candle_triple", THRONE + Vector3(side * 2.2, 0, 0.6), 0, Vector3(1.5, 1.5, 1.5))
	throne_light = OmniLight3D.new()
	throne_light.light_color = Color(1.0, 0.25, 0.2)
	throne_light.omni_range = 9.0
	throne_light.light_energy = 1.6
	throne_light.position = THRONE + Vector3(0, 2.2, 2.4)
	add_child(throne_light)
	# 玉座を上から照らす冷たい光（遠くからでもマスターの姿が見える）
	var top := SpotLight3D.new()
	top.light_color = Color(0.7, 0.75, 1.0)
	top.light_energy = 4.0
	top.spot_range = 9.0
	top.spot_angle = 22.0
	top.position = THRONE + Vector3(0, 7.5, 2.5)
	add_child(top)
	top.look_at(THRONE + Vector3(0, 1.5, 0))
	# がれき
	_piece("rubble_large", Vector3(-7.5, 0, 5.0), 0.4)
	_piece("rubble_half", Vector3(7.0, 0, -6.0), 1.2)


func _sun() -> void:
	# 背後の入口から差しこむ日の光（地上への出口）
	sun_light = SpotLight3D.new()
	sun_light.light_color = Color(1.0, 0.8, 0.5)
	sun_light.light_energy = 9.0
	sun_light.spot_range = 22.0
	sun_light.spot_angle = 24.0
	sun_light.position = Vector3(0, 9.0, HALL_FRONT + 4.0)
	add_child(sun_light)
	sun_light.look_at(Vector3(0, 0, SUN_Z - 1.0))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.85, 0.55)
	_box(Vector3(4.0, 8.0, 0.2), Vector3(0, 4.0, HALL_FRONT + 1.5), glow)
	# 光の帯（半透明）
	var beam := StandardMaterial3D.new()
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam.albedo_color = Color(1.0, 0.75, 0.4, 0.07)
	beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	var b := _box(Vector3(3.6, 0.05, HALL_FRONT - SUN_Z + 1.0), Vector3(0, 0.03, (HALL_FRONT + SUN_Z) * 0.5), beam)
	b.material_override.albedo_color.a = 0.25
	var shaft := _box(Vector3(3.4, 7.0, 3.5), Vector3(0, 3.6, HALL_FRONT - 1.0), beam)
	shaft.rotation.x = -0.35


func _actors() -> void:
	# マスター：玉座に座ってこちらを見下ろす
	master = ACTOR.new()
	add_child(master)
	master.setup_file("res://assets/master/MasterVampire.glb", Color(1, 1, 1), MASTER_SCALE)
	master.position = THRONE
	# 手下の貴族（仮面の見物人）
	var spots := [
		[Vector3(-3.4, DAIS_H, -19.0), 0.4], [Vector3(3.4, DAIS_H, -19.0), -0.4],
		[Vector3(-8.0, 0, -12.0), 0.9], [Vector3(8.0, 0, -10.0), -0.9],
		[Vector3(-8.2, 0, -5.0), 1.3], [Vector3(8.4, 0, -3.0), -1.4],
	]
	var i := 0
	for s in spots:
		var n: Node3D = ACTOR.new()
		add_child(n)
		var file: String = "Rogue_Hooded" if i % 2 == 0 else "Rogue"
		n.setup(file, Color(0.42, 0.3, 0.5) if i % 2 == 0 else Color(0.5, 0.42, 0.38), ["Rogue_Cape"], 1.0)
		n.position = s[0]
		n.rotation.y = s[1]
		_eyes(n, Color(0.9, 0.2, 0.3), 1.4)
		n.play("Idle")
		n.set_loop("Idle", true)
		n.anim.seek(randf() * 2.0)
		nobles.append(n)
		i += 1
	# 狼男：低く構えているが、手は出さない
	for w in [[Vector3(-3.4, 0, -11.5), 0.25], [Vector3(3.6, 0, -10.5), -0.3], [Vector3(-4.6, 0, -5.0), 0.6], [Vector3(4.8, 0, -6.0), -0.7]]:
		var n: Node3D = ACTOR.new()
		add_child(n)
		n.setup("Barbarian", Color(0.38, 0.32, 0.3), [], 1.25)
		n.position = w[0]
		n.rotation.y = w[1]
		_wolf_head(n)
		n.set_loop("2H_Melee_Idle", true)
		n.play("2H_Melee_Idle")
		n.anim.seek(randf())
		wolves.append(n)


func _eyes(a: Node3D, c: Color, energy: float) -> void:
	var h: Node3D = a.head()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = energy
	for sx in [-1, 1]:
		var e := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.06
		s.height = 0.08
		e.mesh = s
		e.material_override = mat
		e.position = Vector3(sx * 0.17, 0.48, 0.47)
		h.add_child(e)


func _wolf_head(a: Node3D) -> void:
	var h: Node3D = a.head()
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.2, 0.16, 0.14)
	fur.roughness = 1.0
	# 鼻先
	var snout := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.42, 0.36, 0.55)
	snout.mesh = pm
	snout.material_override = fur
	snout.position = Vector3(0, 0.32, 0.6)
	snout.rotation.x = PI * 0.5
	h.add_child(snout)
	var nose := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(0.14, 0.1, 0.1)
	nose.mesh = nb
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.02, 0.02, 0.02)
	nose.material_override = black
	nose.position = Vector3(0, 0.36, 0.88)
	h.add_child(nose)
	# 耳
	for sx in [-1, 1]:
		var ear := MeshInstance3D.new()
		var em := PrismMesh.new()
		em.size = Vector3(0.3, 0.45, 0.12)
		ear.mesh = em
		ear.material_override = fur
		ear.position = Vector3(sx * 0.32, 1.05, 0.0)
		ear.rotation.z = -sx * 0.25
		h.add_child(ear)
	_eyes(a, Color(1.0, 0.8, 0.1), 2.5)


## 矢が刺さる面（見た目とは別の当たり判定）
func _col_box(size: Vector3, pos: Vector3, rot_x := 0.0) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	body.position = pos
	body.rotation.x = rot_x
	add_child(body)


func _colliders() -> void:
	var len := HALL_FRONT - HALL_BACK
	var mid := (HALL_FRONT + HALL_BACK) * 0.5
	_col_box(Vector3(HALL_X * 2, 1, len), Vector3(0, -0.5, mid))
	_col_box(Vector3(HALL_X * 2, 1, len), Vector3(0, 8.5, mid))
	for side in [-1, 1]:
		_col_box(Vector3(1, 9, len), Vector3(side * (HALL_X + 0.0), 4, mid))
	_col_box(Vector3(HALL_X * 2, 9, 1), Vector3(0, 4, HALL_BACK))
	var depth := DAIS_Z - HALL_BACK
	_col_box(Vector3(HALL_X * 2, DAIS_H, depth), Vector3(0, DAIS_H * 0.5, DAIS_Z - depth * 0.5))
	# 階段は斜めの板で近似
	var run := 4.0
	var slope := sqrt(run * run + DAIS_H * DAIS_H)
	_col_box(Vector3(8, 0.4, slope), Vector3(0, DAIS_H * 0.5 - 0.2, DAIS_Z + run * 0.5), atan2(DAIS_H, run))
	_col_box(Vector3(1.4, 2.8, 0.3) * MASTER_SCALE, THRONE + Vector3(0, 1.4, -0.45) * MASTER_SCALE)
	var pz := 2.0
	while pz > DAIS_Z:
		for side in [-1, 1]:
			_col_box(Vector3(1.3, 8, 1.3), Vector3(side * 6.0, 4, pz))
		pz -= 6.0
