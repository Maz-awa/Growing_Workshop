extends EnemyShip
## BOSS：一个移动的灾害，碰到什么吃什么
##
## 血量 / 护甲 / 被弹判定 / 进 `entity_enemy` 组全部复用 EnemyShip 那一套，
## 多出来的只有两件事：进 `entity_boss` 组（HUD 靠它找）、碰到就摧毁

func _on_ready() -> void:
	super()
	add_to_group(&"entity_boss")
	# Entity._ready 已经把 area_entered 接给自己的信号转发，这里再挂一个，
	# 两个回调都会跑：一个负责 entity_entered，一个负责「碾碎」
	area_entered.connect(_on_touch)


## 碰到模块就拆、碰到小怪就吞。**只处理这两种**：
## 玩家船体本身不在处理范围内（船是模块的容器，没有独立血量）
func _on_touch(p_area: Area2D) -> void:
	if p_area is Raft:
		_crush_raft(p_area as Raft)
	elif p_area is EnemyShip and p_area != self:
		_crush_enemy(p_area as EnemyShip)


## 拆掉一块模块。**核心不拆**：核心没了整条船就废了，玩家只能重开，
## 那是「坏档」不是「难度」
func _crush_raft(p_raft: Raft) -> void:
	if not is_instance_valid(p_raft):
		return
	if p_raft.config != null and p_raft.config.is_core:
		return

	var manager := p_raft.get_parent() as RaftManager
	if manager == null:
		return

	manager.remove_raft(p_raft.cell)
	AudioManager.play_sfx(&"destroy", -6.0)


## 吞掉一只小怪。**走 stats.die() 而不是 queue_free()**：
## 那样 EnemyManager 的存活计数才会跟着减，波次清场判定才不会卡死
func _crush_enemy(p_enemy: EnemyShip) -> void:
	if not is_instance_valid(p_enemy):
		return
	p_enemy.get_stats().die(ShipStats.DeathCause.CRUSHED)
