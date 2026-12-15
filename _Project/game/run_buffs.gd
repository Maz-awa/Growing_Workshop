class_name RunBuffs
extends RefCounted
## 每波结束后的三选一增益（类似元气骑士的天赋）
##
## 增益列表存在 RunData.buffs（static，跟金币一样全场景可读）。
## 所有系统只读这里的倍率/加成函数，不各自读数组算数——
## 以后要调数值只改这一个文件。

const DAMAGE := &"damage"
const ARMOR := &"armor"
const SPEED := &"speed"
const FIRE_RATE := &"fire_rate"
const ENERGY := &"energy"
const SHIELD := &"shield"
const HULL := &"hull"

## 每层增益的数值
const DAMAGE_PER_STACK: float = 0.20
const ARMOR_PER_STACK: float = 0.20
const SPEED_PER_STACK: float = 0.15
const FIRE_RATE_PER_STACK: float = 0.15
## 发射间隔倍率下限：叠再多也不能快到 0
const FIRE_RATE_MIN: float = 0.4
const ENERGY_PER_STACK: float = 0.20
const SHIELD_PER_STACK: float = 8.0
const HULL_PER_STACK: float = 8.0

## 每种增益最多叠 3 层；叠满后不再出现在选项里
const MAX_STACKS: int = 3
## 每次给玩家几个选项
const CHOICE_COUNT: int = 3

const CATALOG: Array[Dictionary] = [
	{
		"id": DAMAGE,
		"name": "火力强化",
		"desc": "所有炮塔弹药伤害 +20%\n（可叠加，最多 3 层）",
	},
	{
		"id": ARMOR,
		"name": "破甲强化",
		"desc": "所有炮塔弹药破甲 +20%\n（可叠加，最多 3 层）",
	},
	{
		"id": SPEED,
		"name": "弹药加速",
		"desc": "所有炮塔弹药飞行速度 +15%\n（可叠加，最多 3 层）",
	},
	{
		"id": FIRE_RATE,
		"name": "快速装填",
		"desc": "炮塔发射间隔 -15%\n（可叠加，最多 3 层）",
	},
	{
		"id": ENERGY,
		"name": "能量涌动",
		"desc": "核心与产弹模块产出能量 +20%\n（可叠加，最多 3 层）",
	},
	{
		"id": SHIELD,
		"name": "护盾扩容",
		"desc": "最大护盾 +8（立即回满）\n（可叠加，最多 3 层）",
	},
	{
		"id": HULL,
		"name": "船体加固",
		"desc": "最大生命 +8（立即回满）\n（可叠加，最多 3 层）",
	},
]


## 某一增益当前叠了几层
static func stack_count(p_id: StringName) -> int:
	var count := 0
	for buff_id in RunData.buffs:
		if buff_id == p_id:
			count += 1
	return count


## 随机抽 CHOICE_COUNT 个还没叠满的增益。池子不够就返回更少（甚至空）
static func roll_choices() -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for entry in CATALOG:
		if stack_count(entry["id"] as StringName) < MAX_STACKS:
			pool.append(entry)
	pool.shuffle()
	var result: Array[Dictionary] = []
	for i in mini(pool.size(), CHOICE_COUNT):
		result.append(pool[i])
	return result


static func damage_multiplier() -> float:
	return 1.0 + DAMAGE_PER_STACK * float(stack_count(DAMAGE))


static func armor_multiplier() -> float:
	return 1.0 + ARMOR_PER_STACK * float(stack_count(ARMOR))


static func speed_multiplier() -> float:
	return 1.0 + SPEED_PER_STACK * float(stack_count(SPEED))


static func fire_rate_multiplier() -> float:
	return maxf(1.0 - FIRE_RATE_PER_STACK * float(stack_count(FIRE_RATE)), FIRE_RATE_MIN)


static func energy_multiplier() -> float:
	return 1.0 + ENERGY_PER_STACK * float(stack_count(ENERGY))


static func shield_bonus() -> float:
	return SHIELD_PER_STACK * float(stack_count(SHIELD))


static func hull_bonus() -> float:
	return HULL_PER_STACK * float(stack_count(HULL))
