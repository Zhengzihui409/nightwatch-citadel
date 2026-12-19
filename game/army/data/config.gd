extends RefCounted
## 雾谷五波试算。所有时间以模拟步计，位置以逻辑像素计。
const TICK_HZ := 20 # 步/秒
const STEP := 1.0 / TICK_HZ # 秒/步
const CITY_TIME_SCALE := 0.25
const WINDOW := 60 * TICK_HZ # 步，生产窗右开
const MAP_WIDTH := 1000.0 # 像素
const GATE_X := 80.0 # 像素
const BARRACKS_X := 800.0 # 像素
const CAMP_X := 920.0 # 像素
const LANE_TOP := 0 # 路号
const LANE_BOTTOM := 1 # 路号
const LANE_Y := [245.0, 455.0] # 像素
const BRIDGE_LEFT := 450.0 # 像素
const BRIDGE_RIGHT := 550.0 # 像素
const DROP_MIN := 95.0 # 像素
const NEAR_END := 220.0 # 像素
const MID_END := 560.0 # 像素
const DANGER_WARN_X := MID_END
const DANGER_CRIT_X := NEAR_END + 40.0
const DANGER_APPROACH_X := DANGER_WARN_X + 100.0 # 兵力落后时提前预警，像素
const DANGER_HIT_TICKS := 3 * TICK_HZ
const DROP_MAX := BARRACKS_X - 40.0 # 像素，留出敌方出生区
const MID_CHANNEL := 2 * TICK_HZ # 步
const FAR_CHANNEL := 4 * TICK_HZ # 步
const FRONT_WIDTH := 4 # 每侧同时近战只数
const ROW_GAP := 18.0 # 像素，候补排间距
const FILE_GAP := 9.0 # 像素，队列纵向间距
const GUARD_RADIUS := 175.0 # 像素，驻守迎敌距离
const MELEE := 32.0 # 像素，贴身距离
const SUPPRESS_LIMIT := 12 * TICK_HZ # 步/路
const GATE_HP := 800 # 点
const MIGRATION_REPAIR_RATIO := 0.30 # 迁城免费修复已损门血的比例，向上取整
const CAMP_HP := 1100 # 点
const POST_HP := 160 # 点，摧毁守备后通过
const MANA_CAP := 60 # 点
const START_MANA := 35 # 点
# 规则 11 暂定经济。最低整批价也高于三级熔炉整批返灵。
const SUPPLY_RULES := 11
const FLAG_RULES := 12
const TACTICS_RULES := 13
const FIELD_RULES := 14
const OPENING_RULES := 15
const WALL_RULES := 16
const COMMAND_RULES := 17
const WALL_VERSIONS := [WALL_RULES, COMMAND_RULES]
const FIELD_VERSIONS := [FIELD_RULES, OPENING_RULES, WALL_RULES, COMMAND_RULES]
const CHAPTER_VERSIONS := [8,9,10,SUPPLY_RULES,FLAG_RULES,TACTICS_RULES] + FIELD_VERSIONS
const ALTAR_REGEN_BONUS := 25 # 占有引魂台时自然回灵加速，百分数
const ALTAR_HEAL_PCT := 0.04 # 每秒按当前生命上限回复的比例
const RETALIATE_CD := 2 * TICK_HZ # 步，反击切换目标的最短间隔
const RETALIATE_TICKS := 5 * TICK_HZ # 步，最后一次受击后追击时间
const LORD_SKILLS := {
	"warden":{"name":"城火壁垒","ticks":4*TICK_HZ,"radius":104.0,"reduction":0.40},
	"stitcher":{"name":"续魂针","ticks":5*TICK_HZ,"heal":0.20},
	"harbinger":{"name":"破阵号角","ticks":5*TICK_HZ,"speed":1.35,"frequency":1.20},
}
const SCOUT_LEAD := 10*TICK_HZ
const POUNCE_WINDUP := 2*TICK_HZ
const POUNCE_MIN_X := 260.0 # 像素，已贴近时不再蓄力
const SCREEN_GAP := 82.0
const RAID_RALLY := 4*TICK_HZ
const FLAG_LIMIT := 4
const PRECISE_SPEED := 0.35
const REAR_GAP := 54.0 # 远程集结间距，像素
const SUPPLY_PERIOD := 8 # 步/灵
const SUPPLY_COST := {"skeleton":7,"spider":8,"archer":8,"wolf":8,"bat":8,
	"iron_guard":10,"brute":12,"necromancer":11,"wraith":9}
const TELEPORT_PER_UNIT := 3 # 灵/人
const SUPPLY_FLOOR := 10
const STOCK_BATCHES := [2,3,4]
const COURTYARD_TICKS := 2 * TICK_HZ
const MANA_PERIOD := 2 * TICK_HZ # 步/点
const KILL_BUDGET := 8 # 每波击杀入账上限，点
const RECYCLE_RATE := 0.10 # 单只参考价比例
const RECYCLE_CAP := 0.10 # 灵力上限比例
const REMOVE_COST := 4 # 灵力点/件
const LOAD_TIME := 25 # 每超载一点的间隔增幅，百分数
const LOAD_COST := 30 # 每超载一点的费用增幅，百分数
const BASE_PERIOD := 6 * TICK_HZ # 步/批
const BASE_COST := 10 # 灵力点/批
const CAPACITY := 1 # 负荷点
const ROOT := 2 * TICK_HZ # 步
const SLOW := 3 * TICK_HZ # 步，定身结束后
const SLOW_SPEED := 0.5 # 移速倍率
const FANG_THRESHOLD := 0.4 # 初始满血比例
const FANG_DAMAGE := 1.5 # 伤害倍率
const WING_SPEED := 1.25 # 移速倍率
const SPLIT_COUNT := 2 # 只/次
# 每行依次为生命（点）、伤害（点）、攻击间隔（步）、移速（像素/秒）、
# 射程（像素）、稳定时间（秒）、每秒衰败（初始生命比例，0 表示无衰败）。
const STATS := {
	"skeleton": [125, 25, 18, 48.0, MELEE, 30, 0.10],
	"spider": [42, 31, 13, 44.0, 155.0, 34, 0.10],
	"bone_thrall": [34, 12, 18, 55.0, MELEE, 9, 0.25],
	"bone_guard": [65, 10, 22, 28.0, MELEE, 0, 0.0],
	"armored": [185, 20, 25, 25.0, MELEE, 0, 0.0],
	"archer": [60, 15, 23, 32.0, 145.0, 0, 0.0],
	"wolf": [68, 13, 20, 112.0, MELEE, 0, 0.0],
	"bat": [46, 16, 14, 98.0, MELEE, 26, 0.10],
	"iron_guard": [245, 24, 23, 38.0, MELEE, 34, 0.10],
	"brute": [260, 62, 32, 33.0, MELEE, 32, 0.10],
	"necromancer": [78, 18, 24, 36.0, 175.0, 34, 0.10],
	"wraith": [54, 15, 16, 92.0, 38.0, 26, 0.10],
	"enemy_mage": [86, 16, 26, 30.0, 165.0, 0, 0.0],
	"enemy_wraith": [70, 14, 18, 84.0, 36.0, 0, 0.0],
	"enemy_spider": [72, 16, 20, 40.0, 145.0, 0, 0.0],
	"enemy_brute": [320, 35, 32, 27.0, MELEE, 0, 0.0],
	"boss_alpha_wolf": [1040, 36, 16, 105.0, MELEE, 0, 0.0],
	"boss_broodmother": [980, 30, 21, 37.0, 165.0, 0, 0.0],
	"boss_iron_colossus": [1420, 56, 32, 26.0, MELEE, 0, 0.0],
	"boss_crypt_lich": [1300, 35, 23, 35.0, 180.0, 0, 0.0],
	"boss_monarch": [1850, 68, 28, 35.0, MELEE, 0, 0.0],
}
# 共用敌我编号的兵种仅我方有稳定期（秒）和每秒衰败率。
const FRIENDLY_DECAY := {"wolf": [28, 0.10], "archer": [32, 0.10]}
const PLATE_REDUCTION := 0.25 # 减伤比例
const EYE_RATE := 1.15 # 攻频倍率
const EYE_RANGE := 45.0 # 像素
const HEART_HP := 1.40 # 生命倍率
const HEART_STABLE := 8 * TICK_HZ # 步
const POISON_TICKS := 3 * TICK_HZ # 步
const POISON_DAMAGE := 7 # 点/秒
const LEECH := 0.30 # 回复比例
const REFLECT := 0.25 # 反伤比例
const SLAM_PERIOD := 5 * TICK_HZ # 步
const SLAM_WARNING := TICK_HZ # 步
const SLAM_RADIUS := 125.0 # 像素
const SLAM_DAMAGE := 44 # 点/只

# V0.10 雾谷。倍率按百分数，生命、预算和每座建筑的收入分别向上取整。
const DIFFICULTIES := {"normal":{"name":"普通", "threat":100, "boss_hp":100, "income":100},
	"blood_moon":{"name":"血月试炼", "threat":120, "boss_hp":120, "income":115}}
const HOLD_LIMIT := 55 * TICK_HZ
const ELITE_THREAT := 120
const ELITE_BOUNTY := 6
const BOSS_SUMMON := {
	"boss_alpha_wolf":{"guard":"wolf", "period":10 * TICK_HZ},
	"boss_broodmother":{"guard":"enemy_spider", "period":11 * TICK_HZ},
	"boss_crypt_lich":{"guard":"bone_guard", "period":10 * TICK_HZ},
}
const GUARDS_PER_CALL := 2
const GUARD_CALL_LIMIT := 3
const LICH_HEAL_RADIUS := 225.0
const LICH_HEAL := 36
const SLAM_BOSSES := ["boss_iron_colossus","boss_monarch"]
const COLOSSUS_WARNING := 24 # 1.2 秒
const ENRAGE_THRESHOLD := 0.50
const ENRAGE_PERIOD := 0.75
const ENRAGE_RADIUS := 145.0

const START_GOLD := 20 # 金
const PLOTS := 3 # 块
const PRICES := { # 各级购置或升至该级费用（金）
	"hall": [0, 20, 32], "workshop": [0], "mine": [12, 16, 24],
	"altar": [12, 15, 22], "barrack": [20, 14, 22], "morgue": [8, 12, 18],
	"furnace": [18, 22, 26],
}
const HALL_INCOME := [16, 24, 34] # 金/波
const MINE_INCOME := [8, 15, 24] # 金/波
const ALTAR_CAP := [10, 20, 30] # 灵力点
const ALTAR_REGEN := [20, 40, 65] # 自然回复速度增幅百分数
const BARRACK_RATE := [100, 88, 78] # 出兵间隔百分数
const MORGUE_SIZE := [1, 2, 3] # 具
const REPAIR_HP := 100 # 点/次
const REPAIR_PRICE := 6 # 金/次，按实际修复比例向上取整
const EXTRACT := 8 # 灵力/件
const REVIVE := 18 # 灵力/张
const ABANDON := 4 # 金/具
const REMAINS_MAX := 2 # 具/波
const CHOICES := 3 # 张/波
const DEFAULT_SEED := 1214
const SIEGE_LIMIT := 75 * TICK_HZ # 步
const CAMP_HEALTH := [850, 950, CAMP_HP, 1400, 1200] # 点/波
# 秒、路号、兵种、只数。同路计划严格递增。末波首领固定不受压制。
const PLANS := [
	[[0,0,"bone_guard",3], [0,1,"bone_guard",3], [8,1,"archer",2], [12,0,"armored",2],
	[20,1,"bone_guard",3], [26,0,"archer",3], [35,1,"wolf",3], [43,0,"armored",2], [55,1,"bone_guard",4]],
	[[0,0,"wolf",3], [0,1,"armored",2], [3,1,"archer",3], [8,0,"enemy_spider",2],
	[15,0,"wolf",4], [18,1,"bone_guard",4], [25,0,"enemy_spider",3], [30,1,"armored",2],
	[38,0,"wolf",4], [47,1,"archer",3], [56,0,"enemy_spider",3]],
	[[0,0,"bone_guard",4], [0,1,"bone_guard",1], [6,0,"bone_guard",3], [11,0,"armored",2],
	[18,0,"armored",1], [21,0,"archer",3], [26,0,"archer",2], [30,0,"bone_guard",4],
	[32,1,"wolf",5], [36,1,"wolf",3], [43,1,"armored",2], [52,0,"bone_guard",2], [58,1,"wolf",3]],
	[[0,0,"armored",3], [0,1,"bone_guard",5], [5,1,"enemy_spider",2], [10,0,"archer",4],
	[17,1,"enemy_brute",1], [23,0,"enemy_brute",1], [30,1,"wolf",5], [40,0,"armored",3],
	[48,1,"archer",3], [54,0,"enemy_brute",2], [62,1,"wolf",5]],
	[[0,0,"armored",2], [0,1,"armored",3], [6,1,"archer",3], [12,0,"boss_monarch",1],
	[16,1,"wolf",5], [20,0,"enemy_spider",2], [27,1,"armored",3], [36,0,"enemy_brute",2],
	[42,1,"archer",4], [54,1,"wolf",6]],
]
