extends EnemyState
## BOSS 的行为：慢速朝玩家飘过去 + 周期性放射弹幕
##
## 它的核心威胁是「碾过去」——碰到模块就拆、碰到小怪就吞；
## 加强后额外会放慢速放射弹幕，让玩家不能只贴脸硬换血。

## 像素/秒
const MOVE_SPEED: float = 16.0
## 弹幕间隔（秒）
const VOLLEY_INTERVAL: float = 3.0
## 每轮弹幕数量
const VOLLEY_COUNT: int = 12
## 弹幕子弹模板（普通敌人子弹：2.0 能量 / 1.5 破甲 / 弹速 160）
const VOLLEY_BULLET_PATH := "res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres"

var _volley_timer: float = 0.0
var _volley_bullet: BulletData


func _init() -> void:
	state_name = &"boss_approach"


func _on_enter() -> void:
	_volley_timer = 0.0
	_volley_bullet = load(VOLLEY_BULLET_PATH) as BulletData


func _physics_update(delta: float) -> void:
	var target := enemy_ship.get_target_position()
	var to_target := target - enemy_ship.global_position
	# 贴脸时别抖：距离太小就停，否则方向向量会来回翻
	if to_target.length() >= 1.0:
		enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta

	_volley_timer += delta
	if _volley_timer >= VOLLEY_INTERVAL:
		_volley_timer = 0.0
		_fire_volley(target)


func _fire_volley(p_target: Vector2) -> void:
	if _volley_bullet == null:
		return
	AudioManager.play_sfx(&"boss_attack", -8.0, true)
	var base_angle := (p_target - enemy_ship.global_position).angle()
	for i in VOLLEY_COUNT:
		var angle := base_angle + TAU * float(i) / float(VOLLEY_COUNT)
		enemy_ship.fire_at(enemy_ship.global_position + Vector2.from_angle(angle) * 100.0, _volley_bullet)
