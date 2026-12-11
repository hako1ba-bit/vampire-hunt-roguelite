extends RefCounted
## 自動プレイの打ち手（sim.gd と tune.gd で使う）。

const PLAY := preload("res://scripts/play.gd")


func _bot(p, style: String) -> Dictionary:
	var d := {}
	if p.cfg.command:
		return _cmd_bot(p, style)
	if style == "idle":
		return d
	var r: Rect2 = p.master_rect()
	var since: float = p.clock - p.last_heave
	if style == "body":
		# すぐに胴を狙う（揺れは読まずに今の位置へ）
		d.heave = p.st != PLAY.St.STRUGGLE and (since >= 0.6 or (p.st == PLAY.St.TIRED and p.clock - p.tired_start <= PLAY.HEAVE_WINDOW and since > 0.3))
		if p.cfg.shoot and p.bolts > 0 and p.ropes.is_empty():
			d.shoot = r.position + r.size * Vector2(0.5, 0.58)
		return d
	if style == "spam":
		# 照準はマスターの真ん中あたり、撃てる時はいつでも撃つ。引くのは上手い人と同じ
		d.heave = p.st != PLAY.St.STRUGGLE and (since >= 0.6 or (p.st == PLAY.St.TIRED and p.clock - p.tired_start <= PLAY.HEAVE_WINDOW and since > 0.3))
		if p.cfg.shoot and p.bolts > 0:
			d.shoot = r.get_center() + Vector2(p.rng.randf_range(-20, 20), p.rng.randf_range(-45, 45))
		return d
	if style in ["good", "late", "lateS", "lateT"]:
		var delay := 0.0 if style == "good" else 0.3
		var ok: bool = p.st != PLAY.St.STRUGGLE
		if style in ["late", "lateS"] and p.st == PLAY.St.STRUGGLE and p.st_t < delay:
			ok = true
		if style in ["late", "lateT"] and p.st == PLAY.St.TIRED and p.st_t < delay:
			ok = false
		var tired_now: bool = p.st == PLAY.St.TIRED and p.clock - p.tired_start <= PLAY.HEAVE_WINDOW and since > 0.3
		d.heave = ok and (since >= 0.6 or tired_now)
		if p.cfg.shoot and p.bolts > 0 and p.ropes.is_empty():
			# 息切れを待って心臓を狙う
			if p.st == PLAY.St.TIRED and p.st_t < 0.9:
				d.shoot = r.position + r.size * Vector2(0.5, 0.38)
	else:
		d.heave = since >= 0.15   # 連打
		if p.cfg.shoot and p.bolts > 0:
			d.shoot = r.get_center() + Vector2(p.rng.randf_range(-25, 25), p.rng.randf_range(-40, 40))
	return d


func _cmd_bot(p, style: String) -> Dictionary:
	if style == "random":
		return {"cmd": p.rng.randi_range(0, 3)}
	if p.ropes.is_empty():
		if p.bolts <= 0:
			return {"cmd": 0}   # 装填
		if p.st == PLAY.St.TIRED:
			return {"cmd": 0}   # 心臓
		if style == "greedy":
			return {"cmd": 1}   # すぐ胴
		return {"cmd": 3}       # 息切れを待つ
	if p.st == PLAY.St.STRUGGLE:
		return {"cmd": 3}
	return {"cmd": 2}
