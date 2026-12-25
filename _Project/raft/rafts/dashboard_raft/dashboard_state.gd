extends RaftState
## 仪表盘：记录相邻攻击类模块发射弹药造成的伤害；
## 有弹药经过时消耗全部记录，每 3 点伤害使这颗弹药能量 +1、破甲 +1。

const DAMAGE_PER_POINT: float = 3.0

var _recorded_damage: float = 0.0


func _init() -> void:
	state_name = &"dashboard"


func _on_enter() -> void:
	_recorded_damage = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	var gained := int(floor(_recorded_damage / DAMAGE_PER_POINT))
	_recorded_damage = 0.0
	if gained > 0:
		data.energy += float(gained)
		data.armor_break += float(gained)
		data.data_changed.emit()
	raft._send_all(data)


## 由 Raft._notify_adjacent_dashboards() 调用
func record_damage(p_damage: float) -> void:
	if p_damage > 0.0:
		_recorded_damage += p_damage


func get_status_lines() -> Array[String]:
	return ["已记录伤害：%.1f（每 3 点转 1 能量 + 1 破甲）" % _recorded_damage]
