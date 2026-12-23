extends RaftState
## 小型护盾：压低弹药伤害，扣下来的那部分等量变成玩家的护盾
## 与能量盾的区别：能量盾把整颗弹药吸收掉（数据终止），
## 这个模块只抠掉固定的一小点，剩下的继续往下走


## 每经过一颗弹药，从它身上抠掉的伤害（同时也是给的护盾量）
## 扣多少就给多少：数值只在这一处，不会出现「扣了 2 却给了别的数」
## 2 点已经吃掉普通弹 4 点总伤的一半，是「用输出换续航」的明确代价
const SHIELD_PER_SHOT: float = 2.0
## 玩家船所在的分组名
const PLAYER_GROUP: StringName = &"entity_player"


func _init() -> void:
	state_name = &"small_shield"
	
	
## 扣伤害 → 加护盾 → 继续按出口送出去
func output(data: BulletData, _in_dir: int) -> void:
	# 弹药不够扣就只扣实际有的，不给负伤害，也不凭空生护盾
	var taken := minf(data.energy, SHIELD_PER_SHOT)
	if taken > 0.0:
		data.energy -= taken
		data.data_changed.emit()
		var shield_gain := taken
		if data.has_special_flag(BulletType.SpecialFlags.Battery):
			shield_gain *= 2.0
		_grant_shield(shield_gain)
		
	raft._send_all(data)
	
	
## 把抠下来的伤害折成护盾
## setter 会按 max_shield 截断，超出的部分自然浪费掉
func _grant_shield(p_amount: float) -> void:
	var player := _find_player()
	if player == null or player.stats == null:
		return
	player.stats.shield += p_amount
	AudioManager.play_sfx(&"shield_charge", -22.0)
	
	
## 找玩家船，找不到就返回空
func _find_player() -> Ship:
	var tree := raft.get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(PLAYER_GROUP) as Ship
## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	return ["吸收能量 × %.2f 转为玩家护盾" % SHIELD_PER_SHOT]