extends EnemyState
## 教程演示靶：慢慢飘向玩家、贴到一定距离就停住，**永远不开火**
##
## 不直接复用 basic_enemy 是有意的：那一套会朝玩家打三连发，
## 新手还没搞懂怎么装模块就被打死，教程会变成劝退。
## 这里只要它「看得见、打得死、不还手」三件事

## 漂移速度，像素/秒。**慢**：太快会一头撞上船，玩家看不清它是从哪来的
const MOVE_SPEED: float = 70.0
## 离目标多近就停住。太近会压住核心，玩家看不清自己刚放上去的模块
const STOP_DISTANCE: float = 140.0


func _init() -> void:
	state_name = &"tutorial"


## 状态实例复用，本状态没有可变字段，不需要 _on_enter 复位
func _physics_update(delta: float) -> void:
	var target := enemy_ship.get_target_position()
	var to_target := target - enemy_ship.global_position
	if to_target.length() <= STOP_DISTANCE:
		return

	# 按方向推进而不是 move_toward(target)：那样会一路飘到玩家身上，
	# 这里要的是「停在射程内一点的位置」当靶子
	enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta
