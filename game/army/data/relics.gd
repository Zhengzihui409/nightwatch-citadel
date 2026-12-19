extends RefCounted
const C = preload("res://army/data/config.gd")
const LANTERN_CAPTURE_BONUS := 40 # %
const LANTERN_HEAL_BONUS := 50 # %
## 批次、引导和持续时间均按模拟步计。折扣与价格按点计。
const LIMIT := 4
const CATEGORIES := ["fusion", "tactics", "economy"]
const RELIC_WAVES := [1,3,5]
const EVENT_WAVES := [2,4,6]
const RELIC_WAVES_V10 := [1,4,6,8]
const EVENT_WAVES_V10 := [2,5,7]
const ENEMY_CHOICE_WAVES_V10 := [3]
const DEFS := {
	"empty_coffin_drum":{"name":"空棺鼓", "category":"fusion", "advance":40, "earliest":20,
		"effect":"只编一营且有移植，第二批提前2秒"},
	"stitch_needle":{"name":"拆线银针", "category":"fusion", "discount":2,
		"effect":"每次整备首次拆卸少付2灵"},
	"soul_bell":{"name":"渡魂铃", "category":"tactics", "speed":1.5,
		"effect":"每波首次调兵过桥加速50%"},
	"lantern_path":{"name":"异路灯", "category":"tactics", "channel":0.75,
		"effect":"每波首次跨路引导缩短25%"},
	"blank_deed":{"name":"留白地契", "category":"economy", "discount":2,
		"effect":"上波开战留地，本次整备首升普通建筑少付2金"},
	"vigil_candle":{"name":"守灵烛", "category":"economy", "discount":3,
		"effect":"每次整备首次复活旧寄存遗骸少付3灵"},
}
const EVENTS := {
	# V0.10 只有原四个事件全部不合条件时才从未见过的遗赠中抽取。
	"lost_quiver":{"name":"遗落的箭囊", "options":["take","skip"], "organ":"keen_eye", "effect":"收下鹰瞳骨眼"},
	"lost_fang":{"name":"猎人的遗赠", "options":["take","skip"], "organ":"wolf_fang", "effect":"收下裂喉狼牙"},
	"lost_silk":{"name":"荒村织机", "options":["take","skip"], "organ":"web_silk", "effect":"收下织网蛛丝"},
	"fog_lantern":{"name":"雾中的提灯人", "options":["upper","lower","skip"],
		"light":1.5, "dark":0.75, "ticks":120, "effect":"下波首批亮路加速50%，暗路减速25%"},
	"blind_bonesmith":{"name":"盲眼换骨师", "options":["trade","skip"], "mana":2,
		"effect":"交一枚散件和2灵，随机换回其他普通器官"},
	"gatekeeper_bet":{"name":"守门人的赌约", "options":["bet","skip"], "stake":4, "return_gold":7,
		"effect":"押4金，下波获胜且城门未受损返7金"},
	"mine_iou":{"name":"坑道里的借据", "options":["borrow","skip"], "advance":6, "debt":8,
		"effect":"预支6金，下波胜利从大厅收入扣8金"},
}


static func effect(id: String, rules: int) -> String:
	if rules==C.COMMAND_RULES:
		match id:
			"soul_bell":
				return "每波首次移动、疾走、集火或撤退加速50%，到达、目标消失或改令后结束"
			"lantern_path":
				return "引魂台占领速度+%d%%，范围内友军每秒回复量+%d%%"%[LANTERN_CAPTURE_BONUS,LANTERN_HEAL_BONUS]
	return DEFS[id].effect


static func has_relic(city: Dictionary, id: String) -> bool:
	var r: Dictionary = city.get("roguelike", {})
	return r.get("enabled", false) and id in r.relics


static func discount(city: Dictionary, id: String, price: int, minimum := 1) -> int:
	if city.phase != "prep" or not has_relic(city, id) or id in city.roguelike.prep_used:
		return 0
	return clampi(price - minimum, 0, DEFS[id].discount)


static func spend_discount(city: Dictionary, id: String, amount: int) -> void:
	if amount > 0:
		city.roguelike.prep_used[id] = amount
