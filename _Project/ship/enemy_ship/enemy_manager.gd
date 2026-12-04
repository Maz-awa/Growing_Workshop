class_name EnemyManager
extends Node2D
## 敌人波次生成与回收
## 原型阶段不做对象池，敌人死亡后直接 queue_free

signal wave_cleared

## 敌人模板场景
@export var enemy_scene: PackedScene
## 本波使用的敌人配置，为空时用模板场景内联的那份
@export var enemy_config: EnemyConfig
## 敌人要攻击的目标
@export var target_entity: Entity
## 一波的敌人数量
@export var wave_size: int = 5
## 两次生成之间的物理帧间隔
@export var spawn_interval_frames: int = 60
## 敌人生成的纵向位置（世界坐标，玩家在原点附近）
@export var spawn_y: float = -280.0
## 敌人生成的横向随机范围
@export var spawn_x_range: float = 200.0
## 敌人子弹飞出这个矩形就销毁，由 Sandbox 注入
var despawn_bounds: Rect2 = Rect2()

## 本波还没生成的敌人数量
var _remaining: int = 0
## 场上还活着的敌人数量
var _alive: int = 0
## 距离下一次生成的帧数
var _cooldown_frames: int = 0
## 是否处在生成阶段
var _is_spawning: bool = false


## 开始一波；重复调用会先清场再重新开始
func start_wave() -> void:
	clear_all()
	_remaining = wave_size
	_cooldown_frames = 0
	_is_spawning = true


func clear_all() -> void:
	_is_spawning = false
	_remaining = 0
	_alive = 0

	for enemy in get_children():
		if enemy is EnemyShip:
			enemy.queue_free()


## 立刻生成一只敌人，不参与波次计数以外的逻辑
func spawn_one() -> EnemyShip:
	if enemy_scene == null:
		push_error("EnemyManager 没有配置 enemy_scene")
		return null

	var enemy := enemy_scene.instantiate() as EnemyShip
	if enemy == null:
		push_error("EnemyManager.enemy_scene 不是 EnemyShip 场景")
		return null

	if enemy_config != null:
		enemy.config = enemy_config
	enemy.target_entity = target_entity
	enemy.despawn_bounds = despawn_bounds
	enemy.position = Vector2(
		randf_range(-spawn_x_range, spawn_x_range),
		spawn_y
	)

	add_child(enemy)
	_alive += 1
	enemy.stats.died.connect(_on_enemy_died)

	return enemy


func _physics_process(_delta: float) -> void:
	if not _is_spawning:
		return

	if _remaining <= 0:
		_is_spawning = false
		_check_wave_cleared()
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	spawn_one()
	_remaining -= 1
	_cooldown_frames = spawn_interval_frames


func _on_enemy_died(_death_cause) -> void:
	_alive = maxi(_alive - 1, 0)
	_check_wave_cleared()


## 生成完毕且场上没有活着的敌人时，宣布本波结束
func _check_wave_cleared() -> void:
	if _is_spawning or _remaining > 0 or _alive > 0:
		return
	wave_cleared.emit()
