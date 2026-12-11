extends SceneTree
## 自動プレイで各バリエーションを何回も遊び、勝率と残り時間を出す。
## godot --headless --path prototypes/core -s res://tests/sim.gd

const PLAY := preload("res://scripts/play.gd")
const RUNS := 40


func _init() -> void:
	for mode in ["A", "B", "C"]:
		for style in ["good", "late", "naive", "idle"]:
			var wins := 0
			var left := 0.0
			var snaps := 0
			for i in RUNS:
				var p = PLAY.new()
				p.mode = mode
				p.rng.seed = i * 7919 + 1
				p.sfx = Node.new()
				p.sfx.set_script(load("res://tests/mute.gd"))
				p.cfg = PLAY.MODES[mode]
				p.start()
				p.bot = _bot.bind(style)
				p.begin_play()
				var guard := 0
				while p.phase == "play" or p.phase == "burn":
					p.step(1.0 / 60.0)
					guard += 1
					if guard > 60 * 70:
						break
				if p.won:
					wins += 1
					left += p.t_left
				snaps += p.stats.snap
				p.sfx.free()
				p.free()
			print("%s %-5s 勝率 %3d%%  勝った時の残り %4.1f秒  切れた %.1f回" % [mode, style, wins * 100 / RUNS, left / maxf(wins, 1), float(snaps) / RUNS])
	quit()


func _bot(p, style: String) -> Dictionary:
	var d := {}
	if style == "idle":
		return d
	var r: Rect2 = p.master_rect()
	if style == "good" or style == "late":
		d.pull = p.st != PLAY.St.STRUGGLE
		if style == "late":
			# 反応が0.3秒遅れる人
			if p.st == PLAY.St.STRUGGLE:
				d.pull = p.st_t < 0.3
			elif p.st == PLAY.St.TIRED:
				d.pull = p.st_t >= 0.3
		if p.cfg.shoot and p.reload <= 0.0:
			if p.st == PLAY.St.TIRED and p.st_t < 0.9:
				d.shoot = r.position + r.size * Vector2(0.5, 0.38)
			elif p.ropes.size() < p.cfg.allies and p.st != PLAY.St.TIRED:
				d.shoot = r.position + r.size * Vector2(0.5, 0.58) + Vector2(p.rng.randf_range(-12, 12), 0)
	else:
		d.pull = true
		if p.cfg.shoot and p.reload <= 0.0:
			d.shoot = r.get_center() + Vector2(p.rng.randf_range(-25, 25), p.rng.randf_range(-40, 40))
	return d
