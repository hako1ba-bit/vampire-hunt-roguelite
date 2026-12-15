extends Control
## 漫画のコマのように画面の端へ差し込む「ダンジョンの外」のカット。
## 外のジープに残った仲間が、電動ウィンチのケーブル付きリモコンのボタンを押して巻いている。

const ACTOR := preload("res://scripts/actor.gd")
const W := 400
const H := 250

var showing := false
var winding := 0.0      # 0..1 巻いている強さ
var straining := false  # マスターが暴れていて持っていかれそう
var text := ""          # コマの中の書き文字

var _vp: SubViewport
var _tex: TextureRect
var _drum: Node3D
var _mate: Node3D
var _jeep: Node3D
var _cam: Camera3D
var _slide := 0.0
var _t := 0.0
var _mate_anim := ""
var _remote: Node3D
var _btn: MeshInstance3D
var _cable_mesh: ImmediateMesh


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W + 24, H + 24)
	_vp = SubViewport.new()
	_vp.size = Vector2i(W, H)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_build_outside()
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.position = Vector2(12, 12)
	_tex.size = Vector2(W, H)
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)
	pivot_offset = size * 0.5
	rotation = -0.035
	modulate.a = 0.0


func _mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, size3: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size3
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


func _build_outside() -> void:
	var root := Node3D.new()
	_vp.add_child(root)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.78, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.9)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.9, 0.6, 0)
	root.add_child(sun)
	_box(root, Vector3(60, 0.2, 60), Vector3(0, -0.1, 0), _mat(Color(0.55, 0.48, 0.36)))
	# 城の入口（暗い穴）
	_box(root, Vector3(14, 8, 2), Vector3(0, 4, -9), _mat(Color(0.35, 0.33, 0.36)))
	_box(root, Vector3(3.2, 4, 0.3), Vector3(0, 2, -7.95), _mat(Color(0.02, 0.02, 0.03)))
	# ジープ
	_jeep = Node3D.new()
	root.add_child(_jeep)
	var olive := _mat(Color(0.32, 0.36, 0.2))
	var dark := _mat(Color(0.08, 0.08, 0.08), 0.9)
	var steel := _mat(Color(0.5, 0.5, 0.52), 0.4, 0.8)
	_box(_jeep, Vector3(1.8, 0.7, 3.6), Vector3(0, 0.85, 0), olive)
	_box(_jeep, Vector3(1.7, 0.35, 1.3), Vector3(0, 1.35, -1.1), olive)
	_box(_jeep, Vector3(1.7, 0.6, 0.08), Vector3(0, 1.55, -0.3), _mat(Color(0.6, 0.75, 0.85, 1.0), 0.1))
	_box(_jeep, Vector3(1.9, 0.18, 0.25), Vector3(0, 0.5, -1.85), dark)
	for x in [-0.95, 0.95]:
		for z in [-1.2, 1.2]:
			var w := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.42
			c.bottom_radius = 0.42
			c.height = 0.3
			w.mesh = c
			w.material_override = dark
			w.position = Vector3(x, 0.42, z)
			w.rotation.z = PI * 0.5
			_jeep.add_child(w)
	# 前のバンパーのウィンチ
	_drum = Node3D.new()
	_drum.position = Vector3(0, 0.62, -2.0)
	_jeep.add_child(_drum)
	var d := MeshInstance3D.new()
	var dc := CylinderMesh.new()
	dc.top_radius = 0.2
	dc.bottom_radius = 0.2
	dc.height = 0.7
	d.mesh = dc
	d.material_override = steel
	d.rotation.z = PI * 0.5
	_drum.add_child(d)
	for a in 3:
		var r := _box(_drum, Vector3(0.74, 0.05, 0.05), Vector3.ZERO, dark)
		r.rotation.x = a * PI / 3.0
	# ワイヤー（ウィンチから城の入口へ）
	var wire := _box(root, Vector3(0.03, 0.03, 1), Vector3.ZERO, _mat(Color(0.85, 0.85, 0.9), 0.3, 0.8))
	var a := Vector3(0, 0.62, -2.0) + Vector3(0, 0, 4)
	var b := Vector3(0, 0.3, -8.0)
	wire.position = (a + b) * 0.5
	wire.scale.z = a.distance_to(b)
	_jeep.position = Vector3(0, 0, 4)
	# 仲間（ジープ番に残った一人）
	_mate = ACTOR.new()
	root.add_child(_mate)
	_mate.setup("Knight", Color(0.9, 0.85, 0.8), [], 1.0)
	_mate.position = Vector3(1.05, 0, 1.75)
	_mate.rotation.y = 2.2
	_mate.set_loop("Idle", true)
	_mate.play("Idle")
	_mate_anim = "Idle"
	# 右手にケーブル付きのリモコン（重機によくある押しボタン式）
	var hand := BoneAttachment3D.new()
	hand.bone_name = "handslot.r"
	_mate.skel.add_child(hand)
	_remote = Node3D.new()
	_remote.scale = Vector3.ONE * 1.6
	hand.add_child(_remote)
	_box(_remote, Vector3(0.16, 0.32, 0.1), Vector3(0, 0.05, 0), _mat(Color(0.95, 0.75, 0.1), 0.6))
	_btn = _box(_remote, Vector3(0.07, 0.07, 0.04), Vector3(0, 0.12, 0.06), _mat(Color(0.1, 0.6, 0.15), 0.5))
	_box(_remote, Vector3(0.07, 0.07, 0.04), Vector3(0, 0.0, 0.06), _mat(Color(0.75, 0.1, 0.1), 0.5))
	_cable_mesh = ImmediateMesh.new()
	var cable := MeshInstance3D.new()
	cable.mesh = _cable_mesh
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0.05, 0.05, 0.05)
	cable.material_override = cm
	root.add_child(cable)
	_cam = Camera3D.new()
	_cam.fov = 48
	root.add_child(_cam)
	_cam.position = Vector3(4.0, 1.7, -1.6)
	_cam.look_at(Vector3(0.2, 0.8, 2.0))


func _process(delta: float) -> void:
	_t += delta
	_slide = move_toward(_slide, 1.0 if showing else 0.0, delta * 5.0)
	modulate.a = _slide
	visible = _slide > 0.01
	_tex.position.x = 12 + (1.0 - _slide) * 60.0
	if _overlay:
		_overlay.position.x = _tex.position.x
	if not visible:
		return
	_drum.rotate_x(-winding * delta * 9.0)
	# ボタンを押している間は緑のボタンが沈む
	_btn.position.z = 0.04 if winding > 0.05 else 0.06
	var want := "Idle"
	if straining:
		want = "Block_Hit" if winding > 0.05 else "Blocking"
	# リモコンからウィンチまでのケーブル（たるませる）
	_cable_mesh.clear_surfaces()
	var a: Vector3 = _remote.global_position
	var b: Vector3 = _drum.global_position + Vector3(0.4, 0, 0)
	_cable_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 13:
		var t := i / 12.0
		var p := a.lerp(b, t)
		p.y -= sin(t * PI) * 0.45
		p.y = maxf(p.y, 0.02)
		_cable_mesh.surface_add_vertex(p)
	_cable_mesh.surface_end()
	if want != _mate_anim:
		_mate.set_loop(want, true)
		_mate.play(want, 0.15)
		_mate_anim = want
	# 持っていかれそうなときはジープごと揺れる
	_jeep.position.x = sin(_t * 40.0) * 0.03 if straining else 0.0
	_cam.h_offset = randf_range(-1, 1) * (0.04 if straining else 0.01 * winding)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2(12 + (1.0 - _slide) * 60.0, 12), Vector2(W, H))
	# 白いふちと黒い枠線（コマ）
	draw_rect(r.grow(10), Color(1, 1, 1))
	draw_rect(r.grow(2), Color(0, 0, 0))


## 画像の上に重ねる集中線と書き文字（TextureRect より手前に描くため子ノードで）
class Overlay extends Control:
	var host: Control
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var c := r.size * 0.5
		var f := get_theme_default_font()
		var w: float = host.winding
		if w > 0.05 or host.straining:
			var n := 26
			for i in n:
				var a: float = TAU * i / n + host._t * 0.3
				var d := Vector2(cos(a), sin(a))
				var inner := c + d * (r.size.y * (0.42 + 0.08 * sin(float(host._t) * 17.0 + i)))
				var outer := c + d * r.size.length()
				draw_line(inner, outer, Color(0, 0, 0, 0.35), 2.0)
		if host.text != "":
			var pos := Vector2(18, r.size.y - 22)
			draw_string_outline(f, pos, host.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, Color(1, 1, 1))
			draw_string(f, pos, host.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.05, 0.05, 0.05))
		var sfx_txt := ""
		if host.straining:
			sfx_txt = "ギギギッ"
		elif w > 0.05:
			sfx_txt = "ウィィィン"
		if sfx_txt != "":
			var p := Vector2(r.size.x - 175, 44.0 + sin(float(host._t) * 20.0) * 2.0)
			draw_string_outline(f, p, sfx_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(1, 1, 1))
			draw_string(f, p, sfx_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.7, 0.05, 0.05))
	func _process(_d: float) -> void:
		queue_redraw()


var _overlay: Control


func _enter_tree() -> void:
	if _overlay == null:
		_overlay = Overlay.new()
		_overlay.host = self
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.clip_contents = true
		_overlay.size = Vector2(W, H)
		_overlay.position = Vector2(12, 12)
		call_deferred("add_child", _overlay)
