class_name RunBuffs
extends RefCounted
## 每波结束后的三选一普通增益，以及每 5 波额外一次的奖励池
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

# 每 5 波额外奖励选择（每条只能选一次）
const EXTRA_KILL_HEAL := &"extra_kill_heal"
const EXTRA_STATUS_DAMAGE := &"extra_status_damage"
const EXTRA_BURN_DOUBLE := &"extra_burn_double"
const EXTRA_PRODUCTION_SPEED := &"extra_production_speed"
const EXTRA_ATTACK_COOLDOWN := &"extra_attack_cooldown"
const EXTRA_CHARGE_ENERGY := &"extra_charge_energy"
const EXTRA_APOPTOSIS_DOUBLE := &"extra_apoptosis_double"
const EXTRA_GROWTH_COEFF := &"extra_growth_coeff"
const EXTRA_ENEMY_PRESSURE := &"extra_enemy_pressure"
const EXTRA_PERIODIC_HEAL := &"extra_periodic_heal"
const EXTRA_GOLD_DAMAGE := &"extra_gold_damage"
const EXTRA_LOW_HP_DAMAGE := &"extra_low_hp_damage"
const EXTRA_WAVE_DAMAGE := &"extra_wave_damage"
const EXTRA_BOUNTY := &"extra_bounty"
const EXTRA_SHOP_DISCOUNT := &"extra_shop_discount"
const EXTRA_PROCESSOR_ENERGY := &"extra_processor_energy"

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
## 额外奖励“缓慢再生”的间隔（秒）
const PERIODIC_HEAL_INTERVAL: float = 3.0

## 每 5 波额外奖励池；和普通三选一分池，选中后不再出现
const EXTRA_CATALOG: Array[Dictionary] = [
	{
		"id": EXTRA_KILL_HEAL,
		"name": "击杀回充",
		"desc": "击杀敌人时，回复 3 点生命与 3 点护盾。",
	},
	{
		"id": EXTRA_STATUS_DAMAGE,
		"name": "异常增伤",
		"desc": "敌人每带有一种异常状态，受到的伤害 +30%。\n（灼燃 / 凋亡 / 蔓生 / 脆弱各算一种）",
	},
	{
		"id": EXTRA_BURN_DOUBLE,
		"name": "灼燃翻倍",
		"desc": "灼燃的伤害翻倍。",
	},
	{
		"id": EXTRA_PRODUCTION_SPEED,
		"name": "生产加速",
		"desc": "所有生产模块生产速度 +50%。",
	},
	{
		"id": EXTRA_ATTACK_COOLDOWN,
		"name": "超频装填",
		"desc": "所有攻击模块冷却减半。",
	},
	{
		"id": EXTRA_CHARGE_ENERGY,
		"name": "充能增效",
		"desc": "所有带储能池的模块获得的能量 +50%。\n（不含纯转化金币/护盾模块）",
	},
	{
		"id": EXTRA_APOPTOSIS_DOUBLE,
		"name": "凋亡增幅",
		"desc": "凋亡爆炸伤害翻倍。",
	},
	{
		"id": EXTRA_GROWTH_COEFF,
		"name": "蔓生增幅",
		"desc": "蔓生伤害系数 +0.2。",
	},
	{
		"id": EXTRA_ENEMY_PRESSURE,
		"name": "重围",
		"desc": "场上每个敌人使玩家受到的伤害 -7%。\n（最多减免 90%）",
	},
	{
		"id": EXTRA_PERIODIC_HEAL,
		"name": "缓慢再生",
		"desc": "每 3 秒回复 1 点生命。",
	},
	{
		"id": EXTRA_GOLD_DAMAGE,
		"name": "金币即力量",
		"desc": "每持有 1 金币，所有伤害 +1%。",
	},
	{
		"id": EXTRA_LOW_HP_DAMAGE,
		"name": "背水一战",
		"desc": "已损失的生命比例每 1%，伤害 +1%。\n（最多 +100%）",
	},
	{
		"id": EXTRA_WAVE_DAMAGE,
		"name": "越战越勇",
		"desc": "每通过一波，所有伤害 +5%。",
	},
	{
		"id": EXTRA_BOUNTY,
		"name": "赏金猎人",
		"desc": "击杀敌人获得的金币翻倍。",
	},
	{
		"id": EXTRA_SHOP_DISCOUNT,
		"name": "精打细算",
		"desc": "商店所有模块价格 -30%。",
	},
	{
		"id": EXTRA_PROCESSOR_ENERGY,
		"name": "加工大师",
		"desc": "弹药每经过一个加工模块，能量 +10%。",
	},
]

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
	var multiplier := 1.0 + DAMAGE_PER_STACK * float(stack_count(DAMAGE))
	# 额外奖励的金币/低血量/波次增伤都作用于攻击伤害
	return multiplier * extra_outgoing_damage_multiplier()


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


# ---- 每 5 波额外奖励 ----

static func is_extra_reward(p_id: StringName) -> bool:
	for entry in EXTRA_CATALOG:
		var id := entry["id"] as StringName
		if id == p_id:
			return true
	return false


## 额外奖励只能选一次：只抽还没选过的
static func roll_extra_choices() -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for entry in EXTRA_CATALOG:
		if stack_count(entry["id"] as StringName) == 0:
			pool.append(entry)
	pool.shuffle()
	var result: Array[Dictionary] = []
	for i in mini(pool.size(), CHOICE_COUNT):
		result.append(pool[i])
	return result


static func _extra_has(p_id: StringName) -> bool:
	return stack_count(p_id) > 0


static func kill_restore_amount() -> float:
	return 3.0 if _extra_has(EXTRA_KILL_HEAL) else 0.0


static func status_damage_bonus_per_type() -> float:
	return 0.30 if _extra_has(EXTRA_STATUS_DAMAGE) else 0.0


static func burn_damage_multiplier() -> float:
	return 2.0 if _extra_has(EXTRA_BURN_DOUBLE) else 1.0


static func production_speed_multiplier() -> float:
	return 1.5 if _extra_has(EXTRA_PRODUCTION_SPEED) else 1.0


static func attack_cooldown_multiplier() -> float:
	return 0.5 if _extra_has(EXTRA_ATTACK_COOLDOWN) else 1.0


## 充能模块吸收弹药/外部加能量时的倍率
static func stored_energy_gain_multiplier() -> float:
	return 1.5 if _extra_has(EXTRA_CHARGE_ENERGY) else 1.0


static func apoptosis_explosion_multiplier() -> float:
	return 2.0 if _extra_has(EXTRA_APOPTOSIS_DOUBLE) else 1.0


static func growth_damage_bonus() -> float:
	return 0.2 if _extra_has(EXTRA_GROWTH_COEFF) else 0.0


## 玩家每有一个敌人在场减少 7% 受伤，最多 90%
static func player_damage_taken_multiplier(p_enemy_count: int) -> float:
	if not _extra_has(EXTRA_ENEMY_PRESSURE):
		return 1.0
	var reduction := clampf(float(maxi(p_enemy_count, 0)) * 0.07, 0.0, 0.9)
	return 1.0 - reduction


static func periodic_heal_amount() -> float:
	return 1.0 if _extra_has(EXTRA_PERIODIC_HEAL) else 0.0


## 金币即力量：每持有 1 金币，伤害 +1%
static func gold_damage_multiplier() -> float:
	if not _extra_has(EXTRA_GOLD_DAMAGE):
		return 1.0
	return 1.0 + floor(maxf(RunData.gold, 0.0)) * 0.01


## 背水一战：已损失的生命比例每 1%，伤害 +1%（最多 +100%）
static func low_hp_damage_multiplier() -> float:
	if not _extra_has(EXTRA_LOW_HP_DAMAGE):
		return 1.0
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return 1.0
	var player := tree.get_first_node_in_group(&"entity_player") as PlayerShip
	if player == null or player.stats == null or player.stats.max_hp <= 0.0:
		return 1.0
	var missing_ratio := clampf(
		1.0 - player.stats.hp / player.stats.max_hp,
		0.0,
		1.0
	)
	return 1.0 + missing_ratio


## 越战越勇：每通过一波，伤害 +5%
static func wave_damage_multiplier() -> float:
	if not _extra_has(EXTRA_WAVE_DAMAGE):
		return 1.0
	var cleared := maxi(RunData.current_wave_number - 1, 0)
	return 1.0 + float(cleared) * 0.05


## 所有“额外增伤”类奖励合并后的攻击伤害倍率
static func extra_outgoing_damage_multiplier() -> float:
	return gold_damage_multiplier() * low_hp_damage_multiplier() * wave_damage_multiplier()


## 赏金猎人：击杀获得金币翻倍
static func kill_gold_multiplier() -> float:
	return 2.0 if _extra_has(EXTRA_BOUNTY) else 1.0


## 精打细算：商店价格 -30%
static func shop_price_multiplier() -> float:
	return 0.7 if _extra_has(EXTRA_SHOP_DISCOUNT) else 1.0


## 加工大师：弹药每经过一个加工模块，能量 +10%
static func processing_energy_multiplier() -> float:
	return 1.1 if _extra_has(EXTRA_PROCESSOR_ENERGY) else 1.0
