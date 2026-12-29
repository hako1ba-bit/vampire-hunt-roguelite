extends SceneTree
## 手触りまわりの決まりを確かめる。 godot --headless -s tests/feel.gd（撮影は xvfb-run で -- shots <dir>）
var m: Node3D
var step := 0
var t := 0.0
var fails := 0
var dir := ""
var saw := {}
var max_attackers := 0
var bite_at := []
var last_bites := 0
var last_resist := false
var resist_log := []
var warn_before := false
var f := 0

func ok(c: bool, name: String) -> void:
	print(("ok   " if c else "FAIL ") + name)
	if not c: fails += 1

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2: dir = args[1]
	boot()

func boot() -> void:
	m = load("res://main.tscn").instantiate()
	m.bot = true
	root.add_child(m)

func shot(n: String) -> void:
	if dir == "" or saw.has(n): return
	saw[n] = true
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])

func next() -> void:
	step += 1
	t = 0.0

func _process(delta: float) -> bool:
	t += delta
	f += 1
	if f < 3: return false
	var S = m.St
	match step:
		0:  # 装填：噛まれて止まっている間に押したRが、動けるようになったら効く
			m.title.visible = false
			m.hud.fade = 0.0
			m._go(S.SEAT)
			m.reload_pause = 0.8
			m.inp.r_pressed = true
			next()
		1:
			if t > 0.4 and t < 0.5 and m.seat > 0.0: ok(false, "止まっている間は進まない")
			if t > 1.1:
				ok(m.seat > 0.0, "噛まれて止まった間のRを覚えている")
				m.bolt.visible = true
				m.bolt.global_position = Vector3(0, 0, -20)   # 近いと回収が終わってしまう
				m._go(S.RETRIEVE)
				m.gun_ammo = 0
				m.gun_reload = 0.2
				m.inp.fire = true
				next()
		2:  # 再装填の終わりぎわの左クリック
			if t > 0.4:
				ok(m.gun_ammo == m.GUN_MAG - 1, "再装填の終わりぎわのクリックで撃てる")
				m.bats_on = true
				m.hp = 90.0
				next()
		3:  # コウモリ：同時に1匹、前ぶれ、噛まれた直後は来ない
			m.st = S.RETRIEVE
			m.st_t = 20.0
			var n := 0
			for b in m.bats:
				if is_instance_valid(b) and b.state in [b.S.WARN, b.S.BITE]:
					n += 1
					if b.state == b.S.WARN: saw["warn"] = true
			max_attackers = maxi(max_attackers, n)
			if m.hud.threats.size() > 0:
				saw["arrow"] = true
				shot("offscreen_arrow")
			if m.stats.bites > last_bites:
				last_bites = m.stats.bites
				bite_at.append(m._clock)
				ok(m.hud.hp_ghost > m.hp, "減った体力の帯が残る")
			if m.stats.bites > 0 and m._clock - m._last_bite > 0.3: shot("ghost_hp")
			m.yaw = 0.0 if t < 12.0 else PI
			if t > 30.0:
				var gap := 99.0
				for i in range(1, bite_at.size()): gap = minf(gap, bite_at[i] - bite_at[i - 1])
				ok(bite_at.size() >= 2 and gap >= m.BITE_GAP, "噛まれる間隔 %.2f秒 以上（%d回）" % [gap, bite_at.size()])
				ok(max_attackers == 1, "同時に噛みに来るのは1匹")
				ok(saw.has("warn"), "噛む前に前ぶれがある")
				ok(saw.has("arrow"), "画面の外からは矢印が出る")
				m.yaw = 0.0
				next()
		4:  # 撃墜：前ぶれ中の1匹を撃つ
			m.st = S.RETRIEVE
			for b in m.bats:
				if is_instance_valid(b) and b.state == b.S.WARN and b._warn < 0.35:
					var d: Vector3 = (b.global_position - m.cam.global_position).normalized()
					m.yaw = atan2(-d.x, -d.z); m.pitch = asin(d.y); m.recoil = 0.0
					if m.cam.is_position_in_frustum(b.global_position): shot("bat_warn")
					if (-m.cam.global_transform.basis.z).angle_to(d) < 0.05: m.inp.fire = true
			if m.stats.bats > 0:
				shot("bat_hit")
				ok(m._hitstop_until > 0, "撃墜で一瞬止まる")
				next()
			elif t > 40.0:
				ok(false, "撃墜できない"); next()
		5:
			if t > 0.4:
				ok(Engine.time_scale == 1.0, "止まったあと元の速さに戻る")
				m.bats_on = false
				m.hud.winch_on = true
				m._go(S.WINCH)
				m.world.master.global_position = m.FALL_TO
				m.lying = 1.0
				m.resist_t = 1.0
				next()
		6:  # 暴れ：前ぶれ → 暴れ、3回目はフェイント。離すのが0.2秒遅れても抜けかけない
			m.inp.r = not m.resist or m.resist_el < 0.2
			if m.resist_warn and m.resist_t < 0.25: shot("winch_warn")
			if m.resist and not last_resist:
				resist_log.append("%d%s" % [m.thrash_n, "" if warn_before else "!"])
			last_resist = m.resist
			warn_before = m.resist_warn
			if m.st != S.WINCH:
				print("     暴れの順 ", resist_log, " 引き ", m.stats.pulled)
				ok(resist_log.slice(0, 4) == ["1", "2", "3", "3"], "必ず前ぶれがあり、3回目は二段")
				ok(m.strain == 0.0, "0.2秒の遅れは許される")
				m._finish()
				next()
		7:  # やり直し
			if t > 0.2:
				m.queue_free()
				boot()
				next()
		8:
			if t > 0.6:
				ok(m.st == S.AIM1 and not m.title.visible and m.hud.fade < 0.1, "やり直しは0.6秒以内に構えられる")
				shot("retry")
				print("FEEL ", "OK" if fails == 0 else "%d FAILED" % fails)
				quit(1 if fails else 0)
	return false
