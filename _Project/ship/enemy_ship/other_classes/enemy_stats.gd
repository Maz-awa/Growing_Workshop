class_name EnemyStats
extends ShipStats
## 敌人数值：在基础数值之外加一条「护盾自动恢复」
## 恢复由 EnemyShip 每物理帧调 tick_regen() 驱动，本类不持有计时器节点


## 距上次挨打还剩多少秒开始回盾
var _regen_delay_left: float = 0.0
## 挨打后要等多少秒才回盾
var _regen_delay: float = 0.0
## 开始回盾后每秒回多少点（配置里的比例已换算成绝对值）
var _regen_per_second: float = 0.0


## 从配置灌数值，只应在敌人创建时调用一次
## 关卡倍率在这里乘上：血量与回盾速度都跟着关卡涨，
## 护盾上限不涨——它是百分比减伤的分母，涨了等于直接免伤，只能靠破甲磨
func setup(p_config: EnemyConfig) -> void:
	if p_config == null:
		push_error("EnemyStats.setup 收到了空配置，沿用默认值")
		return
		
	var level_scale := RunData.level_scale
		
	max_hp = p_config.max_hp * level_scale
	hp = max_hp
	max_shield = p_config.max_shield
	shield = max_shield
	
	# 比例在这里换算成绝对值，每帧就不用反复算乘法
	_regen_delay = maxf(p_config.shield_regen_delay, 0.0)
	_regen_per_second = p_config.max_shield * p_config.shield_regen_rate * level_scale
	_regen_delay_left = _regen_delay
	
	
## 覆写：挨打就把回盾延迟重置
## 不这么做的话「边打边回」会让玩家的输出白费，战斗变成纯拼 DPS
func take_damage(damage: Damage) -> float:
	_regen_delay_left = _regen_delay
	return super(damage)
	
	
## 每物理帧推进回盾，由 EnemyShip._physics_process 调用
func tick_regen(delta: float) -> void:
	if not is_alive() or _regen_per_second <= 0.0:
		return
		
	# 满盾时不倒计时：否则满盾挨一下之后又要重新等，节奏很怪
	if shield >= max_shield:
		_regen_delay_left = _regen_delay
		return
		
	if _regen_delay_left > 0.0:
		_regen_delay_left -= delta
		return
		
	# setter 会按 max_shield 截断，回满后自然停住
	shield += _regen_per_second * delta