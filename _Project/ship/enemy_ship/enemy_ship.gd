class_name EnemyShip
extends Ship
## 敌人的意思是不是哥们


const BULLET_SCENE := preload("res://_Project/bullet/bullet.tscn")

## 攻击目标
@export var target_entity: Entity
## 敌人的全部数值与状态机配置
@export var config: EnemyConfig

var target_position: Vector2
var state_machine: EnemyStateMachine
## 自己发射的子弹飞出这个矩形就销毁，由 EnemyManager 注入
var despawn_bounds: Rect2 = Rect2()

## 敌人的碰撞箱
## 因为 bullet.gd 里已经玩过了“圆形的碰撞箱是不是应该叫碰撞桶”这个梗，这里就不玩了
@onready var hit_shape: CollisionShape2D = $CollisionShape2D


func _physics_process(delta: float) -> void:
	target_position = get_target_position()

	if state_machine != null:
		state_machine.physics_update(delta)


## 船创建完成后的初始化，Ship._ready 会先建好 stats 再走到这里
func _on_ready() -> void:
	state_machine = _create_state_machine()


## 敌人死亡时放音效，之后交给 Ship._on_death 销毁
func _on_death(_death_cause) -> void:
	AudioManager.play_sfx(&"laugh", -12.0)
	super(_death_cause)


## 朝目标位置发射一颗子弹
func fire_at(p_target_position: Vector2) -> void:
	var enemy_stats := get_stats()
	if enemy_stats == null or enemy_stats.bullet_data == null:
		push_error("EnemyShip 缺少 bullet_data，无法开火")
		return

	# 每发都复制一份，避免多个敌人共用同一个 BulletData 时把 buff 写穿
	var data := enemy_stats.bullet_data.duplicate(true) as BulletData
	data.faction = faction

	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.setup(data, (p_target_position - global_position).angle(), global_position)
	bullet.add_to_group(&"world_bullet")
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = global_position
	bullet.despawn_bounds = despawn_bounds


func get_stats() -> EnemyStats:
	var enemy_stats := stats as EnemyStats
	if enemy_stats == null:
		push_error("EnemyShip 的 stats 不是 EnemyStats")
	return enemy_stats


## 获得目标实体的瞄准坐标
func get_target_position() -> Vector2:
	if target_entity == null:
		return global_position
	return target_entity.get_aim_position()


func _create_state_machine() -> EnemyStateMachine:
	if config == null:
		push_error("EnemyShip 没有配置 EnemyConfig")
		return null
	if config.state_machine_script == null:
		push_error("EnemyConfig 没有配置 state_machine_script")
		return null

	var machine := config.state_machine_script.new() as EnemyStateMachine
	if machine == null:
		push_error("EnemyConfig.state_machine_script 不是 EnemyStateMachine 的子类")
		return null

	machine.enemy_ship = self
	# 空字符串表示沿用状态机的默认路径，不能直接赋空值覆盖掉
	if config.states_dir_path != "":
		machine.states_dir_path = config.states_dir_path

	machine.register_states_from_dir()
	machine.on_enter()

	if machine.initial_state_key != &"":
		machine.change_state_by_key(machine.initial_state_key)

	return machine


func _create_stats() -> EnemyStats:
	var enemy_stats := EnemyStats.new()
	enemy_stats.setup(config)
	return enemy_stats
