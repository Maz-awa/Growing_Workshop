extends Node
## 临时验收：停留中调用 clear_all_ship_bullets()，验证
##   1. 不报错
##   2. 木筏的 is_occupied 回到 false
##   3. 场上没有残留子弹
## 挂到 sandbox 上，manager 拖引用即可。验证完可删。

@export var manager: BulletManager

const TIMEOUT := 30.0


func _ready() -> void:
	_run()


func _run() -> void:
	print("[验收] 等待子弹进入 STAYING…")

	var elapsed := 0.0
	while elapsed < TIMEOUT:
		await get_tree().process_frame
		elapsed += get_process_delta_time()

		var staying: BulletSprite = null
		for child in manager.get_children():
			if child is BulletSprite:
				if child.state == BulletSprite.State.STAYING:
					staying = child
					break

		if staying == null:
			continue

		var raft: Raft = staying.current_raft
		if raft == null:
			print("[验收] ❌ 子弹在 STAYING 但 current_raft 为 null")
			return

		print("[验收] 抓到停留中的子弹，占用木筏 = %s" % str(raft.name))
		print("[验收] 清理前 is_occupied = %s" % raft.is_occupied)

		manager.clear_all_ship_bullets()

		await get_tree().process_frame
		await get_tree().process_frame

		if is_instance_valid(raft):
			print("[验收] 清理后 is_occupied = %s" % raft.is_occupied)
		else:
			print("[验收] ⚠ 木筏已被释放，无法检查")

		var left := 0
		for child in manager.get_children():
			if child is BulletSprite:
				if child.is_alive():
					left += 1

		print("[验收] 剩余存活子弹 = %d" % left)
		print("[验收] 结果：%s" % ("✅ 通过" if left == 0 and is_instance_valid(raft) and not raft.is_occupied else "❌ 失败"))
		return

	print("[验收] 超时：%.0f 秒内没有子弹进入 STAYING，先确认某块木筏的 stay_time > 0" % TIMEOUT)
