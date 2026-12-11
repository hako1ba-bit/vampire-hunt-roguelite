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
	if style in ["good", "late", "lateS", "lateT"]:
		var delay := 0.0 if style == "good" else 0.3
		var ok: bool = p.st != PLAY.St.STRUGGLE
		if style in ["late", "lateS"] and p.st == PLAY.St.STRUGGLE and p.st_t < delay:
			ok = true
		if style in ["late", "lateT"] and p.st == PLAY.St.TIRED and p.st_t < delay:
			ok = false
		var tired_now: bool = p.st == PLAY.St.TIRED and p.clock - p.tired_start <= PLAY.HEAVE_WINDOW and since > 0.3
		d.heave = ok and (since >= 0.6 or tired_now)
		if p.cfg.shoot and p.reload <= 0.0:
			if p.st == PLAY.St.TIRED and p.st_t < 0.9:
				d.shoot = r.position + r.size * Vector2(0.5, 0.38)
			elif p.ropes.size() < p.cfg.allies and p.st != PLAY.St.TIRED:
				d.shoot = r.position + r.size * Vector2(0.5, 0.58) + Vector2(p.rng.randf_range(-12, 12), 0)
	else:
		d.heave = since >= 0.15   # 連打
		if p.cfg.shoot and p.reload <= 0.0:
			d.shoot = r.get_center() + Vector2(p.rng.randf_range(-25, 25), p.rng.randf_range(-40, 40))
	return d


func _cmd_bot(p, style: String) -> Dictionary:
	if style == "random":
		return {"cmd": p.rng.randi_range(0, 3)}
	var n: int = p.ropes.size()
	if p.st == PLAY.St.STRUGGLE:
		return {"cmd": 3 if n > 0 else 1}
	if style == "good" and p.st == PLAY.St.TIRED and p.bolts > 0:
		var has_heart := false
		for rp in p.ropes:
			if rp.part == "heart":
				has_heart = true
		if not has_heart:
			return {"cmd": 0}
	if n < 2 and p.bolts > 0:
		return {"cmd": 1}
	return {"cmd": 2}
