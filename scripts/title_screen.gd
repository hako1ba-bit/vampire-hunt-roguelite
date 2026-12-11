class_name TitleScreen
extends Control
## タイトルメニューとストーリー、あそびかた。終わったら started を出す。

signal started

const TITLE := "ヴァンパイア討伐隊"
const BUILD := "dev"   # 公開時に版（コミット）に置き換わる
const SUBTITLE := "― 日没までに引きずり出せ ―（仮題）"

const STORY := [
	"教会の古い記録に、日の光を恐れる者たちの「根城」の名が記されていた。\n\n夜ごと村を襲う獣と眷属の軍団。それを率いているのは、根城の最も深い場所に潜むマスター・ヴァンパイアだ。",
	"あなたはバチカンの依頼を受けた、ヴァンパイア討伐隊の隊長。\n\n雇った傭兵を率いて根城へ潜る。お金と名声は、教会からの支援として届く。",
	"マスターを倒せるのは、日の光だけだ。\n\n昼のうちに最深部までたどり着き、弱らせたところへハープーンボウガンを撃ち込む。あとは車のウィンチでワイヤーを巻き上げ、入口の外まで引きずり出せばいい。",
	"ただし日没は19:00。奥へ潜るほど、引きずり出す時間は足りなくなる。\n\n間に合わなければ、夜は軍団が拠点へ押し寄せてくる。期限は5日。それを過ぎれば、マスターは目覚めてしまう。\n\nあと1エリア、進むか。戻るか。",
]

const HOWTO := """[b][color=#f0c060]1日の流れ[/color][/b]
[b]朝[/b]　連れて行く仲間を選び、酒場で傭兵を雇う（時間は進まない）
[b]昼[/b]　07:00に出発。次のエリアへは左右2本の道から選ぶ（戦闘・強敵・宝箱・回り道・休憩所・罠の近道）。罠と宝箱はクラスで結果が変わる（シューター＝見抜く・先制、アタッカー＝盾・こじ開け、プリースト＝回復・呪い祓い）。戻ることもできる。戦闘はオートで、速さは画面右下で変えられる
[b]最深部[/b]　マスターのHPを30%まで削るとハープーン命中。ウィンチで巻き上げて入口の外に出せばクリア
[b]夕方[/b]　拠点の防壁を修復し、設備を強化する（時間は進まない）
[b]夜[/b]　拠点の強さだけで自動防衛。朝に結果が出る

[b][color=#f0c060]大事なこと[/color][/b]
・画面上の2本のメーター：[color=#f2c04d]黄色[/color]＝日没までの残り時間、[color=#5a9af2]青[/color]＝巻き上げに必要な時間。青が黄色より長くなる（赤くなる）と、もう間に合わない
・弱点を突くと「弱点！」と出てダメージ1.5倍。アタッカーはコウモリ、シューターは狼男、プリーストはマスターに強い
・仲間はLvが上がるたびに成長を2択で選ぶ。Lv5で上位クラスに転職できる。成長はその隊員だけのもの
・倒れた仲間は戻らない（育てた成長も失われる）。全滅しても隊長は必ず帰ってくる（酒場には毎朝1人、無料の傭兵がいる）
・撤退すると、奥にいるほど仲間が取り残されやすい。翌日そのエリアまで行けば救出できる
・19:00を過ぎるとマスターに逃げられる。削ったダメージは翌日半分だけ回復している
・夜に拠点を2回突破されるか、5日を過ぎるとゲームオーバー

[b][color=#c78cff]残るもの・消えるもの[/color][/b]
・[color=#c78cff]永続[/color]の印：名声と永続強化。ゲームオーバーになっても残る（ブラウザに保存）
・[color=#9ea8b8]このランだけ[/color]の印：お金、隊員とその成長、防衛設備。ランが終わると消える"""

var _page := 0
var _body: RichTextLabel
var _buttons: HBoxContainer
var _title_box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.05, 0.09, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_title_box = VBoxContainer.new()
	_title_box.custom_minimum_size = Vector2(820, 0)
	_title_box.add_theme_constant_override("separation", 18)
	center.add_child(_title_box)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.custom_minimum_size = Vector2(820, 0)
	_body.add_theme_font_size_override("normal_font_size", 17)
	_body.add_theme_font_size_override("bold_font_size", 17)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 20)
	show_title()


func _clear() -> void:
	for c in _title_box.get_children():
		_title_box.remove_child(c)
		if c != _body and c != _buttons:
			c.queue_free()
	for c in _buttons.get_children():
		_buttons.remove_child(c)
		c.queue_free()


func _big_label(t: String, fs: int, col: Color) -> void:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	_title_box.add_child(l)


func _btn(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(220, 48)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(cb)
	_buttons.add_child(b)
	return b


func show_title() -> void:
	_clear()
	visible = true
	_big_label(TITLE, 56, Color(0.95, 0.80, 0.40))
	_big_label(SUBTITLE, 22, Color(0.85, 0.55, 0.55))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 40)
	_title_box.add_child(sp)
	_title_box.add_child(_buttons)
	_btn("はじめる", _start_story).grab_focus()
	_btn("あそびかた", show_howto.bind(false))
	_big_label("サンプル版　絵は仮の四角です　（版 %s）" % BUILD, 16, Color(0.6, 0.6, 0.65))


func _start_story() -> void:
	_page = 0
	_show_story()


func _show_story() -> void:
	_clear()
	_big_label("ストーリー　%d / %d" % [_page + 1, STORY.size()], 18, Color(0.7, 0.7, 0.75))
	_body.text = "[font_size=21]%s[/font_size]" % STORY[_page]
	_title_box.add_child(_body)
	_title_box.add_child(_buttons)
	var last: bool = _page >= STORY.size() - 1
	_btn("出撃する" if last else "次へ", _next_story).grab_focus()
	if not last:
		_btn("飛ばす", show_howto.bind(true))


func _next_story() -> void:
	_page += 1
	if _page >= STORY.size():
		show_howto(true)
	else:
		_show_story()


## from_start: true ならそのままゲーム開始へ、false ならタイトル（またはゲーム）に戻る
func show_howto(from_start: bool, in_game: bool = false) -> void:
	_clear()
	visible = true
	_big_label("あそびかた", 30, Color(0.95, 0.80, 0.40))
	_body.text = HOWTO
	_title_box.add_child(_body)
	_title_box.add_child(_buttons)
	if from_start:
		_btn("ゲーム開始", _go).grab_focus()
	elif in_game:
		_btn("ゲームに戻る", func(): visible = false).grab_focus()
	else:
		_btn("もどる", show_title).grab_focus()


func _go() -> void:
	visible = false
	started.emit()
