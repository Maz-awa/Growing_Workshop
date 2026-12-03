class_name BulletSprite
extends Sprite2D
## 仅在逻辑与画面表现上存在的“预备子弹”节点
## 仅处理子弹贴图与数据传递，具体行为由 bullet_manager 决定


signal bullet_arrived

var move_time := 1.0

var _movement_tween: Tween

var bullet_data: BulletData


func _ready() -> void:
	if bullet_data != null:
		bullet_data.data_changed.connect(_on_data_changed)


#func _draw() -> void:
	#if bullet_data == null:
		#push_warning("绘制子弹时未发现配置文件！")
		#return
	#
	#if bullet_data.damage > 1:
		#draw_circle(Vector2.ZERO, 6.0, Color(1.0,0.3, 0.3))
	#else:
		#draw_circle(Vector2.ZERO, 6.0, Color(1.0,0.85, 0.3))


func move_to(target: Vector2) -> void:
	if _movement_tween and _movement_tween.is_valid():
		_movement_tween.kill()
	
	_movement_tween = create_tween()
	_movement_tween.tween_property(self, "position", target, move_time)
	_movement_tween.finished.connect(_on_movement_tween_finished, CONNECT_ONE_SHOT)


func launch() -> void:
	print("Bullet launch! Damage is: %s" % bullet_data.damage)
	die()


func die() -> void:
	queue_free()


## 完成一次移动（通常是走完半格木筏）时触发
func _on_movement_tween_finished() -> void:
	bullet_arrived.emit()


## bullet_data 发生数据更新时触发
## 用于更新子弹的绘制表现
func _on_data_changed() -> void:
	modulate = Color.RED if bullet_data.damage > 1 else Color.WHITE
