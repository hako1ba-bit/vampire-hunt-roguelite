extends SceneTree
## 画面を実際に組み立てて、ボタンの処理を順に呼んで最後まで進むか確かめる。

func _init() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.speed = 50.0
	var steps := 0
	var shot := 0
	var grown := false
	while steps < 400:
		steps += 1
		var g: Game = main.game
		if main.growth_overlay.visible:
			if not grown:
				grown = true
				await _shot(main, "growth")
			main._on_growth(0)
			continue
		match g.phase:
			Game.Phase.MORNING:
				if steps < 3:
					await _shot(main, "morning")
				if g.party.is_empty():
					g.hire(g.tavern.size() - 1)
					main.refresh()
				main._on_depart()
			Game.Phase.DUNGEON:
				if g.area >= 1 and shot == 0:
					shot = 1
					await _shot(main, "dungeon")
				if g.pending_trap:
					await _shot(main, "trap")
					await main._on_trap(true)
				else:
					await main._on_advance(g.area % 2)
			Game.Phase.EVENING:
				if shot == 1:
					shot = 2
					await _shot(main, "evening")
				main._on_night()
				while main.panel.get_child_count() == 0:
					await process_frame
				if shot == 2:
					shot = 3
					await _shot(main, "night")
				main._on_morning()
			Game.Phase.CLEAR, Game.Phase.GAMEOVER:
				await _shot(main, "end")
				print("UI END: ", Game.Phase.keys()[g.phase], " day ", g.day, " ", g.gameover_reason)
				quit()
				return
			_:
				await process_frame
	print("UI STUCK at ", Game.Phase.keys()[main.game.phase])
	quit(1)


func _shot(main, name: String) -> void:
	if main.title != null:
		main.title.visible = false
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png("/tmp/shots/%s.png" % name)
