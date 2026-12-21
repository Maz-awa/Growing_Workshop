class_name ProfessionCatalog
extends RefCounted
## 职业表：主界面“开始新游戏”后的职业选择、科研职业节点与效果判断共用同一份数据。
## 领航员默认解锁、不进入科研；其余职业都需要在科研中点亮对应职业节点后解锁。
## tier 也是科研价格档位：2 阶=200，4 阶=400，5 阶=500。

const NAVIGATOR := "navigator"
const FIRE_SUPPRESSION := "fire_suppression"
const SUPER_ENTHUSIAST := "super_enthusiast"
const LAZY := "lazy"
const EXTREMIST := "extremist"
const MERCHANT := "merchant"
const COLLECTOR := "collector"
const GOLD_COLONEL := "gold_colonel"

const ALL: Array[Dictionary] = [
	{
		"id": NAVIGATOR,
		"name": "领航员",
		"first": "领",
		"tier": 0,
		"research": false,
		"sort": 0,
		"desc": "通过波次后获得（波次数×100）金币。所有武器类模块攻击速度 +10%。",
	},
	{
		"id": FIRE_SUPPRESSION,
		"name": "火力压制",
		"first": "火",
		"tier": 2,
		"research": true,
		"sort": 1,
		"desc": "武器类模块购买价格 -10%。",
	},
	{
		"id": SUPER_ENTHUSIAST,
		"name": "超武爱好者",
		"first": "超",
		"tier": 2,
		"research": true,
		"sort": 2,
		"desc": "超级武器可额外装载 2 个（同种超级武器仍最多 1 个）。",
	},
	{
		"id": LAZY,
		"name": "懒惰",
		"first": "懒",
		"tier": 2,
		"research": true,
		"sort": 3,
		"desc": "无法装载推进类模块。武器类模块攻击速度与攻击伤害 +10%，且通过波次后获得（波次数×20）金币。",
	},
	{
		"id": EXTREMIST,
		"name": "极端者",
		"first": "极",
		"tier": 4,
		"research": true,
		"sort": 4,
		"desc": "无法装载护盾类模块。武器类模块攻击速度与攻击伤害 +25%。",
	},
	{
		"id": MERCHANT,
		"name": "商人",
		"first": "商",
		"tier": 4,
		"research": true,
		"sort": 5,
		"desc": "地图每波刷出 3 个红色叉形标记，触碰后获得（波次数×50）金币。每花费 1 金币，武器类模块攻击速度与攻击伤害 +0.1%。",
	},
	{
		"id": COLLECTOR,
		"name": "收藏家",
		"first": "收",
		"tier": 5,
		"research": true,
		"sort": 6,
		"desc": "携带传家宝上限 +2（共 6 个）。",
	},
	{
		"id": GOLD_COLONEL,
		"name": "摸金上校",
		"first": "摸",
		"tier": 5,
		"research": true,
		"sort": 7,
		"desc": "每次通过波次，有（波次数×7.5%）的概率获得 1 件传家宝（只会从已解锁且当前未携带的传家宝中出现）。",
	},
]


static func get_entry(p_id: String) -> Dictionary:
	for entry in ALL:
		if String(entry["id"]) == p_id:
			return entry
	return {}


static func get_display_name(p_id: String) -> String:
	var entry := get_entry(p_id)
	return String(entry.get("name", p_id))


static func get_first_char(p_id: String) -> String:
	var entry := get_entry(p_id)
	return String(entry.get("first", "？"))


static func get_desc(p_id: String) -> String:
	var entry := get_entry(p_id)
	return String(entry.get("desc", ""))


static func get_tier(p_id: String) -> int:
	var entry := get_entry(p_id)
	return int(entry.get("tier", 0))


static func get_research_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in ALL:
		if bool(entry.get("research", false)):
			result.append(entry)
	return result


## 科研职业节点的每级出现概率：2 阶 50%、4 阶 35%、5 阶 25%
static func research_spawn_chance(p_id: String) -> float:
	match get_tier(p_id):
		2:
			return 0.5
		4:
			return 0.35
		5:
			return 0.25
		_:
			return 0.0