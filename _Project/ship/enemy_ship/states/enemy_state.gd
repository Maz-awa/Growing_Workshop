class_name EnemyState
extends State
## 敌人状态基类
##
## 攻击冷却统一在这里管理：
## - 冷却时长来自 `EnemyConfig.attackInterval`（<= 0 表示不攻击）；
## - 状态进入时把计时器重置为冷却时长；
## - 每帧在子类移动逻辑之后自动倒计时，到点调用 `_attack()` 并重新计时。
## 子类只覆写 `_attack()` 写「一次攻击怎么打」，不要再自己存攻击计时器。

var enemy_ship: EnemyShip

## 距离下一次攻击还剩多少秒
var _attack_timer: float = 0.0


## 进入状态时重置攻击冷却。子类覆写 `_on_enter()` 做自己的初始化即可，
## 这里会先于 `_on_enter()` 执行（State.on_enter 内部会再调子类钩子）
func on_enter() -> void:
	_attack_timer = _get_attack_interval()
	super()


## 先跑子类的移动 / 行为逻辑，再自动结算攻击。
## 子类在 `_physics_update()` 里切换状态时 is_alive 会变 false，这一帧不会再攻击
func physics_update(delta: float) -> void:
	super.physics_update(delta)
	if not is_alive:
		return
	_tick_attack(delta)


## 一次攻击的具体表现。子类按需覆写；不需要攻击的状态保持空实现即可
func _attack() -> void:
	pass


## 从配置读攻击冷却；<= 0 视为禁用攻击
func _get_attack_interval() -> float:
	if enemy_ship == null or enemy_ship.config == null:
		return 0.0
	return maxf(enemy_ship.config.attackInterval, 0.0)


func _tick_attack(delta: float) -> void:
	var interval := _get_attack_interval()
	if interval <= 0.0:
		return

	_attack_timer -= delta
	if _attack_timer > 0.0:
		return

	_attack_timer = interval
	_attack()
