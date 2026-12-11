class_name P
extends RefCounted
## 数値はすべて叩き台。試算シート「パラメータ」の値をそのまま入れてある。
## 遊びながらここを書き換えて調整する。

# --- 試算シートの値 ---
const DAY_MINUTES := 720          # 昼の長さ（07:00〜19:00）
const MOVE_MIN := 30              # 1エリアの移動
const ROUND_MIN := 10             # 戦闘1ラウンドの時間
const WINCH_MIN := 30             # 巻き上げ（1エリアあたり）
const DEPTH := 5                  # 根城の深さ（マスターは一番奥）
const DAY_LIMIT := 5              # 規定日数
const AREA_ENEMY_HP := 100.0      # 1エリアの敵HP合計（初日）
const ENEMY_DECAY := 0.10         # 敵の減り方（1日ごと）
const WEAK_MULT := 1.5            # 弱点倍率
const MASTER_HP := 800            # マスターの初期HP
const MASTER_HP_PER_DAY := 60     # マスターの毎日のHP増加
const WEAK_LINE := 0.30           # 弱体ライン（これを切るとハープーン）
const HEAL_BACK := 0.5            # 削った分の回復率（再戦時）
const PARTY_SIZE := 2             # 連れて行く仲間の人数（永続強化で最大6）
const PARTY_MAX := 6
# 仲間の成長（成長はその隊員だけのもの。クラス全体の強化はない）
const XP_BASE := 25               # 次のLvまでの経験値 = XP_BASE × 今のLv
const LV_ATK := 1                 # Lvごとに自動で上がる攻撃
const LV_HP := 4                  # Lvごとに自動で上がる最大HP
const GROW_ATK := 3               # 成長「腕を磨く」
const GROW_HP := 12               # 成長「体を鍛える」
const GROW_DEF := 2               # 成長「身のこなし」
const GROW_HEAL := 3              # 成長「祈りを深める」（プリースト）
const GROW_RECKLESS_ATK := 6      # 成長「捨て身」（アタッカー）
const GROW_RECKLESS_DEF := 2
const GROW_WEAK := 0.25           # 成長「急所を見抜く」（シューター）
const XP_MANUAL := 0.2            # 永続強化「指南書」1段階あたりの経験値上乗せ
const PROMOTE_LV := 5             # このLvで上位クラスに転職
const PROMOTIONS := {
	"attacker": {"name": "ヴァンガード", "atk": 4, "hp": 15, "desc": "攻撃+4・最大HP+15"},
	"shooter": {"name": "スナイパー", "atk": 2, "hp": 5, "desc": "弱点ダメージがさらに+50%・攻撃+2"},
	"priest": {"name": "ビショップ", "atk": 1, "hp": 10, "desc": "回復量が2倍・最大HP+10"},
}

# --- 最小版で追加した叩き台 ---
const START_MONEY := 100
const RESERVE_MAX := 3            # 宿舎に置ける控えの人数（宿泊施設で増える）
const LEFT_BEHIND_PER_AREA := 0.06  # 撤退時の取り残し確率（エリアごと）
const DETACH_BASE := 0.30         # 巻き上げ中にワイヤーが外れる確率（基本）
const DETACH_PER_MEMBER := 0.08   # 生きている仲間1人ごとに下がる分
const DETACH_RECOVER := 0.45      # 外れたときマスターが戻るHP割合
const MASTER_ATK := 4             # ＋日数
# エリア間の道（左右どちらかは必ず戦闘、もう片方はこの中から）
const PATH_B_WEIGHTS := {"elite": 30, "treasure": 20, "quiet": 20, "rest": 15, "trap": 15}
const ELITE_MULT := 1.6         # 強敵の群れの敵HP倍率
const ELITE_MONEY := 30         # 強敵の群れの上乗せゴールド
const QUIET_EXTRA_MIN := 30     # 回り道で余計にかかる時間
const REST_EXTRA_MIN := 40      # 休憩所で使う時間
const REST_HEAL := 0.25         # 休憩所の回復（最大HPの割合）
const TRAP_MOVE_MIN := 15       # 罠のある近道の移動時間
const TRAP_DISARM_MIN := 20     # 罠を解除する時間
const TRAP_DAMAGE := 8
# クラスごとの罠・宝箱の判定
const TRAP_DISARM_SHOOTER_MIN := 5   # シューターがいれば罠をすぐ見抜く
const TRAP_DAMAGE_ATTACKER := 4      # アタッカーが盾になると強行のダメージが減る
const TRAP_HEAL_PRIEST := 6          # プリーストがいれば強行後に全員回復
const CURSE_CHANCE := 0.35           # 宝箱が呪われている確率（予告で見える）
const CURSE_DAMAGE := 6              # 呪いを祓えないと全員ダメージ
const CURSE_PURIFY_MONEY := 15       # プリーストが祓うと上乗せ
const PRY_MONEY := 10                # アタッカーが箱をこじ開けて上乗せ

# 夜の防衛
const NIGHT_POWER := 50.0         # 初日の軍団の強さ
const NIGHT_POWER_PER_DAY := 20.0
const KILL_WEAKEN := 0.02         # 昼に倒した敵1体ごとに夜の軍団が弱まる割合
const KILL_WEAKEN_MAX := 0.30
const WALL_HP := 80               # 防壁Lv1のHP
const WALL_HP_PER_LV := 40
const REPAIR_HP_PER_MONEY := 2
const BREACH_LIMIT := 2           # 同じステージでこの回数突破されるとゲームオーバー

const CLASSES := {
	"attacker": {"name": "アタッカー", "hp": 45, "def": 3, "atk": 10, "weak": "bat",
		"range": "前衛", "cost": 30, "color": Color(0.85, 0.35, 0.30)},
	"shooter": {"name": "シューター", "hp": 35, "def": 1, "atk": 10, "weak": "werewolf",
		"range": "どこからでも", "cost": 30, "color": Color(0.35, 0.60, 0.90)},
	"priest": {"name": "プリースト", "hp": 35, "def": 1, "atk": 8, "weak": "master",
		"heal": 4, "range": "前衛・中衛", "cost": 35, "color": Color(0.95, 0.90, 0.50)},
}

const ENEMIES := {
	"bat": {"name": "コウモリ", "hp": 15, "atk": 3, "def": 0, "money": 3, "xp": 4,
		"color": Color(0.55, 0.40, 0.70)},
	"werewolf": {"name": "下級狼男", "hp": 45, "atk": 8, "def": 4, "money": 8, "xp": 10,
		"color": Color(0.55, 0.45, 0.30)},
	"servant": {"name": "眷属", "hp": 25, "atk": 5, "def": 2, "money": 5, "xp": 6,
		"color": Color(0.45, 0.60, 0.45)},
}

const FACILITIES := {
	"wall": {"name": "防壁", "desc": "HPが増え、狼男の突進を止める", "counter": "werewolf", "per_lv": 0.15},
	"tower": {"name": "射撃台", "desc": "コウモリを撃ち落とす", "counter": "bat", "per_lv": 0.20},
	"ward": {"name": "結界", "desc": "ニンニクと聖水で眷属を遠ざける", "counter": "servant", "per_lv": 0.20},
}

## 特性（企画書の特性一覧から。訓練が無いので「努力家」は外している）
const TRAITS := {
	"tough": {"grp": "guard", "name": "頑丈", "kind": "守り", "desc": "最大HP+10%"},
	"iron": {"grp": "guard", "name": "鉄の意志", "kind": "守り", "desc": "倒れる攻撃を1日1回だけ耐える"},
	"timid": {"grp": "guard", "name": "臆病", "kind": "守り", "desc": "撤退時に取り残されにくい"},
	"hunter": {"grp": "weak", "name": "狩人の勘", "kind": "攻め", "desc": "弱点を突いたときのダメージが2倍"},
	"quick": {"grp": "attack", "name": "早撃ち", "kind": "攻め", "desc": "各戦闘の最初のラウンドはダメージ1.5倍"},
	"grudge": {"grp": "attack", "name": "執念", "kind": "攻め", "desc": "その日仲間が倒れていると攻撃+4"},
	"veteran": {"grp": "growth", "name": "実戦派", "kind": "成長", "desc": "根城での経験値+30%"},
	"reckless": {"grp": "attack", "name": "無鉄砲", "kind": "クセ", "desc": "攻撃+3、防御-2"},
}

const NAMES := ["ガルド", "ミラ", "オスカー", "リーナ", "ボルス", "エマ", "ジーク", "ノーラ",
	"ハンス", "セラ", "ディーン", "ユーリ", "ベルタ", "トマス", "イルゼ", "ルカ", "マルタ", "フェリクス"]


static func clock_text(minutes: int) -> String:
	var total := 7 * 60 + minutes
	return "%02d:%02d" % [(total / 60) % 24, total % 60]
