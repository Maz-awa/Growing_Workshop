extends RaftState
## 转化模块：把进来的弹药折算成金币
##
## **吸收型** —— `output()` 里从不调 `_send()` 也不开火，数据到此终止。
## 这是「吸收」在代码里的唯一表达方式（见 raft.gd:_process_bullet 的注释）
##
## 四向全 INPUT 让它同时是**汇聚点**：四条产线不需要先合流，各接一边就行。
## 核心四出口、转化四入口，两者天然是一对镜像


## 换算系数：一点 energy 折多少金币。
## 用户要求提高赚钱所需能量：10 能量 = 1 金币，所以系数从 1.0 降到 0.1。
## 第一版只按 energy 算，其余维度（armor_break / speed）等实测再加。
## **这个数就是 21.9b 里那个待定的 `GOLD_PER_ENERGY`**，
## 它与推进器「一份弹药折多少能量」互相牵制（同一份弹药既换钱也换推力）
const GOLD_PER_ENERGY: float = 0.1

## 待结算缓冲。**收与算分两个阶段**（21.12）
##
## 不在 `output()` 里直接 `add_gold()`：那里是「收」的过程，
## 一旦在收的中途改全局金币，这一拍到底算了几颗就无法复现了。
## 攒满一拍、在 `_physics_update()` 里一次性结转，才能对着日志对账
var _settle: Array[float] = []


func _init() -> void:
	state_name = &"convert"


## 只入缓冲，不在这里结算
## 也**不调用任何发射** —— 这就是「吸收」的全部实现
func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_settle.append(data.get_absorbed_energy())


## 每帧把缓冲结转到全局金币
##
## 用 `_physics_update` 而不是 `_update`：物理帧固定 60Hz，
## 逻辑帧率会随渲染波动，金币结算不该跟着波动
func _physics_update(_delta: float) -> void:
	if _settle.is_empty():
		return
		
	var gain := 0.0
	for energy in _settle:
		gain += maxf(energy, 0.0) * GOLD_PER_ENERGY
	_settle.clear()
	
	# **唯一写入点**。不要在别处写 `RunData.gold += x`（见 run_data.gd）
	if gain > 0.0:
		RunData.add_gold(gain)