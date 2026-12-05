class_name RaftArrowOverlay
extends Node2D
## 单向端口上的箭头
## 单独一层是为了 z 高于通道，又不影响木筏本体和子弹的相对层级

var raft: Raft


func _draw() -> void:
	if raft == null or raft.config == null:
		return

	var config := raft.config
	var in_mask := config.in_ports_mask
	var out_mask := config.out_ports_mask
	var both := in_mask & out_mask
	var local_cell := Raft.CELL_SIZE / maxf(raft.scale.x, 0.001)

	for dir in Direction.mask_to_dirs(in_mask | out_mask):
		if Direction.has(both, dir):
			continue

		var vec := Direction.dir_to_vec2(dir)
		var tip := vec * local_cell * Raft.ARROW_SIZE_RATIO
		var base := vec * local_cell * (Raft.ARROW_SIZE_RATIO * 0.55)
		var side := Vector2(-vec.y, vec.x) * local_cell * (Raft.ARROW_SIZE_RATIO * 0.28)

		var points: PackedVector2Array
		if Direction.has(out_mask, dir):
			# 出口朝外：顶点在远端
			points = PackedVector2Array([tip, base + side, base - side])
		else:
			# 入口朝内：顶点在近端
			points = PackedVector2Array([base, tip + side, tip - side])

		draw_colored_polygon(points, Color(1.0, 1.0, 1.0, 0.9))
