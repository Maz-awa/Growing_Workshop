class_name Enums
extends RefCounted
## 给没用过gdscript的解释一下，我们gdscript是没有全局枚举这种东西的
## 因此咱只能写一个单独的类来改前人的代码，bro把这部分当做全局枚举就行了
## 我会把原cs代码中的内容以注释的方式放在每个对应枚举类的后面，有需要的话可以看看

## 边缘胶水情况
enum ESideType {
	NORMAL,
	GLUE,	# 有胶水的
}
#/// <summary>
#/// 边缘胶水情况
#/// </summary>
#public enum ESideType
#{
	#/// <summary>
	#/// 普通
	#/// </summary>
	#normal,
	#/// <summary>
	#/// 胶水
	#/// </summary>
	#glue
#}

## 木筏种类
enum ERaftType {
	CENTER_RAFT,	# 中心木筏，即玩家初始可操控的那个
	NORMAL_RAFT,
	GLUE_RAFT,
	PRODUCE_RAFT,	# 生产木筏，不知道何意味
	ATTACK_RAFT,	# 武器木筏，不知道何意味×2
}
#/// <summary>
#/// 木筏种类
#/// </summary>
#public enum ERaftType
#{
	#/// <summary>
	#/// 中心木筏
	#/// </summary>
	#centerRaft,
	#/// <summary>
	#/// 普通木筏
	#/// </summary>
	#normalRaft,
	#/// <summary>
	#/// 胶水木筏
	#/// </summary>
	#glueRaft,
	#/// <summary>
	#/// 生产木筏
	#/// </summary>
	#produceRaft,
	#/// <summary>
	#/// 武器木筏
	#/// </summary>
	#attackRaft,
#
#}

## 木筏状态
enum EStateType {
	IDLE,
	SPLICE,		# 拼接中
	FOLLOW,		# 拼接后跟随时
}
#public enum EStateType
#{
	#/// <summary>
	#/// 待机状态
	#/// </summary>
	#idle,
	#/// <summary>
	#/// 拼接状态
	#/// </summary>
	#splice,
	#/// <summary>
	#/// 跟随状态
	#/// </summary>
	#follow
#}
