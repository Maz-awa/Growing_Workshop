class_name CoreRaft
extends Raft
## 核心木筏
## 周期向外发射子弹，位置与数量都由 RaftManager 的初始布局决定

signal core_fired(dir: int)

## 每多少物理帧发射一轮
const FIRE_INTERVAL_FRAMES: int = 30
const DEFAULT_CORE_CONFIG := preload("res://_Project/raft/core/core_config.tres")

## 是否允许发射，拼船阶段由阶段状态机关闭
var is_firing: bool = true

## 距离下一次发射的剩余帧数
var _cooldown_frames: int = 0


func _init() -> void:
	config = DEFAULT_CORE_CONFIG


func _ready() -> void:
	super()
	# 原型阶段用暖色和普通木筏区分开
	modulate = Color(1.0, 0.65, 0.45)


func _on_physics_update(_delta: float) -> void:
	if not is_firing:
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return
	_cooldown_frames = FIRE_INTERVAL_FRAMES

	for fire_dir in Direction.mask_to_dirs(config.out_ports_mask):
		_fire(fire_dir)


## 从自己的格子朝指定方向发一颗舱内子弹
## 走的是和普通木筏一样的生成入口，不再由 BulletManager 代为发射
func _fire(p_dir: int) -> void:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		push_error("核心 %s 找不到 BulletManager，无法发弹" % name)
		return

	bullet_manager.spawn_bullet(cell, p_dir, BulletData.new(), 0)
	core_fired.emit(p_dir)
