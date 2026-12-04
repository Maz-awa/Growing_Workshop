extends GameState
## 战斗阶段：核心开火，清完一波后自动进入拼船


func _init() -> void:
	state_name = &"battle"


func _on_enter() -> void:
	# 从拼船切回来时清掉残留子弹，避免拼船阶段留下的旧子弹继续飞
	if is_instance_valid(sandbox.player_ship):
		sandbox.player_ship.clear_all_bullets()

	sandbox.core_raft.is_firing = true

	if not sandbox.enemy_manager.wave_cleared.is_connected(_on_wave_cleared):
		sandbox.enemy_manager.wave_cleared.connect(_on_wave_cleared)
	sandbox.enemy_manager.start_wave()

	print("[阶段] 进入战斗")


func _on_exit() -> void:
	sandbox.core_raft.is_firing = false

	if sandbox.enemy_manager.wave_cleared.is_connected(_on_wave_cleared):
		sandbox.enemy_manager.wave_cleared.disconnect(_on_wave_cleared)
	sandbox.enemy_manager.clear_all()


func _physics_update(_delta: float) -> void:
	# 调试用：不打敌人也能手动跳到拼船阶段
	if Input.is_action_just_pressed(&"ui_accept"):
		change_state_to(&"build")


func _on_wave_cleared() -> void:
	print("[阶段] 本波清空")
	change_state_to(&"build")
