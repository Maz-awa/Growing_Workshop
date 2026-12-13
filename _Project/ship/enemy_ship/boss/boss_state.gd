extends EnemyState
## BOSS 的行为：**极慢地**朝玩家飘过去，不射击
##
## 它的威胁不是弹幕，而是「碾过去」——碰到模块就拆、碰到小怪就吞。
## 所以速度必须低到玩家有足够时间决定「先跑还是先打」：
## 10 px/s 大约是每 1.6 秒挪一格，从地图另一头开到玩家面前要一分多钟

## 像素/秒
const MOVE_SPEED: float = 10.0


func _init() -> void:
	state_name = &"boss_approach"


func _physics_update(delta: float) -> void:
	var target := enemy_ship.get_target_position()
	var to_target := target - enemy_ship.global_position
	# 贴脸时别抖：距离太小就停，否则方向向量会来回翻
	if to_target.length() < 1.0:
		return

	enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta
