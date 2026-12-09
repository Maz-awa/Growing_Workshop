class_name Sandbox
extends Node2D
## 协调器：扫描配置、持有 RunData、在两个场景之间切换
##
## **双场景分离**（2026-12-09 裁定，撤回上一版的单场景方案）：
##   `voyage.tscn` —— 航行。船有世界位置、有旋转、相机跟随
##   `build.tscn`  —— 组装。船**钉在原点且不旋转**，是纯格子操作
##
## **为什么必须拆**：`RaftManager.grid` 的 key 是**船体局部格坐标**，
## 而拼船的鼠标命中判定要走世界坐标。船只要离开原点一步，两者就错开，
## 表现为「模块拖不动」——并且**任何地方都不报错**。
## 单场景里要靠每处手减船位移来维持，漏一处就是同一个哑 bug；
## 拆开之后组装场景把船钉死在原点，局部坐标恒等于世界坐标，整条链自然成立。
##
## **没有阶段机**：不再有 battle / test_run。两个场景之间直接互切，
## 没有「关卡」「波次」「试运行」这些中间态。

## 模块配置扫描目录，只收非核心的（核心不送）
const RAFT_CONFIG_DIR := "res://_Project/raft/rafts"

## 场景注册表。**只有 Sandbox 持有这两条路径**，
## 场景之间按 key 互相申请，彼此不 preload 对方 —— 那样会形成循环资源依赖
const SCENES := {
	&"voyage": "res://_Project/game/stages/voyage.tscn",
	&"build": "res://_Project/game/stages/build.tscn",
}

## 跨 SceneHost 数据，启动时从存档还原
var run_data: RunData
## 当前挂在 SceneHost 下的场景
var active_scene: StageScene
## 从 RAFT_CONFIG_DIR 扫出来的全部模块配置，商店货架用
var raft_configs: Array[RaftConfig] = []

@onready var scene_host: Node2D = %SceneHost


func _ready() -> void:
	_load_raft_configs()
	run_data = _load_run_data()
	# 推进器的动作名是运行时注册的，InputMap 的改动不落盘。
	# **必须在场景创建之前重建**：动作不存在时 is_action_pressed
	# 会每帧刷警告，而且推进器表现为「按不动」，与「压根没配」一模一样
	ThrusterKeyPanel.restore_actions(run_data.thruster_slots)

	# 开局进航行。组装不是入口——玩家第一件事应该是看见自己的船在海里
	load_scene(&"voyage")


## 关窗口前落盘。**必须同步写完**：这个通知之后进程就退了，任何 await 都来不及
##
## ⚠️ **不要用 `_exit_tree()` 兜底**：它不会在强杀进程时执行，
## 而 NOTIFICATION_WM_CLOSE_REQUEST 至少覆盖了「点 ×」这条正常路径。
## 编辑器里按 F8 强停仍会丢——那是开发期的正常代价，不算 bug
func _notification(p_what: int) -> void:
	if p_what == NOTIFICATION_WM_CLOSE_REQUEST:
		if active_scene != null and is_instance_valid(active_scene):
			active_scene.save_now()


## 切场景。**由场景自己申请**（`Scene.request_scene(key)`），Sandbox 不主动轮换
##
## 顺序不能反：先让旧场景落盘，再摘节点。
## 反过来的话 `save_now()` 里 `player_ship` 已经出树，读到的布局是空的，
## 存档被写成一条空船 —— 而且不报错，下次进游戏船没了
func switch_scene(p_key: StringName) -> void:
	if not SCENES.has(p_key):
		push_error("Sandbox：没有注册的场景 key %s" % p_key)
		return
	load_scene(p_key)


## 加载场景并挂到 SceneHost 下
##
## **离开这一侧统一在这里落盘**（`_ready()` 首次加载也走这条路径）：
## 旧场景出树前调它的 `save_now()`。放在这里而不是交给调用方，是因为
## `switch_scene` 只是其中一个入口，`_ready()` 直接调 `load_scene` 时
## 没有任何人会存，那条路径上的进度就静默丢了
##
## **进入那一侧由场景自己存**：见各场景 `_start()` 末尾的 `save_now()`。
## 不在这里做，是因为 `_start()` 在场景的**第一次 `_physics_process`** 里才跑，
## 此刻布局还没恢复。在这里存会写下一个空 layout，把玩家整条船抹掉 —— 且不报错
func load_scene(p_key: StringName) -> StageScene:
	var path: String = SCENES.get(p_key, "")
	if path.is_empty():
		push_error("Sandbox：没有注册的场景 key %s" % p_key)
		return null

	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Sandbox：场景加载失败 %s" % path)
		return null

	# ---- 离开：旧场景先落盘，再摘 ----
	if active_scene != null and is_instance_valid(active_scene):
		active_scene.save_now()
		scene_host.remove_child(active_scene)
		active_scene.queue_free()
		active_scene = null

	active_scene = packed.instantiate() as StageScene
	if active_scene == null:
		push_error("Sandbox：场景根节点不是 StageScene（%s）" % path)
		return null

	active_scene.setup(run_data, raft_configs, self)
	scene_host.add_child(active_scene)

	return active_scene


## 读档，没有存档或损坏时给一份空档（初始布局由 PlayerShip 自己生成）
## **新档不送任何模块**（2026-12-09 裁定）：背包空、场上只有核心。
## 玩家自己决定第一块买什么——拼船是这个游戏的第一步，
## 送几块反而先替他做了一次选择
func _load_run_data() -> RunData:
	var data := SaveManager.read()
	if data.is_empty():
		var fresh := RunData.new()
		# **新档必须给起始金币**：`to_dict()` 读的是 static 的 `gold`，
		# 它的默认值是 0，不在这里赋值就会存下 0 金币——
		# 玩家进组装面板买不起任何东西，而界面上什么都不报错
		RunData.gold = RunData.STARTER_GOLD
		SaveManager.write(fresh.to_dict())
		return fresh

	# 老档原样读回。**不再补发推进器**：与新档同一口径（背包空开始），
	# 否则老玩家每次进游戏都白拿四块，等于反复撤销他的拆除操作
	var loaded := RunData.from_dict(data)
	# ⚠️ **迁移后必须落盘**：`from_dict()` 会就地补金币、把 version 写成当前版本，
	# 这些**只在内存里**。不写回去的话每次启动都重跑一遍迁移 —— 迁移幂等所以看不出错，
	# 但存档里永远停在旧版本号，排查时会以为迁移没生效（本次实踩）
	if int(data.get("version", 0)) != RunData.CURRENT_VERSION:
		SaveManager.write(loaded.to_dict())
	return loaded


## 递归扫描 RAFT_CONFIG_DIR，收集所有非核心的模块配置（给商店货架）
func _load_raft_configs() -> void:
	raft_configs.clear()
	_scan_raft_configs(RAFT_CONFIG_DIR)


## 递归扫目录，加载 RaftConfig，排除自动产出的核心木筏
func _scan_raft_configs(p_dir_path: String) -> void:
	var dir := DirAccess.open(p_dir_path)
	if dir == null:
		push_warning("打不开木筏配置目录: %s" % p_dir_path)
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()

	while file_name != "":
		if dir.current_is_dir():
			if not file_name.begins_with("."):
				_scan_raft_configs(p_dir_path.path_join(file_name))
		elif file_name.ends_with(".tres"):
			var config := load(p_dir_path.path_join(file_name)) as RaftConfig
			# 核心不进候选池，玩家不能自己放核心
			# 判 is_core 而不是 auto_tick：聚能模块也定时输出，但它是可放的普通模块
			if config != null and not config.is_core:
				raft_configs.append(config)

		file_name = dir.get_next()

	dir.list_dir_end()