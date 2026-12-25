extends RaftState
## 融合器：
## - 两个输入口（本地 LEFT = 1号，RIGHT = 2号），一个输出口（本地 UP）
## - 双标签（标签数 >= 2）弹药进入时直接输出
## - 单标签 / 无标签弹药会按输入口排队等待；两侧都有弹药时按 FIFO 配对
## - 配对后数值叠加、标签取并集；若两侧都是不同标签的单标签弹药，则合并出的双标签弹药能量 ×1.5

const INPUT_1_LOCAL: int = Direction.LEFT
const INPUT_2_LOCAL: int = Direction.RIGHT
const OUTPUT_LOCAL: int = Direction.UP
const DUAL_TAG_ENERGY_MULTIPLIER: float = 1.5

var _queue_1: Array[BulletData] = []
var _queue_2: Array[BulletData] = []


func _init() -> void:
	state_name = &"fusion"


func _on_enter() -> void:
	_queue_1.clear()
	_queue_2.clear()


func output(data: BulletData, in_dir: int) -> void:
	if data == null or raft == null:
		return

	var local_in := Direction.dir_rotate(in_dir, raft.raft_rot, true)

	# 双标签弹药：不参与等待，直接输出
	if data.get_special_flags().size() >= 2:
		_emit(data)
		return

	if local_in == INPUT_1_LOCAL:
		_queue_1.append(data)
	elif local_in == INPUT_2_LOCAL:
		_queue_2.append(data)
	else:
		return

	_fuse_pairs()


func _fuse_pairs() -> void:
	while not _queue_1.is_empty() and not _queue_2.is_empty():
		var first := _queue_1.pop_front() as BulletData
		var second := _queue_2.pop_front() as BulletData
		_emit(_fuse_data(first, second))


func _fuse_data(p_first: BulletData, p_second: BulletData) -> BulletData:
	var tags_first := p_first.get_special_flags()
	var tags_second := p_second.get_special_flags()

	var fused := p_first.duplicate(true) as BulletData
	fused.energy = p_first.energy + p_second.energy
	fused.armor_break = p_first.armor_break + p_second.armor_break
	fused.move_speed = p_first.move_speed + p_second.move_speed
	fused.ricochet_left = p_first.ricochet_left + p_second.ricochet_left
	fused.pellet_count = maxi(p_first.pellet_count, p_second.pellet_count)
	fused.pellet_energy = maxf(p_first.pellet_energy, p_second.pellet_energy)
	fused.splash_radius = maxf(p_first.splash_radius, p_second.splash_radius)
	fused.shockwave_radius = maxf(p_first.shockwave_radius, p_second.shockwave_radius)
	fused.intercept_only = p_first.intercept_only and p_second.intercept_only
	fused.processor_count = maxi(p_first.processor_count, p_second.processor_count)
	fused.hitbox_scale = maxf(p_first.hitbox_scale, p_second.hitbox_scale)
	if fused.bullet_type == null:
		fused.bullet_type = p_second.bullet_type

	var merged_tags: Array[BulletType.SpecialFlags] = []
	for flag in tags_first:
		if not merged_tags.has(flag):
			merged_tags.append(flag)
	for flag in tags_second:
		if not merged_tags.has(flag):
			merged_tags.append(flag)
	fused.special_flags = merged_tags

	# 两个不同标签的单标签弹药合成双标签弹药：能量额外 ×1.5
	if tags_first.size() == 1 and tags_second.size() == 1 and tags_first[0] != tags_second[0]:
		fused.energy *= DUAL_TAG_ENERGY_MULTIPLIER

	fused.data_changed.emit()
	return fused


func _emit(p_data: BulletData) -> void:
	var world_out := Direction.dir_rotate(OUTPUT_LOCAL, raft.raft_rot)
	raft._send(p_data, world_out)


## 融合器的行为内部按左右两个输入口分别存放；容量检查要算上各自队列
func get_stored_ammo_count_for_input(p_world_in_dir: int) -> int:
	if raft == null:
		return 0
	var local_dir := Direction.dir_rotate(p_world_in_dir, raft.raft_rot, true)
	if local_dir == INPUT_1_LOCAL:
		return _queue_1.size()
	if local_dir == INPUT_2_LOCAL:
		return _queue_2.size()
	return 0


func get_status_lines() -> Array[String]:
	return [
		"等待融合：1号输入口 %d 枚，2号输入口 %d 枚" % [_queue_1.size(), _queue_2.size()],
	]
