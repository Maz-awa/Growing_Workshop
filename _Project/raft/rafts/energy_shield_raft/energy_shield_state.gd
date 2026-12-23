extends RaftState


## 子弹能量伤害转护盾的比例
## 0.2 = 每颗弹按 20% 能量折成护盾。护盾上限只有 20，
## 抬高比例比抬高上限安全——上限是减伤率的分母，不能乱动
const SHIELD_RATIO: float = 0.2
## 玩家船所在的分组名
const PLAYER_GROUP: StringName = &"entity_player"


func _init() -> void:
	state_name = &"energy_shield"
	
	
## 吸收：折算成护盾，不发送。数据到此终止
func output(data: BulletData, _in_dir: int) -> void:
	var energy := data.get_absorbed_energy() * SHIELD_RATIO
	if energy <= 0.0:
		return
		
	var player := _find_player()
	if player == null or player.stats == null:
		return
		
	# setter 会按 max_shield 截断，超出的部分自然浪费掉
	player.stats.shield += energy
	AudioManager.play_sfx(&"shield_charge", -22.0)
	
	
## 找玩家船，找不到就返回空
func _find_player() -> Ship:
	var tree := raft.get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(PLAYER_GROUP) as Ship

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	return ["收到能量 × %.2f 转为玩家护盾（每点 %.1f）" % [SHIELD_RATIO, SHIELD_RATIO]]