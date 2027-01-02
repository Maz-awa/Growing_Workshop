class_name ShopState
extends Resource
## 单个商店的完整状态：货架、手动刷新次数与费用、商店等级与升级费用、免费刷新。
##
## **波次商店直接由 RunData 继承本类**；每个据点另存一份本类实例（见
## `RunData.outpost_shops`）。两者共享金币与模块池，但货架、刷新费、等级互不影响。
## 这样波次清场时调用 `run_data.roll_shop_offers()` 只会刷新波次商店，
## 据点商店既不跟着波次换货，也不会把刷新次数 / 费用串到别的商店。

## 商店最高等级
const SHOP_LEVEL_MAX: int = 5
const SHOP_REFRESH_BASE_COST: int = 10
const SHOP_REFRESH_COST_STEP: float = 1.5
## 商店升级费用：初始 50；之后每次升级费用 = 上一级费用 × 1.2 + 10
const SHOP_UPGRADE_BASE_COST: int = 50
const SHOP_UPGRADE_COST_MULTIPLIER: float = 1.2
const SHOP_UPGRADE_COST_ADD: int = 10
## 基础货架槽位数；实际槽位数还会受商店等级与随机奖励装置影响
const SHOP_OFFER_COUNT: int = 5
## 商店升级时，低等级模块概率的缩减比例（相对当前概率）
const SHOP_LEVEL_REDUCTION_RATIO: float = 0.4
## 概率再分配的三个目标：当前等级-2、当前等级-1、当前等级，权重 4:3:2
const SHOP_LEVEL_DISTRIBUTE_WEIGHTS: Array[int] = [4, 3, 2]

## 商店等级，默认 1，最高 5。升级后刷新概率与货架槽位数一起成长
@export var shop_level: int = 1
## 本轮随机货架：槽位数由商店等级（与随机奖励装置）决定，存 RaftConfig.resource_path。
## 空串 = 该槽已售出，等下次刷新补货。**长度必须等于当前货架槽位数**：
## 旧档缺字段是 []，而全卖光的档是等长空串，两者靠长度区分，不会把卖空误判成未初始化
@export var shop_offers: Array[String] = []
## 手动刷新次数，决定下一轮刷新费用；波次自动刷新不增加这里
@export var shop_refresh_count: int = 0
## 免费刷新次数（目前由随机奖励装置发给波次商店）；使用免费刷新不扣金币、不增加 shop_refresh_count
@export var shop_free_refreshes: int = 0
var currentShopRefreshCost: int = SHOP_REFRESH_BASE_COST
var currentShopUpgradeCost: int = SHOP_UPGRADE_BASE_COST


## 下一次手动刷新要花的金币。
func shop_refresh_cost() -> int:
	return (int)(currentShopRefreshCost * SHOP_REFRESH_COST_STEP + 5)


## 当前商店等级对应的货架槽位数
func get_shop_offer_count() -> int:
	return RunModifiers.shop_offer_count(shop_level)


## 当前这一次商店升级需要的金币
func shop_upgrade_cost() -> int:
	return maxi(currentShopUpgradeCost, 0)


## 应用一次已经付过钱的升级。**金币扣除由 ShopPanel / RunData 负责**：
## 本类不引用 RunData（RunData 反过来继承本类，互相引用会形成循环类依赖）。
## 升级只改变等级、概率和槽位数，**不会重新抽取当前货架**；
## 已有货架槽位保持不变，新增槽位用空串占位，等下次刷新/波次清场时补货。
func apply_shop_upgrade() -> bool:
	if shop_level >= SHOP_LEVEL_MAX:
		return false
	var paid_cost := shop_upgrade_cost()
	shop_level = mini(maxi(shop_level, 1) + 1, SHOP_LEVEL_MAX)
	currentShopUpgradeCost = int(round(
		float(paid_cost) * SHOP_UPGRADE_COST_MULTIPLIER + float(SHOP_UPGRADE_COST_ADD)
	))
	# 已生成过货架时只扩展槽位，保留原有商品；空货架留给 ensure_shop_offers 首次抽取
	if not shop_offers.is_empty():
		var offer_count := get_shop_offer_count()
		while shop_offers.size() < offer_count:
			shop_offers.append("")
	return true


## 计算当前商店等级下各等级的出货概率。
## 返回数组下标 0 对应 1 级模块，下标 1 对应 2 级，以此类推，和恒为 1。
##
## 升级到 X 级时：
## 1. X-2 及以下等级的现有概率各自缩减 40%（相对各自当前概率）；
## 2. 若没有符合条件的等级，则缩减 1 级概率的 40%；
## 3. 减少的总概率按 4:3:2 分给 X-2、X-1、X 级；
## 4. 1 级永远不参与分配；目标等级小于 1 或等于 1 时，
##    把它的权重去掉后按剩余权重比例分给其他目标。
func get_shop_level_probabilities() -> Array[float]:
	var probs: Array[float] = [1.0]
	for level in range(2, maxi(shop_level, 1) + 1):
		probs.resize(level)
		var freed := 0.0
		var had_eligible := false
		# 低于当前等级两级及以上：1 级到 (level-2) 级
		for index in range(level - 2):
			if probs[index] <= 0.0:
				continue
			var reduction := probs[index] * SHOP_LEVEL_REDUCTION_RATIO
			probs[index] -= reduction
			freed += reduction
			had_eligible = true
		if not had_eligible:
			var reduction := probs[0] * SHOP_LEVEL_REDUCTION_RATIO
			probs[0] -= reduction
			freed += reduction

		var target_indices: Array[int] = []
		var target_weights: Array[float] = []
		var total_weight := 0.0
		var first_target_level := level - 2
		for offset in range(SHOP_LEVEL_DISTRIBUTE_WEIGHTS.size()):
			var target_level := first_target_level + offset
			# 1 级永远不参与分配；0 级及以下同样无意义
			if target_level <= 1:
				continue
			var weight := float(SHOP_LEVEL_DISTRIBUTE_WEIGHTS[offset])
			target_indices.append(target_level - 1)
			target_weights.append(weight)
			total_weight += weight

		if total_weight <= 0.0:
			continue
		for i in target_indices.size():
			probs[target_indices[i]] += freed * target_weights[i] / total_weight
	return probs


## 随机刷新货架：从所有 price > 0 的模块里不重复抽当前货架槽位数个。
## 槽位数 = 基础槽位 + 商店等级成长 + 随机奖励装置 +2；
## 先按商店等级概率抽取等级，再在该等级剩余模块中随机取一个；
## p_required 里的路径优先放进货架（教程要保证小推进器/普通必出）。
## p_exclude_signatures 用于据点商店：抽到与波次商店 / 其他据点完全相同的
## 商品组合时重抽，避免「独立商店」开局撞货。
## 池子不足时用空串补满槽位，保证数组长度恒定。
func roll_shop_offers(
		p_configs: Array[RaftConfig],
		p_required: Array[String] = [],
		p_exclude_signatures: Array[String] = []
) -> void:
	var attempts := 0
	while true:
		_roll_shop_offers_once(p_configs, p_required)
		attempts += 1
		if p_exclude_signatures.is_empty() or attempts >= 16 \
				or not p_exclude_signatures.has(shop_signature()):
			return


func _roll_shop_offers_once(
		p_configs: Array[RaftConfig],
		p_required: Array[String]
) -> void:
	var offer_count := get_shop_offer_count()
	var pool: Array[RaftConfig] = []
	for config in p_configs:
		if config != null and config.price > 0.0 \
				and RunModifiers.can_install_category(config.category):
			pool.append(config)
	var picked: Array[RaftConfig] = []
	for required_path in p_required:
		for config in pool:
			if config.resource_path == required_path and not picked.has(config):
				picked.append(config)
				break
	var remaining: Array[RaftConfig] = []
	for config in pool:
		if not picked.has(config):
			remaining.append(config)
	remaining.shuffle()
	var probabilities := get_shop_level_probabilities()
	while picked.size() < offer_count and not remaining.is_empty():
		# 只统计“还有剩余模块”的等级；等级超过商店等级或者概率为 0 的等级权重为 0
		var level_weights: Dictionary = {}
		for config in remaining:
			var lvl := maxi(config.level, 1)
			if lvl <= probabilities.size():
				level_weights[lvl] = probabilities[lvl - 1]
		var total_weight := 0.0
		for weight in level_weights.values():
			total_weight += float(weight)

		var chosen_level := -1
		if total_weight > 0.0:
			var roll := randf() * total_weight
			var accumulated := 0.0
			for lvl in level_weights.keys():
				accumulated += float(level_weights[lvl])
				if roll < accumulated:
					chosen_level = int(lvl)
					break
		var chosen_index := -1
		if chosen_level >= 1:
			for i in remaining.size():
				if maxi(remaining[i].level, 1) == chosen_level:
					chosen_index = i
					break
		# 概率兜底：没有可用的等级权重时，从剩余池随机取
		if chosen_index < 0:
			chosen_index = randi() % remaining.size()
		picked.append(remaining[chosen_index])
		remaining.remove_at(chosen_index)

	shop_offers.clear()
	for i in mini(picked.size(), offer_count):
		shop_offers.append(picked[i].resource_path)
	while shop_offers.size() < offer_count:
		shop_offers.append("")


## 把当前货架的有效商品路径排序后拼成签名，供「不撞货」判断。
func shop_signature() -> String:
	var paths: Array[String] = []
	for path in shop_offers:
		if not path.is_empty():
			paths.append(path)
	paths.sort()
	return "|".join(paths)


## 打开商店时补一次初始货架：新档/旧档没有足够槽位，或槽里路径在当前目录里不存在时重抽。
## **全部空串（售罄）不算未初始化**：不能因为重开面板就白送一轮。
func ensure_shop_offers(
		p_configs: Array[RaftConfig],
		p_required: Array[String] = [],
		p_exclude_signatures: Array[String] = []
) -> bool:
	var offer_count := get_shop_offer_count()
	var valid_paths := {}
	for config in p_configs:
		if config != null and config.price > 0.0 \
				and RunModifiers.can_install_category(config.category):
			valid_paths[config.resource_path] = true
	if shop_offers.size() == offer_count:
		var all_valid := true
		for path in shop_offers:
			if not path.is_empty() and not valid_paths.has(path):
				all_valid = false
				break
		if all_valid:
			return false
	roll_shop_offers(p_configs, p_required, p_exclude_signatures)
	return true


## 序列化到 JSON 友好的字典。外层键由 RunData 决定（波次商店平铺，据点商店嵌套）。
func to_shop_dict() -> Dictionary:
	return {
		"shop_level": shop_level,
		"shop_offers": shop_offers.duplicate(),
		"shop_refresh_count": shop_refresh_count,
		"currentShopRefreshCost": currentShopRefreshCost,
		"currentShopUpgradeCost": currentShopUpgradeCost,
		"shop_free_refreshes": shop_free_refreshes,
	}


## 从字典还原。缺字段时按新商店默认值处理；已删除模块的槽位直接跳过。
func from_shop_dict(p_dict: Dictionary) -> void:
	var raw_level: Variant = p_dict.get("shop_level", 1)
	if raw_level is float or raw_level is int:
		shop_level = clampi(int(raw_level), 1, SHOP_LEVEL_MAX)
	else:
		shop_level = 1

	shop_offers.clear()
	var raw_offers: Variant = p_dict.get("shop_offers", [])
	if raw_offers is Array:
		for entry in raw_offers as Array:
			var offer_path := String(entry)
			if _is_retired_offer_path(offer_path):
				continue
			shop_offers.append(offer_path)

	var raw_refresh_count: Variant = p_dict.get("shop_refresh_count", 0)
	if raw_refresh_count is float or raw_refresh_count is int:
		shop_refresh_count = maxi(int(raw_refresh_count), 0)
	else:
		shop_refresh_count = 0

	var raw_refresh_cost: Variant = p_dict.get("currentShopRefreshCost", SHOP_REFRESH_BASE_COST)
	if raw_refresh_cost is float or raw_refresh_cost is int:
		currentShopRefreshCost = maxi(int(raw_refresh_cost), 0)
	else:
		currentShopRefreshCost = SHOP_REFRESH_BASE_COST

	var raw_upgrade_cost: Variant = p_dict.get("currentShopUpgradeCost", SHOP_UPGRADE_BASE_COST)
	if raw_upgrade_cost is float or raw_upgrade_cost is int:
		currentShopUpgradeCost = maxi(int(raw_upgrade_cost), 0)
	else:
		currentShopUpgradeCost = SHOP_UPGRADE_BASE_COST

	var raw_free_refreshes: Variant = p_dict.get("shop_free_refreshes", 0)
	if raw_free_refreshes is float or raw_free_refreshes is int:
		shop_free_refreshes = maxi(int(raw_free_refreshes), 0)
	else:
		shop_free_refreshes = 0


## 已从工程删除的模块不再占商店槽位。
static func _is_retired_offer_path(p_path: String) -> bool:
	return p_path.contains("/ricochet_raft/") or p_path.contains("/armor_pierce_raft/") \
		or p_path.contains("/barrage_raft/") or p_path.contains("/killshot_raft/")
