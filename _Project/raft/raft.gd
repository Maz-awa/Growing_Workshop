class_name Raft
extends Sprite2D
## 木筏的基类
## 行为与表现全部由 RaftConfig 决定，核心木筏也只是配置里 is_core = true 的一种

signal core_fired(dir: int)

const CELL_SIZE: float = 16.0
const DEFAULT_CONFIG := preload("res://_Project/raft/rafts/basic_raft/basic_raft_config.tres")
## 原型阶段的基础贴图，正式美术资源到位后替换
const DEFAULT_TEXTURE := preload("res://_Project/Arts/icon.svg")
## 默认表现状态脚本
const DEFAULT_VISUAL_STATE_PATH := "res://_Project/raft/visual_states/default_visual_state.gd"

## 端口通道的宽度占格子的比例
const PORT_WIDTH_RATIO: float = 0.3
## 通道的占位颜色，比木筏贴图暗一档方便区分
const PORT_MODULATE := Color(0.25, 0.25, 0.25, 1.0)
## 箭头长度占格子的比例
const ARROW_SIZE_RATIO: float = 0.3

## 木筏所使用的配置文件
@export var config: RaftConfig
## 木筏的船体内坐标
@export var cell: Vector2i = Vector2i.ZERO
## 木筏朝向，UP 视作未旋转方向
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var raft_rot: int = Direction.UP:
	set(value):
		raft_rot = value
		rotation = _rot_to_angle(value)
		# 中心盖板不跟着木筏转，反向抵消
		if is_node_ready() and _center_sprite != null:
			_center_sprite.rotation = -rotation
			
## 是否被子弹占用
var is_occupied: bool = false
## 是否允许发射，只对 is_core 的配置有效
var is_firing: bool = true
## 行为，State 子类（状态机或单个状态），config 没配时为空
var behavior: State
## 表现状态，不经过状态机，直接持有
var visual_state: RaftVisualState

var _bullet_manager: BulletManager
## 本地方向 -> 通道 Sprite2D
var _port_sprites: Dictionary = {}
## 距离下一次核心发射的剩余帧数
var _cooldown_frames: int = 0

@onready var _port_up: Sprite2D = $PortUp
@onready var _port_right: Sprite2D = $PortRight
@onready var _port_down: Sprite2D = $PortDown
@onready var _port_left: Sprite2D = $PortLeft
@onready var _center_sprite: Sprite2D = $Center
@onready var _arrow_overlay: RaftArrowOverlay = $Arrows


func _ready() -> void:
	if config == null:
		config = DEFAULT_CONFIG
		
	_port_sprites = {
		Direction.UP: _port_up,
		Direction.RIGHT: _port_right,
		Direction.DOWN: _port_down,
		Direction.LEFT: _port_left,
	}
	
	_apply_texture()
	
	position = Vector2(cell) * CELL_SIZE
	modulate = config.modulate
	
	add_to_group(&"raft")
	
	_arrow_overlay.raft = self
	_refresh_port_visuals()
	_refresh_center_sprite()
	_create_visual_state()
	
	behavior = _create_behavior()
	
	refresh_visuals()
	
	
func _physics_process(delta: float) -> void:
	if behavior != null:
		behavior.physics_update(delta)
		
	if visual_state != null:
		visual_state.physics_update(delta)
		
	_on_physics_update(delta)
	
	
## 子类加自己的每帧逻辑就覆写这里，不要覆写 _physics_process
## 默认实现只处理核心木筏的周期发射
func _on_physics_update(_delta: float) -> void:
	if config == null or not config.is_core or not is_firing:
		return
		
	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return
	_cooldown_frames = config.fire_interval_frames
	
	for fire_dir in Direction.mask_to_dirs(config.out_ports_mask):
		_fire(fire_dir)
		
		
## 换配置后刷新全部表现，拼船预览会调
func apply_config(p_config: RaftConfig) -> void:
	config = p_config
	_apply_texture()
	modulate = config.modulate if config != null else Color.WHITE
	_refresh_port_visuals()
	_refresh_center_sprite()
	refresh_visuals()
	
	
## 刷新所有自绘节点
func refresh_visuals() -> void:
	queue_redraw()
	if _arrow_overlay != null:
		_arrow_overlay.queue_redraw()
		
		
## 中心覆盖层的亮度，由表现状态调
func set_center_glow(p_value: float) -> void:
	if _center_sprite == null:
		return
		
	_center_sprite.modulate = Color(p_value, p_value, p_value, 1.0)
	
	
## 返回世界方向下指定的 dir 是否有准入口
func can_enter(world_dir: int) -> bool:
	return Direction.has(_get_world_ports(config.in_ports_mask), world_dir)
	
	
## 返回世界方向下指定的 dir 是否有准出口
func can_exit(world_dir: int) -> bool:
	return Direction.has(_get_world_ports(config.out_ports_mask), world_dir)
	
	
## 子弹到达此木筏中心点时触发，由 BulletManager 调用
## 为了把「世界方向 → 本地方向」的换算锁死在这一处，子类不得直接重写此方法
func on_bullet_reached_center(data: BulletData, in_dir: int, p_sprite: BulletSprite) -> BulletCenterResult:
	return _handle_bullet(data, Direction.dir_rotate(in_dir, raft_rot, true), p_sprite)
	
	
## 在 on_bullet_reached_center 内部被调用，这里的 dir 都是本地方向
func _handle_bullet(data: BulletData, in_dir: int, p_sprite: BulletSprite) -> BulletCenterResult:
	var res := BulletCenterResult.new()
	
	_apply_bullet_config(data, res)
	
	var current_state := _current_state()
	if current_state != null:
		current_state.handle_bullet(data, res, in_dir, p_sprite)
		
	# 状态没有消费这颗子弹时，按默认出口交给下一颗
	if res.is_passable:
		var world_out_dir := Direction.dir_rotate(_resolve_out_dir(), raft_rot)
		request_spawn(cell, world_out_dir, data, p_sprite)
		
	return res
	
	
## 根据木筏的 config 数据配置子弹的 data 数据
func _apply_bullet_config(data: BulletData, res: BulletCenterResult) -> void:
	res.stay_time = config.stay_time
	
	for buff in config.buffs:
		data.damage_buffs.append(buff.duplicate(true))
		
	# 留空表示这块木筏不改变子弹类型
	if config.bullet_type != null:
		data.bullet_type = config.bullet_type
		
	data.data_changed.emit()
	
	
## 请求生成下一颗舱内子弹
func request_spawn(p_cell: Vector2i, p_dir: int, p_data: BulletData, p_sprite: BulletSprite) -> void:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		push_error("木筏 %s 找不到 BulletManager" % name)
		return
		
	# 寿命在离开当前格时已经扣过，子子弹直接继承
	bullet_manager.spawn_bullet(p_cell, p_dir, p_data, p_sprite.step_count + 1, p_sprite, p_sprite.life_left)
	
	
## 请求直接发射一颗真实子弹，用于「木筏把子弹变成实弹」这类特殊规则
func request_launch(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		push_error("木筏 %s 找不到 BulletManager" % name)
		return
		
	bullet_manager.request_launch(p_data, p_angle, p_position)
	
	
## 核心从自己的格子朝指定方向发一颗舱内子弹
func _fire(p_dir: int) -> void:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		push_error("核心 %s 找不到 BulletManager，无法发弹" % name)
		return
		
	bullet_manager.spawn_bullet(cell, p_dir, BulletData.new(), 0)
	core_fired.emit(p_dir)
	AudioManager.play_sfx(&"xjimix2", -26.0)
	
	
# ↓ 这玩意是ai写的 ↓
## 解析实际出口：default_out_dir 合法就直接用；
## 不合法时报警，并按 UP → RIGHT → DOWN → LEFT 的顺序回退到准出口里的第一个方向
## 回退仅用于测试期兜底，正式版应改成配置校验
func _resolve_out_dir() -> int:
	var out_dir := config.default_out_dir
	if Direction.has(config.out_ports_mask, out_dir):
		return out_dir
		
	var fallback := Direction.NONE
	for direction in Direction.DIRECTIONS:
		if Direction.has(config.out_ports_mask, direction):
			fallback = direction
			break
			
	push_warning("木筏 %s：默认出口 %s 不在准出口 %s 里，已回退为 %s" % [
		name,
		Direction.to_str(out_dir),
		Direction.to_str(config.out_ports_mask),
		Direction.to_str(fallback),
	])
	return fallback
	
	
## 获得考虑了木筏旋转的端口 mask
## 我只是觉得这么封装一下很好看而已（
func _get_world_ports(ports_mask: int) -> int:
	return Direction.mask_rotate(ports_mask, raft_rot)
	
	
## 把朝向换成贴图旋转角度，UP 为 0
func _rot_to_angle(p_rot: int) -> float:
	return Direction.dir_to_angle(p_rot) - Direction.dir_to_angle(Direction.UP)
	
	
## 按「config 贴图 > 场景直配贴图 > 默认贴图」的优先级选贴图，并缩放到格子大小
func _apply_texture() -> void:
	if config.texture != null:
		texture = config.texture
	elif texture == null:
		texture = DEFAULT_TEXTURE
		
	if texture == null:
		return
		
	var texture_size := texture.get_size()
	var longest := maxf(texture_size.x, texture_size.y)
	if longest > 0.0:
		scale = Vector2.ONE * (CELL_SIZE / longest)
		
		
## 按 config 的端口开关场景里预置的通道节点
## 子节点会继承 Raft 的 scale，所以 position 和 scale 都要除以父级缩放
func _refresh_port_visuals() -> void:
	if config == null:
		return
		
	var port_texture := config.texture if config.texture != null else DEFAULT_TEXTURE
	if port_texture == null:
		return
		
	var texture_size := port_texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
		
	var parent_scale := maxf(scale.x, 0.001)
	var all_mask := config.in_ports_mask | config.out_ports_mask
	
	for dir in _port_sprites:
		var sprite: Sprite2D = _port_sprites[dir]
		var port_enabled := Direction.has(all_mask, dir)
		sprite.visible = port_enabled
		
		if not port_enabled:
			continue
			
		sprite.texture = port_texture
		sprite.modulate = PORT_MODULATE
		sprite.rotation = _rot_to_angle(dir)
		sprite.position = Direction.dir_to_vec2(dir) * CELL_SIZE * 0.25 / parent_scale
		# 未旋转时通道朝 UP，沿 Y 轴长、X 轴窄
		sprite.scale = Vector2(
			CELL_SIZE * PORT_WIDTH_RATIO / (texture_size.x * parent_scale),
			CELL_SIZE * 0.5 / (texture_size.y * parent_scale)
		)
		
		
## 中心覆盖层：优先用 config.center_texture，大小留在场景里调
## 旋转反向抵消父级，保证盖板朝向不跟着木筏转
func _refresh_center_sprite() -> void:
	if _center_sprite == null:
		return
		
	var center_texture: Texture2D = null
	if config != null:
		center_texture = config.center_texture if config.center_texture != null else config.texture
	if center_texture == null:
		center_texture = DEFAULT_TEXTURE
		
	_center_sprite.texture = center_texture
	_center_sprite.rotation = -rotation
	
	
## 建表现状态；优先级：config 里配的 > 默认
func _create_visual_state() -> void:
	var script: Script = null
	if config != null:
		script = config.visual_state_script
	if script == null:
		script = load(DEFAULT_VISUAL_STATE_PATH) as Script
		
	if script == null:
		return
		
	var state := script.new() as RaftVisualState
	if state == null:
		push_error("RaftConfig.visual_state_script 不是 RaftVisualState 的子类")
		return
		
	state.raft = self
	state.on_enter()
	visual_state = state
	
	
## 按 config 创建行为（状态机或单个状态）；没配时返回空，木筏只做基础端口路由
func _create_behavior() -> State:
	if config == null or config.behavior_script == null:
		return null
		
	var behavior := config.behavior_script.new() as State
	if behavior == null:
		push_error("RaftConfig.behavior_script 不是 State 子类")
		return null
		
	# 注入木筏引用
	if behavior is RaftStateMachine:
		(behavior as RaftStateMachine).raft = self
	elif behavior is RaftState:
		(behavior as RaftState).raft = self
		
	# 状态机要注册子状态
	if behavior is StateMachine:
		(behavior as StateMachine).state_scripts = config.state_scripts
		
	behavior.on_enter()
	
	return behavior
	
	
## 取当前行为里的 RaftState：状态机取当前子状态，单个状态就是它自己
func _current_state() -> RaftState:
	if behavior is StateMachine:
		return (behavior as StateMachine).get_current_state() as RaftState
	return behavior as RaftState
	
	
## 懒加载子弹管理器，避免在 _ready 阶段依赖节点顺序
func _get_bullet_manager() -> BulletManager:
	if _bullet_manager == null:
		_bullet_manager = %BulletManager as BulletManager
	return _bullet_manager
