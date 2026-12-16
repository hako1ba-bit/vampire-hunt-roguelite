extends SceneTree
## 自動プレイで最初から最後まで通す。撮影する場合は -- shots <dir>
var m: Node3D
var f := 0
var shots_dir := ""
var shot_marks := {}
var phase_log := []
var last_st := -1
var real_t := 0.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "shots":
		shots_dir = args[1]
		DirAccess.make_dir_recursive_absolute(shots_dir)
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	m.bot = true

func _shot(name: String) -> void:
	if shots_dir == "" or shot_marks.has(name):
		return
	shot_marks[name] = true
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots_dir, name])

func _process(delta: float) -> bool:
	f += 1
	real_t += delta
	if f == 3:
		_shot("00_title")
		m.start()
	var S = m.St
	var st: int = m.st
	if st != last_st:
		phase_log.append("%s @%.1fs" % [S.keys()[st], real_t])
		last_st = st
	var inp: Dictionary = m.inp
	inp.ads = false; inp.r = false; inp.lmb = false; inp.breath = false
	match st:
		S.INTRO:
			if m.st_t > 6.0: _shot("01_intro")
		S.AIM1, S.AIM2:
			inp.ads = true
			if m.st_t > 1.0: inp.breath = true
			if m.st_t > 1.4:
				_shot("02_aim1" if st == S.AIM1 else "07_aim2")
			if m.st_t > 1.6: inp.fire = true
		S.FLIGHT1:
			_shot("03_flight1")
		S.MISSED:
			if m.st_t > 1.0: _shot("04_missed")
		S.RETRIEVE:
			inp.r = true
			if int(m.st_t * 10) % 7 == 0: inp.fire = true
			if m.st_t > 5.0: _shot("05_retrieve")
			if m.st_t > 3.2 and m.st_t < 3.4: _shot("05b_cutin_open")
		S.SPAN:
			inp.r = true
			if m.span > 0.5: _shot("06_span")
		S.SEAT, S.CLIP:
			inp.r = true
		S.FLIGHT2:
			if m.st_t > 0.15: _shot("08_flight2")
		S.HITREACT:
			if m.st_t > 2.4:
				m.debug_fov = 30.0
				var to: Vector3 = m.world.master.global_position + Vector3(0, 0.6, 0) - m.cam.global_position
				m.yaw = atan2(-to.x, -to.z)
				m.pitch = asin(to.normalized().y)
			if m.st_t > 3.4: _shot("09b_writhe")
			if m.st_t > 3.8: m.debug_fov = 0.0
		S.WINCH:
			inp.r = not m.resist
			if m.st_t > 10.0 and m.inp.r: _shot("10_winch")
		S.BETRAY:
			if m.st_t > 1.3: _shot("11_pullout")
			if m.st_t > 5.0: _shot("12_face")
		S.DEATH:
			if m.st_t > 1.6: _shot("13_death")
		S.PRIEST:
			if m.st_t > 8.0: _shot("14_priest")
		S.END:
			_shot("15_end")
			print("FLOW ", " -> ".join(phase_log))
			print("STATS ", m.stats, " hp=", m.hp)
			return true
	if real_t > 240.0:
		print("TIMEOUT at ", S.keys()[st], " ", phase_log)
		return true
	return false
