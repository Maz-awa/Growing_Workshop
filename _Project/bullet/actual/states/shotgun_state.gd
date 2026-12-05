extends BulletState
## 霰弹：这颗子弹射出时不飞，而是原地炸成若干颗弹丸
## 每颗弹丸拿同一份 BulletData，只是换成弹丸类型、角度偏一点


## 一次生成的弹丸数量
const PELLET_COUNT: int = 4
## 弹丸相对原方向的左右偏移，度
const SPREAD_DEGREE: float = 2.0
## 弹丸用的子弹类型，伤害会被统一压到 0.2 倍
const PELLET_TYPE_PATH := "res://_Project/bullet/basic_buffs/shotgun_pellet_type.tres"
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


## 把本体复制成若干颗弹丸，角度在本体方向左右 SPREAD_DEGREE 内均匀铺开
func _spawn_pellets() -> void:
	var parent := bullet.get_parent()
	if parent == null:
		return

	var pellet_type := load(PELLET_TYPE_PATH) as BulletType
	if pellet_type == null:
		push_error("找不到霰弹弹丸类型：%s" % PELLET_TYPE_PATH)
		return

	var spread := deg_to_rad(SPREAD_DEGREE)

	for index in PELLET_COUNT:
		# 均匀分布在 [-spread, +spread] 之间
		var ratio := 0.0
		if PELLET_COUNT > 1:
			ratio = float(index) / float(PELLET_COUNT - 1)
		var offset := lerpf(-spread, spread, ratio)

		var data := bullet.data.duplicate(true) as BulletData
		data.bullet_type = pellet_type

		var pellet := BULLET_SCENE.instantiate() as Bullet
		pellet.setup(data, bullet.angle + offset, bullet.global_position)
		pellet.despawn_bounds = bullet.despawn_bounds
		pellet.add_to_group(&"world_bullet")

		parent.add_child(pellet)
		pellet.global_position = bullet.global_position
