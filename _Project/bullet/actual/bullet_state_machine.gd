class_name BulletStateMachine
extends StateMachine
## 子弹移动状态机

var bullet: Bullet


## 只接受子弹状态
func can_handle(next: State) -> bool:
	return next is BulletState
	
	
func _setup_state(state: State) -> bool:
	var bullet_state := state as BulletState
	if bullet_state == null or bullet == null:
		return false
	bullet_state.bullet = bullet
	return true
