extends Node
## 科研进度（autoload: ResearchManager）。
##
## 与主存档分离，保存在 user://research.json：
## - 每次对局结束（死亡 / 击败 BOSS 通关）获得科研点；
## - 科研点是跨局、跨存档的全局资源，开始新游戏不会清空；
## - 每次只生成当前科研等级的一棵树；从中心支点开始，必须点亮内侧相邻支点
##   才能解锁外侧支点；当一个树里所有支点都被点亮或侵蚀后，升级并重新生成。
##
## 支点数量公式（用户委托“想一个非常复杂的公式”，第 1 级必须为 6）：
##   n(L) = 6 + ceil(0.7 * (L-1)^1.4) + floor((L-1)^2 / 12) + floor((L-1) / 5)
## 前 10 级为：6, 7, 8, 10, 12, 16, 19, 22, 25, 29。
## 第 10 级起触发侵蚀：点亮第 6 个支点后，每次点亮一个支点会额外吞噬一个
## 最末端（无剩余子支点、离中心最远）未点亮支点；被侵蚀的支点不再需要点亮。
##
## 传家宝（不是配件）：子弹袋 2 阶（100 点）、亡命之徒 5 阶（250 点），
## 每级生成树时每个尚未拥有的传家宝独立判定一次：
##   p = (1 - 品阶 * 5%) * (科研等级 * 5%)
## 一级最多各出现一次，所以一级可能刷出 0~2 个；首次点亮后解锁、不再出现。

const SAVE_PATH: String = "user://research.json"
const HEIRLOOM_DIR: String = "res://_Project/research/heirlooms"
const SAVE_VERSION: int = 4
const STARTING_LEVEL: int = 1
const START_NODE_COUNT: int = 6
## 普通品质（品阶 1）的单价；品阶每 +1，单价 +50（所有项目解锁成本已减半）
const QUALITY_BASE_COST: int = 50
## 每局科研点结算倍率（用户要求：每局收益提升 1 倍）
const RUN_REWARD_MULTIPLIER: float = 2.0
## 科研等级达到 10 后触发侵蚀；点亮第 6 个支点开始，之后每次点亮都吞噬一个
const EROSION_START_LEVEL: int = 10
const EROSION_AFTER_CLICKS: int = 6
## 品阶显示名（普通支点用；传家宝的“2 阶 / 5 阶”来自 HeirloomConfig.tier）
const QUALITY_NAMES: Array[String] = ["普通", "精良", "稀有", "史诗", "传说"]
## 传家宝每级的出现率公式步长：p = (1 - 品阶*5%) * (等级*5%)
const HEIRLOOM_TIER_CHANCE_STEP: float = 0.05
const HEIRLOOM_LEVEL_CHANCE_STEP: float = 0.05

var _level: int = STARTING_LEVEL
var _points: int = 0
var _total_earned: int = 0
var _nodes: Array[Dictionary] = []
## 传家宝定义（从 res://_Project/research/heirlooms 扫描）
var _heirlooms: Array[HeirloomConfig] = []
var _heirlooms_by_id: Dictionary = {}
## 已解锁的传家宝 id；已拥有的不再进入随机刷新池
var _owned_heirlooms: Array[String] = []
## 已解锁的职业 id（领航员默认解锁，不在这个列表里）；解锁后不再进入随机刷新池
var _unlocked_professions: Array[String] = []


func _ready() -> void:
	_load_heirlooms()
	_load_progress()


# ---- 支点数量与品质 ----

## 当前等级树的支点数量。第 1 级固定 6 个；增长公式见文件头。
func node_count_for_level(p_level: int) -> int:
	var t := float(maxi(p_level, 1) - 1)
	var a := ceilf(0.7 * pow(t, 1.4))
	var b := floorf((t * t) / 12.0)
	var c := floorf(t / 5.0)
	return START_NODE_COUNT + int(a + b + c)


## 支点单价：普通 50，品阶每提高一阶 +50
func get_node_cost(p_quality: int) -> int:
	return QUALITY_BASE_COST * maxi(p_quality, 1)


func get_quality_name(p_quality: int) -> String:
	var index := maxi(p_quality, 1) - 1
	if index >= 0 and index < QUALITY_NAMES.size():
		return QUALITY_NAMES[index]
	return "品阶 %d" % p_quality


# ---- 传家宝 ----

## 扫描传家宝定义。新增传家宝只需往目录里放一个 HeirloomConfig .tres 和图片
func _load_heirlooms() -> void:
	_heirlooms.clear()
	_heirlooms_by_id.clear()
	for entry in ResourceLoader.list_directory(HEIRLOOM_DIR):
		if entry.ends_with("/") or not entry.ends_with(".tres"):
			continue
		var cfg := load(HEIRLOOM_DIR.path_join(entry)) as HeirloomConfig
		if cfg == null or cfg.id.is_empty():
			continue
		_heirlooms.append(cfg)
	_heirlooms.sort_custom(func(p_a: HeirloomConfig, p_b: HeirloomConfig) -> bool:
		if p_a.sort_order != p_b.sort_order:
			return p_a.sort_order < p_b.sort_order
		return p_a.id < p_b.id
	)
	for cfg in _heirlooms:
		_heirlooms_by_id[cfg.id] = cfg


func get_heirlooms() -> Array[HeirloomConfig]:
	return _heirlooms.duplicate()


func get_heirloom(p_id: String) -> HeirloomConfig:
	return _heirlooms_by_id.get(p_id, null) as HeirloomConfig


func get_owned_heirlooms() -> Array[String]:
	return _owned_heirlooms.duplicate()


func get_owned_heirloom_count() -> int:
	return _owned_heirlooms.size()


func is_heirloom_owned(p_id: String) -> bool:
	return _owned_heirlooms.has(p_id)


# ---- 职业解锁 ----

func get_unlocked_professions() -> Array[String]:
	return _unlocked_professions.duplicate()


func is_profession_unlocked(p_id: String) -> bool:
	# 领航员默认解锁，不参与科研
	if p_id == ProfessionCatalog.NAVIGATOR:
		return true
	return _unlocked_professions.has(p_id)


## 科研职业节点的每级出现率：2 阶 50%、4 阶 35%、5 阶 25%
func get_profession_spawn_chance(p_id: String) -> float:
	return ProfessionCatalog.research_spawn_chance(p_id)


## 每级生成树时该传家宝独立判定一次的出现率：p = (1 - 品阶*5%) * (科研等级*5%)
func get_heirloom_spawn_chance(p_id: String, p_tree_level: int) -> float:
	var cfg := get_heirloom(p_id)
	if cfg == null:
		return 0.0
	var p := (1.0 - float(cfg.tier) * HEIRLOOM_TIER_CHANCE_STEP) \
		* (float(maxi(p_tree_level, 1)) * HEIRLOOM_LEVEL_CHANCE_STEP)
	return clampf(p, 0.0, 1.0)


func is_erosion_active() -> bool:
	return _level >= EROSION_START_LEVEL


# ---- 对局结算 ----

## 科研点公式：((波次 * 10) + floor(金币 / 1000) + (击败 BOSS ? 200 : 0)) × 2
func calculate_run_reward(p_waves: int, p_gold: float, p_boss_killed: bool) -> int:
	var reward := maxi(p_waves, 0) * 10
	reward += int(floor(maxf(p_gold, 0.0) / 1000.0))
	if p_boss_killed:
		reward += 200
	return int(round(float(reward) * RUN_REWARD_MULTIPLIER))


## 对局结束时调用：把本局奖励加进全局科研点并立即落盘，返回实际获得值
func award_run_reward(p_waves: int, p_gold: float, p_boss_killed: bool) -> int:
	var reward := calculate_run_reward(p_waves, p_gold, p_boss_killed)
	if reward <= 0:
		return 0
	_points += reward
	_total_earned += reward
	_save_progress()
	return reward


# ---- 只读查询 ----

func get_level() -> int:
	return _level


func get_points() -> int:
	return _points


func get_total_earned() -> int:
	return _total_earned


func get_nodes() -> Array[Dictionary]:
	return _nodes.duplicate(true)


func get_node_count() -> int:
	return _nodes.size()


func get_clicked_count() -> int:
	var count := 0
	for node in _nodes:
		if bool(node["clicked"]):
			count += 1
	return count


func get_eroded_count() -> int:
	var count := 0
	for node in _nodes:
		if bool(node["eroded"]):
			count += 1
	return count


## 当前还未点亮、也未被侵蚀的支点数量（归零即进入下一级）
func get_unresolved_count() -> int:
	var count := 0
	for node in _nodes:
		if not bool(node["clicked"]) and not bool(node["eroded"]):
			count += 1
	return count


## 是否已从内侧解锁：中心永远可点；其余支点要求父支点已点亮
func is_node_unlocked(p_node_id: int) -> bool:
	if p_node_id < 0 or p_node_id >= _nodes.size():
		return false
	var node: Dictionary = _nodes[p_node_id]
	var parent := int(node["parent"])
	if parent < 0:
		return true
	if parent >= _nodes.size():
		return false
	return bool((_nodes[parent] as Dictionary)["clicked"])


# ---- 点击支点 ----

## 尝试点亮一个支点。返回：
## { ok, reason, cost, eroded(被侵蚀的支点 id，-1 表示没有), completed, old_level, new_level,
##   heirloom(本次新获得的传家宝 id，空串表示没有), heirloom_name }
func try_click_node(p_node_id: int) -> Dictionary:
	var result := {
		"ok": false,
		"reason": "",
		"cost": 0,
		"eroded": -1,
		"completed": false,
		"old_level": _level,
		"new_level": _level,
		"heirloom": "",
		"heirloom_name": "",
		"profession": "",
		"profession_name": "",
	}
	if p_node_id < 0 or p_node_id >= _nodes.size():
		result["reason"] = "无效的支点"
		return result
	var node: Dictionary = _nodes[p_node_id]
	if bool(node["eroded"]):
		result["reason"] = "这个支点已经被侵蚀了"
		return result
	if bool(node["clicked"]):
		result["reason"] = "这个支点已经点亮了"
		return result
	if not is_node_unlocked(p_node_id):
		result["reason"] = "需要先点亮与它相连的内侧支点"
		return result
	var cost := get_node_cost(int(node["quality"]))
	if _points < cost:
		result["reason"] = "科研点不足：需要 %d，现有 %d" % [cost, _points]
		return result

	_points -= cost
	node["clicked"] = true
	_nodes[p_node_id] = node
	result["cost"] = cost

	# 传家宝：首次点亮即解锁，之后的树不再刷出它
	var heirloom_id := String(node.get("heirloom", ""))
	if not heirloom_id.is_empty() and not _owned_heirlooms.has(heirloom_id):
		_owned_heirlooms.append(heirloom_id)
		result["heirloom"] = heirloom_id
		var heirloom_cfg := get_heirloom(heirloom_id)
		result["heirloom_name"] = (
			heirloom_cfg.display_name if heirloom_cfg != null else heirloom_id
		)

	# 职业：首次点亮即永久解锁，之后再也不会出现在科研树里
	var profession_id := String(node.get("profession", ""))
	if not profession_id.is_empty() and not _unlocked_professions.has(profession_id):
		_unlocked_professions.append(profession_id)
		result["profession"] = profession_id
		result["profession_name"] = ProfessionCatalog.get_display_name(profession_id)

	# 第 10 级起：点亮第 6 个支点后侵蚀开始，之后每次点亮额外吞噬一个最末端支点
	if _level >= EROSION_START_LEVEL and get_clicked_count() >= EROSION_AFTER_CLICKS:
		var eroded_id := _erode_outermost_leaf()
		result["eroded"] = eroded_id

	var completed := get_unresolved_count() == 0
	result["completed"] = completed
	if completed:
		_level += 1
		_generate_tree(_level)
	result["new_level"] = _level
	result["ok"] = true
	_save_progress()
	return result


## 侵蚀一个最末端支点：未点亮/未侵蚀、且没有“未点亮的子支点”、离中心最远。
## 被侵蚀的支点保留在树上显示（UI 画成暗色 ×），但不计入未处理数量。
func _erode_outermost_leaf() -> int:
	var best_id := -1
	var best_dist := -1.0
	for i in _nodes.size():
		var node: Dictionary = _nodes[i]
		if bool(node["clicked"]) or bool(node["eroded"]):
			continue
		var has_remaining_child := false
		for j in _nodes.size():
			if i == j:
				continue
			var other: Dictionary = _nodes[j]
			if bool(other["eroded"]):
				continue
			if int(other["parent"]) == i and not bool(other["clicked"]):
				has_remaining_child = true
				break
		if has_remaining_child:
			continue
		# 用生成时的虚拟像素距离（x 方向 450 半宽 / y 方向 180 半高）比较“最末端”
		var px := float(node["x"]) * 450.0
		var py := float(node["y"]) * 180.0
		var dist := px * px + py * py
		if dist > best_dist:
			best_dist = dist
			best_id = i
	if best_id >= 0:
		var target: Dictionary = _nodes[best_id]
		target["eroded"] = true
		_nodes[best_id] = target
	return best_id


# ---- 树的生成 ----

## 随机从中心向外长出一棵树：每个新支点挑一个靠外的父支点，再向外偏一个角度延伸。
## 只保存归一化坐标（x/y 都在约 ±0.9 内），UI 按当前树区域大小换算成像素。
func _generate_tree(p_level: int) -> void:
	_nodes.clear()
	var count := maxi(node_count_for_level(p_level), 1)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var center := Vector2(450.0, 180.0)
	var positions: Array[Vector2] = [center]
	_nodes.append(_new_node(0, -1, center, 1))

	for i in range(1, count):
		var chosen_parent := 0
		var chosen_pos := center
		var found := false
		# 多次尝试：方向向外偏、尽量不与已有支点重叠。
		# 父支点 60% 概率偏向外层（形成向外延伸的主干），40% 完全随机
		# （让侧枝从树干分叉出来，避免永远长成一条链）
		for _attempt in 80:
			var parent := rng.randi_range(0, i - 1)
			if rng.randf() < 0.6:
				var best_radius := -1.0
				for _k in 3:
					var candidate_parent := rng.randi_range(0, i - 1)
					var radius := positions[candidate_parent].distance_to(center)
					if radius > best_radius:
						best_radius = radius
						parent = candidate_parent
			var origin := positions[parent]
			var outward := origin - center
			var base_angle := rng.randf() * TAU
			if outward.length() > 1.0:
				base_angle = outward.angle()
			var angle := base_angle + rng.randf_range(-1.15, 1.15)
			# 支点越多步长略收紧，避免高等级挤出区域
			# 步长取得足够大，让最初 6 个支点也能在面板里展开；支点多了以后略收紧
			var step := rng.randf_range(72.0, 108.0) * (
				1.0 - 0.3 * clampf((float(count) - 6.0) / 60.0, 0.0, 1.0)
			)
			var candidate := origin + Vector2.from_angle(angle) * step
			candidate.x = clampf(candidate.x, 60.0, 840.0)
			candidate.y = clampf(candidate.y, 45.0, 315.0)
			var clear := true
			for existing in positions:
				if existing.distance_to(candidate) < 42.0:
					clear = false
					break
			if clear:
				chosen_parent = parent
				chosen_pos = candidate
				found = true
				break
		if not found:
			# 兜底：父支点旁放一个点，保证数量一定正确（可能略挤）
			chosen_parent = rng.randi_range(0, i - 1)
			chosen_pos = positions[chosen_parent] + Vector2.from_angle(rng.randf() * TAU) * 28.0
			chosen_pos.x = clampf(chosen_pos.x, 60.0, 840.0)
			chosen_pos.y = clampf(chosen_pos.y, 45.0, 315.0)
		positions.append(chosen_pos)
		_nodes.append(_new_node(i, chosen_parent, chosen_pos, 1))

	# 树形位置固定后，把未拥有的传家宝/未解锁职业按概率刷到随机的非中心支点上
	_assign_heirlooms(p_level, rng)
	_assign_professions(p_level, rng)


## 把尚未拥有的传家宝按概率随机刷进当前树的支点（不改坐标/父节点）。
## 每个传家宝一级最多出现一次，所以一级最多出现 1~2 个传家宝支点；
## 已拥有的、已被点亮或侵蚀的支点不会被占用。
func _assign_heirlooms(p_level: int, p_rng: RandomNumberGenerator) -> void:
	if _heirlooms.is_empty():
		return
	var candidates: Array[int] = []
	for i in range(1, _nodes.size()):
		var node: Dictionary = _nodes[i]
		if bool(node["clicked"]) or bool(node["eroded"]):
			continue
		if not String(node.get("heirloom", "")).is_empty():
			continue
		if not String(node.get("profession", "")).is_empty():
			continue
		candidates.append(i)
	if candidates.is_empty():
		return
	for cfg in _heirlooms:
		if _owned_heirlooms.has(cfg.id):
			continue
		var chance := get_heirloom_spawn_chance(cfg.id, p_level)
		if chance <= 0.0 or p_rng.randf() >= chance:
			continue
		if candidates.is_empty():
			break
		var pick_index := p_rng.randi_range(0, candidates.size() - 1)
		var node_id := candidates[pick_index]
		candidates.remove_at(pick_index)
		var node: Dictionary = _nodes[node_id]
		node["heirloom"] = cfg.id
		node["quality"] = maxi(cfg.tier, 1)
		_nodes[node_id] = node


## 把尚未解锁的职业按品阶固定概率随机刷进当前树的支点：
## 2 阶 50%、4 阶 35%、5 阶 25%；每个职业一级最多出现一次，解锁后不再出现。
## 一个支点只会是普通/传家宝/职业三者之一。
func _assign_professions(p_level: int, p_rng: RandomNumberGenerator) -> void:
	var entries := ProfessionCatalog.get_research_entries()
	if entries.is_empty():
		return
	var candidates: Array[int] = []
	for i in range(1, _nodes.size()):
		var node: Dictionary = _nodes[i]
		if bool(node["clicked"]) or bool(node["eroded"]):
			continue
		if not String(node.get("heirloom", "")).is_empty():
			continue
		if not String(node.get("profession", "")).is_empty():
			continue
		candidates.append(i)
	if candidates.is_empty():
		return
	for entry in entries:
		var profession_id := String(entry["id"])
		if _unlocked_professions.has(profession_id):
			continue
		var chance := ProfessionCatalog.research_spawn_chance(profession_id)
		if chance <= 0.0 or p_rng.randf() >= chance:
			continue
		if candidates.is_empty():
			break
		var pick_index := p_rng.randi_range(0, candidates.size() - 1)
		var node_id := candidates[pick_index]
		candidates.remove_at(pick_index)
		var node: Dictionary = _nodes[node_id]
		node["profession"] = profession_id
		node["quality"] = maxi(int(entry["tier"]), 1)
		_nodes[node_id] = node


func _new_node(p_id: int, p_parent: int, p_pos: Vector2, p_quality: int) -> Dictionary:
	return {
		"id": p_id,
		"parent": p_parent,
		"x": (p_pos.x - 450.0) / 450.0,
		"y": (p_pos.y - 180.0) / 180.0,
		"quality": maxi(p_quality, 1),
		"heirloom": "",
		"profession": "",
		"clicked": false,
		"eroded": false,
	}


# ---- 开发者功能 ----

## 开发者：解锁所有可科研职业（领航员本来默认解锁）
func debug_unlock_all_professions() -> int:
	var added := 0
	for entry in ProfessionCatalog.get_research_entries():
		var profession_id := String(entry.get("id", ""))
		if profession_id.is_empty() or _unlocked_professions.has(profession_id):
			continue
		_unlocked_professions.append(profession_id)
		added += 1
	_save_progress()
	return added


## 开发者：拥有所有传家宝
func debug_unlock_all_heirlooms() -> int:
	var added := 0
	for cfg in _heirlooms:
		if cfg == null or cfg.id.is_empty() or _owned_heirlooms.has(cfg.id):
			continue
		_owned_heirlooms.append(cfg.id)
		added += 1
	_save_progress()
	return added


## 开发者：把当前科研树的全部支点点亮，并发放支点上的职业/传家宝
func debug_unlock_all_tree_nodes() -> int:
	var count := 0
	for i in _nodes.size():
		var node: Dictionary = _nodes[i]
		if bool(node.get("clicked", false)) and not bool(node.get("eroded", false)):
			continue
		node["clicked"] = true
		node["eroded"] = false
		var heirloom_id := String(node.get("heirloom", ""))
		if not heirloom_id.is_empty() and not _owned_heirlooms.has(heirloom_id):
			_owned_heirlooms.append(heirloom_id)
		var profession_id := String(node.get("profession", ""))
		if not profession_id.is_empty() and not _unlocked_professions.has(profession_id):
			_unlocked_professions.append(profession_id)
		_nodes[i] = node
		count += 1
	_save_progress()
	return count


## 开发者：把科研进度初始化回新档状态
func debug_initialize_progress() -> void:
	_level = STARTING_LEVEL
	_points = 0
	_total_earned = 0
	_owned_heirlooms.clear()
	_unlocked_professions.clear()
	_generate_tree(_level)
	_save_progress()


# ---- 持久化 ----

func _load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_start_new_progress()
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		_start_new_progress()
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		_start_new_progress()
		return
	var data := parsed as Dictionary
	var raw_version := int(data.get("version", 1))
	_level = maxi(int(data.get("level", STARTING_LEVEL)), STARTING_LEVEL)
	_points = maxi(int(data.get("points", 0)), 0)
	_total_earned = maxi(int(data.get("total_earned", 0)), _points)
	_nodes.clear()
	var raw_nodes: Variant = data.get("nodes", [])
	if raw_nodes is Array:
		for entry: Variant in (raw_nodes as Array):
			if entry is Dictionary:
				_nodes.append(_parse_node(entry as Dictionary))
	_owned_heirlooms.clear()
	var raw_owned: Variant = data.get("owned_heirlooms", [])
	if raw_owned is Array:
		for entry: Variant in (raw_owned as Array):
			var heirloom_id := String(entry)
			if heirloom_id.is_empty() or not _heirlooms_by_id.has(heirloom_id):
				continue
			if not _owned_heirlooms.has(heirloom_id):
				_owned_heirlooms.append(heirloom_id)
	_unlocked_professions.clear()
	var raw_professions: Variant = data.get("unlocked_professions", [])
	if raw_professions is Array:
		for entry: Variant in (raw_professions as Array):
			var profession_id := String(entry)
			if profession_id.is_empty() or ProfessionCatalog.get_entry(profession_id).is_empty():
				continue
			if not _unlocked_professions.has(profession_id):
				_unlocked_professions.append(profession_id)
	if not _nodes_are_valid():
		_generate_tree(_level)
	elif raw_version < SAVE_VERSION:
		# 旧版科研树没有传家宝/职业支点：把尚未拥有的传家宝和职业按当前等级概率补进未处理支点
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		if raw_version < 2:
			_assign_heirlooms(_level, rng)
		if raw_version < 3:
			_assign_professions(_level, rng)
		if raw_version < 4:
			# v4：新增 6 个传家宝与“摸金上校”职业；把尚未拥有的新特殊支点也补进当前树
			_assign_heirlooms(_level, rng)
			_assign_professions(_level, rng)
	_save_progress()


func _start_new_progress() -> void:
	_level = STARTING_LEVEL
	_points = 0
	_total_earned = 0
	_owned_heirlooms.clear()
	_unlocked_professions.clear()
	_generate_tree(_level)
	_save_progress()


func _parse_node(p_raw: Dictionary) -> Dictionary:
	var quality := maxi(int(p_raw.get("quality", 1)), 1)
	var heirloom_id := String(p_raw.get("heirloom", ""))
	var heirloom_cfg := get_heirloom(heirloom_id)
	var profession_id := String(p_raw.get("profession", ""))
	if heirloom_cfg != null:
		# 价格以传家宝定义里的品阶为准，防止旧数据把价格对错
		quality = maxi(heirloom_cfg.tier, 1)
		profession_id = ""
	else:
		heirloom_id = ""
	if heirloom_id.is_empty():
		var profession_entry := ProfessionCatalog.get_entry(profession_id)
		if profession_entry.is_empty():
			profession_id = ""
		else:
			quality = maxi(int(profession_entry.get("tier", 1)), 1)
	return {
		"id": int(p_raw.get("id", -1)),
		"parent": int(p_raw.get("parent", -1)),
		"x": float(p_raw.get("x", 0.0)),
		"y": float(p_raw.get("y", 0.0)),
		"quality": quality,
		"heirloom": heirloom_id,
		"profession": profession_id,
		"clicked": bool(p_raw.get("clicked", false)),
		"eroded": bool(p_raw.get("eroded", false)),
	}


func _nodes_are_valid() -> bool:
	if _nodes.is_empty():
		return false
	if int(_nodes[0].get("parent", 0)) != -1:
		return false
	for i in _nodes.size():
		var node: Dictionary = _nodes[i]
		if int(node.get("id", -1)) != i:
			return false
		var parent := int(node.get("parent", -1))
		if i > 0 and (parent < 0 or parent >= i):
			return false
		var x := float(node.get("x", 0.0))
		var y := float(node.get("y", 0.0))
		if not is_finite(x) or not is_finite(y):
			return false
		if absf(x) > 1.25 or absf(y) > 1.25:
			return false
		if int(node.get("quality", 1)) < 1:
			return false
	return true


func _save_progress() -> void:
	var serialized_nodes: Array[Dictionary] = []
	for node in _nodes:
		serialized_nodes.append({
			"id": int(node["id"]),
			"parent": int(node["parent"]),
			"x": float(node["x"]),
			"y": float(node["y"]),
			"quality": int(node["quality"]),
			"heirloom": String(node.get("heirloom", "")),
			"profession": String(node.get("profession", "")),
			"clicked": bool(node["clicked"]),
			"eroded": bool(node["eroded"]),
		})
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("科研进度写入失败：%s（%s）" % [
			SAVE_PATH, error_string(FileAccess.get_open_error())
		])
		return
	file.store_string(JSON.stringify({
		"version": SAVE_VERSION,
		"level": _level,
		"points": _points,
		"total_earned": _total_earned,
		"owned_heirlooms": _owned_heirlooms,
		"unlocked_professions": _unlocked_professions,
		"nodes": serialized_nodes,
	}, "\t"))
	file.close()