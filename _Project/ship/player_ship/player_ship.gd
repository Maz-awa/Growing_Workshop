class_name PlayerShip
extends Ship
## 玩家船根节点

## 常态移动速度
@export var move_speed: float = 200.0
## 低速模式的倍率
@export var slow_ratio: float = 0.4
## 本体血量上限（基础值，实际值会按关卡倍率放大）
## 10 点时敌人一发 1 点伤害，10 发就死，容错太窄；30 点让玩家能吃几次失误
@export var max_hp: float = 30.0
## 护盾上限，开局满盾
## **不能高**：护盾是百分比减伤，满盾即完全免伤，20 已经是安全上限
## 想变强只能靠护盾模块的恢复量，抬高上限会让玩家直接被锁成无敌
@export var max_shield: float = 20.0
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
	# 这里不建连接图：拼船阶段还要反复摆放拆除，建了也是白建
	# 等真正进入战斗或开试运行时由战斗状态调 build_links()
	bullet_manager.raft_manager = raft_manager
	
	
## 数值从 @export 灌进 stats，Ship._ready 在创建时就调用
## 血量跟着关卡涨，护盾不涨：护盾是减伤率的分母，涨了就是变相免伤
func _create_stats() -> ShipStats:
	var ship_stats := ShipStats.new()
	ship_stats.max_hp = max_hp * RunData.level_scale
	ship_stats.hp = ship_stats.max_hp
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
	# 玩家死亡 = 这一局结束：清空存档并退出
	# 清档必须在 queue_free 之前做，这里还是活节点，不依赖任何场景状态
	SaveManager.clear()
	print("[失败] 存档已清空，退出游戏")
	get_tree().quit()
	
	
## 清掉场上所有活跃子弹，阶段切换时用
func clear_all_bullets() -> void:
	if bullet_manager == null:
		return
		
	bullet_manager.clear_transits()
	bullet_manager.clear_all_world_bullets()
	
	
## 把船摆回原点，拼船阶段用
func reset_to_origin() -> void:
	global_position = Vector2.ZERO
