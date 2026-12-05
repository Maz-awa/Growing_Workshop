extends RaftState
## 能量盾：吸收从任意方向进来的子弹，把它的能量伤害按比例转成玩家船的护盾
## 没有出口，子弹到这里就消失


## 子弹能量伤害转护盾的比例
const SHIELD_RATIO: float = 0.1
## 玩家船所在的分组名
const PLAYER_GROUP: StringName = &"entity_player"


func _init() -> void:
	state_name = &"energy_shield"


func handle_bullet(data: BulletData, res: BulletCenterResult, _in_dir: int, _p_sprite: BulletSprite) -> void:
	# 四方向都收，吸完不出弹
	res.is_passable = false

	var energy := data.get_damage().energy * SHIELD_RATIO
	if energy <= 0.0:
		return

	var player := _find_player()
	if player == null or player.stats == null:
		return

	# setter 会按 max_shield 截断，超出的部分自然浪费掉
	player.stats.shield += energy


## 找玩家船，找不到就返回空
func _find_player() -> Ship:
	var tree := raft.get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(PLAYER_GROUP) as Ship
