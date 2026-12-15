extends RaftState
## 导弹：吸收进来的能量攒着，攒够一轮就朝最近的敌人齐射 4 枚追踪导弹
## 和重炮一样是「吸收型」模块——output() 里从不调用 _send()，数据到此终止
## 发射走 `Raft.fire_turret_volley()`：沿**炮塔朝向**、从**炮口**扇形射出；
## 炮塔还在转向 / 没目标 / 发射节拍没到 → 这一轮先留着，等对准再打（发数不会凭空消失）


## 一轮齐射需要多少点能量充能
## 单发武器 1 秒 1 发（fire_interval = 1.0）；导弹一次齐射 4 发，
## 「蓄力时间比单发长 4 倍」= 4 秒（核心每秒供 1 点能量 → 4 点）
const CHARGE_PER_VOLLEY: float = 4.0
## 一轮打几发
const VOLLEY_COUNT: int = 4
## 扇面总扩散角（度）：4 发从 -half 到 +half 均匀铺开
const VOLLEY_SPREAD_DEGREE: float = 8.0
## 相邻两发的横向间距（世界像素）：对齐发射巢里并排的 4 根管（管距 44 tex = 2.75 px）
const VOLLEY_LATERAL: float = 2.75
## 导弹子弹模板（能量 / 破甲 / 小溅射 / 追踪弹种都在这里）
const MISSILE_DATA: BulletData = preload("res://_Project/raft/rafts/homing_raft/missile_bullet_data.tres")

## 攒着还没花掉的能量
var _charge: float = 0.0
## 已经攒够但还没打出去的轮数
var _pending_volleys: int = 0


func _init() -> void:
	state_name = &"missile"


func _on_enter() -> void:
	_charge = 0.0
	_pending_volleys = 0


func _physics_update(_delta: float) -> void:
	# 每帧把攒下的轮数打出去，打不出去就留着
	# 打不出去有三类原因：没目标、炮塔还没转到目标方向、发射节拍还没到，都停下等下一帧
	while _pending_volleys > 0:
		if not _fire_volley():
			break
		_pending_volleys -= 1


## 吸收：把能量攒起来，不做任何发送
## 所以这颗数据在这里就终止了，下游收不到，也不需要 res 之类的返回值
func output(data: BulletData, _in_dir: int) -> void:
	var energy := data.energy
	if energy <= 0.0:
		return

	_charge += energy
	while _charge >= CHARGE_PER_VOLLEY:
		_charge -= CHARGE_PER_VOLLEY
		_pending_volleys += 1


## 齐射一轮；打不出去时返回 false，剩下的轮数留到下次
## 打不出去的三类原因：没有目标、炮塔还在转向、发射节拍还没到。
## 都要把轮数留着，否则弹药会因为「被节拍拦住」而凭空消失
func _fire_volley() -> bool:
	var datas: Array[BulletData] = []
	for i in VOLLEY_COUNT:
		datas.append(MISSILE_DATA.duplicate(true) as BulletData)
	# 导弹由木筏直接发射，不走连接；方向/出生点由炮塔决定（Raft.fire_turret_volley）
	return raft.fire_turret_volley(datas, VOLLEY_SPREAD_DEGREE, VOLLEY_LATERAL)
