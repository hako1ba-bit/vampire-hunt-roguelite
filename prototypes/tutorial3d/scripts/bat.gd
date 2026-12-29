extends Node3D
## マスターの手下のコウモリ。顔のまわりを飛び回り、ときどき噛みついて離れる。

signal bit(bat)
signal warned(bat)

enum S { APPROACH, WARN, BITE, FLEE, DEAD, SCATTER }

var state := S.APPROACH
var vel := Vector3.ZERO
var target_fn: Callable      # プレイヤーの顔の位置を返す
var can_attack: Callable     # 今噛みに行ってよいか（同時に来るのは1匹だけ）
var hp := 1
const WARN_TIME := 0.65     # 噛む前に止まって鳴く（この間に撃ち落とせる）
var _warn := 0.0
var _eyes: Array[Node3D] = []
var _t := 0.0
var _wait := 0.0
var _orbit := randf() * TAU
var _wings: Array[Node3D] = []
var _flee_to := Vector3.ZERO
var speed := 7.0
var bite_every := 3.0
var alive_time := 0.0


func _ready() -> void:
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.06, 0.04, 0.05)
	black.roughness = 1.0
	var body := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.26
	body.mesh = s
	body.material_override = black
	body.scale = Vector3(1, 0.9, 1.3)
	add_child(body)
	for sx in [-1, 1]:
		var pivot := Node3D.new()
		pivot.position = Vector3(sx * 0.08, 0.02, 0)
		add_child(pivot)
		var w := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.42, 0.24, 0.01)
		w.mesh = pm
		w.material_override = black
		w.position = Vector3(sx * 0.21, 0, 0)
		w.rotation = Vector3(PI * 0.5, 0, sx * PI * 0.5)
		pivot.add_child(w)
		_wings.append(pivot)
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(1, 0.1, 0.1)
	for sx in [-1, 1]:
		var e := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.02
		es.height = 0.04
		e.mesh = es
		e.material_override = eye
		e.position = Vector3(sx * 0.05, 0.04, -0.13)
		add_child(e)
		_eyes.append(e)
	_wait = randf_range(1.5, 3.0)


func shoot() -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	vel = Vector3(randf_range(-1, 1), 1.5, randf_range(-1, 1))


func scatter(from: Vector3) -> void:
	if state == S.DEAD:
		return
	state = S.SCATTER
	vel = (global_position - from).normalized() * 9.0 + Vector3(0, 4, 0)


func _process(delta: float) -> void:
	_t += delta
	alive_time += delta
	var flap := sin(_t * (60.0 if state == S.WARN else 32.0)) * 0.9
	for e in _eyes:
		e.scale = Vector3.ONE * (2.0 if state in [S.WARN, S.BITE] else 1.0)
	if state == S.DEAD:
		flap = 0.3
	for i in _wings.size():
		_wings[i].rotation.z = flap * (1 if i == 0 else -1)
	var face: Vector3 = target_fn.call()
	match state:
		S.APPROACH:
			_orbit += delta * 1.8
			var r := 1.6 + sin(_t * 0.7) * 0.4
			var goal := face + Vector3(cos(_orbit) * r, 0.3 + sin(_t * 2.3) * 0.4, sin(_orbit) * r * 0.6 - 0.8)
			_steer(goal, delta, speed)
			_wait -= delta
			if _wait <= 0.0 and (not can_attack.is_valid() or can_attack.call()):
				state = S.WARN
				_warn = WARN_TIME
				warned.emit(self)
		S.WARN:
			# その場で羽ばたきながらこちらを向く
			var away := global_position - face
			away.y = 0.0
			_steer(face + away.normalized() * 1.8 + Vector3(0, 0.25, 0), delta, speed * 0.6)
			_warn -= delta
			if _warn <= 0.0:
				state = S.BITE
		S.BITE:
			_steer(face + Vector3(0, -0.1, -0.35), delta, speed * 1.7)
			if global_position.distance_to(face) < 0.65:
				bit.emit(self)
				state = S.FLEE
				_flee_to = face + Vector3(randf_range(-4, 4), randf_range(1.5, 3.0), randf_range(-6, -3))
				_wait = bite_every + randf_range(0.0, 1.5)
		S.FLEE:
			_steer(_flee_to, delta, speed * 1.2)
			if global_position.distance_to(_flee_to) < 0.8:
				state = S.APPROACH
		S.DEAD:
			vel.y -= 14.0 * delta
			global_position += vel * delta
			rotation.z += delta * 9.0
			if global_position.y < 0.1:
				queue_free()
		S.SCATTER:
			vel.y += 2.0 * delta
			global_position += vel * delta
			if alive_time > 30.0 or global_position.y > 9.0:
				queue_free()
	if state in [S.APPROACH, S.WARN, S.BITE, S.FLEE]:
		global_position += vel * delta
		if state == S.WARN:
			if absf((face - global_position).normalized().y) < 0.97:
				look_at(face, Vector3.UP)
		elif vel.length() > 0.1 and absf(vel.normalized().y) < 0.97:
			look_at(global_position + vel, Vector3.UP)


func _steer(goal: Vector3, delta: float, spd: float) -> void:
	var want := (goal - global_position).limit_length(1.0) * spd
	vel = vel.lerp(want, clampf(delta * 3.0, 0.0, 1.0))
