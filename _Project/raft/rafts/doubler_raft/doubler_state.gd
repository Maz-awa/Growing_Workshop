extends RaftState
## 翻倍器：
## - 输出口：本地 UP
## - 主输入口：与输出口相对的本地 DOWN
## - 侧输入口：本地 LEFT
## 侧输入口累计 2 枚、主输入口累计 1 枚后，把这 3 枚弹药的能量与破甲各 ×2 后逐枚输出。

const SIDE_INPUT_LOCAL: int = Direction.LEFT
const MAIN_INPUT_LOCAL: int = Direction.DOWN
const MULTIPLIER: float = 2.0

var _side_queue: Array[BulletData] = []
var _main_queue: Array[BulletData] = []


func _init() -> void:
	state_name = &"doubler"


func _on_enter() -> void:
	_side_queue.clear()
	_main_queue.clear()


func output(data: BulletData, in_dir: int) -> void:
	if data == null or raft == null:
		return
	var local_in := Direction.dir_rotate(in_dir, raft.raft_rot, true)
	if local_in == SIDE_INPUT_LOCAL:
		_side_queue.append(data)
	elif local_in == MAIN_INPUT_LOCAL:
		_main_queue.append(data)
	else:
		return
	_process_batches()


func _process_batches() -> void:
	while _side_queue.size() >= 2 and _main_queue.size() >= 1:
		var first_side := _side_queue.pop_front() as BulletData
		var second_side := _side_queue.pop_front() as BulletData
		var main := _main_queue.pop_front() as BulletData
		var batch: Array[BulletData] = [first_side, second_side, main]
		for entry in batch:
			entry.energy *= MULTIPLIER
			entry.armor_break *= MULTIPLIER
			entry.data_changed.emit()
			raft._send_all(entry)


func get_status_lines() -> Array[String]:
	return [
		"侧输入存储：%d / 2 枚　主输入存储：%d / 1 枚" % [
			_side_queue.size(), _main_queue.size()
		],
		"凑齐 3 枚后每枚能量、破甲 ×%.1f 输出" % MULTIPLIER,
	]
