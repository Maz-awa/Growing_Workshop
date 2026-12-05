extends BulletState
## 霰弹：这颗子弹射出时不飞，而是原地炸成若干颗弹丸
## 每颗弹丸拿同一份 BulletData，只把「基础伤害」压到很低，buff 原样带过去


## 一次生成的弹丸数量
const PELLET_COUNT: int = 4
## 弹丸相对原方向的左右偏移上限，度。每颗在这个范围内随机取一个角度
const SPREAD_DEGREE: float = 2.5
## 弹丸基础伤害相对原始基础伤害的倍率
## 只压基础值，不动 buff，所以加算类 buff 会在每颗弹丸上各算一次
const BASE_DAMAGE_RATIO: float = 0.2
## 弹丸速度相对原子弹的倍率
const SPEED_RATIO: float = 1.5
## 弹丸用的子弹类型
const PELLET_TYPE_PATH := "res://_Project/raft/rafts/shotgun_raft/shotgun_pellet_type.tres"
const BULLET_SCENE := preload("res://_Project/bullet/actual/bullet.tscn")


func _init() -> void:
	state_name = &"shotgun"


func _on_enter() -> void:
	_spawn_pellets()

	# 本体不参与飞行，直接退场
	bullet.set_physics_process(false)
	bullet.queue_free()


func _physics_update(_delta: float) -> void:
	pass


## 把本体复制成若干颗弹丸，每颗的角度在本体方向左右 SPREAD_DEGREE 内随机
func _spawn_pellets() -> void:
	var parent := bullet.get_parent()
	if parent == null:
		return

	var pellet_type := load(PELLET_TYPE_PATH) as BulletType
	if pellet_type == null:
		push_error("找不到霰弹弹丸类型：%s" % PELLET_TYPE_PATH)
		return

	var spread := deg_to_rad(SPREAD_DEGREE)

	for _index in PELLET_COUNT:
		# 每颗独立随机，不做均匀铺开
		var offset := randf_range(-spread, spread)

		var data := bullet.data.duplicate(true) as BulletData
		data.bullet_type = pellet_type
		# 只压基础伤害，buff 不动
		data.base_shield *= BASE_DAMAGE_RATIO
		data.base_body *= BASE_DAMAGE_RATIO
		data.base_energy *= BASE_DAMAGE_RATIO
		# 弹丸飞得更快
		data.move_speed *= SPEED_RATIO

		var pellet := BULLET_SCENE.instantiate() as Bullet
		pellet.setup(data, bullet.angle + offset, bullet.global_position)
		pellet.despawn_bounds = bullet.despawn_bounds
		pellet.add_to_group(&"world_bullet")

		parent.add_child(pellet)
		pellet.global_position = bullet.global_position
