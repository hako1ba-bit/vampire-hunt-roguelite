extends SceneTree
## 自動プレイで各バリエーションを何回も遊び、勝率と残り時間を出す。
## godot --headless --path prototypes/core -s res://tests/sim.gd

const PLAY := preload("res://scripts/play.gd")
const RUNS := 40
const BOTS := preload("res://tests/bots.gd")
var _bots = BOTS.new()


func _init() -> void:
	for mode in ["A", "B", "C", "D"]:
		var styles: Array = ["good", "late", "mash", "idle"] if mode == "B" else (["good", "late", "body", "spam", "idle"] if mode != "D" else ["good", "greedy", "random"])
		for style in styles:
			var wins := 0
			var left := 0.0
			var snaps := 0
			for i in RUNS:
				var p = PLAY.new()
				p.mode = mode
				p.rng.seed = i * 7919 + 1
				p.sfx = Node.new()
				p.sfx.set_script(load("res://tests/mute.gd"))
				p.font = null
				p.start()
				p.bot = _bots._bot.bind(style)
				p.begin_play()
				var guard := 0
				while p.phase == "play" or p.phase == "burn":
					p.step(1.0 / 60.0)
					guard += 1
					if guard > 60 * 200:
						break
				if p.won:
					wins += 1
					left += p.t_left
				snaps += p.stats.snap
				p.sfx.free()
				p.free()
			print("%s %-6s 勝率 %3d%%  勝った時の残り %4.1f  切れた %.1f回" % [mode, style, wins * 100 / RUNS, left / maxf(wins, 1), float(snaps) / RUNS])
	quit()
