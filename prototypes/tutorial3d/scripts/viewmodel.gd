extends Node3D
## 手元のボウガン（巨大で重い。鉄の大矢とウィンチ付き）とハンドガン。カメラの子に置く。

enum Pose { HIP, LOWERED, LOADING, DOWN }

var pose := Pose.HIP
var ads := 0.0           # 0=腰だめ 1=構え
var kick := 0.0          # 撃った反動
var gun_kick := 0.0
var string_pull := 1.0   # 1=弦が引かれている 0=戻っている
var bolt_loaded := true
var bolt_slide := 1.0    # 0=手元にない 1=レールに乗った
var wire_clip := 1.0     # ワイヤー留め具 0..1
var reel_speed := 0.0
var show_gun := false
var bob := 0.0
var strain := 0.0        # 巻き上げの力み（揺れ）

var cb: Node3D
var gun: Node3D
var _string: MeshInstance3D
var _bolt: Node3D
var _reel: Node3D
var _crank: Node3D
var _clip: MeshInstance3D
var _gun_slide: Node3D
var _flash: MeshInstance3D
var _flash_t := 0.0
var _t := 0.0

var wood: StandardMaterial3D
var iron: StandardMaterial3D
var dark: StandardMaterial3D


func _ready() -> void:
	wood = _mat(Color(0.28, 0.17, 0.1), 0.85)
	iron = _mat(Color(0.32, 0.33, 0.36), 0.45, 0.8)
	dark = _mat(Color(0.08, 0.08, 0.09), 0.6, 0.5)
	_build_crossbow()
	_build_gun()


func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


func _boxm(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _cyl(r: float, h: float, seg := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	return c


func _build_crossbow() -> void:
	cb = Node3D.new()
	add_child(cb)
	# 銃床（長く太い木）
	_part(cb, _boxm(0.12, 0.11, 0.95), wood, Vector3(0, -0.02, -0.1))
	_part(cb, _boxm(0.1, 0.2, 0.28), wood, Vector3(0, -0.1, 0.32), Vector3(0.25, 0, 0))
	# 鉄の補強
	_part(cb, _boxm(0.135, 0.03, 0.7), iron, Vector3(0, 0.045, -0.2))
	for z in [-0.45, -0.1, 0.15]:
		_part(cb, _boxm(0.14, 0.125, 0.03), iron, Vector3(0, -0.02, z))
	# 弓（鉄板の重いプロッド）
	for sx in [-1, 1]:
		var limb := _part(cb, _boxm(0.42, 0.05, 0.06), iron, Vector3(sx * 0.22, 0.03, -0.58), Vector3(0, sx * 0.32, 0))
		var tip := _part(cb, _boxm(0.04, 0.08, 0.05), dark, Vector3(sx * 0.42, 0.03, -0.5))
	_part(cb, _boxm(0.16, 0.12, 0.12), dark, Vector3(0, 0.02, -0.6))
	# 弦
	_string = _part(cb, _boxm(0.84, 0.012, 0.012), dark, Vector3(0, 0.07, -0.5))
	# 鉄の大矢
	_bolt = Node3D.new()
	cb.add_child(_bolt)
	_part(_bolt, _cyl(0.018, 0.85, 8), iron, Vector3(0, 0, 0), Vector3(PI * 0.5, 0, 0))
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.045
	head.height = 0.16
	head.radial_segments = 4
	_part(_bolt, head, iron, Vector3(0, 0, -0.5), Vector3(-PI * 0.5, 0, 0))
	for sx in [-1, 1]:
		_part(_bolt, _boxm(0.005, 0.05, 0.12), dark, Vector3(sx * 0.02, 0.02, 0.36))
	_bolt.position = Vector3(0, 0.085, -0.15)
	# ワイヤー留め具（矢尻のうしろ）
	_clip = _part(cb, _boxm(0.05, 0.05, 0.05), iron, Vector3(0, 0.09, 0.26))
	# ウィンチのリール（銃床の下）とクランク
	_reel = Node3D.new()
	cb.add_child(_reel)
	_reel.position = Vector3(0, -0.14, -0.28)
	_part(_reel, _cyl(0.075, 0.14, 12), iron, Vector3.ZERO, Vector3(0, 0, PI * 0.5))
	_part(_reel, _cyl(0.082, 0.1, 12), _mat(Color(0.55, 0.5, 0.45), 0.4, 0.9), Vector3.ZERO, Vector3(0, 0, PI * 0.5))
	for a in 4:
		_part(_reel, _boxm(0.16, 0.02, 0.02), dark, Vector3.ZERO, Vector3(a * PI * 0.25, 0, 0))
	_crank = Node3D.new()
	_reel.add_child(_crank)
	_crank.position = Vector3(0.1, 0, 0)
	_part(_crank, _boxm(0.02, 0.15, 0.02), iron, Vector3(0, -0.07, 0))
	_part(_crank, _cyl(0.018, 0.08, 6), wood, Vector3(0.04, -0.14, 0), Vector3(0, 0, PI * 0.5))
	# 照準（前の鉄の柱）
	_part(cb, _boxm(0.012, 0.05, 0.012), dark, Vector3(0, 0.1, -0.62))
	_part(cb, _boxm(0.05, 0.035, 0.01), dark, Vector3(0, 0.09, 0.2))


func _build_gun() -> void:
	gun = Node3D.new()
	add_child(gun)
	_part(gun, _boxm(0.045, 0.055, 0.22), dark, Vector3(0, 0, -0.05))
	_gun_slide = Node3D.new()
	gun.add_child(_gun_slide)
	_part(_gun_slide, _boxm(0.05, 0.035, 0.24), iron, Vector3(0, 0.04, -0.05))
	_part(gun, _boxm(0.04, 0.13, 0.06), wood, Vector3(0, -0.08, 0.04), Vector3(-0.25, 0, 0))
	_flash = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.06
	s.height = 0.12
	_flash.mesh = s
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1, 0.8, 0.4)
	fm.emission_enabled = true
	fm.emission = Color(1, 0.7, 0.3)
	fm.emission_energy_multiplier = 4.0
	_flash.material_override = fm
	_flash.position = Vector3(0, 0.03, -0.22)
	_flash.visible = false
	gun.add_child(_flash)
	gun.visible = false


func fire_gun() -> void:
	gun_kick = 1.0
	_flash_t = 0.05
	_flash.visible = true


## 矢を撃った瞬間：矢が消える、弦が戻る
func fire_bolt() -> void:
	kick = 1.0
	bolt_loaded = false
	bolt_slide = 0.0
	string_pull = 0.0
	wire_clip = 0.0


func muzzle_global() -> Vector3:
	return cb.global_transform * Vector3(0, 0.085, -0.65)


func _process(delta: float) -> void:
	_t += delta
	kick = move_toward(kick, 0.0, delta * 2.2)
	gun_kick = move_toward(gun_kick, 0.0, delta * 7.0)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false
	# ボウガンの置き場所
	var hip := Transform3D(Basis.from_euler(Vector3(0.02, 0.06, 0.03)), Vector3(0.26, -0.34, -0.62))
	var aim := Transform3D(Basis.IDENTITY, Vector3(0.0, -0.165, -0.5))
	var target: Transform3D
	match pose:
		Pose.HIP:
			target = hip.interpolate_with(aim, ads)
		Pose.LOWERED:
			target = Transform3D(Basis.from_euler(Vector3(-0.55, 0.5, 0.2)), Vector3(-0.12, -0.52, -0.5))
		Pose.LOADING:
			target = Transform3D(Basis.from_euler(Vector3(0.9, 0.15, -0.1)), Vector3(0.04, -0.42, -0.42))
		Pose.DOWN:
			target = Transform3D(Basis.from_euler(Vector3(-1.2, 0.3, 0.6)), Vector3(0.1, -1.3, -0.4))
	var wob := sin(_t * 1.3) * 0.004 + bob
	target.origin += Vector3(0, wob, 0)
	# 反動：大きく跳ね上がって、ゆっくり戻る
	var k := kick * kick
	target.origin += Vector3(0, 0.03 * k, 0.16 * k)
	target.basis = target.basis * Basis.from_euler(Vector3(0.35 * k, 0, 0.05 * k))
	if strain > 0.0:
		target.origin += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.006 * strain
	cb.transform = cb.transform.interpolate_with(target, clampf(delta * 9.0, 0.0, 1.0))
	# 弦と矢
	_string.position.z = lerpf(-0.5, 0.2, string_pull)
	_string.scale.x = lerpf(1.0, 0.72, string_pull)
	_bolt.visible = bolt_slide > 0.01
	_bolt.position = Vector3(0, 0.085, lerpf(0.55, -0.15, bolt_slide))
	_clip.position.y = lerpf(0.06, 0.09, wire_clip)
	_reel.rotation.x += reel_speed * delta
	# ハンドガン
	gun.visible = show_gun
	if show_gun:
		var gt := Transform3D(Basis.from_euler(Vector3(0.12 * gun_kick * 3.0, 0, 0)), Vector3(0.24, -0.22 + 0.02 * gun_kick, -0.42 + 0.06 * gun_kick))
		gun.transform = gun.transform.interpolate_with(gt, clampf(delta * 18.0, 0.0, 1.0))
		_gun_slide.position.z = 0.05 * gun_kick
