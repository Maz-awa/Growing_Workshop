class_name BulletSprite
extends Node2D

signal bullet_arrived

var move_time := 1.0

var _movement_tween: Tween

#func _ready() -> void:
	#bullet_arrived.connect(func(): print("arrived ", position))
	#move_to(position + Vector2(124, 0))


func _draw() -> void:
	draw_circle(Vector2.ZERO, 6.0, Color(1.0,0.85, 0.3))


func move_to(target: Vector2) -> void:
	if _movement_tween and _movement_tween.is_valid():
		_movement_tween.kill()
	
	_movement_tween = create_tween()
	_movement_tween.tween_property(self, "position", target, move_time)
	_movement_tween.finished.connect(_on_movement_tween_finished, CONNECT_ONE_SHOT)


func launch() -> void:
	print("Bullet launch!")
	die()


func die() -> void:
	queue_free()


func _on_movement_tween_finished() -> void:
	bullet_arrived.emit()
