class_name RunData
extends Resource
## 跨局需要保留的船体数据
## 只记「玩家的船」：船上放了哪些木筏、背包还剩哪些模块、有多少金币、
## 船在世界里的哪个位置朝哪边
## 不记血量、不记护盾——那些都在运行时重新开始

## 存档格式版本
## v2：加入背包（bag）与「奖励在战斗关闭前发放」
## v3：加入推进器键位（thruster_slots / thruster_keys）与负载上限（load_capacity）
## v4：加入金币（gold）——资源循环的载体，见方案 21.13
## v5：**删除关卡制**。level / wave_index 两个字段随之作废
## v6：加入 ship_center（船的**世界坐标**）。大地图上位置就是进度，
##     不记的话开出去两千米再退出，下次进来回到出生点
## v7：位置锚点从「几何中心」改为**核心位置**（core_position），并加入朝向
##     （ship_rotation）。几何中心随布局漂移，读档会整条船跳一格
## v8：加入新手教程标记（tutorial_done）。老档缺这个字段时按「已看完」处理
## v9：加入新手教程进度（tutorial_step）
## v10：教程从「按条件推进」改成「按对话推进」，旧进度号对不上，读档时归零
## v11：加入玩家与飞船的名字（教程里让玩家自己起）
## v12：曾加入电线（wires）与发电机——能源系统
## v13：**移除能源系统**。发电机、电线、断电判定全部删除，回到「弹药端口链」玩法；
##      wires 字段不再读写，v12 存档里的 wires 直接忽略；
##      教程删掉「拉电线」一句，v12 存档的 tutorial_step ≥ 8 回退一位
## v14：波次进度（wave_index）与三选一增益（buffs）落盘。
##      战斗途中不能再进组装，波次进度必须存下来，从组装回来才会接着打下一波
## 旧版存档没有背包概念，升级后按新档重开，起始候选由 Sandbox 发
const CURRENT_VERSION: int = 14

@export var version: int = CURRENT_VERSION
## 玩家放在船上的木筏，不含核心木筏（核心永远由 PlayerShip 的初始布局生成）
@export var layout: Array[RaftPlacement] = []
## 还在背包里的候选模块，顺序即背包显示顺序
## 这是唯一的背包真相：解锁新模块时塞进来并落盘，
## 组装面板只负责显示它，不再自己随机抽
@export var bag: Array[RaftConfig] = []

## 推进器按键槽，有序。每一项形如
##   { "action": "thrust_1", "keys": [74] }      # keys 是 physical_keycode 列表
## **顺序决定「槽 1 / 槽 2」的编号**，而编号会被玩家口头使用，所以不能换成字典
##
## **必须存两份数据，缺一不可**：`InputMap` 的运行时改动**不落盘**，
## 只存 `thruster_keys`（哪块推进器用哪个动作名）会让重进游戏后
## `thrust_2` 这个动作根本不存在，症状是「按不动 + 红色高亮」——
## 与「压根没配」一模一样，极难区分。所以动作名与物理按键都要在这里存一份
@export var thruster_slots: Array[Dictionary] = []

## 推进器锚点格 → 动作名，形如 { Vector2i(0,0): "thrust_1" }
## **key 用锚点格不用实例 id**：实例 id 每次读档都会变，锚点格是稳定的
## 多格模块（2×2 大推进器）两边都必须用锚点格，否则读档后键位丢失**且不报错**
@export var thruster_keys: Dictionary = {}

## 船的**世界位置**，锚在核心木筏的中心（v7）
##
## **为什么改成核心、而不是几何中心（v6 的做法）**：
## 几何中心是整船包围盒的中点，**会随布局漂移**——船头多接一格，中心就跳 8px。
## 读档时先按存档位置摆船、再挂模块，几何中心在这两个时刻并不相同，
## 结果就是「读档后整条船偏移半格到几格」，且不报错、只在肉眼对比时看得出。
## 核心是布局的锚点（永远存在、永远只有一块、不进存档 layout），
## 以它为参照，摆出来的船必然和存档那一刻逐格重合
@export var core_position: Vector2 = Vector2.ZERO

## 船的朝向，弧度。**只保存 PlayerShip.rotation**
##
## 木筏自己的 `raft_rot` 是格子朝向（`Direction` 的 4 档位），
## 与这里的连续角是两回事，前者已经在 `layout` 里逐块存了，不要混
@export var ship_rotation: float = 0.0

## 新手教程是否已经走完。**新档为 false**，教程波清完置 true 并落盘
##
## 存进档而不是只放内存：航行 ↔ 组装来回切时场景会重建，
## 只放内存的话每次回航行都会把教程演示波重刷一遍
@export var tutorial_done: bool = false

## 教程对话进行到第几句（0 基）。**台词表在 Sandbox.TUTORIAL_LINES**，
## 这里只存进度：VoyageScene 需要它判断「该不该刷教程演示波」——
## 只有讲到「开打」那一步才放靶子，否则玩家刚装上武器就把靶子打没了
@export var tutorial_step: int = 0

## 玩家给**自己**起的名字（教程里填）。空串 = 还没起过，显示时用默认称呼
@export var player_name: String = ""
## 玩家给**飞船**起的名字。同上
@export var ship_name: String = ""

## 已经打完的普通波次数，也就是下一波要打的波次下标（0 = 还没打第 1 波）。
## 达到 `wave_configs.size()` 表示普通波全清完，下一场是 BOSS 战
@export var wave_index: int = 0

## 三选一增益（见 RunBuffs）。**static 跟金币同理**：子弹管理器、木筏、玩家船
## 都没有 RunData 实例引用，只有 static 才够得着
static var buffs: Array[StringName] = []


## 当前难度倍率。**关卡制已删除 → 恒为 1.0**
## 保留 static 是因为 EnemyStats / PlayerShip 还在读它，
## 敌人停用期间它不起作用；接回来时把新的难度来源写进
## `refresh_level_scale()`，两处调用点不用动
static var level_scale: float = 1.0

## 新档起始金币。**不能给 0**：0 金币开局等于「一块模块都买不起」，
## 玩家第一眼看到的就是什么都做不了，而界面不会报任何错
##
## **测试期临时值 5000**：足够把商店 16 种模块全买一遍，用来验布局与推进手感，
## 不必先攒钱。正式数值待商店价格与产出速率配平后回填
## （配平起点可参考：两小块推进器 40 + 转化 8 = 48 就能动起来）
const STARTER_GOLD: float = 5000.0

## 本局已获得的金币，唯一货币。原料弹药只是中间产物，不落盘
##
## ⚠️ **为什么是 static 而不是 `@export`**：转化模块（`convert_state.gd`）是
## `RefCounted`，拿不到 `RunData` 实例引用，只有 static 才够得着。
## 与 `level_scale` 同一种做法。
## ⚠️ **不能同时再声明一个同名的 `@export var gold`** —— GDScript 直接报
## 重复声明。**真相只有这一份**，`to_dict()` / `from_dict()` 直接搬运它
static var gold: float = 0.0


## 金币的唯一写入点。**不要在模块里写 `RunData.gold += x`**：
## 金币是跨场景的全局量，写入点散开以后，
## 某天出现「金币数对不上」时无从下手
static func add_gold(p_amount: float) -> void:
	gold = maxf(gold + p_amount, 0.0)


## 花钱。返回是否成功扣款
## **与 add_gold 成对**：金币的写入点只有这两个，都在 RunData 里。
## 不要在商店面板里写 `RunData.gold -= x` —— 那样出问题时无从下手
static func spend_gold(p_amount: float) -> bool:
	if p_amount <= 0.0:
		return false
	if gold < p_amount:
		return false
	gold -= p_amount
	return true


## 按 level 重算难度倍率 —— **关卡制已删除，此函数保留为空壳**
## 保留它是因为 EnemyStats / PlayerShip 还在调 `RunData.level_scale`。
## 敌人当前处于停用状态，接回来时把倍率逻辑放回这里即可，
## 不必再把调用点重新铺一遍
func refresh_level_scale() -> void:
	pass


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
		
	# 键位是玩家配置，跨局保留才有意义
	# thruster_slots 只含基础类型，可以直接进 JSON
	var keys_list: Array[Dictionary] = []
	for cell in thruster_keys:
		var c: Vector2i = cell
		keys_list.append({
			"cell": [c.x, c.y],
			"action": String(thruster_keys[cell]),
		})
		
	return {
		"version": version,
		"layout": layout_list,
		"bag": bag_list,
		"thruster_slots": thruster_slots,
		"thruster_keys": keys_list,
		# 直接读 static 的真相。**不要写成 self.gold** —— 没有这个成员
		"gold": RunData.gold,
		# 世界位置与朝向。**每次都必须写**：省掉的话新档存下的位置下次读不回来
		"core_position": [core_position.x, core_position.y],
		"ship_rotation": ship_rotation,
		# 教程标记。**必须落盘**：否则重开游戏又得再教一遍
		"tutorial_done": tutorial_done,
		# 教程进度。场景来回切时靠它接着往下走
		"tutorial_step": tutorial_step,
		# 玩家起的名字。**空串也照写**：读回来时「空」就是还没起过
		"player_name": player_name,
		"ship_name": ship_name,
		# 波次进度与增益（v14）
		"wave_index": wave_index,
		"buffs": _buffs_to_array(),
	}


## buffs 的 StringName 不能直接进 JSON，转成字符串数组
func _buffs_to_array() -> Array[String]:
	var result: Array[String] = []
	for buff_id in RunData.buffs:
		result.append(String(buff_id))
	return result


## 添加一项增益。唯一写入点，与 add_gold / spend_gold 同一口径
static func add_buff(p_id: StringName) -> void:
	if p_id == &"":
		return
	buffs.append(p_id)


## 从字典还原，字段缺失或路径失效时跳过该条，不让整档报废
static func from_dict(p_dict: Dictionary) -> RunData:
	var data := RunData.new()
	
	# **版本号一律写成当前版本**，不保留存档里的旧值：否则「读进来 → 原样存回去
	# → 还是旧版」，下次启动又走一遍迁移。迁移是幂等的所以看不出来，
	# 只是存档里永远看不到版本号前进，排查时会以为迁移没生效
	# 注意 `version` 字段的默认值就是 CURRENT_VERSION，不用再赋值

	# 金币缺失（v4 以前的档）：给一笔起步金币，**不能给 0**
	# 0 金币开局等于「一块模块都买不起」，而界面不会报任何错
	# **v5 起不再按 level 折算**：关卡制删了，老档的 level 字段直接忽略，
	# 一律给 STARTER_GOLD。这是有意的——老玩家重开时不会比新玩家更穷
	var raw_gold: Variant = p_dict.get("gold", null)
	if raw_gold is float or raw_gold is int:
		RunData.gold = maxf(float(raw_gold), 0.0)
	else:
		RunData.gold = STARTER_GOLD
		
	var raw_layout: Variant = p_dict.get("layout", [])
	if raw_layout is Array:
		for entry in raw_layout as Array:
			var placement := _placement_from_dict(entry)
			if placement != null:
				data.layout.append(placement)
				
	# 电线（v12 的 wires 字段）在 v13 已废弃：存档里出现也只是忽略，不报错

	var raw_bag: Variant = p_dict.get("bag", [])
	if raw_bag is Array:
		for path in raw_bag as Array:
			var config := _load_config(path)
			if config != null:
				data.bag.append(config)
				
	# 老档没有这两个字段：缺了就是「一块推进器都没配键」，不是错误
	var raw_slots: Variant = p_dict.get("thruster_slots", [])
	if raw_slots is Array:
		for entry in raw_slots as Array:
			if not (entry is Dictionary):
				continue
			var e := entry as Dictionary
			var action := String(e.get("action", ""))
			if action.is_empty():
				continue
			# keys 在 JSON 里是 float 数组，读回来转 int 才能给 physical_keycode 用
			var keys: Array[int] = []
			var raw_keys: Variant = e.get("keys", [])
			if raw_keys is Array:
				for k in raw_keys as Array:
					if k is float or k is int:
						keys.append(int(k))
			data.thruster_slots.append({"action": action, "keys": keys})
			
	var raw_keys_map: Variant = p_dict.get("thruster_keys", [])
	if raw_keys_map is Array:
		for entry in raw_keys_map as Array:
			if not (entry is Dictionary):
				continue
			var e := entry as Dictionary
			var raw_cell: Variant = e.get("cell", [])
			if not (raw_cell is Array):
				continue
			var arr := raw_cell as Array
			if arr.size() < 2:
				continue
			var cell := Vector2i(int(arr[0]), int(arr[1]))
			var action := String(e.get("action", ""))
			if not action.is_empty():
				data.thruster_keys[cell] = action
				
	# 世界位置与朝向（v7）。旧档没有这两个字段：给原点与 0 度。
	# 旧档的船本来就从原点朝上开始，这不是丢失而是原样——
	# **不要因为缺字段就跳过**，缺了会以 ZERO 存回去
	#
	# ⚠️ **不读 v6 的 `ship_center`**：那是几何中心口径，与 core_position
	# 差着半条船。拿它当核心位置会把船整体推偏（5×5 船能偏出 40px），
	# 而且能正常读档、不报错。v6 及更旧的档一律回原点，代价只是位置丢一次
	var raw_core: Variant = p_dict.get("core_position", null)
	if raw_core is Array and (raw_core as Array).size() >= 2:
		var core_arr := raw_core as Array
		data.core_position = Vector2(float(core_arr[0]), float(core_arr[1]))
	else:
		data.core_position = Vector2.ZERO

	var raw_rot: Variant = p_dict.get("ship_rotation", null)
	if raw_rot is float or raw_rot is int:
		data.ship_rotation = float(raw_rot)
	else:
		data.ship_rotation = 0.0

	# 教程标记（v8）。**缺字段的老档按「已经看完」处理**：
	# 那些玩家的船早就拼好了，再拉去做一遍教程是打扰，而不是帮忙
	data.tutorial_done = bool(p_dict.get("tutorial_done", true))
	# 教程进度（v9 起）。**v10 换成了按对话推进，旧进度号与新文案对不上**：
	# 低于 v10 的档一律从头开始，反正对话本来就是从第一句讲的
	var save_version := int(p_dict.get("version", 0))
	data.tutorial_step = int(p_dict.get("tutorial_step", 0)) if save_version >= 10 else 0
	# v12 在「放模块」与「配喷口按键」之间插过一句「拉电线」，v13 删掉了：
	# v12 存档里已经过了那一句的（step ≥ 8）序号往回挪一位，对上旧台词表
	if save_version == 12 and data.tutorial_step >= 8:
		data.tutorial_step = mini(data.tutorial_step - 1, 12)

	# 玩家与飞船的名字（v11）。缺字段就是空串，显示时由教程那边退到默认称呼
	data.player_name = String(p_dict.get("player_name", ""))
	data.ship_name = String(p_dict.get("ship_name", ""))

	# 波次进度与增益（v14）。缺字段 = 新流程开始：从第 1 波打、没有增益
	var raw_wave: Variant = p_dict.get("wave_index", 0)
	if raw_wave is float or raw_wave is int:
		data.wave_index = maxi(int(raw_wave), 0)
	else:
		data.wave_index = 0

	RunData.buffs.clear()
	var raw_buffs: Variant = p_dict.get("buffs", [])
	if raw_buffs is Array:
		for entry in raw_buffs as Array:
			var buff_id := StringName(String(entry))
			if buff_id != &"":
				RunData.buffs.append(buff_id)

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
