class_name BulletCenterResult
extends RefCounted
## 木筏接受子弹后需要告诉 BulletManager 的信息


## 原子弹是否可继续传递
var is_passable: bool = true
## 原子弹在木筏中央的停留时间
var stay_time: float = 0.0
## 原子弹的出口方向
var out_dir: int = Direction.NONE
## 额外生成的子弹的数组
var spawned_bullets: Array[SpawnedBullet] = []


## 根据输入 rot 旋转所有可旋转的成员变量
## 方便外部调用时根据木筏方向旋转数据
func rotate_all(rot: int) -> void:
	if out_dir != Direction.NONE:
		out_dir = Direction.dir_rotate(out_dir, rot)
	for spawned_bullet in spawned_bullets:
		spawned_bullet.dir = Direction.dir_rotate(spawned_bullet.dir, rot)


## 额外子弹的初始配置信息
class SpawnedBullet:
	var dir: int
	var data: BulletData
	
	func _init(input_dir: int, input_data: BulletData = null) -> void:
		dir = input_dir
		data = input_data
