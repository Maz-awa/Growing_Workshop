extends WaveState
## BOSS 波：一只极慢的 BOSS ＋ 很低频补位的小怪
##
## 清场判定只看「场上没有敌人」：BOSS 死了 `get_alive_count()` 归零，
## 本波自然结束，VoyageScene 收到 wave_cleared 后进胜利画面

## BOSS 的配置 key
const BOSS_KEY: StringName = &"boss"
## 补位小怪用的配置 key
const MOB_KEY: StringName = &"basic"
## 小怪间隔帧数。**比正常波慢得多**（300 帧 = 5 秒一只）：
## BOSS 战的注意力应该在 BOSS 身上，杂兵只是不让场地太干净
const MOB_INTERVAL_FRAMES: int = 180
## 小怪生成点在战斗区上边界下多少
const MOB_SPAWN_TOP_INSET: float = 40.0
## 小怪横向随机范围
const MOB_SPAWN_X_RANGE: float = 220.0
## BOSS 初始位置相对战斗区中心的纵向偏移（在视野内偏上，慢慢压进来）
const BOSS_SPAWN_OFFSET_Y: float = -120.0

var _boss_spawned: bool = false
var _mob_cooldown: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"boss_wave"


## 状态实例复用：三个进度字段都要归零
func _on_enter() -> void:
	_boss_spawned = false
	_mob_cooldown = 0
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if not _boss_spawned:
		_spawn_boss()
		return

	# 小怪低频补位：先递减冷却，到 0 就刷一只并重置
	if _mob_cooldown > 0:
		_mob_cooldown -= 1
	else:
		_spawn_mob()
		_mob_cooldown = MOB_INTERVAL_FRAMES

	# BOSS 死且小怪清空才算本波结束
	if not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()


func _spawn_boss() -> void:
	# 缺场景时宁可不刷：`spawn_one` 会退回通用敌人场景，
	# 那样「BOSS」会变成一只普通小怪，打完还直接判通关——比不刷更难查
	if manager.boss_scene == null:
		push_error("BOSS 波：EnemyManager.boss_scene 没有配置")
		_boss_spawned = true
		return

	# **传自己的场景**：EnemyManager 默认那个是普通小怪
	var boss := manager.spawn_one(manager.get_wave_enemy_config(BOSS_KEY), manager.boss_scene)
	if boss == null:
		return

	var center := manager.get_combat_bounds().get_center()
	boss.position = center + Vector2(0.0, BOSS_SPAWN_OFFSET_Y)
	_boss_spawned = true


func _spawn_mob() -> void:
	var mob := manager.spawn_one(manager.get_wave_enemy_config(MOB_KEY))
	if mob == null:
		return

	var bounds := manager.get_combat_bounds()
	mob.position = Vector2(
		bounds.get_center().x + randf_range(-MOB_SPAWN_X_RANGE, MOB_SPAWN_X_RANGE),
		bounds.position.y + MOB_SPAWN_TOP_INSET
	)
