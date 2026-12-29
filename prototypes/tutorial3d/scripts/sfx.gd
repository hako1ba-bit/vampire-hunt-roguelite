extends Node
## 効果音をコードで合成して鳴らす（音声ファイルなし）。play3d は場所から鳴る音。

const RATE := 22050

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _p3d: Array[AudioStreamPlayer3D] = []
var _next := 0
var _next3 := 0
var wind: AudioStreamPlayer


func _ready() -> void:
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_db = 3.0
		add_child(p)
		_p3d.append(p)
	_streams["twang"] = _gen(0.7, _twang)
	_streams["hit"] = _gen(0.35, _hit)
	_streams["clang"] = _gen(0.9, _clang)
	_streams["gun"] = _gen(0.35, _gun)
	_streams["click"] = _gen(0.05, _click)
	_streams["ratchet"] = _gen(0.06, _ratchet)
	_streams["creak"] = _gen(0.35, _creak)
	_streams["strain"] = _gen(0.5, _strain)
	_streams["clunk"] = _gen(0.2, _clunk)
	_streams["flap"] = _gen(0.18, _flap)
	_streams["squeak"] = _gen(0.18, _squeak)
	_streams["bite"] = _gen(0.2, _bite)
	_streams["laugh"] = _gen(1.4, _laugh)
	_streams["laugh_low"] = _gen(1.8, _laugh_low)
	_streams["growl"] = _gen(1.2, _growl)
	_streams["roar"] = _gen(0.9, _roar)
	_streams["whoosh"] = _gen(0.5, _whoosh)
	_streams["stab"] = _gen(0.5, _stab)
	_streams["beat"] = _gen(0.4, _beat)
	_streams["scrape"] = _gen(0.3, _scrape)
	_streams["drip"] = _gen(0.25, _drip)
	_streams["breath"] = _gen(1.1, _breath)
	_streams["murmur"] = _gen(0.5, _murmur)
	_streams["snap"] = _gen(0.4, _snap)
	_streams["thud"] = _gen(0.3, _thud)
	_streams["tick"] = _gen(0.06, _tick)
	_streams["echo"] = _gen(1.3, _echo)
	var w := _gen(4.0, _wind)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(4.0 * RATE)
	wind = AudioStreamPlayer.new()
	wind.stream = w
	wind.volume_db = -14.0
	add_child(wind)


func play(name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not _streams.has(name):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	p.volume_db = vol_db
	p.play()


## 短い音を重ねて1つの手応えにする。[名前, 遅れ秒, 高さ, 音量dB] の並び
func layer(parts: Array) -> void:
	for a in parts:
		if a[1] <= 0.0:
			play(a[0], a[2], a[3])
		else:
			# 時間が止まっている間も遅れは実時間で数える
			get_tree().create_timer(a[1], false, false, true).timeout.connect(play.bind(a[0], a[2], a[3]))


func play3d(name: String, pos: Vector3, pitch := 1.0, vol_db := 0.0) -> void:
	if not _streams.has(name):
		return
	var p := _p3d[_next3]
	_next3 = (_next3 + 1) % _p3d.size()
	p.stream = _streams[name]
	p.global_position = pos
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	p.volume_db = vol_db
	p.play()


func _gen(sec: float, f: Callable) -> AudioStreamWAV:
	var n := int(sec * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var state := {"lp": 0.0, "lp2": 0.0, "prev": 0.0, "phase": 0.0, "ph2": 0.0}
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


# 重い弦が戻る「バシュン…ゴン」
func _twang(t: float, s: Dictionary) -> float:
	var v := 0.0
	if t < 0.03:
		v += _noise() * (1.0 - t / 0.03)
	s.phase += TAU * (95.0 + 260.0 * exp(-t * 30.0)) / RATE
	v += sin(s.phase) * exp(-t * 7.0) * 0.8
	s.ph2 += TAU * 41.0 / RATE
	v += sin(s.ph2) * exp(-t * 9.0) * 0.7
	s.lp += (_noise() - s.lp) * 0.05
	v += s.lp * exp(-t * 12.0) * 1.2
	return v


# 肉に深く刺さる「ドスッ」
func _hit(t: float, s: Dictionary) -> float:
	s.phase += TAU * (90.0 - t * 120.0) / RATE
	s.lp += (_noise() - s.lp) * 0.2
	return sin(s.phase) * exp(-t * 14.0) * 1.0 + s.lp * exp(-t * 25.0) * 1.2


# 石に当たって弾ける「カァン」
func _clang(t: float, s: Dictionary) -> float:
	var v := (sin(TAU * 820.0 * t) * 0.35 + sin(TAU * 1310.0 * t) * 0.25 + sin(TAU * 2270.0 * t) * 0.15) * exp(-t * 6.0)
	if t < 0.02:
		v += _noise() * 0.9
	s.lp += (_noise() - s.lp) * 0.2
	v += s.lp * exp(-t * 20.0) * 0.6
	return v


func _gun(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.35
	var v: float = s.lp * exp(-t * 16.0) * 1.3
	v += sin(TAU * 70.0 * t) * exp(-t * 20.0) * 0.8
	if t < 0.006:
		v += _noise()
	return v


func _click(t: float, _s: Dictionary) -> float:
	return (sin(TAU * 2400.0 * t) + _noise() * 0.5) * exp(-t * 120.0) * 0.6


# ウィンチの爪「カチッ」
func _ratchet(t: float, _s: Dictionary) -> float:
	return (sin(TAU * 1800.0 * t) * 0.6 + _noise() * 0.5) * exp(-t * 90.0) + sin(TAU * 300.0 * t) * exp(-t * 60.0) * 0.4


# ワイヤーがきしむ
func _creak(t: float, s: Dictionary) -> float:
	var f := 70.0 + sin(t * 50.0) * 12.0 + randf() * 8.0
	s.phase = fmod(s.phase + f / RATE, 1.0)
	var saw: float = s.phase * 2.0 - 1.0
	return saw * sin(PI * t / 0.35) * 0.4 * (0.6 + 0.4 * sin(TAU * 19.0 * t))


# 張りつめた鋼線の高い鳴き
func _strain(t: float, s: Dictionary) -> float:
	var f := 620.0 + sin(t * 30.0) * 40.0
	s.phase += TAU * f / RATE
	return sin(s.phase) * sin(PI * t / 0.5) * 0.22 * (0.5 + 0.5 * sin(TAU * 13.0 * t))


# 矢がレールにはまる「ガチン」
func _clunk(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.3
	return (sin(TAU * 180.0 * t) * 0.7 + s.lp * 0.6 + sin(TAU * 1500.0 * t) * 0.2) * exp(-t * 30.0)


func _flap(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.12
	return s.lp * absf(sin(TAU * 11.0 * t)) * 1.4 * exp(-t * 6.0)


func _squeak(t: float, s: Dictionary) -> float:
	var f := 3200.0 + sin(t * 90.0) * 600.0 - t * 4000.0
	s.phase += TAU * f / RATE
	return sin(s.phase) * sin(PI * t / 0.18) * 0.25


func _bite(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.4
	var v: float = s.lp * exp(-t * 30.0) * 1.1
	v += sin(TAU * 140.0 * t) * exp(-t * 25.0) * 0.5
	return v


# 貴族たちの忍び笑い（声のような母音の連続）
func _laugh(t: float, s: Dictionary) -> float:
	var syl := fmod(t, 0.19) / 0.19
	var env := sin(PI * syl) * exp(-t * 1.2)
	var f0 := 260.0 - t * 40.0
	s.phase += TAU * f0 / RATE
	var src: float = fmod(s.phase / TAU, 1.0) * 2.0 - 1.0
	s.lp += (src - s.lp) * 0.25
	s.lp2 += (_noise() - s.lp2) * 0.3
	return (s.lp * 0.6 + s.lp2 * 0.25) * env * 0.7


func _laugh_low(t: float, s: Dictionary) -> float:
	var syl := fmod(t, 0.26) / 0.26
	var env := sin(PI * syl) * minf(t / 0.2, 1.0) * exp(-t * 0.9)
	var f0 := 105.0 - t * 12.0
	s.phase += TAU * f0 / RATE
	var src: float = fmod(s.phase / TAU, 1.0) * 2.0 - 1.0
	s.lp += (src - s.lp) * 0.18
	s.lp2 += (_noise() - s.lp2) * 0.2
	return (s.lp * 0.9 + s.lp2 * 0.2) * env * 0.9


func _growl(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.05
	var env := minf(t / 0.2, 1.0) * minf((1.2 - t) / 0.3, 1.0)
	var trem := 0.5 + 0.5 * sin(TAU * 27.0 * t)
	return (s.lp * 2.6 + sin(TAU * 62.0 * t) * 0.3) * env * trem * 0.8


func _roar(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.06
	var env := minf(t / 0.25, 1.0) * exp(-maxf(t - 0.5, 0.0) * 5.0)
	var trem := 0.6 + 0.4 * sin(TAU * 11.0 * t)
	return (s.lp * 2.2 + sin(TAU * 55.0 * t) * 0.5) * env * trem


func _whoosh(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * (0.05 + 0.3 * sin(PI * t / 0.5))
	return s.lp * sin(PI * t / 0.5) * 1.3


func _stab(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.5
	var v: float = s.lp * exp(-t * 18.0)
	v += sin(TAU * (60.0 - t * 40.0) * t) * exp(-t * 6.0) * 1.0
	return v


func _beat(t: float, _s: Dictionary) -> float:
	var v := sin(TAU * 52.0 * t) * exp(-t * 28.0)
	if t > 0.16:
		var u := t - 0.16
		v += sin(TAU * 46.0 * u) * exp(-u * 24.0) * 0.7
	return v * 0.9


func _scrape(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.35
	var grit := 1.0 if randf() < 0.3 else 0.4
	return s.lp * grit * sin(PI * t / 0.3) * 0.7


# 遠くの水滴「ピチョン」
func _drip(t: float, s: Dictionary) -> float:
	var f := 900.0 + 1300.0 * exp(-t * 30.0)
	s.phase += TAU * f / RATE
	return sin(s.phase) * exp(-t * 18.0) * 0.4


# 息を吐く
func _breath(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.12
	return s.lp * sin(PI * t / 1.1) * 0.6


# マスターの低い声（字幕に添える）
func _murmur(t: float, s: Dictionary) -> float:
	var f0 := 85.0 + sin(t * 9.0) * 8.0
	s.phase += TAU * f0 / RATE
	var src: float = fmod(s.phase / TAU, 1.0) * 2.0 - 1.0
	s.lp += (src - s.lp) * 0.12
	return s.lp * sin(PI * t / 0.5) * (0.6 + 0.4 * sin(TAU * 6.0 * t)) * 0.9


func _snap(t: float, s: Dictionary) -> float:
	var v := 0.0
	if t < 0.025:
		v += _noise()
	s.phase += TAU * (1400.0 * exp(-t * 9.0) + 120.0) / RATE
	v += sin(s.phase) * exp(-t * 9.0) * 0.5
	return v


func _thud(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.1
	return (sin(TAU * 45.0 * t) + s.lp) * exp(-t * 14.0) * 0.9


# 石の広間に残る低い響き
func _echo(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.04
	return (s.lp * 2.4 + sin(TAU * 48.0 * t) * 0.25) * minf(t / 0.05, 1.0) * exp(-t * 3.5)


func _tick(t: float, _s: Dictionary) -> float:
	return sin(TAU * 1600.0 * t) * exp(-t * 80.0) * 0.5


# 廊下を抜ける低い風（ループ）
func _wind(t: float, s: Dictionary) -> float:
	s.lp += (_noise() - s.lp) * 0.015
	s.lp2 += (s.lp - s.lp2) * 0.05
	var swell := 0.6 + 0.4 * sin(TAU * t / 4.0)
	return s.lp2 * 6.0 * swell
