extends Node
## 临时验收脚本：验证「子弹在停留期间被销毁时，木筏的 is_occupied 会回到 false」
## 挂到 sandbox 场景上，把 manager 拖到导出槽即可。验证完可以删掉。

@export var manager: BulletManager

const TIMEOUT := 30.0


func _ready() -> void:
	_run()


func _run() -> void:
	print("[测试] 等待子弹进入 STAYING…")

	var elapsed := 0.0
	while elapsed < TIMEOUT:
		await get_tree().process_frame
		elapsed += get_process_delta_time()

		for child in manager.get_children():
			if child is BulletSprite and child.state == BulletSprite.State.STAYING:
				await _check(child)
				return

	print("[测试] 超时：%.0f 秒内没有子弹进入 STAYING，先确认某块木筏的 stay_time > 0" % TIMEOUT)


func _check(sprite: BulletSprite) -> void:
	var raft: Raft = sprite.current_raft
	var raft_name: String = str(raft.name) if raft != null else "null"
	print("[测试] 抓住停留中的子弹，占用木筏 = %s" % raft_name)

	# 关键：走 die()，不是直接 queue_free
	sprite.die()

	await get_tree().process_frame

	if is_instance_valid(raft):
		print("[测试] 结果：%s.is_occupied = %s" % [raft.name, raft.is_occupied])
		if raft.is_occupied:
			print("[测试] ❌ 失败：die() 没有释放占用，木筏被永久占住")
		else:
			print("[测试] ✅ 通过：占用已释放")
	else:
		print("[测试] ⚠ 木筏已被释放，无法检查（测试场景不该发生）")
