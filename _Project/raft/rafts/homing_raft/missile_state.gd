extends RaftState
## 导弹：吸收进来的能量往发射架里装填 4 发，装满后按固定间隔「一发一发」打出去；
## 每打一发，炮塔上的发射架就少一枚弹（`Turret.rack_remaining` 切帧显示）
## 和重炮一样是「吸收型」模块——output() 里从不调用 _send()，数据到此终止
## 发射走 `Raft.fire_turret_volley()`：沿**炮塔朝向**、从**炮口**射出；
## 炮塔还在转向 / 没目标 / 发射节拍没到 → 这一发先留在架上，等对准再打（弹数不会凭空消失）


## 发射架容量：一次装满 4 发
const MAGAZINE_SIZE: int = 4
## 装一发要多少点能量（核心每秒供 1 点 → 4 秒装满一架）
const CHARGE_PER_SHOT: float = 1.0
## 相邻两发之间的间隔（秒）；满架后也先停这么久再打第一发、打空后也停这么久再装填
## 0.15s（9 帧）≈ 4 发在 0.6 秒内连着打完，形成连贯的逐发爆发（之前 0.5s 太拖）
## ⚠️ 与 `homing_raft_config.tres` 的 `fire_interval = 0.15` 对齐：
## `fire_interval` 是 `Raft._begin_launch()` 的冷却，改这里要同步改配置
const SHOT_INTERVAL: float = 0.15
## 导弹子弹模板（能量 / 破甲 / 小溅射 / 追踪弹种都在这里）
const MISSILE_DATA: BulletData = preload("res://_Project/raft/rafts/homing_raft/missile_bullet_data.tres")

## 攒着还没装填的能量
var _charge: float = 0.0
## 发射架上还剩几发（0..MAGAZINE_SIZE），炮塔贴图按它切帧
var _loaded: int = 0
## 是否在装填：装满后开火，打空后重新装填（打空之前不装填，才能看清「打一发少一发」）
var _loading: bool = true
## 距离下一发还有几秒
var _shot_wait: float = 0.0


func _init() -> void:
	state_name = &"missile"


func _on_enter() -> void:
	_charge = 0.0
	_loaded = 0
	_loading = true
	_shot_wait = 0.0
	# 不在这里同步炮塔：组装预览没通电，炮塔保持 prefab 默认的「满架」外观；
	# 进航行后 `_physics_update()` 第一帧才同步成实际弹数（从空架开始装填）


func _physics_update(delta: float) -> void:
	if _shot_wait > 0.0:
		_shot_wait = maxf(_shot_wait - delta, 0.0)

	# 装填：每 1 点能量装一发，装满 4 发就停；满架后先停一拍再开火
	# 打空后也等这一拍过去（`_shot_wait` 归零）才重新装填，空架状态能看清
	if _loading:
		if _shot_wait <= 0.0:
			_load_from_charge()
		if _loaded >= MAGAZINE_SIZE:
			_loading = false
			_shot_wait = _shot_interval()

	# 逐发开火：打不出去（没目标 / 炮塔没对准 / 冷却没到）就留在架上等下一帧
	if not _loading and _loaded > 0 and _shot_wait <= 0.0:
		if _fire_one():
			_loaded -= 1
			_shot_wait = _shot_interval()
			if _loaded <= 0:
				_loading = true

	_sync_rack()


## 吸收：把能量攒起来，不做任何发送
## 所以这颗数据在这里就终止了，下游收不到，也不需要 res 之类的返回值
func output(data: BulletData, _in_dir: int) -> void:
	if data.get_absorbed_energy() <= 0.0:
		return
	_charge += data.get_absorbed_energy()


## 把攒着的能量换成发射架上的导弹
func _load_from_charge() -> void:
	while _loaded < MAGAZINE_SIZE and _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_loaded += 1


## 打一发；打不出去时返回 false（没目标 / 炮塔还在转向 / 发射冷却没到）
## 打出去的导弹由木筏直接发射，不走连接；方向/出生点由炮塔决定
func _fire_one() -> bool:
	var datas: Array[BulletData] = [MISSILE_DATA.duplicate(true) as BulletData]
	return raft.fire_turret_volley(datas)


## 把剩余弹数告诉炮塔（没变化时 Turret 的 setter 自己会跳过重绘）
func _sync_rack() -> void:
	if raft == null:
		return
	raft.set_turret_rack_remaining(_loaded)

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("导弹：%d/%d 枚　储能：%.2f　间隔：%.2f 秒" % [_loaded, MAGAZINE_SIZE, _charge, SHOT_INTERVAL])
	lines.append("单发：能量 %.1f　破甲 %.1f　溅射 %.0f　弹速 %.0f" % [MISSILE_DATA.energy * 1.5, MISSILE_DATA.armor_break * 1.5, MISSILE_DATA.splash_radius, MISSILE_DATA.move_speed])
	return lines

## 供“第一类永动机”读取当前储能
func get_heirloom_energy() -> float:
	# 余量 + 已装填在发射架上的导弹都算模块拥有的储能
	return _charge + float(_loaded) * CHARGE_PER_SHOT


## 外部加能量（生物发电电池）：导弹模块在下一拍装填时再换算成导弹
func add_heirloom_energy(p_amount: float) -> void:
	if p_amount > 0.0:
		_charge += p_amount


## 导弹逐发间隔（吃魔鬼所享/第一类永动机的冷却缩减）
func _shot_interval() -> float:
	if raft != null and is_instance_valid(raft):
		return SHOT_INTERVAL * raft.module_cooldown_multiplier()
	return SHOT_INTERVAL
