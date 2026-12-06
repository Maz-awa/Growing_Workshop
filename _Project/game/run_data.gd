class_name RunData
extends Resource
## 跨局需要保留的船体数据
## 只记「玩家的船」：船上放了哪些木筏、背包还剩哪些模块、当前打到第几关
## 不记血量、不记护盾、不记阶段、不记敌人与子弹——那些都在运行时重新开始

## 存档格式版本
## v2：加入背包（bag）与「奖励在战斗关闭前发放」
## 旧版存档没有背包概念，升级后按新档重开，起始候选由 Sandbox 发
const CURRENT_VERSION: int = 2

@export var version: int = CURRENT_VERSION
## 波次配置列表里的下标，只决定「下一波用哪个配置」，满了会绕回 0
@export var wave_index: int = 0
## 累计通关数，只增不减，永远不绕回
## 与 wave_index 分开是必须的：wave_index 会取模绕回，而难度必须单调增长
@export var level: int = 0
## 玩家放在船上的木筏，不含核心木筏（核心永远由 PlayerShip 的初始布局生成）
@export var layout: Array[RaftPlacement] = []
## 还在背包里的候选模块，顺序即背包显示顺序
## 这是唯一的背包真相：战斗场景关闭前把奖励塞进来并落盘，
## 拼船界面只负责显示它，不再自己随机抽——否则退出重进就能刷奖励
@export var bag: Array[RaftConfig] = []


## 每波通关后发几块木筏进背包
const REWARD_COUNT: int = 3

## 每通关一关，敌人血量 / 敌人护盾恢复 / 玩家血量上调的幅度
## 用线性而不是复利：复利到第 10 关就翻到 6 倍以上，数值很难预测，
## 线性则第 10 关正好 2.5 倍，调参时心里有数
const LEVEL_GROWTH_STEP: float = 0.15

## 当前关卡的难度倍率，由 Sandbox 读档后调 refresh_level_scale() 写入
## 做成 static 是因为 EnemyStats / PlayerShip 都不持有 RunData，
## 为了一个倍率把 RunData 一路传进刷怪链和 ship 构造，代价远大于收益
static var level_scale: float = 1.0


## 按 level 重算难度倍率
func refresh_level_scale() -> void:
	RunData.level_scale = 1.0 + LEVEL_GROWTH_STEP * float(level)


## 打完一波的奖励：从池里抽几块塞进背包
## 这是 bag 的唯一写入点。战斗结束时调它并立刻落盘，
## 之后无论玩家退出、切场景还是重开，看到的都是同一批奖励
func grant_wave_reward(p_pool: Array[RaftConfig], p_count: int = REWARD_COUNT) -> int:
	if p_pool.is_empty():
		return 0
		
	var granted := 0
	for _i in p_count:
		bag.append(p_pool[randi() % p_pool.size()])
		granted += 1
		
	return granted


## 只写基础类型，供 SaveManager 序列化成 JSON
func to_dict() -> Dictionary:
	var layout_list: Array[Dictionary] = []
	for placement in layout:
		if placement == null or placement.config == null:
			continue
		layout_list.append({
			"config": placement.config.resource_path,
			"cell": [placement.cell.x, placement.cell.y],
			"rot": placement.raft_rot,
		})
		
	var bag_list: Array[String] = []
	for config in bag:
		if config == null:
			continue
		bag_list.append(config.resource_path)
		
	return {
		"version": version,
		"wave_index": wave_index,
		"level": level,
		"layout": layout_list,
		"bag": bag_list,
	}


## 从字典还原，字段缺失或路径失效时跳过该条，不让整档报废
static func from_dict(p_dict: Dictionary) -> RunData:
	var data := RunData.new()
	
	var raw_version: Variant = p_dict.get("version", 0)
	if raw_version is float or raw_version is int:
		data.version = int(raw_version)
		
	var raw_wave: Variant = p_dict.get("wave_index", 0)
	if raw_wave is float or raw_wave is int:
		data.wave_index = int(raw_wave)
		
	# 老档没有 level 字段，缺失时退回 0，不影响既有存档可用
	var raw_level: Variant = p_dict.get("level", 0)
	if raw_level is float or raw_level is int:
		data.level = maxi(int(raw_level), 0)
		
	var raw_layout: Variant = p_dict.get("layout", [])
	if raw_layout is Array:
		for entry in raw_layout as Array:
			var placement := _placement_from_dict(entry)
			if placement != null:
				data.layout.append(placement)
				
	var raw_bag: Variant = p_dict.get("bag", [])
	if raw_bag is Array:
		for path in raw_bag as Array:
			var config := _load_config(path)
			if config != null:
				data.bag.append(config)
				
	return data


## 一条布局记录 → RaftPlacement，配置路径失效返回 null
static func _placement_from_dict(p_entry: Variant) -> RaftPlacement:
	if not (p_entry is Dictionary):
		return null
		
	var entry := p_entry as Dictionary
	var config := _load_config(entry.get("config", ""))
	if config == null:
		return null
		
	var placement := RaftPlacement.new()
	placement.config = config
	
	var raw_cell: Variant = entry.get("cell", [0, 0])
	if raw_cell is Array:
		var cell_arr := raw_cell as Array
		if cell_arr.size() >= 2:
			placement.cell = Vector2i(int(cell_arr[0]), int(cell_arr[1]))
		
	var raw_rot: Variant = entry.get("rot", Direction.UP)
	if raw_rot is float or raw_rot is int:
		placement.raft_rot = int(raw_rot)
		
	return placement


## 按路径加载 RaftConfig，路径为空或加载失败返回 null
static func _load_config(p_path: Variant) -> RaftConfig:
	if not (p_path is String) or (p_path as String).is_empty():
		return null
	var path := p_path as String
	if not ResourceLoader.exists(path):
		push_warning("RunData：木筏配置路径失效，已跳过 %s" % path)
		return null
		
	return load(path) as RaftConfig