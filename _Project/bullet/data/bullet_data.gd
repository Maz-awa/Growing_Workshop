class_name BulletData
extends Resource
## 一颗弹药的全部数值
## 只回答「有多少数」，不做伤害计算链；算账交给 ShipStats
## 六项核心字段各司其职，互不重复表达同一件事

signal data_changed

enum Factions {
	NO_FACTION,
	PLAYER,
	ENEMY,
}
## 能量与破甲的下界，模块倍率再怎么叠也不会低于这个值
## 归零会让这颗弹完全不产生效果：打不动护盾也扣不掉血，命中后只是白飞一趟。
## 留一个下限，代价类模块就只能「削弱」而不能「废掉」一发弹药
const MIN_VALUE: float = 0.25

## 子弹阵营
@export var faction: Factions = Factions.PLAYER
## 子弹速度，单位为 像素/秒
## 玩家基准值。必须比敌人快——目前敌人是 140 / 70，
## 玩家 600 大约是敌人的 4 倍，追得上也躲得开
@export var move_speed: float = 600.0

## 能量：既是伤害值，也是木筏可用的能量资源
## 命中时护盾先消耗；没有护盾时只按能量扣本体
@export var energy: float = 1.0
## 破甲：目标有护盾时与能量相加成为本次伤害；目标没护盾时不参与结算
@export var armor_break: float = 1.0
## 剩余弹射次数，默认 0 表示命中即销毁
@export var ricochet_left: int = 0
## 发射时的弹丸数量，1 表示单发
## 只影响「分成几份」，不影响总伤害：发射时总量固定为 energy × 1.5，
## 分成 n 份就是每份 energy × 1.5 / n。所以堆弹丸数不会让总伤害翻倍
@export var pellet_count: int = 1
## 固定单颗弹丸能量，0 表示不启用（沿用上面的均分规则）
## >0 时：弹数 = floor(输入端总能量 / 这里的值)，每颗能量固定为该值，
## 余量向下取整丢弃；由霰弹模块填写
@export var pellet_energy: float = 0.0
## 碰撞判定半径倍率（1 = 原碰撞箱；反转模块发射的子弹为 3）
@export var hitbox_scale: float = 1.0

## 溅射半径（世界像素），0 表示没有溅射
## > 0 时命中后会以命中点为中心画一个扩张渐淡的爆炸圈（Bullet._explode），
## 并对半径内的其他敌对目标结算溅射伤害（随距离衰减）。
## 直接命中的目标仍吃全额直击伤害，不会被溅射重复计算
@export var splash_radius: float = 0.0

## 冲击波特效半径（世界像素），0 表示不显示
## > 0 时命中后会在命中点生成一段纯表现、无伤害的冲击波：
## 先剧烈发光爆闪，再以匀速（不减速）扩散到该半径并淡出
## 用来做大范围武器的全屏级视觉冲击；不影响任何伤害结算
@export var shockwave_radius: float = 0.0

## 拦截专用弹（近防炮用）：true 时这颗子弹不与任何船/模块/墙交互
## （`Bullet._can_interact_with()` 直接返回 false），只会被专门的拦截行为拿来撞掉敌方子弹。
## 它自身打中什么都不会造成伤害
@export var intercept_only: bool = false

## 子弹类型，决定行为与外观；为空时子弹走内置直线移动
@export var bullet_type: BulletType
## 发射来源模块的实例 id（生命哀叹者等命中回调模块用）
@export var source_raft_id: int = 0
## 命中后在这颗子弹的位置生成一片扎根领域
@export var root_field_on_hit: bool = false
## 扎根领域持续时间（秒）；由扎根模块按进入时的弹药能量预先写入
@export var root_field_duration: float = 0.0
## 命中后立即引爆目标身上的灼燃
@export var burn_detonate_on_hit: bool = false
## 命中造成伤害时按这个比例治疗玩家（吸血模块）
@export var heal_on_hit_ratio: float = 0.0
## 命中后施加脆弱效果的持续时间（0 = 不施加）
@export var vulnerable_on_hit_duration: float = 0.0
## 已经经过的加工类模块数量；进入第 6 个加工模块时销毁
@export var processor_count: int = 0
## 附加在弹药数据上的特殊标签。
## 生产模块把标签写在 BulletType.specialFlags 上；融合器跨类型合并时写到这里，
## 这样即使下游模块改写了 bullet_type，合并得到的标签也不会丢。
@export var special_flags: Array[BulletType.SpecialFlags] = []

## 累积染色，仅用于表现，不参与任何伤害计算
## **只在没有子弹类型时才有意义**：有类型就一律显示类型色，
## 因为玩家判断「这颗是什么弹」靠的是颜色，颜色必须和行为一致。
## 累积染色会把途经模块的颜色叠成第三种颜色，出现「看着红的实际是追踪弹」
@export var tint: Color = Color.WHITE


## 最终显示颜色
## 有类型时直接返回类型色——颜色是玩家判断弹药种类的唯一线索，
## 必须和行为完全对应，不能被沿途染色污染
## 无类型时才退回 tint（裸 new 出来的数据、或无类型的自定义弹药）
func get_modulate() -> Color:
	if bullet_type != null:
		return Color(
			bullet_type.modulate.r,
			bullet_type.modulate.g,
			bullet_type.modulate.b,
			1.0,
		)
	return tint


## 产出这次命中要结算的伤害包
## 不做加算/乘算链：数值就在字段上，木筏直接改字段
func make_damage() -> Damage:
	var result := Damage.new()
	result.armor_break = armor_break
	result.energy = energy
	return result


## 被模块作为能量吸收时使用的能量值。
## Battery 标签只在“吸收”这一步生效，命中敌人时仍用原始 energy。
func get_absorbed_energy() -> float:
	var result := energy
	if has_special_flag(BulletType.SpecialFlags.Battery):
		result *= 2.0
	return maxf(result, 0.0)


func has_special_flag(p_flag: BulletType.SpecialFlags) -> bool:
	if special_flags.has(p_flag):
		return true
	return bullet_type != null and bullet_type.has_special_flag(p_flag)


## 返回子弹当前的完整标签集合（类型上的标签 + 数据上附加的标签），去重
func get_special_flags() -> Array[BulletType.SpecialFlags]:
	var result: Array[BulletType.SpecialFlags] = []
	if bullet_type != null:
		for flag in bullet_type.specialFlags:
			if not result.has(flag):
				result.append(flag)
	for flag in special_flags:
		if not result.has(flag):
			result.append(flag)
	return result


## 把另一颗弹药的数值合并进来（融合器 / 转化器共用）
func merge_from(p_other: BulletData) -> void:
	if p_other == null:
		return
	energy += p_other.energy
	armor_break += p_other.armor_break
	move_speed += p_other.move_speed
	ricochet_left += p_other.ricochet_left
	pellet_count = maxi(pellet_count, p_other.pellet_count)
	pellet_energy = maxf(pellet_energy, p_other.pellet_energy)
	splash_radius = maxf(splash_radius, p_other.splash_radius)
	shockwave_radius = maxf(shockwave_radius, p_other.shockwave_radius)
	intercept_only = intercept_only and p_other.intercept_only
	processor_count = maxi(processor_count, p_other.processor_count)
	hitbox_scale = maxf(hitbox_scale, p_other.hitbox_scale)
	var merged: Array[BulletType.SpecialFlags] = get_special_flags()
	for flag in p_other.get_special_flags():
		if not merged.has(flag):
			merged.append(flag)
	special_flags = merged
	data_changed.emit()
