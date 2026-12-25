class_name RunModifiers
extends RefCounted
## 职业 + 携带传家宝带来的全局战斗/经济修正。
## 所有系统都从这里读，不各自翻数组算数；改动只需改这一个文件。
## 领航员/职业/传家宝的选择存在 RunData 的 static 字段（gold 的同一套做法），
## 因此木筏、子弹管理器、敌人管理器都能直接读到当前对局的配置。

const WEAPON_CATEGORY := "武器"
const SUPERWEAPON_CATEGORY := "超级武器"
const THRUSTER_CATEGORY := "推进"
const SHIELD_CATEGORY := "护盾"

const HEIRLOOM_BULLET_BAG := "bullet_bag"
const HEIRLOOM_DESPERADO := "desperado"
const HEIRLOOM_BLOOD_PACK := "blood_pack"
const HEIRLOOM_SPIDER_WEB := "spider_web"
const HEIRLOOM_COIN_FLIP := "coin_flip"
const HEIRLOOM_GREED_HAMMER := "greed_hammer"
const HEIRLOOM_BIRDCAGE := "empty_birdcage"
const HEIRLOOM_STONE_SLAB := "stone_slab"
const HEIRLOOM_CHARGE_FIELD := "charge_field"
const HEIRLOOM_FIRST_PERPETUAL := "first_perpetual"
const HEIRLOOM_DEVIL_FEAST := "devil_feast"
const HEIRLOOM_RANDOM_REWARD := "random_reward_device"
const HEIRLOOM_REST := "rest"
const HEIRLOOM_BIO_BATTERY := "bio_battery"

const BASE_HEIRLOOM_CAPACITY: int = 4
const EXTRA_HEIRLOOM_CAPACITY: int = 2
const EXTRA_SUPERWEAPONS: int = 2
const MERCHANT_PER_GOLD: float = 0.001  # 每花费 1 金币 +0.1%
const DESPERADO_SCATTER_PER_SUPER: float = 0.05
const DESPERADO_SPEED_PER_SUPER: float = 0.05
const DESPERADO_DAMAGE_PER_SUPER: float = 0.10
const CHARGE_FIELD_SHIELD_BONUS: float = 10.0
const DEVIL_FEAST_COOLDOWN_REDUCTION: float = 0.25
const GOLD_COLONEL_HEIRLOOM_CHANCE_PER_WAVE: float = 0.075
const RANDOM_REWARD_EXTRA_SHOP_SLOTS: int = 2
const RANDOM_REWARD_GOLD_PER_FREE_REFRESH: int = 200
const WAVE_GOLD_EARLY: int = 5
const WAVE_GOLD_LATE: int = 350


static func active_profession() -> String:
	return RunData.profession


static func has_profession(p_id: String) -> bool:
	return RunData.profession == p_id


static func has_heirloom(p_id: String) -> bool:
	return RunData.carried_heirlooms.has(p_id)


static func is_weapon_module(p_config: RaftConfig) -> bool:
	return p_config != null and p_config.category == WEAPON_CATEGORY


## 当前玩家船上已安装的超级武器数量；没有玩家船（测试/预览）时按 0
static func get_player_superweapon_count() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return 0
	var ship := tree.get_first_node_in_group(&"entity_player") as PlayerShip
	if ship == null or ship.raft_manager == null:
		return 0
	return ship.raft_manager.count_installed_category(SUPERWEAPON_CATEGORY)


## 武器类模块攻击速度倍率（+10% 表示攻速 ×1.10）。
## p_superweapon_count < 0 时自动查当前玩家船；测试可直接传数量。
static func weapon_attack_speed_multiplier(p_superweapon_count: int = -1) -> float:
	var bonus := 0.0
	match RunData.profession:
		ProfessionCatalog.NAVIGATOR:
			bonus += 0.10
		ProfessionCatalog.LAZY:
			bonus += 0.10
		ProfessionCatalog.EXTREMIST:
			bonus += 0.25
		ProfessionCatalog.MERCHANT:
			bonus += maxf(RunData.spent_gold, 0.0) * MERCHANT_PER_GOLD
	if has_heirloom(HEIRLOOM_DESPERADO):
		var super_count := (
			get_player_superweapon_count() if p_superweapon_count < 0 else p_superweapon_count
		)
		# 亡命之徒：超级武器达到 3 个后“攻击速度”这条生效
		if super_count >= 3:
			bonus += float(super_count) * DESPERADO_SPEED_PER_SUPER
	return 1.0 + maxf(bonus, 0.0)


## 武器类模块攻击伤害倍率
static func weapon_damage_multiplier(p_superweapon_count: int = -1) -> float:
	var bonus := 0.0
	match RunData.profession:
		ProfessionCatalog.LAZY:
			bonus += 0.10
		ProfessionCatalog.EXTREMIST:
			bonus += 0.25
		ProfessionCatalog.MERCHANT:
			bonus += maxf(RunData.spent_gold, 0.0) * MERCHANT_PER_GOLD
	if has_heirloom(HEIRLOOM_DESPERADO):
		var super_count := (
			get_player_superweapon_count() if p_superweapon_count < 0 else p_superweapon_count
		)
		# 亡命之徒：超级武器达到 5 个后“攻击伤害”这条生效
		if super_count >= 5:
			bonus += float(super_count) * DESPERADO_DAMAGE_PER_SUPER
	return 1.0 + maxf(bonus, 0.0)


## 武器类模块散射角倍率；亡命之徒在至少有 1 个超级武器时按数量减 5%/个，最低 0
static func weapon_scatter_multiplier(p_superweapon_count: int = -1) -> float:
	if not has_heirloom(HEIRLOOM_DESPERADO):
		return 1.0
	var super_count := (
		get_player_superweapon_count() if p_superweapon_count < 0 else p_superweapon_count
	)
	if super_count <= 0:
		return 1.0
	return maxf(0.0, 1.0 - float(super_count) * DESPERADO_SCATTER_PER_SUPER)


## 攻速 +10% ≈ 发射间隔 ×(1/1.10)；缓存间隔的地方乘这个系数
static func weapon_attack_interval_factor(p_superweapon_count: int = -1) -> float:
	return 1.0 / maxf(weapon_attack_speed_multiplier(p_superweapon_count), 0.05)


## 子弹袋：武器类模块每次开火额外一发完整伤害子弹
static func extra_weapon_projectiles() -> int:
	return 1 if has_heirloom(HEIRLOOM_BULLET_BAG) else 0


## 职业/额外奖励对模块价格的修正：火力压制使武器类模块 -10%；
## 额外奖励“精打细算”使所有商品 -30%
static func module_price(p_config: RaftConfig) -> int:
	if p_config == null:
		return 0
	var price := float(p_config.price)
	if has_profession(ProfessionCatalog.FIRE_SUPPRESSION) and is_weapon_module(p_config):
		price *= 0.9
	price *= RunBuffs.shop_price_multiplier()
	return int(round(price))


## 某些职业禁止装载整类模块
static func can_install_category(p_category: String) -> bool:
	if has_profession(ProfessionCatalog.LAZY) and p_category == THRUSTER_CATEGORY:
		return false
	if has_profession(ProfessionCatalog.EXTREMIST) and p_category == SHIELD_CATEGORY:
		return false
	return true


## 超级武器整船总上限：基础 3 + 超武爱好者 2
static func superweapon_limit() -> int:
	var limit := RaftManager.MAX_SUPER_WEAPONS
	if has_profession(ProfessionCatalog.SUPER_ENTHUSIAST):
		limit += EXTRA_SUPERWEAPONS
	return limit


## 可携带传家宝数量：基础 4 + 收藏家 2
static func heirloom_capacity() -> int:
	var capacity := BASE_HEIRLOOM_CAPACITY
	if has_profession(ProfessionCatalog.COLLECTOR):
		capacity += EXTRA_HEIRLOOM_CAPACITY
	return capacity


## 所有职业通过普通波次时的保底波次金币：
## 第 1~10 波：波次 × 200；第 11~16 波：波次 × 350；Boss 波不套用这条。
static func base_wave_clear_gold(p_wave_number: int) -> int:
	if p_wave_number <= 0 or p_wave_number > 16:
		return 0
	return p_wave_number * WAVE_GOLD_EARLY+25;


## 通过波次时职业/全职业保底合计的金币
static func wave_clear_gold(p_wave_number: int) -> int:
	var amount := base_wave_clear_gold(p_wave_number)
	if has_profession(ProfessionCatalog.NAVIGATOR):
		amount += p_wave_number * 5
	if has_profession(ProfessionCatalog.LAZY):
		amount += p_wave_number * 3
	return amount


## 充能力场：护盾上限 +10
static func shield_max_bonus() -> float:
	return CHARGE_FIELD_SHIELD_BONUS if has_heirloom(HEIRLOOM_CHARGE_FIELD) else 0.0


## 充能力场：每次通过波次恢复 50% 护盾（按护盾上限）
static func wave_clear_shield_fraction() -> float:
	return 0.5 if has_heirloom(HEIRLOOM_CHARGE_FIELD) else 0.0


## 魔鬼所享：所有冷却 -25%（只作用在冷却计时，不改 run_interval 的周期产出）
static func devil_feast_cooldown_reduction() -> float:
	return DEVIL_FEAST_COOLDOWN_REDUCTION if has_heirloom(HEIRLOOM_DEVIL_FEAST) else 0.0


## 随机奖励装置：商店货架 +2 格
## 初始 5 格；1→2 级 +2；2→3 级改为 +2（旧版为 +1）；3 级之后每级 +1
## 即：5、7、9、10、11……
static func shop_offer_count(p_shop_level: int = 1) -> int:
	var count := RunData.SHOP_OFFER_COUNT
	var level := maxi(p_shop_level, 1)
	if level == 2:
		count += 2
	elif level >= 3:
		count += 4 + (level - 3)
	if has_heirloom(HEIRLOOM_RANDOM_REWARD):
		count += RANDOM_REWARD_EXTRA_SHOP_SLOTS
	return count


## 随机奖励装置：每波次开始，每持有 200 金币获得 1 次免费刷新（向下取整）
static func free_shop_refreshes_on_wave_start(p_gold: float) -> int:
	if not has_heirloom(HEIRLOOM_RANDOM_REWARD):
		return 0
	return int(floor(maxf(p_gold, 0.0) / float(RANDOM_REWARD_GOLD_PER_FREE_REFRESH)))


## 摸金上校：通过波次后获得已解锁传家宝的概率 = 波次数 × 7.5%（封顶 100%）
static func gold_colonel_heirloom_chance(p_wave_number: int) -> float:
	if not has_profession(ProfessionCatalog.GOLD_COLONEL):
		return 0.0
	return clampf(float(maxi(p_wave_number, 0)) * GOLD_COLONEL_HEIRLOOM_CHANCE_PER_WAVE, 0.0, 1.0)


## 采血包：每次通过波次恢复 10% 最大生命
static func wave_clear_heal_fraction() -> float:
	return 0.10 if has_heirloom(HEIRLOOM_BLOOD_PACK) else 0.0


## 石板：击杀敌人恢复 5% 最大生命
static func kill_heal_fraction() -> float:
	return 0.05 if has_heirloom(HEIRLOOM_STONE_SLAB) else 0.0


## 商人标记单次奖励：波次数 × 50
static func merchant_mark_gold(p_wave_number: int) -> int:
	return p_wave_number * 50 if has_profession(ProfessionCatalog.MERCHANT) else 0


## 贪婪之锤：击杀敌人额外获得（波次数 × 10）金币
static func greed_hammer_gold(p_wave_number: int) -> int:
	return p_wave_number * 10 if has_heirloom(HEIRLOOM_GREED_HAMMER) else 0


## 空荡的鸟笼 / 安息：无人机上限各 +1（可叠加）
static func drone_capacity_bonus() -> int:
	var bonus := 0
	if has_heirloom(HEIRLOOM_BIRDCAGE):
		bonus += 1
	if has_heirloom(HEIRLOOM_REST):
		bonus += 1
	return bonus


## 安息：每次补充无人机时，可多补充 1 架
static func drone_replenish_bonus() -> int:
	return 1 if has_heirloom(HEIRLOOM_REST) else 0