extends Control
## コア試作のメニュー。遊ばせ方を3通りから選ぶ。

const BUILD := "dev"   # 公開時に版（コミット）に置き換わる
const PLAY := preload("res://scripts/play.gd")
const SFX := preload("res://scripts/sfx.gd")

const DESCS := {
	"A": "撃つ場所とタイミングだけを試す。仲間は自動で引き、暴れる時は手を緩める。腕や脚に刺さったロープは暴れると抜ける。息切れで腕が下がった一瞬だけ心臓を狙える",
	"B": "綱引きだけを試す。ロープ3本は撃ち込み済み。長押しで引く。暴れている時に引くとロープが切れる。息切れした瞬間に引き始めると「今だ！」で大きく引ける",
	"C": "撃つのと引くのを両方やる。矢が限られ、仲間の数しかロープを持てない。良い場所に当てて持ち替えつつ、暴れる時は緩め、息切れで引く",
}

var sfx: Node
var menu: VBoxContainer
var play: Node2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sfx = SFX.new()
	add_child(sfx)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.06, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	menu = VBoxContainer.new()
	menu.position = Vector2(190, 50)
	menu.custom_minimum_size = Vector2(900, 0)
	menu.add_theme_constant_override("separation", 14)
	add_child(menu)
	_label("コア試作：日没までに引きずり出せ", 36, Color(1, 0.85, 0.4))
	_label("ボウガンでロープを撃ち込み、城の影に潜むマスター・ヴァンパイアを日なたへ引きずり出す。1回1分。遊ばせ方を3通り用意したので、くらべてみてください。", 18, Color(0.85, 0.85, 0.9))
	for m in ["A", "B", "C"]:
		var b := Button.new()
		b.text = "%s（キー %d）" % [PLAY.MODES[m].name, ["A", "B", "C"].find(m) + 1]
		b.add_theme_font_size_override("font_size", 26)
		b.custom_minimum_size = Vector2(900, 52)
		b.pressed.connect(_start.bind(m))
		menu.add_child(b)
		_label(DESCS[m], 17, Color(0.8, 0.8, 0.85))
	if OS.has_feature("web"):
		var back := Button.new()
		back.text = "現行版（準備・討伐・防衛つき）を遊ぶ"
		back.pressed.connect(func(): JavaScriptBridge.eval("location.href = '../'"))
		menu.add_child(back)
	_label("版 " + BUILD, 14, Color(0.5, 0.5, 0.55))


func _label(s: String, size: int, c: Color) -> void:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(900, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	menu.add_child(l)


func _start(m: String) -> void:
	menu.visible = false
	play = PLAY.new()
	play.mode = m
	play.sfx = sfx
	play.exit_requested.connect(_back)
	add_child(play)
	sfx.play("hit", 1.3, -6.0)


func _back() -> void:
	if play:
		play.queue_free()
		play = null
	menu.visible = true


func _unhandled_input(e: InputEvent) -> void:
	if play == null and e is InputEventKey and e.pressed and not e.echo:
		var i := [KEY_1, KEY_2, KEY_3].find(e.keycode)
		if i >= 0:
			_start(["A", "B", "C"][i])
