class_name PlayerShip
extends Ship
## 玩家船根节点

## 常态移动速度
@export var move_speed: float = 200.0
## 低速模式的倍率
@export var slow_ratio: float = 0.4
## 本体血量上限
@export var max_hp: float = 10.0
## 护盾上限，开局满盾
@export var max_shield: float = 15.0
## 移动范围，由 Sandbox 在初始化时按游玩区比例注入
var move_bounds: Rect2 = Rect2(-151.0, -476.0, 643.0, 552.0)

## 是否允许移动，拼船阶段由阶段状态机关闭
var is_movement_enabled: bool = true

@onready var raft_manager: RaftManager = %RaftManager
@onready var bullet_manager: BulletManager = %BulletManager
## 低速时显示的判定点，仿东方
@onready var _hit_point: Sprite2D = $HitPoint


## 船创建完成后建立木筏管理器与子弹管理器的引用关系
func _on_ready() -> void:
	# 供需要找玩家船的东西（比如能量盾木筏）使用
	add_to_group(&"entity_player")
	
	if raft_manager == null or bullet_manager == null:
		push_error("PlayerShip 缺少 RaftManager 或 BulletManager")
		return
		
	raft_manager.build_initial_layout()
	bullet_manager.raft_manager = raft_manager
	
	
## 数值从 @export 灌进 stats，Ship._ready 在创建时就调用
func _create_stats() -> ShipStats:
	var ship_stats := ShipStats.new()
	ship_stats.max_hp = max_hp
	ship_stats.hp = max_hp
	ship_stats.max_shield = max_shield
	ship_stats.shield = max_shield
	return ship_stats
	
	
func _physics_process(delta: float) -> void:
	if not is_movement_enabled:
		_hit_point.visible = false
		return
		
	var is_focusing := Input.is_action_pressed(&"focus_mode")
	_hit_point.visible = is_focusing
	
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if direction == Vector2.ZERO:
		return
		
	var speed := move_speed
	if is_focusing:
		speed *= slow_ratio
		
	global_position = (global_position + direction * speed * delta).clamp(
		move_bounds.position, move_bounds.end
	)
	
	
func _on_death(_death_cause) -> void:
	print("哎你怎么似了")
	AudioManager.play_sfx(&"lives", -20.0)
	# 占位：暂时直接销毁，以后改成留在场上显示残骸 / 失败界面
	queue_free()
	
	
## 清掉场上所有活跃子弹，阶段切换时用
func clear_all_bullets() -> void:
	if bullet_manager == null:
		return
		
	bullet_manager.clear_all_ship_bullets()
	bullet_manager.clear_all_world_bullets()
	
	
## 把船摆回原点，拼船阶段用
func reset_to_origin() -> void:
	global_position = Vector2.ZERO
