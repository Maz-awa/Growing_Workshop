class_name StageScene
extends Node2D
## 场景基类：只保留「坐标换算 + 视口尺寸」这类与具体玩法无关的工具
##
## **不再有阶段切换**（S9 起）：`phase_finished` 信号与 `finish_phase()` 已删，
## 场景之间不互相访问节点、跨场景数据只通过 RunData 传这条约定仍然有效。
##
## **不再有「屏幕游玩区」**：那是单屏时代的做法——PlayArea 节点圈出屏幕一块，
## 相机、移动边界、碰撞墙全部从它反算。地图比屏幕大之后这条链就断了，
## 现在权威是世界矩形（由子类给），屏幕矩形只在组装模式算「看得见多大」时用得上。

## 游玩区四边各自向内收的像素，游戏内容不贴边
@export var play_area_margin: float = 48.0

## 跨场景数据，由 Sandbox 在加载场景时注入
var run_data: RunData
## 木筏配置随机池，由 Sandbox 注入
var raft_configs: Array[RaftConfig] = []

## 协调器本体，场景靠它申请切换场景
## **刻意不写 `Sandbox` 类型**：Sandbox 里也要 `preload` 本场景，
## 两边都写 class_name 类型会形成循环依赖
var sandbox: Node


## 由 Sandbox 在 add_child 之前注入，子类可以覆写它做自己的初始化
func setup(
	p_run_data: RunData,
	p_raft_configs: Array[RaftConfig],
	p_sandbox: Node = null
) -> void:
	run_data = p_run_data
	raft_configs = p_raft_configs
	sandbox = p_sandbox


## 落盘。**基类不实现**：航行与组装各有一份真相（位置 / 布局），
## 但 Sandbox 在切场景前要无条件调一次，所以这里必须有个空壳
func save_now() -> void:
	pass


## 申请切到另一个场景，按名字。子类只管调这个，不自己碰 SceneHost
##
## ⚠️ **必须按名字申请，不能让场景自己 `preload` 对方**：
## 航行场景要切去组装、组装场景要切回航行，两个脚本互相 preload
## 就形成循环资源依赖，加载顺序不可控（表现为某一方 `instantiate()` 返回 null）
func request_scene(p_key: StringName) -> void:
	if sandbox != null and sandbox.has_method("switch_scene"):
		sandbox.switch_scene(p_key)


## 世界坐标转格子坐标
func world_to_cell(p_position: Vector2) -> Vector2i:
	return Vector2i(
		roundi(p_position.x / Raft.CELL_SIZE),
		roundi(p_position.y / Raft.CELL_SIZE)
	)


## 屏幕上「看得见的那块区域」。子类按面板是否展开覆写
## 基类给全屏——航行的默认状态
func get_play_area_screen_rect() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport_size_for(1.0))


## 游玩区可用尺寸，已内收 play_area_margin，可直接拿来算相机缩放
func get_play_view_size() -> Vector2:
	var rect := get_play_area_screen_rect()
	return Vector2(
		maxf(rect.size.x - play_area_margin * 2.0, 0.0),
		maxf(rect.size.y - play_area_margin * 2.0, 0.0)
	)


## 世界矩形。**子类必须覆写**：基类没有「地图多大」这个概念
## 给一个退化值，让漏写覆写时表现成「船开不动」而不是崩掉
func get_play_area_world_rect() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2.ZERO)


## 船的移动范围
func get_play_bounds() -> Rect2:
	return get_play_area_world_rect().grow(-play_area_margin)


## 子弹的出界矩形：游玩区向外扩出一圈，保证墙在出界判定之内
## 反过来的话，子弹会在游玩区边界那一帧先被判出界销毁，永远撞不到墙，
## 弹射次数就成了死数据
func get_bullet_despawn_bounds(p_padding: float) -> Rect2:
	return get_play_area_world_rect().grow(p_padding)


## 让世界坐标 p_world_point 正好落在「可见区中心」时的相机位置
func get_camera_position_for_center(p_zoom: float, p_world_point: Vector2) -> Vector2:
	var viewport_center := get_viewport_size_for(1.0) * 0.5
	var target := get_play_area_screen_rect().get_center()
	return p_world_point - (target - viewport_center) / maxf(p_zoom, 0.01)


## 顶部状态栏的「电力 耗/发」文本，两个场景共用
## 总耗电 > 总发电时标「过载！」；有耗电模块没接到电时标「断电！」
func get_power_status_text() -> String:
	var ship := get_node_or_null("%PlayerShip") as PlayerShip
	if ship == null:
		return ""
	var s := ship.raft_manager.get_power_summary()
	var text := "电力 %d/%d" % [int(round(float(s["demand"]))), int(round(float(s["supply"])))]
	if int(s["overloaded"]) > 0:
		text += " 过载！"
	elif int(s["unpowered"]) > 0:
		text += " 断电！"
	return text


## 子类返回自己的相机，没有相机时返回空
func get_camera() -> Camera2D:
	return null


## 教程讲到「去击败那两艘飞船」时由 Sandbox 调用；只有航行场景会真的刷演示靶
## 基类不做事：组装场景里没有战斗
func begin_tutorial_fight() -> void:
	pass


## 教程结束、正常波次接管。只有航行场景有波次可刷
## **必须提供**：读完最后一句的那一刻玩家就在航行里，
## 不主动接上就得等他下次切场景，中间会一直空场
func begin_normal_waves() -> void:
	pass


## 视口在世界坐标下的尺寸，已考虑指定缩放
## 视口尺寸取 project.godot 的配置值，headless 下 get_viewport_rect() 不可靠
func get_viewport_size_for(p_zoom: float) -> Vector2:
	return Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	) / maxf(p_zoom, 0.01)


## 右侧 UI 侧栏的左边界（屏幕 x）
## 直接读场景里 SidePanel 的位置，不从可见区反推：
## 那会把两个本该独立的布局绑在一起，调一个另一个跟着动
func get_ui_panel_left() -> float:
	var panel := get_node_or_null(^"UILayer/SidePanel") as Control
	if panel != null:
		return panel.global_position.x
	return get_viewport_size_for(1.0).x * 0.5


## 右侧 UI 侧栏的宽度
func get_ui_panel_width() -> float:
	var panel := get_node_or_null(^"UILayer/SidePanel") as Control
	if panel != null:
		return panel.size.x
	return maxf(get_viewport_size_for(1.0).x - get_ui_panel_left(), 0.0)
