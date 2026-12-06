class_name PortKind
extends RefCounted
## 端口类型：一块木筏的每个方向要么是入口、要么是出口、要么什么都没有
## 把「进 / 出 / 无」三态明确分开，取代原来两张 bool 掩码的叠加判断

enum {
	NONE,		# 该方向没有端口
	INPUT,		# 只收不发
	OUTPUT,		# 只发不收
}


## 判断一个 int 是不是合法的 PortKind
static func is_valid(p_kind: int) -> bool:
	return p_kind >= NONE and p_kind <= OUTPUT