extends Node
## 効果音をコードで合成して鳴らす（音声ファイルなし）。

const RATE := 22050

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_streams["shoot"] = _gen(0.2, _shoot)
	_streams["hit"] = _gen(0.22, _hit)
	_streams["heart"] = _gen(0.6, _heart)
	_streams["miss"] = _gen(0.12, _miss)
	_streams["creak"] = _gen(0.28, _creak)
	_streams["snap"] = _gen(0.4, _snap)
	_streams["roar"] = _gen(0.9, _roar)
	_streams["heave"] = _gen(0.3, _heave)
	_streams["sizzle"] = _gen(1.6, _sizzle)
	_streams["bell"] = _gen(2.6, _bell)
	_streams["tick"] = _gen(0.06, _tick)
	_streams["win"] = _gen(1.0, _win)
	_streams["thud"] = _gen(0.25, _thud)
	_streams["beat"] = _gen(0.4, _beat)
	_streams["scrape"] = _gen(0.3, _scrape)


func play(name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not _streams.has(name):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	p.volume_db = vol_db
	p.play()


func _gen(sec: float, f: Callable) -> AudioStreamWAV:
	var n := int(sec * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var state := {"lp": 0.0, "prev": 0.0, "phase": 0.0}
	for i in n:
		var t := float(i) / RATE
		var v: float = f.call(t, state)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


static func _noise() -> float:
	return randf() * 2.0 - 1.0


# 弦がはじける「ビンッ」
func _shoot(t: float, s: Dictionary) -> float:
	var f := 180.0 + 320.0 * exp(-t * 25.0)
	s.phase += TAU * f / RATE
	var v := sin(s.phase) * exp(-t * 16.0) * 0.7
	if t < 0.012:
		v += _noise() * 0.8
	return v


# 肉に刺さる「ドスッ」
func _hit(t: float, s: Dictionary) -> float:
	s.phase += TAU * (110.0 - t * 200.0) / RATE
	s.lp += (_noise() - s.lp) * 0.25
	return sin(s.phase) * exp(-t * 22.0) * 0.9 + s.lp * exp(-t * 35.0) * 0.9


func _heart(t: float, s: Dictionary) -> float:
	var v := _hit(t, s) if t < 0.22 else 0.0
	v += (sin(TAU * 880.0 * t) * 0.3 + sin(TAU * 1320.0 * t) * 0.2) * exp(-t * 6.0)
	return v


func _miss(t: float, _s: Dictionary) -> float:
	return _noise() * exp(-t * 45.0) * 0.5


# ロープがきしむ「ギギ…」
func _creak(t: float, s: Dictionary) -> float:
	var f := 75.0 + sin(t * 60.0) * 10.0 + randf() * 8.0
	s.phase = fmod(s.phase + f / RATE, 1.0)
	var saw: float = s.phase * 2.0 - 1.0
	var env := sin(PI * t / 0.28)
	return saw * env * 0.45 * (0.6 + 0.4 * sin(TAU * 23.0 * t))


# ロープが切れる「バチン」
func _snap(t: float, s: Dictionary) -> float:
	var v := 0.0
	if t < 0.025:
		v += _noise()
	s.phase += TAU * (1400.0 * exp(-t * 9.0) + 120.0) / RATE
	v += sin(s.phase) * exp(-t * 9.0) * 0.5
	return v


# マスターのうなり
func _roar(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.06
	var env := minf(t / 0.25, 1.0) * exp(-maxf(t - 0.5, 0.0) * 5.0)
	var trem := 0.6 + 0.4 * sin(TAU * 11.0 * t)
	return (s.lp * 2.2 + sin(TAU * 55.0 * t) * 0.5) * env * trem


# みんなで引く「ドッ」
func _heave(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.15
	return (sin(TAU * 60.0 * t) * 0.9 + s.lp * 0.8) * exp(-t * 14.0)


func _thud(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.1
	return (sin(TAU * 45.0 * t) + s.lp) * exp(-t * 18.0) * 0.8


# 日に焼ける「ジュウ…」
func _sizzle(t: float, s: Dictionary) -> float:
	var n := _noise()
	var hp: float = n - s.prev
	s.prev = n
	var crackle := 1.0 if randf() < 0.01 else 0.3
	return hp * 0.35 * crackle * minf(t / 0.1, 1.0) * exp(-t * 1.6)


# 日没の鐘
func _bell(t: float, _s: Dictionary) -> float:
	var v := sin(TAU * 196.0 * t) * 0.5 + sin(TAU * 392.0 * t) * 0.25
	v += sin(TAU * 523.0 * t) * 0.15 * exp(-t * 3.0) + sin(TAU * 784.0 * t) * 0.1 * exp(-t * 4.0)
	return v * exp(-t * 1.4) * minf(t / 0.005, 1.0)


func _tick(t: float, _s: Dictionary) -> float:
	return sin(TAU * 1600.0 * t) * exp(-t * 80.0) * 0.5


func _win(t: float, _s: Dictionary) -> float:
	var notes := [523.0, 659.0, 784.0, 1046.0]
	var i := mini(int(t / 0.14), 3)
	var lt := t - i * 0.14
	var f: float = notes[i]
	var sq := 1.0 if fmod(t * f, 1.0) < 0.5 else -1.0
	return sq * 0.18 * exp(-lt * (3.0 if i == 3 else 10.0))


# 心音「ドクン」
func _beat(t: float, _s: Dictionary) -> float:
	var v := sin(TAU * 52.0 * t) * exp(-t * 28.0)
	if t > 0.16:
		var u := t - 0.16
		v += sin(TAU * 46.0 * u) * exp(-u * 24.0) * 0.7
	return v * 0.9


# 地面を引きずる「ズザッ」
func _scrape(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.3
	var grit := 1.0 if randf() < 0.3 else 0.4
	return s.lp * grit * sin(PI * t / 0.3) * 0.8
