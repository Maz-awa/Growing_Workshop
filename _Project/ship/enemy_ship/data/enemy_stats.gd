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


## 每经过一个波次，敌人生命值提高 10%（第 1 波为基准 100%，按波次号线性成长）
const WAVE_HEALTH_GROWTH: float = 0.1


## 从配置灌数值，只应在敌人创建时调用一次
func setup(p_config: EnemyConfig) -> void:
	if p_config == null:
		push_error("EnemyStats.setup 收到了空配置，沿用默认值")
		return
		
	var cleared_waves := maxi(RunData.current_wave_number - 1, 0)
	max_hp = p_config.max_hp * (1.0 + float(cleared_waves) * WAVE_HEALTH_GROWTH)
	hp = max_hp
	max_shield = p_config.max_shield
	shield = max_shield
	
	# 比例在这里换算成绝对值，每帧就不用反复算乘法
	_regen_delay = maxf(p_config.shield_regen_delay, 0.0)
	_regen_per_second = p_config.max_shield * p_config.shield_regen_rate
	_regen_delay_left = _regen_delay
	
	
## 覆写：挨打就把回盾延迟重置
## 不这么做的话「边打边回」会让玩家的输出白费，战斗变成纯拼 DPS
func take_damage(damage: Damage) -> float:
	_regen_delay_left = _regen_delay
	return super(damage)
	
	
## 覆写：真实伤害同样重置回盾延迟
func take_true_damage(p_energy: float) -> float:
	_regen_delay_left = _regen_delay
	return super(p_energy)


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
