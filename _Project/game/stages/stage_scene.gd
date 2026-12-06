class_name StageScene
extends Node2D
## 阶段场景基类：battle / build / test_run 三者共用
## 只负责「游玩区几何 + 相机 + 退出时通知」，不含任何具体阶段的玩法逻辑
## 场景之间不互相访问节点，跨阶段数据只通过 RunData 传

## 本阶段结束，请求切到 p_key 阶段
signal phase_finished(p_key: StringName)

## 游玩区范围由场景里的 PlayArea 节点定义，不再用宽高比硬编码
## 想改范围直接在编辑器里拖它，相机、UI 侧栏、移动边界全部跟着走，一行代码都不用改
## 节点放在 CanvasLayer 下，拿到的是屏幕坐标，不受相机缩放影响
@export var play_area_path: NodePath = ^"UILayer/PlayArea"
## 游玩区四边各自向内收的像素，游戏内容不贴边
@export var play_area_margin: float = 48.0
## 战斗阶段的相机缩放，位置由它和游玩区自动算出
@export var battle_camera_zoom: float = 1.0
## 战斗时 (0,0) 距离游玩区底边的像素，玩家在下方迎击
@export var battle_player_bottom_offset: float = 80.0

## 找不到 PlayArea 节点时的兜底宽高比（宽 / 高）
const DEFAULT_PLAY_AREA_ASPECT: float = 0.9

## 跨阶段数据，由 Sandbox 在加载场景时注入
var run_data: RunData
## 木筏配置随机池，由 Sandbox 注入
var raft_configs: Array[RaftConfig] = []
## 波次配置列表，由 Sandbox 注入
var wave_configs: Array[EnemyWaveConfig] = []


## 由 Sandbox 在 add_child 之前注入，子类覆写它做自己的初始化
func setup(p_run_data: RunData, p_raft_configs: Array[RaftConfig],
		p_wave_configs: Array[EnemyWaveConfig]) -> void:
	run_data = p_run_data
	raft_configs = p_raft_configs
	wave_configs = p_wave_configs
	
	
## 世界坐标转格子坐标
func world_to_cell(p_position: Vector2) -> Vector2i:
	return Vector2i(
		roundi(p_position.x / Raft.CELL_SIZE),
		roundi(p_position.y / Raft.CELL_SIZE)
	)
	
	
## 游玩区在屏幕上的矩形，直接读场景里的 PlayArea 节点
## 节点在 CanvasLayer 下，get_global_rect() 就是屏幕坐标，与相机无关
## 找不到节点时退回「高度吃满、按默认比例居中」，保证场景没搭好也不会崩
func get_play_area_screen_rect() -> Rect2:
	var node := get_node_or_null(play_area_path) as Control
	if node != null and node.size.x > 0.0 and node.size.y > 0.0:
		return node.get_global_rect()
		
	var viewport_size := get_viewport_size_for(1.0)
	var play_width := viewport_size.y * DEFAULT_PLAY_AREA_ASPECT
	return Rect2(
		Vector2((viewport_size.x - play_width) * 0.5, 0.0),
		Vector2(play_width, viewport_size.y)
	)
	
	
## 游玩区可用尺寸，已内收 play_area_margin，可直接拿来算相机缩放
func get_play_view_size() -> Vector2:
	var rect := get_play_area_screen_rect()
	return Vector2(
		maxf(rect.size.x - play_area_margin * 2.0, 0.0),
		maxf(rect.size.y - play_area_margin * 2.0, 0.0)
	)
	
	
## 战斗相机位置：世界原点落在「游玩区横向中心、距底边 bottom_offset」处
## 由 screen = 视口中心 + (world - camera) * zoom 反解出来
func get_battle_camera_position() -> Vector2:
	var viewport_center := get_viewport_size_for(1.0) * 0.5
	var rect := get_play_area_screen_rect()
	var anchor := Vector2(rect.get_center().x, rect.end.y - battle_player_bottom_offset)
	return -(anchor - viewport_center) / maxf(battle_camera_zoom, 0.01)
	
	
## 游玩区在世界坐标里的矩形（已内收 play_area_margin）
## 供战斗阶段的移动边界、刷怪范围使用
func get_play_bounds() -> Rect2:
	var zoom := maxf(battle_camera_zoom, 0.01)
	var viewport_center := get_viewport_size_for(1.0) * 0.5
	var rect := get_play_area_screen_rect()
	var camera_position := get_battle_camera_position()
	
	var world_position := camera_position + (rect.position - viewport_center) / zoom
	var world_size := rect.size / zoom
	var inset := play_area_margin / zoom
	return Rect2(
		world_position + Vector2(inset, inset),
		Vector2(
			maxf(world_size.x - inset * 2.0, 0.0),
			maxf(world_size.y - inset * 2.0, 0.0)
		)
	)
	
	
## 战斗相机的完整可见区域，子弹飞出这里就销毁
func get_battle_view_bounds() -> Rect2:
	var viewport_world := get_viewport_size_for(battle_camera_zoom)
	return Rect2(get_battle_camera_position() - viewport_world * 0.5, viewport_world)
	
	
## 游玩区在世界坐标里的矩形，**不内收** margin
## 与 get_play_bounds() 的区别：那个是给玩家移动用的活动范围，四周留了边距；
## 这个是给碰撞墙用的，墙必须正好贴在玩家看得见的那条框线上
func get_play_area_world_rect() -> Rect2:
	var zoom := maxf(battle_camera_zoom, 0.01)
	var viewport_center := get_viewport_size_for(1.0) * 0.5
	var rect := get_play_area_screen_rect()
	var camera_position := get_battle_camera_position()
	return Rect2(camera_position + (rect.position - viewport_center) / zoom, rect.size / zoom)
	
	
## 子弹的出界矩形：游玩区向外扩出一圈，保证墙在出界判定之内
## 反过来的话，子弹会在游玩区边界那一帧先被判出界销毁，永远撞不到墙，
## 弹射次数就成了死数据
func get_bullet_despawn_bounds(p_padding: float) -> Rect2:
	return get_play_area_world_rect().grow(p_padding)
	
	
## 切到战斗阶段的相机
func apply_battle_camera() -> void:
	var camera := get_camera()
	if camera != null:
		camera.zoom = Vector2.ONE * battle_camera_zoom
		camera.global_position = get_battle_camera_position()
	
	
## 让世界坐标 p_world_point 正好落在「游玩区中心」时的相机位置
## 试运行把船体中心、组装把放置区中心对齐到这里，所以两者都自然居中
## 游玩区节点拖到哪，居中就跟着到哪，不需要各场景自己算偏移
func get_camera_position_for_center(p_zoom: float, p_world_point: Vector2) -> Vector2:
	var viewport_center := get_viewport_size_for(1.0) * 0.5
	var target := get_play_area_screen_rect().get_center()
	return p_world_point - (target - viewport_center) / maxf(p_zoom, 0.01)
	
	
## 子类返回自己的相机，没有相机时返回空
func get_camera() -> Camera2D:
	return null
	
	
## 视口在世界坐标下的尺寸，已考虑指定缩放
## 视口尺寸取 project.godot 的配置值，headless 下 get_viewport_rect() 不可靠
func get_viewport_size_for(p_zoom: float) -> Vector2:
	return Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	) / maxf(p_zoom, 0.01)
	
	
## 游玩区在屏幕宽度上占的比例
func get_play_area_screen_ratio() -> float:
	var viewport_width := get_viewport_size_for(1.0).x
	if is_zero_approx(viewport_width):
		return 0.5
	return clampf(get_play_area_screen_rect().size.x / viewport_width, 0.0, 1.0)
	
	
## 右侧 UI 侧栏的左边界（屏幕 x），等于游玩区的右边界
func get_ui_panel_left() -> float:
	return get_play_area_screen_rect().end.x
	
	
## 右侧 UI 侧栏的宽度
func get_ui_panel_width() -> float:
	return maxf(get_viewport_size_for(1.0).x - get_ui_panel_left(), 0.0)
	
	
## 请求切换阶段，子类直接调它
func finish_phase(p_key: StringName) -> void:
	phase_finished.emit(p_key)