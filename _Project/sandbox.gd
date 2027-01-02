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
## 当前场景的 key（`SCENES` 里的那个）。**由 `load_scene()` 唯一写入**：
## 教程靠它判断「玩家现在在航行还是组装」，比读 `scene_file_path` 稳
## （实例化出来的场景根不一定带文件路径）
var active_scene_key: StringName = &""
## 从 RAFT_CONFIG_DIR 扫出来的全部模块配置，商店货架用
var raft_configs: Array[RaftConfig] = []

## 据点组装叠加层。进入据点时把 build.tscn 叠在航行上方，**航行场景不销毁**，
## 只是把整棵场景树暂停、把航行侧可见节点临时隐藏（见 open_outpost_build）。
## 这样返回时敌人、子弹、倒计时、弹幕都还停在原处。
var _outpost_build: StageScene = null
## 被临时隐藏的航行侧节点及其原可见状态（只记原本可见的，恢复时逐一还原）
var _outpost_hidden_visibility: Dictionary = {}
var _outpost_tree_was_paused: bool = false

@onready var scene_host: Node2D = %SceneHost


func _ready() -> void:
	_load_raft_configs()
	run_data = _load_run_data()
	var initRaftIndex = raft_configs.find_custom(func(n): return n.display_name == "普通")
	if(initRaftIndex != -1):
		run_data.bag.append(raft_configs[initRaftIndex])

	# 教程要跑就把 BGM 先锁成教程曲。**必须在载入场景之前**：
	# 否则 PlayerShip 一建立，血量分档会先放出开局曲（白うさぎ）再被教程曲覆盖，
	# 听感上是「开场闪了一下另一首」
	_lock_tutorial_bgm_before_load()

	# 开局进航行。组装不是入口——玩家第一件事应该是看见自己的船在海里
	load_scene(&"voyage")

	# 教程要在航行场景起来之后再拉：它要靠 active_scene 判断「玩家在哪个场景」
	_maybe_start_tutorial()


## 教程模式（教程还没看完）就把 BGM 锁成教程曲；正常游戏什么都不做，
## 让血量分档在 PlayerShip 建立时自己放开局曲
func _lock_tutorial_bgm_before_load() -> void:
	if not SaveManager.is_tutorial_mode():
		return
	if run_data == null or run_data.tutorial_done:
		return
	AudioManager.set_bgm_override(TUTORIAL_BGM)


## 关窗口前落盘。**必须同步写完**：这个通知之后进程就退了，任何 await 都来不及
##
## ⚠️ **不要用 `_exit_tree()` 兜底**：它不会在强杀进程时执行，
## 而 NOTIFICATION_WM_CLOSE_REQUEST 至少覆盖了「点 ×」这条正常路径。
## 编辑器里按 F8 强停仍会丢——那是开发期的正常代价，不算 bug
func _notification(p_what: int) -> void:
	if p_what == NOTIFICATION_WM_CLOSE_REQUEST:
		# 据点组装打开时，组装场景的布局还没被写回航行侧；
		# 关窗口前先让叠加层落盘，否则最后几分钟的改装会丢。
		if is_outpost_build_open():
			_outpost_build.save_now()
		elif active_scene != null and is_instance_valid(active_scene):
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
	active_scene_key = p_key

	return active_scene


# ---- 据点组装叠加层 ----

func is_outpost_build_open() -> bool:
	return _outpost_build != null and is_instance_valid(_outpost_build)


## 打开据点组装：**不切场景**，把 build.tscn 叠在航行场景上方并暂停整棵树。
##
## 为什么不能走 `switch_scene(&"build")`：切场景会销毁航行场景，敌人、子弹、
## 波次倒计时全部消失，与「进入组装时所有敌人与子弹暂停」的约定不符。
## 暂停整棵树则连挂在 Sandbox（current_scene）下的世界子弹一起冻结；
## 叠加层根节点设 PROCESS_MODE_ALWAYS，所以拼船与它的 UI 仍能正常响应。
func open_outpost_build(p_outpost_id: String, p_outpost_title: String = "") -> bool:
	if is_outpost_build_open():
		return false
	if active_scene == null or not is_instance_valid(active_scene):
		return false
	if active_scene_key != &"voyage":
		return false
	if run_data == null:
		return false

	var build_path: String = SCENES.get(&"build", "")
	var packed := load(build_path) as PackedScene
	if packed == null:
		push_error("Sandbox：据点组装场景加载失败 %s" % build_path)
		return false
	var build := packed.instantiate() as StageScene
	if build == null or not build.has_method(&"configure_outpost_build"):
		push_error("Sandbox：据点组装场景根节点不是 BuildScene")
		if build != null:
			build.queue_free()
		return false

	# 先让航行侧落盘：位置、朝向、当前布局，组装场景要用
	active_scene.save_now()

	var shop := run_data.get_outpost_shop(p_outpost_id)
	if p_outpost_title.is_empty():
		p_outpost_title = p_outpost_id
	build.call(
		&"configure_outpost_build",
		shop,
		p_outpost_id,
		p_outpost_title,
		Callable(self, &"close_outpost_build")
	)
	build.setup(run_data, raft_configs, self)
	# 整棵树暂停时它仍要跑（否则连拖模块、点商店都不响应）
	build.process_mode = Node.PROCESS_MODE_ALWAYS

	# 隐藏航行侧的整个世界与 UI，以及挂在 current_scene 下的世界子弹 / 特效
	_outpost_tree_was_paused = get_tree().paused
	_hide_world_for_outpost_build()
	add_child(build)
	_outpost_build = build
	get_tree().paused = true

	# 航行相机还占着「当前相机」，叠加层相机必须主动抢过来才看得到拼船
	var build_camera: Camera2D = build.get_camera()
	if build_camera != null:
		build_camera.make_current()
	print("[据点] 进入 %s 的组装界面（世界暂停）" % p_outpost_title)
	return true


## 关闭据点组装：落盘、恢复航行可见性、按组装后的布局重建航行船，再解除暂停。
## 敌人、子弹与倒计时停在哪就接着从哪继续。
func close_outpost_build() -> void:
	if not is_outpost_build_open():
		return
	var build := _outpost_build
	_outpost_build = null

	# 布局在 BuildScene.leave_building() 里已经存过；这里再存一次兜底，
	# 防止以后有别的入口直接关叠加层却不落盘。
	if build.has_method(&"save_now"):
		build.save_now()
	remove_child(build)
	build.queue_free()

	_restore_world_after_outpost_build()

	if active_scene != null and is_instance_valid(active_scene) \
			and active_scene.has_method(&"on_outpost_build_closed"):
		active_scene.call(&"on_outpost_build_closed")

	get_tree().paused = _outpost_tree_was_paused
	_outpost_tree_was_paused = false
	print("[据点] 离开组装界面，恢复航行（敌人与子弹从暂停处继续）")


## 把航行侧所有可见的 CanvasItem / CanvasLayer 临时隐藏。
## 不能只隐藏 SceneHost：世界子弹、激光、爆炸等挂在 current_scene（Sandbox）下，
## 只暂停而不隐藏的话，它们仍会画在叠加层的星盘上。
func _hide_world_for_outpost_build() -> void:
	_outpost_hidden_visibility.clear()
	for child in get_children():
		_hide_visible_branch(child)


func _hide_visible_branch(p_node: Node) -> void:
	if p_node is CanvasLayer:
		if (p_node as CanvasLayer).visible:
			_outpost_hidden_visibility[p_node] = true
			(p_node as CanvasLayer).visible = false
	elif p_node is CanvasItem:
		if (p_node as CanvasItem).visible:
			_outpost_hidden_visibility[p_node] = true
			(p_node as CanvasItem).visible = false
	for child in p_node.get_children():
		_hide_visible_branch(child)


func _restore_world_after_outpost_build() -> void:
	for node in _outpost_hidden_visibility.keys():
		if not is_instance_valid(node):
			continue
		if node is CanvasLayer:
			(node as CanvasLayer).visible = true
		elif node is CanvasItem:
			(node as CanvasItem).visible = true
	_outpost_hidden_visibility.clear()


## 读档，没有存档或损坏时给一份空档（初始布局由 PlayerShip 自己生成）
## **新档不送任何模块**（2026-12-09 裁定）：背包空、场上只有核心。
## 玩家自己决定第一块买什么——拼船是这个游戏的第一步，
## 送几块反而先替他做了一次选择
func _load_run_data() -> RunData:
	var tutorial_mode := SaveManager.is_tutorial_mode()
	var data := SaveManager.read()
	if data.is_empty():
		var fresh := RunData.new()
		# **新档必须给起始金币**：`to_dict()` 读的是 static 的 `gold`，
		# 它的默认值是 0，不在这里赋值就会存下 0 金币——
		# 玩家进组装面板买不起任何东西，而界面上什么都不报错
		RunData.gold = RunData.STARTER_GOLD
		# 增益也是 static，新档必须清空，免得上一条命选的增益残留
		RunData.buffs.clear()
		# 教程/未预写的新档没有职业与传家宝；正式新游戏的职业由标题界面预先写入存档
		RunData.profession = ""
		RunData.carried_heirlooms.clear()
		RunData.spent_gold = 0.0
		RunData.current_wave_number = 1
		# 教程已改为主界面独立入口：正常开始新游戏直接跳过教程；
		# 只有进入教程模式的新档才把 tutorial_done 置 false 从第 0 句开始
		fresh.tutorial_done = not tutorial_mode
		SaveManager.write(fresh.to_dict())
		return fresh

	# 老档原样读回。**不再补发推进器**：与新档同一口径（背包空开始），
	# 否则老玩家每次进游戏都白拿四块，等于反复撤销他的拆除操作
	var loaded := RunData.from_dict(data)
	var needs_write := int(data.get("version", 0)) != RunData.CURRENT_VERSION
	# 教程独立后，正常存档里残留的 tutorial_done=false（旧版教程中途档）不再续播教程：
	# 直接按「已看完」处理，否则 VoyageScene 的教程门禁会挡住正常波次
	if not tutorial_mode and not loaded.tutorial_done:
		loaded.tutorial_done = true
		needs_write = true
	# ⚠️ **迁移后必须落盘**：`from_dict()` 会就地补金币、把 version 写成当前版本，
	# 这些**只在内存里**。不写回去的话每次启动都重跑一遍迁移 —— 迁移幂等所以看不出错，
	# 但存档里永远停在旧版本号，排查时会以为迁移没生效（本次实踩）
	if needs_write:
		SaveManager.write(loaded.to_dict())
	return loaded


## 递归扫描 RAFT_CONFIG_DIR，收集所有非核心的模块配置（给商店货架）
func _load_raft_configs() -> void:
	raft_configs.clear()
	_scan_raft_configs(RAFT_CONFIG_DIR)


## 递归扫目录，加载 RaftConfig，排除自动产出的核心木筏
##
## **必须用 ResourceLoader.list_directory 而不是 DirAccess**：导出包里文本资源会被转成
## 二进制，DirAccess 看到的文件名是 `xxx.tres.remap`，按 `.tres` 过滤会一个都扫不到，
## 表现为打包后商店为空（编辑器里却正常）。list_directory 返回的是导出前编辑器里
## 看到的原始文件名，子目录名以 "/" 结尾，编辑器和导出包行为一致（Godot 4.4+）。
func _scan_raft_configs(p_dir_path: String) -> void:
	for entry in ResourceLoader.list_directory(p_dir_path):
		if entry.ends_with("/"):
			_scan_raft_configs(p_dir_path.path_join(entry.trim_suffix("/")))
		elif entry.ends_with(".tres"):
			var config := load(p_dir_path.path_join(entry)) as RaftConfig
			# 核心不进候选池，玩家不能自己放核心
			# 判 is_core 而不是 auto_tick：聚能模块也定时输出，但它是可放的普通模块
			if config != null and not config.is_core:
				var path := config.resource_path
				if not path.contains("/ricochet_raft/") \
						and not path.contains("/armor_pierce_raft/") \
						and not path.contains("/barrage_raft/") \
						and not path.contains("/killshot_raft/"):
					raft_configs.append(config)


# ---- 新手教程 ----
#
# 教程状态放在 Sandbox：它是唯一跨场景存活的节点（切场景只换 SceneHost 的子节点），
# 而教程本来就要横跨航行与组装两个场景。
# 进度（讲到第几句）存在 RunData 里，所以退游戏再进也能接着讲。

## 教程对话脚本。**一句一行**，玩家按 Enter 翻页。
## **不写「爱丽丝：」前缀**：说话人由左侧立绘 + 下面的名字标识
## `{player}` / `{ship}` 是起名之后才替换的占位符
const TUTORIAL_LINES: Array[String] = [
	"贵安，恭喜您，被选为这个故事的主人公。",
	"我是爱丽丝。首先请告诉我您的名字。",
	"{player}先生，和{ship}。真是个好名字。是呢，我觉得两个都是很好的名字",
	"您眼前的模块是您的船的核心，它的四周在自动发射弹药。",
	"请您点击右上角的「组装」（或按 ESC 打开菜单后选择「进入组装」），完善您的船。",
	"请您点击「商店」，用顶部的分类栏找到并购买「小推进器」和「普通」模块。",
	"请您将模块放在核心旁边，确保连接的三角形方向一致。",
	"航行中使用 W/S 前进后退，使用 A/D 左右转向。",
	"每个模块都会增加重量，让船移动变慢；推进器可以提高移动速度来抵消重量。",
	"请您点击 ESC，或者右上角的「返回航行」，试一试刚才装备的模块吧。",
	"攻击类模块吸收弹药后会转化成子弹发射以造成伤害。弹药拥有能量和破甲两项属性，在敌人拥有护盾时伤害等于能量加破甲，未拥有护盾时伤害等于能量。",
	"请再次打开商店",
	"商店的右边是升级按钮，请点击升级",
	"升级商店可以提高获得高等级模块的概率，现在回到改装界面",
	"这是一个加工类模块，可以改变子弹的属性。虽然似乎有着很大的潜力，但是弹药的耐久是有限的，一个弹药最多经过5次加工，第6次加工后会被直接销毁。",
	"另外，你可以按下F来放置传送带，传送带的重量只有普通模块的四分之一。",
	"……也差不多该开幕了呢。请不要气馁地跨越挫折，努力到最后吧。",
	"那么，我也只能陪您到这里为止了。",
]

## 关键句的序号（0 基）。**改台词顺序时只改这一组**：
## 判据与副作用都按名字取，不在正文里散落魔术数字
const LINE_ASK_NAME: int = 1        # 「首先请告诉我您的名字」→ 亮出输入框
const LINE_CONFIRM_NAME: int = 2    # 「XX先生，和XX」→ 显示真名、收起输入框
const LINE_ENTER_BUILD: int = 4     # 「点击 ESC 或组装」
const LINE_BUY: int = 5             # 「商店买推进器 + 普通」
const LINE_PLACE: int = 6           # 「放在核心旁边」
const LINE_BACK_VOYAGE: int = 9     # 「点击 ESC 回航行」
const LINE_FIGHT: int = 10          # 新弹种说明 → 放演示靶
const LINE_REOPEN_SHOP: int = 11    # 「请再次打开商店」
const LINE_UPGRADE_SHOP: int = 12   # 「商店的右边是升级按钮」
const LINE_RETURN_BUILD: int = 13   # 「现在回到改装界面」
const LINE_BOOST_REWARD: int = 14   # 强化奖励说明
const LINE_BELT_HINT: int = 15      # F 键传送带提示
## 必须完成对应动作才能继续的句子（Enter 也不能跳过）
const TUTORIAL_ACTION_LINES: Array[int] = [
	LINE_ENTER_BUILD, LINE_BUY, LINE_PLACE, LINE_BACK_VOYAGE,
	LINE_FIGHT, LINE_REOPEN_SHOP, LINE_UPGRADE_SHOP, LINE_RETURN_BUILD,
]

## 到第几句才把说话人从「？？？」换成真名：
## 只有第一句是「不知道谁在说话」，她自报家门那一句起就显示「爱丽丝」
const TUTORIAL_NAME_REVEAL_LINE: int = LINE_ASK_NAME
## 从第几句开始显示「按F1跳过新手教程」：
## 开场 / 自我介绍 / 起名这三句不给跳过提示，那几句本来就不在正题里
const TUTORIAL_SKIP_HINT_FROM_LINE: int = 3
## 教程购买阶段必须真正拿到手的两种模块（路径片段）
const TUTORIAL_PURCHASE_PARTS: Array[String] = [
	"/small_thruster_raft/",
	"/basic_raft/",
]
## 教程“正确放置普通”判断用的模块路径片段
const TUTORIAL_BASIC_PART: String = "/basic_raft/"
## 教程结束时发放的“强化”模块
const TUTORIAL_BOOST_CONFIG_PATH: String = \
	"res://_Project/raft/rafts/simple_boost_raft/simple_boost_raft_config.tres"
## 对话框右下角的操作提示。**固定文案**：它说明的是「怎么翻页」，不随台词变
const TUTORIAL_HINT_TEXT := "按ENTER继续对话"
## 对话框左下角的跳过提示。**F1**：Esc 在航行里打开菜单、在组装里是「返回航行」，
## 空格/回车是翻页，这些都被占了，F1 才是空键
const TUTORIAL_SKIP_HINT_TEXT := "按F1跳过新手教程"
## 说话人的立绘。**写死在常量里**：教程是一段固定演出，不需要数据驱动
const TUTORIAL_PORTRAIT_PATH := "res://_Project/Arts/pictures/Alice.PNG"
## 立绘的显示边长（正方形框，等比缩放居中，不变形）
const TUTORIAL_PORTRAIT_SIZE: float = 140.0
## 立绘下方的角色名：前两句显示「？？？」，报了名字之后换成真名
const TUTORIAL_SPEAKER_UNKNOWN := "？？？"
const TUTORIAL_SPEAKER_NAME := "爱丽丝"
## 玩家没填名字时的兜底称呼
const TUTORIAL_DEFAULT_PLAYER_NAME := "旅人"
const TUTORIAL_DEFAULT_SHIP_NAME := "小船"

# ---- 彩蛋：玩家把名字填成「格林」 ----
#
## 触发用的名字。**逐字比较**，不做模糊匹配
const EGG_PLAYER_NAME := "格林"
## 彩蛋台词。第一句还是爱丽丝在说，第二句身份不明（立绘撤掉、名字变回？？？）
const EGG_LINES: Array[String] = [
	"啊啊……格林大人……你回想起来了啊…我是……",
	"啊咧咧？我应该已经修改了他的记忆了啊。算了，再来一次吧。",
]
## 开始界面。彩蛋结束时靠它强制回到标题
const TITLE_SCENE := "res://_Project/Scenes/main.tscn"
## 教程专用 BGM。**盖掉按血量分档的那套**：教学途中掉血不该突然切歌
## 第 5 棒更换：和全局 BGM 统一成 Synthwave Battle Mixed New
const TUTORIAL_BGM := "Synthwave Battle Mixed New"
## 讲到开打（新弹种说明）那一句的序号：航行场景只在这一句刷演示靶
const TUTORIAL_FIGHT_STEP: int = LINE_FIGHT
## 对话框的 CanvasLayer 层级：压过场景 UI（10）与商店面板，低于淡入层（100）
const TUTORIAL_LAYER: int = 60

var _tutorial_active: bool = false
var _tutorial_panel: PanelContainer
var _tutorial_label: Label
## 立绘本身：彩蛋第二句要把它撤掉
var _tutorial_portrait: TextureRect
## 立绘下方那行名字（？？？ / 爱丽丝）
var _tutorial_speaker: Label
## 左下角「按F1跳过新手教程」，前几句要藏起来
var _tutorial_skip_hint: Label
## 右下角翻页提示：动作句显示“完成操作后自动继续”
var _tutorial_hint_label: Label
## 起名行（两个输入框 + 确定），只在「请告诉我您的名字」那一句显示
var _tutorial_naming: HBoxContainer
var _player_name_edit: LineEdit
var _ship_name_edit: LineEdit
## 演示靶是否已经被打光。**由航行场景通知**（on_wave_cleared 里调），
## 对话讲到「去击败那两艘飞船」之后靠它自动翻页
var _tutorial_fight_cleared: bool = false
## 购买教学里是否真的打开过商店；防止只靠背包已有物品跳过“点击商店”这一步
var _tutorial_shop_entered: bool = false
## 彩蛋进行到第几句。-1 = 没进彩蛋；0 / 1 = 正在播 EGG_LINES 的哪一句
var _egg_step: int = -1


## 教程模式开局把教程拉起来；正常游戏 / 读档不会走到这里启动
func _maybe_start_tutorial() -> void:
	if not SaveManager.is_tutorial_mode():
		return
	if run_data == null or run_data.tutorial_done:
		return

	_tutorial_active = true
	_egg_step = -1
	_tutorial_shop_entered = false
	# 教程曲在这里不再重复设置：`_lock_tutorial_bgm_before_load()` 已经在
	# 载入场景之前锁好了，这里再设一次会把同一首从头重播一遍
	# 存档里的进度可能越界（改过文案），夹一下再显示
	run_data.tutorial_step = clampi(run_data.tutorial_step, 0, TUTORIAL_LINES.size() - 1)
	# 读档时如果两件教程模块已经在手，视为曾经打开商店并购买完成
	if run_data.tutorial_step == LINE_BUY and _tutorial_has_purchase_items():
		_tutorial_shop_entered = true
	# 读档恰好停在升级提示这一句时，也保证升级费用足够
	if run_data.tutorial_step == LINE_UPGRADE_SHOP:
		_tutorial_ensure_upgrade_gold()
	_show_tutorial_line()


## 玩家把这一句要求的事做完就自动翻页，不必再按 ENTER。
## **只有需要动手的几句有判据**：开场、描述、结尾这类只认 ENTER
func _process(_delta: float) -> void:
	if not _tutorial_active or run_data == null:
		return
	# 彩蛋期间不自动翻页：那两句只认 Enter
	if _egg_step >= 0:
		return
	if _tutorial_panel == null or not _tutorial_panel.visible:
		return
	# 买模块这一句必须先真的打开过商店
	if run_data.tutorial_step == LINE_BUY and _tutorial_shop_is_open():
		_tutorial_shop_entered = true
	if _tutorial_line_done(run_data.tutorial_step):
		_advance_tutorial()


## 这一句是否必须完成动作才能继续（不能用 Enter 跳过）
func _tutorial_line_requires_action(p_line: int) -> bool:
	return TUTORIAL_ACTION_LINES.has(p_line)


## 第 p_line 句对应的动作做完没有。序号用上面那组命名常量，不写数字
func _tutorial_line_done(p_line: int) -> bool:
	match p_line:
		LINE_ENTER_BUILD:
			# 「点击右上角组装 / ESC 菜单里的进入组装」→ 人已经站在组装界面里
			return _is_in_scene(&"build")
		LINE_BUY:
			# 「买小推进器 + 普通」→ 必须先打开商店，并真的把这两件买到手
			return _tutorial_shop_entered and _tutorial_has_purchase_items()
		LINE_PLACE:
			# 「把模块放在核心旁边」→ 普通必须通过端口真正接到核心链路
			return _tutorial_has_connected_basic()
		LINE_BACK_VOYAGE:
			# 「点 ESC 回航行」→ 人已经在航行界面
			return _is_in_scene(&"voyage")
		LINE_FIGHT:
			# 演示靶清空（航行场景会来通知）
			return _tutorial_fight_cleared
		LINE_REOPEN_SHOP:
			# 打光敌人后必须再次打开商店
			return _tutorial_shop_is_open()
		LINE_UPGRADE_SHOP:
			# 只有在升级按钮真正可用并完成升级后才继续
			return run_data != null and run_data.shop_level > 1
		LINE_RETURN_BUILD:
			# 「现在回到改装界面」→ 关掉商店，回到组装界面
			return _is_in_scene(&"build") and not _tutorial_shop_is_open()
	return false


## 是否已经拿到教程要求购买的两件模块（背包或已放置都算）
func _tutorial_has_purchase_items() -> bool:
	for part in TUTORIAL_PURCHASE_PARTS:
		if not _tutorial_owns_part(part):
			return false
	return true


func _tutorial_owns_part(p_part: String) -> bool:
	if run_data != null:
		for config in run_data.bag:
			if config != null and config.resource_path.contains(p_part):
				return true
	var ship = _active_player_ship()
	if ship != null:
		for raft in ship.raft_manager.get_rafts():
			if raft != null and raft.config != null \
					and raft.config.resource_path.contains(p_part):
				return true
	return false


## 普通模块必须放在与核心有真实端口连接的位置。
## 组装场景不建连接图（见 build_scene._start），这里按 build_links 的同一套
## 面段规则手动 BFS，避免为了教学判定而把商店前的输入口隐藏掉。
func _tutorial_has_connected_basic() -> bool:
	var ship = _active_player_ship()
	var manager: RaftManager = null
	if ship != null:
		manager = ship.raft_manager as RaftManager
	if manager == null:
		return false
	var cores: Array[Raft] = manager.get_cores()
	if cores.is_empty():
		return false

	var visited: Dictionary = {}
	var queue: Array[Raft] = []
	for core in cores:
		visited[core] = true
		queue.append(core)

	while not queue.is_empty():
		var current: Raft = queue.pop_front()
		for out_dir in Direction.DIRECTIONS:
			for seg in current.get_segment_count(out_dir):
				if current.get_segment_kind(out_dir, seg) != PortKind.OUTPUT:
					continue
				var neighbor_cell := current.get_segment_neighbor_cell(out_dir, seg)
				var neighbor := manager.grid.get(neighbor_cell) as Raft
				if neighbor == null or neighbor == current or visited.has(neighbor):
					continue
				var in_dir := Direction.opposite(out_dir)
				var in_seg := neighbor.get_segment_facing(in_dir, neighbor_cell)
				if in_seg < 0:
					continue
				if neighbor.get_segment_kind(in_dir, in_seg) != PortKind.INPUT:
					continue
				if neighbor.config != null \
						and neighbor.config.resource_path.contains(TUTORIAL_BASIC_PART):
					return true
				visited[neighbor] = true
				queue.append(neighbor)
	return false


## 当前是否是组装界面且商店面板开着
func _tutorial_shop_is_open() -> bool:
	if active_scene == null or not is_instance_valid(active_scene):
		return false
	if not active_scene.has_method(&"is_shop_open"):
		return false
	return bool(active_scene.call(&"is_shop_open"))


## 取当前场景的玩家船。两个场景的船都叫 `PlayerShip` 且带 unique_name_in_owner，
## 按唯名取即可，不必为此再给 StageScene 加一层接口
func _active_player_ship():
	if active_scene == null or not is_instance_valid(active_scene):
		return null
	return active_scene.get_node_or_null("%PlayerShip")


## 航行场景通知「演示靶打完了」，对话据此自动翻到下一句
func notify_tutorial_wave_cleared() -> void:
	_tutorial_fight_cleared = true


## 对话翻页：**只认 Enter**，不走 `ui_accept`
## （那个还包含空格，而空格在组装场景里是「旋转 / 回航行」，会和翻页抢）
func _input(p_event: InputEvent) -> void:
	if not _tutorial_active:
		return

	var key := p_event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	# 彩蛋优先：这时候只认 Enter，连 F1 都吞掉——
	# 这段是强制演出，跳掉就接不上「清档回标题」的结局了
	if _egg_step >= 0:
		if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			_advance_egg()
		return

	# 跳过键优先：**F1 才是空键**，Esc/空格/回车都被场景或翻页占了
	if key.keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		_skip_tutorial()
		return

	# **先过 Enter 再分支**：起名框开着时，字母键必须让给输入框去打字。
	# 之前把「起名框开着」判在 Enter 之前，结果随便按一个字母都会走到确认，
	# 名字当场被填成默认值
	if key.keycode != KEY_ENTER and key.keycode != KEY_KP_ENTER:
		return

	# 吃掉这次输入：同一帧里别的节点不该再把它当成 ui_accept
	get_viewport().set_input_as_handled()

	if _tutorial_naming != null and is_instance_valid(_tutorial_naming) \
			and _tutorial_naming.visible:
		_confirm_names()
		return

	# 需要动手的句子不能靠 Enter 跳过：必须满足对应动作后才放行。
	# 自动翻页仍由 _process 里的 _tutorial_line_done 负责。
	if _tutorial_line_requires_action(run_data.tutorial_step) \
			and not _tutorial_line_done(run_data.tutorial_step):
		return

	_advance_tutorial()


## 跳过教程：直接记成「已看完」并收尾。**不回溯已经讲过的内容**，
## 教程是一次性引导，跳过只是不再显示
func _skip_tutorial() -> void:
	print("[教程] 玩家跳过了新手教程")
	_finish_tutorial()


## 翻到下一句；最后一句之后再按一次 Enter 就收尾
func _advance_tutorial() -> void:
	run_data.tutorial_step += 1
	if run_data.tutorial_step >= TUTORIAL_LINES.size():
		_finish_tutorial()
		return

	_run_tutorial_side_effect(run_data.tutorial_step)
	_show_tutorial_line()


## 讲到某一句时的副作用：
## - 讲到开打才放演示靶；
## - 升级提示出现时保证金币足够并刷新商店升级按钮；
## - 升级后回到改装界面，发放“强化”模块并刷新背包显示。
func _run_tutorial_side_effect(p_line: int) -> void:
	if p_line == LINE_FIGHT:
		_try_begin_fight()
	elif p_line == LINE_UPGRADE_SHOP:
		_tutorial_ensure_upgrade_gold()
		_refresh_tutorial_shop()
	elif p_line == LINE_BOOST_REWARD:
		_tutorial_grant_boost()


## 确保教程升级操作可以执行：不足升级费用时补到刚好够
func _tutorial_ensure_upgrade_gold() -> void:
	if run_data == null:
		return
	var cost := run_data.shop_upgrade_cost()
	if RunData.gold < float(cost):
		RunData.add_gold(float(cost) - RunData.gold)
	SaveManager.write(run_data.to_dict())


## 教程进度推进后刷新商店的升级按钮和金币显示（不重抽货架）
func _refresh_tutorial_shop() -> void:
	if active_scene != null and is_instance_valid(active_scene) \
			and active_scene.has_method(&"refresh_shop_for_tutorial"):
		active_scene.call(&"refresh_shop_for_tutorial")


## 发放一个“强化”到背包；玩家此时已经回到改装界面
func _tutorial_grant_boost() -> void:
	if run_data == null:
		return
	var config := load(TUTORIAL_BOOST_CONFIG_PATH) as RaftConfig
	if config == null:
		push_warning("教程：找不到强化模块配置 %s" % TUTORIAL_BOOST_CONFIG_PATH)
		return
	run_data.bag.append(config)
	if active_scene != null and is_instance_valid(active_scene) \
			and active_scene.has_method(&"reload_bag"):
		active_scene.call(&"reload_bag")
	SaveManager.write(run_data.to_dict())


## 对话框是否正在显示。**组装场景要靠它让开 Enter**：
## 那边空手按 ui_accept 会直接回航行，翻页时会误触
func is_tutorial_dialog_open() -> bool:
	return _tutorial_active and _tutorial_panel != null and _tutorial_panel.visible


## 当前场景是不是 p_key 指向的那个（`SCENES` 里的 key）
func _is_in_scene(p_key: StringName) -> bool:
	return active_scene != null and is_instance_valid(active_scene) and active_scene_key == p_key


## 让航行场景开始放演示靶。不在航行场景时什么都不会发生，
## 进场时 `_start_enemies()` 会按 `tutorial_step` 自己补上
func _try_begin_fight() -> void:
	if active_scene != null and is_instance_valid(active_scene):
		active_scene.begin_tutorial_fight()


## 显示当前这句。**面板建一次就复用**：教程期间没必要反复 new 节点
##
## 四件事一起刷新：正文（含名字替换）、说话人、跳过提示的显隐、起名行的显隐
func _show_tutorial_line() -> void:
	_build_tutorial_ui()
	if _tutorial_panel == null:
		return

	var was_visible := _tutorial_panel.visible
	# **先让面板可见再动焦点**：隐藏的控件 grab_focus() 不生效，
	# 起名那一句就点不到输入框了
	_tutorial_panel.visible = true
	if not was_visible:
		UiAnim.pop_in(_tutorial_panel)

	var line := clampi(run_data.tutorial_step, 0, TUTORIAL_LINES.size() - 1)
	var text := TUTORIAL_LINES[line]
	# 起名之后那句带 {player} / {ship}，显示时替换成玩家填的名字
	if text.contains("{player}") or text.contains("{ship}"):
		text = text.format({
			"player": _resolved_player_name(),
			"ship": _resolved_ship_name(),
		})
	_tutorial_label.text = text
	if _tutorial_hint_label != null:
		_tutorial_hint_label.text = "完成当前引导操作后自动继续" \
			if _tutorial_line_requires_action(line) else TUTORIAL_HINT_TEXT

	# 前两句是「谁在说话」的悬念，报了名字之后才换成真名
	_tutorial_speaker.text = TUTORIAL_SPEAKER_NAME if line >= TUTORIAL_NAME_REVEAL_LINE \
		else TUTORIAL_SPEAKER_UNKNOWN

	# 跳过提示只从正题开始显示：开场 / 自我介绍 / 起名这三句不给
	_tutorial_skip_hint.visible = line >= TUTORIAL_SKIP_HINT_FROM_LINE
	# 正常台词一律带立绘（彩蛋第二句才撤掉它，而那条路径不会回到这里）
	_tutorial_portrait.visible = true

	# 讲「请告诉我您的名字」时才亮出输入框，其余时候收起来
	var is_asking := line == LINE_ASK_NAME
	_tutorial_naming.visible = is_asking
	if is_asking:
		_player_name_edit.text = run_data.player_name
		_ship_name_edit.text = run_data.ship_name
		_player_name_edit.grab_focus()


## 起名确认：存进 RunData（要跨场景、跨重启），然后翻到「名字」那一句
func _confirm_names() -> void:
	if run_data == null:
		return

	var player_input := _player_name_edit.text.strip_edges()
	var ship_input := _ship_name_edit.text.strip_edges()
	# 空着就用兜底称呼：结果那句总得有个名字可念
	run_data.player_name = player_input if not player_input.is_empty() \
		else TUTORIAL_DEFAULT_PLAYER_NAME
	run_data.ship_name = ship_input if not ship_input.is_empty() \
		else TUTORIAL_DEFAULT_SHIP_NAME
	SaveManager.write(run_data.to_dict())

	_tutorial_naming.visible = false

	# 彩蛋：名字填「格林」就不走正常台词，改播特殊对话。
	# **立刻掐掉 BGM**：这段是「世界出了岔子」的演出，背景音乐留着会稀释气氛，
	# 而且最后要回到标题，标题本来就不该有音乐
	if run_data.player_name == EGG_PLAYER_NAME:
		AudioManager.stop_bgm()
		_show_egg_line(0)
		return

	_advance_tutorial()


## 播彩蛋的某一句。第一句还是爱丽丝在说；第二句立绘撤掉、名字变回「？？？」
func _show_egg_line(p_index: int) -> void:
	_build_tutorial_ui()
	if _tutorial_panel == null:
		return

	_egg_step = p_index
	_tutorial_panel.visible = true
	_tutorial_label.text = EGG_LINES[p_index]

	var is_alice := p_index == 0
	_tutorial_portrait.visible = is_alice
	_tutorial_speaker.text = TUTORIAL_SPEAKER_NAME if is_alice else TUTORIAL_SPEAKER_UNKNOWN
	# 强制演出不给跳过提示，也不留起名框
	_tutorial_skip_hint.visible = false
	if _tutorial_hint_label != null:
		_tutorial_hint_label.text = TUTORIAL_HINT_TEXT
	_tutorial_naming.visible = false


## 彩蛋推进：第一句 → 第二句；第二句 → 清掉教程存档并强制回到开始界面
func _advance_egg() -> void:
	if _egg_step == 0:
		_show_egg_line(1)
		return

	_egg_step = -1
	# 教程是独立存档，这里 clear 的只是 tutorial_save.json；主存档不受影响
	print("[教程] 格林线：清空教程存档并回到开始界面")
	_leave_tutorial_to_title()


## 显示用的玩家名：没填过就退到兜底称呼
func _resolved_player_name() -> String:
	if run_data != null and not run_data.player_name.is_empty():
		return run_data.player_name
	return TUTORIAL_DEFAULT_PLAYER_NAME


## 显示用的飞船名：同上
func _resolved_ship_name() -> String:
	if run_data != null and not run_data.ship_name.is_empty():
		return run_data.ship_name
	return TUTORIAL_DEFAULT_SHIP_NAME


## 教程结束/跳过：收起对话框、清掉教程存档并回主界面。
## 教程已改为独立入口，**不再把本局接到正常波次**，也不会写主存档
func _finish_tutorial() -> void:
	if _tutorial_panel != null and is_instance_valid(_tutorial_panel):
		_tutorial_panel.visible = false
	_leave_tutorial_to_title()


## 从教程返回开始界面。当前 SaveManager 在教程模式下只清 tutorial_save.json，
## 清完立刻切回主存档路径；主 save.json 从头到尾没被碰过
func _leave_tutorial_to_title() -> void:
	_tutorial_active = false
	if SaveManager.is_tutorial_mode():
		SaveManager.clear()
		SaveManager.set_tutorial_mode(false)

	# 回标题前把教程 BGM 收掉：标题界面不放音乐
	AudioManager.set_bgm_override("")
	AudioManager.stop_bgm()

	var error := get_tree().change_scene_to_file(TITLE_SCENE)
	if error != OK:
		push_error("教程：返回开始界面失败（%s），错误码 %d" % [TITLE_SCENE, error])


## 搭对话框：左下角一块半透明面板
## **布局**：左边一列是立绘（图 + 图下的角色名），右边一列放全部文字。
## 两列在同一个 HBox 里，**文字天然在立绘右侧，不会压到图上**
## **用代码搭而不是新建 .tscn**：与商店 / 按键面板同一套做法
func _build_tutorial_ui() -> void:
	if _tutorial_panel != null and is_instance_valid(_tutorial_panel):
		return

	var layer := CanvasLayer.new()
	layer.name = "TutorialLayer"
	layer.layer = TUTORIAL_LAYER
	add_child(layer)

	var panel := PanelContainer.new()
	panel.name = "TutorialPanel"
	# **左下角定宽，不铺满底部**：组装场景的右侧栏从 583px 起，
	# 底部通栏会把背包槽压住，而教程正要说“从背包拖模块”
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 20.0
	# 右边界 570：给侧栏的 583 再让 13px，避免贴边
	panel.offset_right = 570.0
	# 高度要装得下「立绘 + 名字」这一列；起名行出现时还要再挤一点，留足余量
	panel.offset_top = -252.0
	panel.offset_bottom = -24.0
	# **不吃鼠标**：对话框只负责显示，挡住下面的按钮就本末倒置了
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_tutorial_style())
	layer.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	# ⚠️ **容器也要设 IGNORE**：Control 的默认 mouse_filter 是 STOP，
	# 只给 Label 设是不够的——Margin/VBox/HBox 会把整块对话框区域的
	# 点击与滚轮全部吃掉，下面的商店就点不动了
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	# 横向两列：左立绘、右文字
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	# ---- 左列：立绘 + 图下的角色名 ----
	var portrait_box := VBoxContainer.new()
	portrait_box.add_theme_constant_override("separation", 4)
	portrait_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(portrait_box)

	# 立绘要能单独撤掉（彩蛋第二句），所以留引用
	_tutorial_portrait = TextureRect.new()
	_tutorial_portrait.texture = _load_texture(TUTORIAL_PORTRAIT_PATH)
	_tutorial_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# 等比塞进正方框再居中：换一张比例不同的立绘也不会被拉扁
	_tutorial_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tutorial_portrait.custom_minimum_size = Vector2(TUTORIAL_PORTRAIT_SIZE, TUTORIAL_PORTRAIT_SIZE)
	_tutorial_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_box.add_child(_tutorial_portrait)

	# 名字随台词变（？？？ → 爱丽丝），所以要留引用
	_tutorial_speaker = Label.new()
	_tutorial_speaker.text = TUTORIAL_SPEAKER_UNKNOWN
	_tutorial_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_speaker.add_theme_font_size_override("font_size", 16)
	_tutorial_speaker.add_theme_color_override("font_color", Color(0.92, 0.86, 1.0, 1.0))
	_tutorial_speaker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_box.add_child(_tutorial_speaker)

	# ---- 右列：正文 + 底部两个提示 ----
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)

	_tutorial_label = Label.new()
	_tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_label.add_theme_font_size_override("font_size", 18)
	_tutorial_label.add_theme_color_override("font_color", Color(0.96, 0.96, 1.0))
	_tutorial_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 撑满可用高度，把下面那行提示压到面板底部
	_tutorial_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tutorial_label)

	# 起名行：两个输入框 + 确定。**默认隐藏**，讲到「请告诉我您的名字」才亮。
	# 放在正文和底部提示之间，所以它出现时正文会往上让一点，不会盖住字
	_tutorial_naming = HBoxContainer.new()
	_tutorial_naming.add_theme_constant_override("separation", 8)
	_tutorial_naming.visible = false
	column.add_child(_tutorial_naming)

	_player_name_edit = LineEdit.new()
	_player_name_edit.placeholder_text = "你的名字"
	_player_name_edit.max_length = 12
	_player_name_edit.custom_minimum_size = Vector2(120.0, 30.0)
	_tutorial_naming.add_child(_player_name_edit)

	_ship_name_edit = LineEdit.new()
	_ship_name_edit.placeholder_text = "飞船的名字"
	_ship_name_edit.max_length = 12
	_ship_name_edit.custom_minimum_size = Vector2(140.0, 30.0)
	_tutorial_naming.add_child(_ship_name_edit)

	var confirm := Button.new()
	confirm.text = "确定"
	confirm.custom_minimum_size = Vector2(64.0, 30.0)
	confirm.pressed.connect(_confirm_names)
	_tutorial_naming.add_child(confirm)

	# 底部一行操作提示：左边跳过、右边翻页
	# **字号小一档**：它们是操作说明，不该和台词抢注意力
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)

	# 跳过提示要按台词显隐，留引用
	_tutorial_skip_hint = Label.new()
	_tutorial_skip_hint.text = TUTORIAL_SKIP_HINT_TEXT
	_tutorial_skip_hint.add_theme_font_size_override("font_size", 13)
	_tutorial_skip_hint.add_theme_color_override("font_color", Color(0.78, 0.7, 0.9, 1.0))
	_tutorial_skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_tutorial_skip_hint)

	_tutorial_hint_label = Label.new()
	_tutorial_hint_label.text = TUTORIAL_HINT_TEXT
	_tutorial_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 撑满剩余宽度，把「继续」推到最右
	_tutorial_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_hint_label.add_theme_font_size_override("font_size", 13)
	_tutorial_hint_label.add_theme_color_override("font_color", Color(0.72, 0.74, 0.82, 1.0))
	_tutorial_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_tutorial_hint_label)

	_tutorial_panel = panel
	_tutorial_panel.visible = false


## 读一张贴图，**导入缺失时直接读文件兜底**
##
## 场景：`Alice.PNG` 是大写扩展名、又刚丢进工程，编辑器可能一直没生成 `.import`，
## 此时 `load()` 拿到的是空。编辑器 / F5 运行时 `res://` 指向真实目录，直读能出图；
## 导出包里 PNG 会被烘成 `.ctex`，走的是上面那条 `load()`
func _load_texture(p_path: String) -> Texture2D:
	# **先 exists 再 load**：直接 load 一个没导入的路径会往控制台抛错误，
	# 而「还没导入」是允许的状态，不该因此刷红字
	if ResourceLoader.exists(p_path):
		var texture := load(p_path) as Texture2D
		if texture != null:
			return texture

	var image := Image.load_from_file(p_path)
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


func _make_tutorial_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.92)
	style.border_color = Color(0.85, 0.7, 1.0, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style
