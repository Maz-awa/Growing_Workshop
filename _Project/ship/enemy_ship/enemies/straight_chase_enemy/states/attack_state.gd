extends EnemyState
## 原地发射子弹，超距或失去目标时切回追击
## 攻击参数属于状态自己，不单独做配置资源

## 子弹模板，暂时借用 basic_enemy 的，这个敌人要自己独占时再复制一份
const BULLET_DATA := preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
## 触发开火的距离
const ATTACK_RANGE: float = 200.0
## 两次开火的间隔帧数
const ATTACK_INTERVAL_FRAMES: int = 180

var _cooldown_frames: int


func _init() -> void:
	state_name = &"attack"


func _on_enter() -> void:
	# 状态实例复用，每次进入都要清掉上一轮残留的冷却
	_cooldown_frames = 0


func _physics_update(_delta: float) -> void:
	if enemy_ship.target_entity == null:
		change_state_to(&"chase")
		return

	var target := enemy_ship.get_target_position()

	if enemy_ship.get_aim_position().distance_to(target) > ATTACK_RANGE:
		change_state_to(&"chase")
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	enemy_ship.fire_at(target, BULLET_DATA)
	_cooldown_frames = ATTACK_INTERVAL_FRAMES
