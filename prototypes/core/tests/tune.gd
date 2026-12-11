extends SceneTree
## 引く強さを何段階か試して、勝率と残り時間を出す（調整用）。
const PLAY := preload("res://scripts/play.gd")
const BOTS := preload("res://tests/bots.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0]
	var sim = BOTS.new()
	for k in range(1, args.size()):
		var pull := float(args[k])
		var line := "%s pull=%.2f" % [mode, pull]
		for style in (["good", "late", "lateS", "lateT", "mash"] if mode != "D" else ["good", "greedy", "random"]):
			var wins := 0
			var left := 0.0
			for i in 24:
				var p = PLAY.new()
				p.mode = mode
				p.rng.seed = i * 7919 + 1
				p.sfx = Node.new()
				p.sfx.set_script(load("res://tests/mute.gd"))
				p.start()
				p.pull_override = pull
				p.bot = sim._bot.bind(style)
				p.begin_play()
				var g := 0
				while (p.phase == "play" or p.phase == "burn") and g < 12000:
					p.step(1.0 / 60.0)
					g += 1
				if p.won:
					wins += 1
					left += p.t_left
				p.sfx.free()
				p.free()
			line += "  %s %3d%% 残%4.1f" % [style, wins * 100 / 24, left / maxf(wins, 1)]
		print(line)
	quit()
