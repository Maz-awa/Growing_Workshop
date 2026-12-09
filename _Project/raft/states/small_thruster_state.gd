extends ThrusterState
## 小推进器：1×1，3 个输入口 + 1 个喷口
##
## **数值只能写在这里**：State 继承 RefCounted，@export 既不进面板也不能被 .tres 覆盖。
## 「两档 = 两个子类」的真实理由就是 RefCounted 上没有「同脚本不同数值」的载体

func _init() -> void:
	state_name = &"small_thruster"
	# 喷口在底边 → 推力朝上（本地方向）。**只有面没有段**，位置自动取该边中点
	nozzle_face = Direction.DOWN
	# 60 太小：3 格船推起来每秒只有 20 像素，玩家会觉得「按了没反应」。
	# 120 是「一块小推进器能明显推动 3～5 格船」的量级，多块叠加才需要配平
	thrust_power = 120.0
	energy_burn_per_sec = 2.0