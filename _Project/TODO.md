# TODO · GDScript 重写与去 Unity 化

> **本项目**：Godot 游戏接龙 · 第二棒
> **来源**：上一棒的 C# 项目（归并时已全部删除，历史见附录 C）
> **目标**：用 GDScript 全量重写，同时拆掉前一位作者堆的 Unity 风格封装，回到 Godot 原生写法
> **原则**：翻译时**顺手**按原生重写，不要先 1:1 平移再重构（等于写两遍）；算法逻辑（拼接判定、相机取景）本身是干净的，原样搬

---

## 0 · 怎么用这份文档

1. **勾选推进**：`- [ ]` → `- [x]`，完成后在行尾补 `✅ yyyy-mm-dd`。已完成项由协作者（Agent）按实际进度**直接代为勾选**，不必等本人确认。
2. **ID 规则**：`阶段.序号`（如 `4.3`），全文档唯一，方便在附录 C 里引用"本次改动影响 4.3"。
3. **追加规则**：
   - 新发现的**坑 / 约束** → 追加到 [附录 B](#附录-b--地雷清单)，编号 `D-xx`；
   - **没想好归到哪个阶段**的想法 → 追加到 [附录 D](#附录-d--待定--未排期)，编号 `N-xx`；
   - 每次批量修改 → 在 [附录 C](#附录-c--变更记录) 记一行。
4. **不要重排阶段编号**。阶段顺序本身就是依赖顺序，插队请用 `4.5b` 这种子编号，别改号。
5. **交接约定**：第三棒接手时，未勾选项即"已知欠账"，附录 B / D 即"已知风险与待定项"。

**图例**：`[ ]` 未开始 ｜ `[~]` 进行中 ｜ `[x]` 已完成 ｜ `[!]` 阻塞

---

## 1 · 进度速览

| 阶段 | 内容 | 任务数 | 状态 |
| --- | --- | --- | --- |
| 0 | 存档与基线 | 5 | `[x]` |
| 0.5 | 玩法设计与架构调整 | 33 | `[~]` |
| 0.6 | 沙盒原型（子弹路由） | 10 | `[~]` |
| 0.7 | 原型第二迭代（状态/组件/场景化） | 28 | `[~]` |
| 0.8 | 战斗闭环 | — | `[~]` |
| 0.9 | 原型收尾与归并 | — | `[~]` |
| 1 | 类型地基（`enums` / `direction` 已完成） | 6 | `[~]` |
| 2 | 检测点 CheckPoint | 5 | **作废** |
| 3 | 输入层 | 5 | `[ ]` |
| 4 | 木筏核心 + 状态机 | 10 | **大幅缩减** |
| 5 | 具体木筏 | 5 | **作废** |
| 6 | 管理器（池 / 生成） | 8 | 部分保留 |
| 7 | 相机 | 4 | `[ ]` |
| 8 | 场景重挂 + 去 C# | 8 | `[ ]` |
| 9 | 归并验收 | 6 | `[ ]` |

> 阶段 0.8 未拆细，子项见对应小节。当前活跃链：`0.8.5` → `0.8.5b` → `0.8.6` → `0.8.7` → `0.8.8` → `0.9`。
> **归并策略（2026-12-04）**：原型验证完直接并入原项目，原型此后不再维护。阶段 2 / 4 / 5 大部分作废，实际执行以 [阶段 0.9](#阶段-09--原型收尾与归并) 为准。
> 阶段 2~7 属于"代码就位但还没接线"，期间项目**可能不可运行**，这是预期。全部 `.gd` 写完后由阶段 8 一次性切换，别逐层换一半。

---

## 阶段 0 · 存档与基线

> 目的：动手前留下一个明确可回退的点，并用它当验收对照。

- [x] `0.1` 在 git 上打 tag 或开分支 ✅ 2026-12-02 —— 分支 `relay2-gdscript` 已建、切换并推送 `origin`，基线 tag `relay2-csharp-baseline` 指向 `21fa5d3`（纯 C# 可运行版本），已在远程确认
- [x] `0.2` 完整跑一次现有 C# 版本，确认基线行为：移动、吸附、跟随、相机缩放、随机生成
- [x] `0.3` 录一段 30s 的基线视频/截图，作为阶段 9 的对照物
- [x] `0.4` 确认重写策略为"一次性切换"（本清单默认）；若改为逐层切换，需额外维护临时兼容层，并在附录 C 记录
- [x] `0.5` 确认 Godot 版本与 `project.godot` 的 `config/features` 一致（当前 `4.7`）

---

## 阶段 0.5 · 玩法设计与架构调整

> **状态**：构思中，规则未冻结
> **背景**：原设计是"自动吸附 + 随机刷筏"，只有机制没有玩法。现改为**「拼木筏打怪」**，战斗与拼船两阶段交替。
> **影响**：阶段 2 / 4 / 5 / 6 的自动吸附相关条目将作废或重写，**动手前先读完这一章**。

### 0.5.1 核心循环

```
战斗（清掉一波敌人） → 拼船（摆木筏、改结构） → 战斗 → 拼船 → …
```

### 0.5.2 核心机制：子弹改装链

- `CenterRaft` 在**战斗阶段**按 CD 向四个方向发射基础子弹（基础伤害 1）
- 子弹沿直线飞行，**每进入一个木筏格，就按该木筏的规则处理一次**
- 木筏**可以旋转**，玩家自己决定"进→出"的方向
- 木筏能做的事（不只是加 buff）：
  - **改装**：叠加效果，方向不变（伤害 +1、追踪、穿透…）
  - **导流**：改变子弹方向（左进上出、上进左出…）
  - **复制**：一分为多
  - **吸收**：终结子弹，转成别的收益（重炮、护盾）
  - **条件分流**：按当前状态决定走哪条路
- 路径上没有木筏时，子弹直接飞出
- 子弹**保持当前效果和方向**离开船体，命中敌人
- 因为四面都会发弹，玩家可以把四面八方的子弹**导流到同一方向**（比如全部汇到上方）

> 本质：**拼船 = 给子弹设计一条路由**；移动整船 = 改变射线的世界位置，用来瞄准。

### 0.5.3 木筏的两类角色

| 类型 | 参与子弹循环 | 作用 | 例子 |
| --- | --- | --- | --- |
| 改装型 | 是 | 叠加效果，不改变方向 | 伤害 +1、追踪、穿透 |
| 导流型 | 是 | 改变子弹方向 | 左进上出、交叉导流 |
| 复制型 | 是 | 一分为多 | 分裂成 2 枚 |
| 吸收型 | 是（终结） | 吃掉子弹，转成别的收益 | 重炮（锁定打击）、护盾力场（按伤害转盾） |
| 条件型 | 是 | 按当前状态决定怎么处理 | 血量低时优先导流、否则加伤 |
| 常驻型 | 否 | 船体级被动 | 护甲：受伤减半 |

### 0.5.4 拼船阶段

- 船体静止
- 从待选池取木筏，放到已有木筏的**四邻格**，不能悬空
- 可拆除、可重放
- 玩家真正的决策是**形状 + 朝向**：形状决定子弹经过哪些木筏，旋转决定子弹往哪走
- 提供**试发射**功能：不进战斗也能预览子弹路径

### 0.5.5 战斗阶段

- 玩家控制整船四方向移动
- 敌人从上方来，会发射子弹
- 敌方子弹命中 → 按**整船总血量**结算，单块木筏不会被打爆
- 玩家没有主动攻击键，输出完全来自子弹链
- **可视化**：子弹以圆形贴图沿木筏移动，经过改装时贴图随增益变化（颜色/大小/特效），让玩家"看得见强化过程"
- **失败**：总血量归零
- **胜利条件**：本棒不做，留给后人

### 0.5.6 待确认项

- [x] `0.5.6a` 木筏可旋转（2026-12-02 定案）——拼船是"摆管道"，玩家自己决定"进→出"方向
- [ ] `0.5.6b` 多个改装木筏的效果**顺序**是否影响结果？（`+1` 和 `×2` 谁先谁后）
- [ ] `0.5.6c` 多条子弹路径**共用同一格**时怎么办？（各走各的 / 排队 / 冲突）
- [ ] `0.5.6d` 复制型木筏的**上限**怎么定？（不做限制会指数爆炸，一帧几千颗子弹）
- [ ] `0.5.6e` "条件分流"里的**状态**具体指什么？（血量 / 敌人方位 / 子弹已复制次数 / 随机）
- [ ] `0.5.6f` 子弹在木筏内是"瞬移一格"还是"逐格推进"？（影响表现和帧率）
- [ ] `0.5.6g` 拼船阶段的木筏从哪来？（随机池 / 资源购买 / 击杀掉落）
- [ ] `0.5.6h` 拼船阶段有没有时间限制
- [ ] `0.5.6i` 木筏数量上限、船体尺寸上限
- [ ] `0.5.6j` 敌人种类与数量（第一版先做一种？）
- [x] `0.5.6k` ~~船内子弹相撞规则~~ **已取消**（2026-12-02）
	  > 取消原因：相撞的时序判定会让玩家难以预判，增加思考负担，不做了
	  > 同格多颗子弹直接共存，不做任何湮灭

### 0.5.7 现有代码处置

| 资产 | 处置 | 说明 |
| --- | --- | --- |
| `CenterRaft` | 保留改造 | 变成"子弹发射器 + 玩家控制" |
| `RaftBase` | 保留改造 | 增加效果数据，去掉 `fatherRaft` 链式跟随 |
| `TryClaimConnection` / `SpliceState` / `FollowState` | **作废** | 自动吸附整套逻辑不再需要 |
| `CheckPoint` | 改造或删除 | "方向"概念还能用（子弹进出口），但检测机制从 Area2D 换成格位查表 |
| `IsCellTaken` / 碰撞占格判定 | 重写 | 从"物理碰撞检测"改成"格子占用表" |
| `Direction`（已写） | **更重要了** | 子弹进/出方向、木筏路由规则都用位掩码表达 |
| `PoolManager` | 保留 | 木筏实例化仍然需要 |
| `RaftManager` | 保留 | 预制体登记仍有价值 |
| `RaftSpawner` | **作废** | 不再随机刷游离木筏 |
| `CameraAutoZoom` | 保留改造 | 战斗时跟随/固定，不再缩放到整条链 |
| `PlayerInputHandle` | 保留框架 | 增加拼船阶段的 UI 操作 |
| `LifeCycle` | 按原计划删除 | — |

### 0.5.8 新增系统清单

- [ ] `0.5.8a` 子弹系统（飞行、改装效果叠加、命中判定）
- [ ] `0.5.8b` 木筏效果组件（数据驱动，方便加新木筏）
- [ ] `0.5.8c` 整船血量与受伤结算
- [ ] `0.5.8d` 敌人（生成、移动、射击）
- [ ] `0.5.8e` 阶段状态机（战斗 / 拼船 切换）
- [ ] `0.5.8f` 拼船 UI（待选池、放置预览、拆除）
- [ ] `0.5.8g` 网格/格位系统（替代 Area2D 检测）
- [ ] `0.5.8h` 子弹路由解析（按格位查表决定下一格的方向）
- [ ] `0.5.8i` 子弹效果栈（伤害、追踪、穿透、复制次数，含防复制爆炸上限）
- [ ] `0.5.8j` 子弹路径可视化（拼船阶段试发射预览 + 战斗中子弹贴图随增益变化）

### 0.5.9 对后续阶段的调整

- 阶段 1（类型地基）大部分仍可用：`Direction` 从"拼接方向"升级成"子弹方向 + 路由方向"，位掩码设计反而更核心
- `1.4 RaftUnit` 的 `glue_mask` 语义要重定义——不再是"哪面是胶水"，而是"这颗木筏怎么处理进出的子弹"
- 阶段 2（CheckPoint）、阶段 4（状态机 + 自动吸附）、阶段 5（木筏子类）、阶段 6（随机生成）整体重写
- 阶段 3（输入层）、阶段 7（相机）改造成本较低
- 新增的设计阶段应排在阶段 1 之后、阶段 2 之前

### 0.5.10 数值模型（增量向）

> 目标：让单发子弹的伤害可以叠得很高，突出"构筑变强"的爽感。

**公式草案**

```
最终伤害 = (基础伤害 + Σ加算) × Π(各乘区)
```

- **加算区**：所有"+N 伤害"木筏先累加，最后才进乘区
- **乘算区**：按**类型**分组，同类内部加算、异类之间乘算
- 例：火焰系叠了 3 块（各 +20%）→ 火焰乘区 = 1.6；再叠一块"暴击 ×2" → 最终 ×3.2

**为什么必须分组**

不分组、每块木筏各自一个乘区的话，堆 10 块 ×1.2 就是 ×6.19，堆 20 块就是 ×38，数值会失控，玩家也算不明白。分组后"同类加算"能自然收敛，同时保留"把加成堆到一个乘区里再乘"的优化空间。

**待定项**

> 平衡性（数值调参、难度曲线）**不在本棒范围**，交给后续棒次。但 `0.5.10c` 属于**结构安全**而不是平衡——不设上限会直接导致浮点精度崩坏或性能崩溃，必须现在定。同理还有「子弹复制次数上限」「同屏子弹总数上限」，这两条要和乘区上限一起定。

- [ ] `0.5.10a` 敌人血量是否同步指数膨胀？不膨胀会变成秒杀，膨胀太快会变成纯数值对轰
- [ ] `0.5.10b` 伤害溢出要不要转化？（溢出伤害 → 护盾 / 资源 / 下一轮拼船的材料）
- [ ] `0.5.10c` 乘区数量上限（建议 3~4 个，超过就不好理解）
- [ ] `0.5.10d` 要不要跨局成长（prestige / 永久词条）？这决定游戏是 roguelite 还是单局构筑

### 0.5.11 子弹架构（已定）

**三层结构**

| 层 | 类型 | 职责 |
| --- | --- | --- |
| 数据 | `BulletData`（`extends Resource`） | 伤害、追踪、穿透、复制次数、阵营…纯数据，无节点 |
| 船内表现 | `BulletSprite`（轻量 `Node2D`） | 圆形贴图 + `Tween` 沿木筏移动，只负责"看得见" |
| 真实子弹 | `Bullet`（`Node2D` / `Area2D`） | 发射后在世界里飞，读 `BulletData` 决定行为 |

- 玩家子弹与敌人子弹**共用同一个 `Bullet` 类**，用 `BulletData.faction` + 碰撞层区分，不按类型区分
- 发射时从池里取出 `Bullet`，塞入 `BulletData`；船内表现节点走到最后一格后隐藏，真实子弹在同一位置生成

**路由计算**

- `BulletRouter`（Manager 节点）负责"子弹在木筏间怎么走、每步数据怎么变"
- 木筏发信号 `bullet_entered(sprite, in_dir)`，Router 处理并更新 `BulletData`，再驱动表现
- `Tween` 挂在表现节点上，Router **不碰 Tween**

**四条硬约束**

- [ ] `0.5.11a` 每颗子弹的 `BulletData` 必须 `duplicate()`，绝不共享同一个 Resource 实例
- [ ] `0.5.11b` 逻辑**按格推进**：走完一格、算完一格，再进下一格；不允许 Tween 和计算并行跑多格
- [ ] `0.5.11c` 玩家/敌人子弹用碰撞层 + `faction` 字段区分，不要用 `is EnemyBullet` 这类类型判断
- [ ] `0.5.11d` `BulletRouter` 只做路由计算，不碰动画、碰撞、UI，避免变成上帝对象

### 0.5.13 船内碰撞（数据化）—— **已取消**

> **取消**（2026-12-02）：相撞的时序判定容易让玩家难以预判，从玩法里移除。船内子弹不再互相碰撞，同格可任意共存。
>
> **保留的结论**：船内子弹仍然**不挂碰撞箱**，它是逻辑实体，不是物理实体。
> **仍然需要**：全局同屏子弹数上限（复制木筏会指数增长），只是不再做"相撞"判定。

---

## 阶段 0.6 · 沙盒原型

> **目标**：验证「子弹路由」手感。不接 UI、不接战斗、不接数值。
> **产物**：`_Project/Prototype/` 下的独立场景，**不碰 `main.tscn` 和任何 `.cs`**。

- [x] `0.6.1` `core.gd`：定时向四个方向各发一颗船内子弹（CD 先写死 1 秒）✅ 2026-12-02
- [x] `0.6.2` `bullet_sprite.gd`：圆形贴图，`move_to(pos)` 用 `Tween` 移动，完成时发 `arrived` 信号 ✅ 2026-12-02
- [x] `0.6.3` `bullet_manager.gd`：维护 `grid: Dictionary[Vector2i, Raft]`，用 `await` 逐格推进 ✅ 2026-12-02
- [x] `0.6.4` `raft.gd`：占一格，`on_bullet_enter(data, in_dir)` 先写死一条规则（比如"上进右出"）✅ 2026-12-02
- [x] `0.6.5` 跑起来：核心发弹 → 子弹撞到木筏 → 拐弯 → 从边缘飞出 ✅ 2026-12-02
- [x] `0.6.6` 记录手感问题 ✅ 2026-12-02
	  > 格子 124px：**待有贴图后再评估**，现在没图看不出来
	  > 移动速度：`move_time` 从 0.12 改成 1.0 用于观察轨迹；**船内慢、真实子弹快**，两者本来就不是一类
	  > 转向停顿：**不需要**，格子中央会有盖住子弹的图标，停不停都行
- [x] `0.6.7` 木筏端口位掩码：`@export_flags("UP","RIGHT","DOWN","LEFT") var ports_mask: int` ✅ 2026-12-02
	  > **方向语义**：子弹往右飞 = 从目标格的 LEFT 面进入，所以「入口面 = `Direction.opposite(移动方向)`」，别搞反
	  > 无端口的面 = 子弹从那里进来就在交界处销毁
	  > 已定案：位值按顺时针排列 `UP=1, RIGHT=2, DOWN=4, LEFT=8`，旋转 = 索引相加
- [x] `0.6.8` 子弹三段式生命周期：`enter`（交界处）→ `center`（加成生效）→ `exit`（离开始下一格）✅ 2026-12-02
	  > 每段都能接出去做判断；`center` 是"加成实际生效"的唯一位置，保证视觉和逻辑对齐
- [x] `0.6.9` 无端口时在交界处销毁：tween 只走到半格位置再消失 ✅ 2026-12-02
- [ ] `0.6.10` 骨架移植（**推迟到阶段 0.7 完成后**）：把 `_run()` 推进循环 + `grid` 查询 + 职责划分搬进正式项目，替换掉取巧实现

> **实际执行顺序**：`0.6.2` → `0.6.1` → `0.6.3` → `0.6.4`。先把表现跑通，再接逻辑，不然不好排查。

> **验收标准**：不要求好看，只要**子弹真的被拐弯了**，核心机制就成立。
> **不要做**：拼船 UI、旋转操作、敌人、伤害、阶段切换。

> **原型与正式版的关系**：原型**不删除**，留在 `Prototype/` 当长期实验场（调格子大小、试新木筏类型、试手感都在这做）。
> 正式项目从原型"抽骨架、换血肉"：
> - **保留**：`_run()` 的推进循环、`grid` 查询、Core/Manager/Raft 的职责划分、`Direction.to_vec2`
> - **替换**：动态 `new()` → `PackedScene` + 对象池；硬编码 `CELL_SIZE` → 共享常量；写死的 `on_bullet_enter` → 数据驱动 `RaftData`；裸 `await` → 加 `is_instance_valid` 保护
> - **新增**：`BulletData`、真实 `Bullet`、敌人、阶段机
> - 结论：正式版不是从零写，是从原型移植骨架 + 换掉取巧实现

---

## 阶段 0.7 · 原型第二迭代（状态 / 组件 / 场景化）

> **目标**：把「子弹状态」「伤害组件」「可换贴图的子弹场景」落到原型里
> **依赖**：阶段 0.6 完成 ｜ **产物**：仍在 `_Project/Prototype/`，不碰正式项目
> **顺序**：`0.7.5`（场景化）→ `0.7.1`（状态）→ `0.7.4a`（木筏配置化）→ `0.7.6`（停留）→ `0.7.2`（中心占用）→ `0.7.3`（清理）→ `0.7.4b`（伤害组件）。先换掉画圆；**配置化要早于停留**，否则 `stay_time` 要写两遍；**停留要早于中心占用**，否则 `0.7.2` 没有 `STAYING` 状态可测。

### 0.7.1 子弹状态枚举

- [x] `BulletSprite` 加状态枚举和 `var state` ✅ 2026-12-04（实际命名为 `BulletState`，比这里多一个 `WAITING`，由 `0.7.8` 追加）
- [x] 状态流转：`LEAVING`（走前半格）→ `ENTERING`（走后半格）→ `PROCESSING`（木筏逻辑处理中）→ `STAYING`（有意停留，可选）→ `LEAVING` ✅ 2026-12-04
- [x] `PROCESSING` 只覆盖"调用木筏 `on_bullet_reached_center`"这段同步代码，正常只存在不到一帧；它和 `STAYING` 的区别是"无意/有意" ✅ 2026-12-04
- [x] 提供 `is_staying() -> bool` 给外部查询 ✅ 2026-12-04

### 0.7.2 中心占用与进入冲突

- [x] `Raft` 加运行时字段 `is_occupied: bool = false`（**不 `@export`**）✅ 2026-12-03
- [x] `BulletSprite` 加 `_is_dead` + `is_alive()`，让 `die()` **幂等** ✅ 2026-12-03
- [x] `BulletSprite` 加 `current_raft: Raft`（子弹**当前所在**的木筏），`die()` 里仅在 `STAYING` 时释放占用 ✅ 2026-12-03
- [x] 进入检查：`new_raft.is_occupied` 为真 → 子弹在交界处销毁 ✅ 2026-12-03
- [x] 停留开始时占用、停留结束时释放；`PROCESSING` 期间不占用（同步代码，不会冲突）✅ 2026-12-03
- [x] **占用状态跟着木筏走，manager 不维护额外字典** ✅ 2026-12-03
- [x] 子弹在停留期间被外部清理时，`die()` 释放 `is_occupied`，不会永久占用 ✅ 2026-12-03
- [x] 验收通过：`test_clear.gd` 抓到 `STAYING` → `die()` → `is_occupied == false` ✅ 2026-12-03

### 0.7.3 die() 唤醒 + 全局清理

- [x] `BulletSprite.die()`：置 `_is_dead` → emit `bullet_arrived` → `queue_free` ✅ 2026-12-03
- [x] `_move_sprite_to()` 封装"移动 + await + `is_alive` 检查" ✅ 2026-12-03
- [x] 子弹加入 `ship_bullet` 组 ✅ 2026-12-03
- [x] `clear_all_ship_bullets()`：遍历组调 `die()`，带 `is BulletSprite` 防御 ✅ 2026-12-03
- [x] 验收通过：停留中调用清理 → 不报错、`is_occupied` 归零、无残留子弹 ✅ 2026-12-03

### 0.7.4 木筏配置化 + 伤害组件

**前半：配置化（先做）**

- [x] 新建 `RaftConfig`（`Resource`）：`in_ports_mask` / `out_ports_mask` / `default_out_dir` / `buffs` / `stay_time` ✅ 2026-12-04
- [x] 新建 `BulletBuff`（`Resource`）：先只占个类型，内部待定 ✅ 2026-12-04
- [x] `Raft` 改为持有 `config: RaftConfig`；**`raft_rot` 留在节点上**（玩家行为，不属于数据配置）✅ 2026-12-04
- [x] 端口拆成 `can_enter()` / `can_exit()`，两者都是本地方向，查询时按 `raft_rot` 换算 ✅ 2026-12-04
- [x] `_apply_config(data, res)`：可覆写，负责把 `config.buffs` 挂到 `data.buffs`、写入 `stay_time` / `out_dir` ✅ 2026-12-04（实际函数名 `_apply_bullet_config`，出口字段叫 `default_out_dir`）
- [ ] `_apply_special(data, in_dir, res)`：可覆写，基类空实现；分裂这类行为放这里
	  > 实际没采用这个钩子：`SplitRaft` 直接覆写 `_handle_bullet` 了。要不要补回这个钩子，等 `0.8.8` 木筏数据驱动时一起定
- [x] 端口语义：同一个方向两个 mask 都勾 = 可进可出，和现有行为一致 ✅ 2026-12-04
- [x] `out_dir` 必须在 `out_ports_mask` 内，否则 assert ✅ 2026-12-04

**后半：伤害组件（结构已落地，buff 内部待实现）**

- [x] `BulletData.base_damage` 只在创建时定，之后只读 ✅ 2026-12-03
- [x] `BulletData.buffs: Array[BulletBuff]`，`get_damage()` 先只返回 `base_damage` ✅ 2026-12-03
- [x] `_apply_bullet_config` 把 `config.buffs` 深拷贝挂到 `data.buffs` ✅ 2026-12-03
- [x] **复制子弹必须 `duplicate(true)` 深拷贝 buff** ✅ 2026-12-03
- [ ] buff 内部实现（加成 / 乘算 / 特殊效果）待定

### 0.7.5 BulletSprite 场景化

- [x] `BulletSprite` 改为 `extends Sprite2D` ✅ 2026-12-03
- [x] 新建 `bullet_sprite.tscn`：根节点就是 `Sprite2D` ✅ 2026-12-03
- [x] 删掉 `_draw()` 画圆，颜色改用 `modulate` ✅ 2026-12-03
- [x] manager 改为 `preload` + `instantiate()` + `as BulletSprite` ✅ 2026-12-03
- [x] 贴图放 `Sprite2D.texture` ✅ 2026-12-03

### 0.7.6 停留（stay_time）

- [x] `BulletCenterResult` 加 `stay_time` ✅ 2026-12-03
- [x] `RaftConfig.stay_time` 经 `_apply_config` 写入 `res.stay_time` ✅ 2026-12-03
- [x] manager 用 `_wait_physics(stay_time)` 停留（**已不是 `create_timer`，统一物理帧**）✅ 2026-12-03
- [x] 木筏可设置；0 表示不停留 ✅ 2026-12-03
- [x] 醒来后检查实例有效性 ✅ 2026-12-03

### 0.7.7 Core 改为继承 Raft

- [x] `CoreRaft` 改为 `extends Raft`，`_ready()` 里调 `super()` ✅ 2026-12-04
- [x] 新建 `core_config.tres`：`in_ports_mask = 0`、`out_ports_mask = 15` ✅ 2026-12-04
- [x] `BulletManager` 的发射源改用 `core.cell` ✅ 2026-12-04
- [x] 文件与类名从 `Core` 改为 `CoreRaft` ✅ 2026-12-04
- [ ] 验收：核心能在 `grid` 里查到；绕回来的子弹进不了核心（待跑）

### 0.7.8 土狼时间（边界容错）

- [x] `BulletSprite.State` 加 `WAITING` ✅ 2026-12-03
- [x] `BulletManager` 加 `const COYOTE_TIME := 0.08` ✅ 2026-12-03
- [x] 被占用时进入 `WAITING`，物理帧轮询到释放或超时（**不是死等固定时长**）✅ 2026-12-03
- [x] 等待中检查 `is_alive()` / `is_instance_valid` ✅ 2026-12-03
- [x] 验收：停留期间到达边界的子弹能等到释放后进入，不再因帧漂移误判 ✅ 2026-12-03

### 0.7.9 物理帧计时改造（消除漂移）

> **问题**：移动用 `Tween`、停留用 `SceneTreeTimer`，两者都在渲染帧更新，完成回调落在帧边界，多段累加会产生 0~64ms 漂移；漂移会传给下一颗子弹，导致排队时间逐颗增长。
> **目标**：参数正确时结果必须正确，逻辑误差不允许累积。

- [x] `BulletSprite.move_to(target, duration)` 改为 `_physics_process` 插值，删掉 `Tween` ✅ 2026-12-03
- [x] 插值"每帧从 `start_position` 重算"，不累积 ✅ 2026-12-03
- [x] `MoveState` 封装移动状态（`is_active` / `elapsed_time` / `total_duration_time` / `start_position` / `end_position`）✅ 2026-12-03
- [x] `BulletManager` 新增 `_wait_physics(seconds)` ✅ 2026-12-03
- [x] 停留改用 `_wait_physics(res.stay_time)` ✅ 2026-12-03
- [x] `_move_sprite_to` 显式传 `sprite.move_time` ✅ 2026-12-03
- [x] 验收通过：计时改为整数帧后停留恒为 30 帧，等待不再逐颗增长 ✅ 2026-12-03
- [ ] **视觉平滑（方案 C）后置**：逻辑留在 `_physics_process`，表现用 `Engine.get_physics_interpolation_fraction()` 在 `_process` 插值，见 `N-11`

---

## 阶段 0.8 · 战斗闭环

> 已跑通：船内子弹 → 飞出 → 命中敌人 → 扣血消失。

### 0.8.1 真实子弹 Bullet

- [x] 新建 `bullet.tscn`：`Area2D` + `CollisionShape2D`（`CircleShape2D`）+ `Sprite2D` ✅ 2026-12-04
- [x] `BulletData.move_speed: float = 900.0` ✅ 2026-12-04
- [x] `bullet.gd`：`angle: float`（弧度）+ `_physics_process` 直线飞行 ✅ 2026-12-04
- [x] 持有 `hit_shape: CollisionShape2D` 引用，供碰撞箱 buff 使用 ✅ 2026-12-04
- [x] 命中检测用 **`area_entered`**（`Enemy` 也是 `Area2D`，`body_entered` 不会触发）✅ 2026-12-04

### 0.8.2 敌人 Enemy

- [x] 新建 `enemy.tscn`：`Area2D` + `CollisionShape2D` + `Sprite2D` ✅ 2026-12-04
- [x] `enemy.gd`：`hp`、`take_damage`、`die` ✅ 2026-12-04
- [ ] 临时移动逻辑：朝船体缓慢前进（暂时不需要，敌人静止也能测）

### 0.8.3 发射接驳

- [x] `Direction.dir_to_angle(dir)` ✅ 2026-12-04
- [x] `BulletManager._launch` 生成真实子弹 ✅ 2026-12-04
- [x] `BulletManager` 改为 `Node2D`，船内子弹有明确坐标系 ✅ 2026-12-04
- [x] 真实子弹挂到 `world_node`（世界层），不挂在船体下 ✅ 2026-12-04
- [x] `world_node` 为空时兜底 `get_tree().current_scene` ✅ 2026-12-04
- [x] 真实子弹加入 `world_bullet` 组，`clear_all_world_bullets()` 统一清理 ✅ 2026-12-04
- [x] 数据直接交接，不 `duplicate()` ✅ 2026-12-04

### 0.8.4 验收

- [x] 子弹从船体边缘飞出并直线飞行 ✅ 2026-12-04
- [x] 撞到敌人后敌人扣血、死亡消失 ✅ 2026-12-04
- [x] `area_entered` 正常触发 ✅ 2026-12-04

---

### 0.8.5 Ship 基类、行为基类与敌人反击

> 前置、行为基类、敌人接行为已完成；**敌人攻击**与**血量联动**还没做。
> `CoreRaft` 不是根节点，它是船上的一个特殊木筏，**不**继承 `Ship`。

**前置：Entity / Ship 基类与场景根改造**

- [x] `entity.gd`：`Entity extends Area2D`，提供 `get_aim_position()` 与 `entity_entered` 信号 ✅ 2026-12-04
- [x] `entity.gd` 的 `_ready` 连 `area_entered` → 过滤后 emit `entity_entered`，并调 `_on_ready()` 钩子 ✅ 2026-12-04
- [x] `ship_stats.gd`：`ShipStats extends RefCounted`，`max_hp` / `hp` setter 带 clamp，`take_damage` / `die` / `is_alive` ✅ 2026-12-04
- [x] **`ShipStats` 不依赖 `BulletData`**，只接收 `float` ✅ 2026-12-04
- [x] `ship.gd`：`extends Entity`，初始化放 `_on_ready()` ✅ 2026-12-04
- [x] `ShipStats` 的 `max_hp` 允许运行时修改，修改时 clamp 当前 `hp` ✅ 2026-12-04
- [x] `player_ship.gd`：`PlayerShip extends Ship`，覆写 `_on_death()` ✅ 2026-12-04
- [x] `player_ship.tscn`：`Area2D` 根 + `CollisionShape2D` + 船体子节点 ✅ 2026-12-04
- [x] `bullet.gd`：`extends Entity`，改用 `entity_entered` ✅ 2026-12-04
- [x] `sandbox.tscn`：根为 `Sandbox`（`Node2D`），`PlayerShip` / `EnemyShip` 为实例 ✅ 2026-12-04
- [x] `BulletManager.core` → `NodePath("../CoreRaft")` ✅ 2026-12-04
- [x] `EnemyShip extends Ship`，`target_entity: Entity`，`get_target_position()` 用 `get_aim_position()` ✅ 2026-12-04
- [x] `CoreRaft` 保持 `extends Raft` ✅ 2026-12-04

**行为基类**

- [x] `behavior.gd`：`Behavior extends Resource`，空壳 ✅ 2026-12-04
- [x] `enemy_behavior.gd`：`_update` / `_physics_update` 钩子 ✅ 2026-12-04
- [x] `straight_chase_behavior.gd`：直线追击，进入 `attack_range` 停下 ✅ 2026-12-04
- [x] 行为不持有运行时状态（`Resource` 共享）✅ 2026-12-04

**敌人接行为**

- [x] `EnemyShip.behavior` / `move_speed` / `attack_range` ✅ 2026-12-04
- [x] `EnemyShip._physics_process` 调 `behavior._physics_update(self, delta)` ✅ 2026-12-04
- [x] `target_position` 每帧同步 ✅ 2026-12-04

**状态机基础（已完成）**

- [x] `basic_classes/state.gd`：`State extends RefCounted`，实函数 `on_enter` / `on_exit` / `update` / `physics_update` 处理 `is_alive` 与门禁，子类只覆写 `_on_enter` / `_on_exit` / `_update` / `_physics_update` ✅ 2026-12-04
- [x] `State.state_name: StringName` 作为注册键，由状态自己在 `_init` 里声明；空值不参与自动注册 ✅ 2026-12-04
- [x] `basic_classes/state_machine.gd`：`StateMachine extends State`，覆写实函数 + `super()` 转发给 `_current` ✅ 2026-12-04
- [x] 状态注册表：`register_state(key, state)` / `change_state_by_key(key)`，`State.change_state_to(state_key: StringName)` ✅ 2026-12-04
- [x] `restart_state()`、`can_handle()`、`allowed_state_script`、`fallback_state` ✅ 2026-12-04
- [x] `register_state` / `change_state_by_key` 入口统一 `StringName()` 归一化（`String` 和 `StringName` 在 Dictionary 里是不同 key）✅ 2026-12-04
- [x] 按官方 GDScript Code order 排过顺序：变量 public → private，方法 覆写 → public → private ✅ 2026-12-04

**目录自动注册（已完成）**

- [x] `StateMachine.states_dir_path`，默认 `"states"`，相对本状态机脚本所在目录；子类在扫描前改 ✅ 2026-12-04
- [x] `register_states_from_dir()`：显式调用，**不放 `_init`**（那时宿主和路径都还没就位）✅ 2026-12-04
- [x] 只遍历文件，认 `.gd` / `.gdc` 两种扩展名，`.gd.uid` 自然被过滤 ✅ 2026-12-04
- [x] 逐个过滤后告警跳过：`load` 失败 / 非 `GDScript` / `can_instantiate` 为假 / 无参构造失败 / 非 `State` / `state_name` 为空 / 重名 / `can_handle` 不通过 ✅ 2026-12-04
- [x] `_setup_state(state) -> bool` 依赖注入钩子：基类返回 true 不注入；哪套状态体系需要宿主就由那套基类覆写。返回 false 时拒绝注册 ✅ 2026-12-04
- [x] 扫描幂等：`_scanned_script_paths` 记录已处理脚本，重复调用不会重复注册 ✅ 2026-12-04

**敌人状态接入（已完成）**

- [x] `enemy_state.gd`：删 `_init(p_enemy_ship)`，只保留 `var enemy_ship: EnemyShip`，值由状态机注册时注入 ✅ 2026-12-04
- [x] `enemy_state_machine.gd`：删 `_init`；改覆写 `can_handle` 用 `is EnemyState` 判类型，`allowed_state_script` 那套对敌人不再使用；覆写 `_setup_state` 注入 `enemy_ship`，为空时返回 false ✅ 2026-12-04
- [x] `straight_chase_enemy/state_machine.gd`：删掉手写注册，只剩 `_init` 里设 `initial_state_key = &"chase"` ✅ 2026-12-04
- [x] `StateMachine` 加 `initial_state_key: StringName` 作为「首次进哪个状态」的唯一来源，不进 `EnemyConfig` ✅ 2026-12-04
- [x] `straight_chase_state.gd`：`state_name = &"chase"`，切换用 `change_state_to(&"attack")`，数值从 `get_stats()` 读 ✅ 2026-12-04
- [x] `attack_state.gd`：`state_name = &"attack"`，`_on_enter` 清零冷却，`_physics_update` 按「目标空 → 超距 → 冷却未到 → 调 `fire_at` 并重置冷却」判定 ✅ 2026-12-04
- [x] `enemy_ship.gd`：删 `behavior` 与测试用 `@export`；加 `config`、`state_machine`、`fire_at`、`get_stats`、`_create_state_machine`、`_create_stats`；`_physics_process` 改调状态机 ✅ 2026-12-04
- [x] `Ship` 加 `faction: BulletData.Factions`；`Bullet._on_entity_entered` 比对阵营，同阵营直接忽略 ✅ 2026-12-04
- [x] `PlayerShip` / `EnemyShip` 场景上配 `faction`（1 / 2），不配的话双方子弹都会打自己人 ✅ 2026-12-04
- [x] 删除 `behavior/` 目录（三个 `.gd` + 三个 `.uid`）✅ 2026-12-04
- [x] `sandbox.tscn` 去掉 `behavior` 的 `ext_resource`、`SubResource` 和节点上的赋值 ✅ 2026-12-04

> **敌人是远程攻击**：`attack_state` 只负责发射子弹，伤害由 `Bullet` 命中后调 `Ship.take_damage` → `ShipStats.take_damage` 结算。状态里不出现任何扣血代码，扣血逻辑永远只有 `ShipStats` 一处。

**调用顺序（写进代码注释，不要靠记）**

```
machine = script.new()                      # 无参
machine.enemy_ship = self                   # 宿主先就位，否则 _setup_state 会拒绝注册
machine.register_states_from_dir()          # 扫目录，每个状态在这里注入
machine.on_enter()                          # 只置 is_alive，此时 _current 还是 null
machine.change_state_by_key(initial_key)    # 首次进入
```

> `on_enter()` 必须在 `change_state_by_key()` 之前：`StateMachine.on_enter()` 会再 enter 一次 `_current`，顺序反了初始状态会 enter 两次、`_on_enter` 里的重置跑两遍。

**血量联动**

- [x] 血量归零后停止发射：`PlayerShip._on_death` 走 `queue_free()`，`BulletManager` / `CoreRaft` / 全部木筏都是它的子节点，整棵子树一起销毁，发射自然停止 ✅ 2026-12-04
- [ ] 留残骸 / 失败界面：现在直接销毁，归并后再做

**验收**

- [x] 敌人直线靠近船体并停在 `attack_range` ✅ 2026-12-04
- [x] 靠近后发射子弹、`PlayerShip` 血量下降 ✅ 2026-12-04
- [x] 血量归零后核心停止发射（靠子树销毁自动满足）✅ 2026-12-04
- [x] 打死敌人后血量不再下降 ✅ 2026-12-04

### 0.8.5b 数据驱动敌人（EnemyConfig）

> **目标**：敌人不再写子类、不再有专属场景，全部由配置资源创建。`EnemyManager`（0.8.7）只认 config。
> **前置**：`0.8.5` 状态机接入完成。
> **注意**：这条会返工已经标"完成"的 `Ship` 基类（加工厂钩子、钩子拆层），属于结构调整，不是新功能。

**配置资源**

- [x] 新建 `EnemyConfig`（`Resource`）：`max_hp` / `move_speed` / `attack_range` / `attack_interval_frames` / `bullet_data: BulletData` / `state_machine_script: Script` / `states_dir_path: String` ✅ 2026-12-04
- [x] `state_machine_script` 用 `Script` 类型导出 ✅ 2026-12-04
- [x] `states_dir_path` 语义：空字符串 = 用状态机脚本同级的 `states/`；非空 = 绝对 `res://` 覆盖。`EnemyShip` 里显式判空再赋值，不能把空串写进状态机 ✅ 2026-12-04
- [x] 初始状态 key 归状态机（`StateMachine.initial_state_key`），不进 config ✅ 2026-12-04
- [x] config 只放静态数据，运行时可变状态一律不进配置 ✅ 2026-12-04
- [x] 子弹参数（伤害、速度）归 `BulletData`，`EnemyConfig` 只持有引用；发射时 `duplicate(true)` 一次 ✅ 2026-12-04

**EnemyStats**

- [x] 新建 `EnemyStats extends ShipStats`：数值副本 + `bullet_data` 引用，`setup(config)` 灌值，`bullet_data` 为空时告警 ✅ 2026-12-04
- [x] `ShipStats._init` 改无参：`max_hp` 给默认值，`hp` 在 `_init()` 里对齐 ✅ 2026-12-04
- [x] `Ship` 覆写 `_ready`：先 `stats = _create_stats()`、连 `died`，再 `super()` 走 `Entity._ready` → `_on_ready()` 钩子 ✅ 2026-12-04
- [x] `Ship` 加 `_create_stats() -> ShipStats` 工厂钩子，`EnemyShip` 覆写返回 `EnemyStats`，两者都不需要 super ✅ 2026-12-04
- [x] `EnemyShip` 覆写 `_on_ready` 建状态机，不覆写 `_ready` ✅ 2026-12-04
- [x] `EnemyShip.get_stats() -> EnemyStats`，null 时 `push_error` ✅ 2026-12-04
- [x] 状态里直接用 `get_stats()` 取数值，不做缓存（原型阶段状态实例与状态机 1:1，开销可忽略）✅ 2026-12-04
- [x] `EnemyShip` 上测试用的 `@export` 数值删除 ✅ 2026-12-04

**创建流程**

- [x] `EnemyShip._create_state_machine()` 读 config，`new()` 后校验 `is EnemyStateMachine` ✅ 2026-12-04
- [x] 运行时校验都带 `push_error`：`config` 为空 / `state_machine_script` 为空 / 构造结果类型不对 ✅ 2026-12-04
- [x] 通用敌人模板场景，不建专属场景；原型阶段 `BulletData` 与 `EnemyConfig` 直接内联在 `enemy_ship.tscn` 里（`EnemyManager` 落地时再抽成独立 `.tres`）✅ 2026-12-04

**边界（先记着，别提前做）**

- [ ] 生命周期钩子无法用 config + 状态机表达（死亡分裂、受击反击、碰撞伤害），需要时在 `EnemyConfig` 里加策略资源或给 `EnemyShip` 留 signal，**不要**为了这个提前抽抽象

### 0.8.6 拼船阶段

> **已完成**。阶段切换复用 `State` + `StateMachine`，没有另起一套。

**船体结构改造**

- [x] 新建 `RaftManager`（`raft/raft_manager.gd`）：持有 `grid`，提供 `rebuild()` / `get_raft()` / `has_raft()` / `place_raft()` / `remove_raft()` ✅ 2026-12-04
- [x] `player_ship.tscn` 加 `RaftManager` 节点 ✅ 2026-12-04
- [x] `BulletManager` 剥离 `grid` 与 `_init_rafts_grid()`，改持 `raft_manager` 引用，查询统一走 `_get_raft_at()` ✅ 2026-12-04
- [x] `PlayerShip._on_ready` 里 `rebuild()` 并注入 `bullet_manager.raft_manager` ✅ 2026-12-04
- [x] `CoreRaft` 加 `is_firing` 发射开关 ✅ 2026-12-04
- [x] `rebuild()` 用宿主船的子节点扫描而不是全场景扫 `raft` 组，两条船同场时不会串 ✅ 2026-12-04

**阶段机**

- [x] 新建 `GameState` / `GameStateMachine`（`game/`），`can_handle` 覆写为 `is GameState`，`_setup_state` 注入 `sandbox` ✅ 2026-12-04
- [x] 状态目录 `game/states/`，`battle_state` / `build_state` ✅ 2026-12-04
- [x] `sandbox.gd` 挂 `sandbox.tscn` 根节点，建阶段机并转发 `physics_update` ✅ 2026-12-04
- [x] `battle_state` 进时开火、退时停火 ✅ 2026-12-04
- [x] `build_state` 进时停火、退时恢复开火 ✅ 2026-12-04

**拼船操作**

- [x] `Sandbox.world_to_cell()`：世界坐标转格子坐标 ✅ 2026-12-04
- [x] 左键放置：判空格 + 判四邻已有木筏（不能悬空），`Raft.new()` + `place_raft()` ✅ 2026-12-04
- [x] 左右方向键旋转预览朝向，`ROT_STEPS` 循环 ✅ 2026-12-04
- [x] 右键拆除，走 `raft_manager.remove_raft()` ✅ 2026-12-04

**未做（原型阶段不要求）**

- [ ] 木筏视觉表现：`Raft` 节点没有 `_draw` 也没有 `Sprite2D`，拼船放上去看不见方块，只能靠子弹路径判断有没有放对
- [ ] 放置预览格子（半透明高亮）
- [ ] **试发射 / 子弹路径预览**（用户 2026-12-05 决定现在做，实现方案待定）：
	  > 选项 A 影子子弹：真跑一次 `BulletManager`，预演子弹不占位不堵塞，所有 `behavior_script` 都生效，但要给 manager 加预演模式，且走完需要真实时间
	  > 选项 B 纯端口模拟：只用 `can_enter` / `can_exit` / `default_out_dir` 走格子，零侵入，但分裂这类行为算不出来
	  > 选项 C 木筏预演接口：给 `Raft` 加 `simulate_bullet(data, in_dir) -> Array[出口]`，状态机在预演模式下跑，准但每个状态要写两套逻辑
	  > 倾向先做 B，后续升级时 B 的格子遍历逻辑能直接复用
- [ ] 阶段切换方式：现在按空格手动切，`EnemyManager` 做完后应改成清完波次自动切

### 0.8.7 敌人管理与对象池

> **已完成**，对象池后置到归并后。

- [x] `EnemyManager`（`ship/enemy_ship/enemy_manager.gd`）：`start_wave()` / `clear_all()` / `spawn_one()`，`wave_cleared` 信号 ✅ 2026-12-04
- [x] 生成时注入 `enemy_config` 与 `target_entity`，生成位置在玩家上方一段距离、横向随机 ✅ 2026-12-04
- [x] 波次计数：生成完毕且场上清空时发 `wave_cleared`，`battle_state` 收到后自动切拼船 ✅ 2026-12-04
- [x] `EnemyConfig` / `BulletData` 从 `enemy_ship.tscn` 抽成独立 `.tres`，模板场景和 manager 共用同一份 ✅ 2026-12-04
- [x] `sandbox.tscn` 删除静态敌人，改由 `EnemyManager` 生成 ✅ 2026-12-04
- [ ] 敌人对象池：后置到归并后（见 `0.9.2`）
- [ ] 波次配置表（多种敌人混编、数量曲线）：后置

### 0.8.8 木筏数据驱动改造

> **已完成**。木筏行为从「子类覆写钩子」改成「状态提供一个钩子」，`SplitRaft` / `DamageBuffRaft` 已删，`DamageBuffRaft` 因为原本就没有实际效果（`BulletBuff` 是空壳）直接移除，没有迁成状态。

**配置**

- [x] `RaftConfig` 加 `texture: Texture2D`，贴图进配置，取值优先级「config > 场景直配 > `Raft.DEFAULT_TEXTURE`」✅ 2026-12-04
- [x] `RaftConfig` 加 `state_machine_script: Script` / `states_dir_path: String` / `initial_state_key: StringName`，和 `EnemyConfig` 同构 ✅ 2026-12-04

**状态机**

- [x] 新建 `RaftState extends State`：多一个 `handle_bullet(data, res, in_dir)` 钩子，参数是**本地方向** ✅ 2026-12-04
- [x] 新建 `RaftStateMachine extends StateMachine`：`can_handle` 用 `is RaftState`，`_setup_state` 注入 `raft` ✅ 2026-12-04
- [x] `raft/states/normal_state.gd`：空实现，只做基础端口路由 ✅ 2026-12-04
- [x] `raft/states/split_state.gd`：本地方向为 DOWN 时不可通行并分裂左右两颗 ✅ 2026-12-04
- [x] `Raft._handle_bullet` 先 `_apply_bullet_config`，再把 `res` 交给当前状态 ✅ 2026-12-04
- [x] `Raft._create_state_machine()`：从 config 建，`initial_state_key` 也要从 config 传进去（漏了会一直停在无状态）✅ 2026-12-04
- [x] `Raft` 加 `_physics_process` 转发状态机（没有状态机时直接空转）✅ 2026-12-04
- [x] 废弃 `_apply_bullet_special` 钩子 ✅ 2026-12-04

**清理**

- [x] 删除 `split_raft.gd` / `damage_buff_raft.gd` 及 `.uid` ✅ 2026-12-04
- [x] `player_ship.tscn` 的 `SplitRaft` 节点改成普通 `Raft` + `split_raft_config.tres`，`DamageBuffRaft` 节点删除 ✅ 2026-12-04
- [x] `split_raft_config.tres` 配 `state_machine_script` + `initial_state_key = &"split"` ✅ 2026-12-04

**留到归并后**

- [ ] `BulletBuff` 内部实现（加算 / 乘算），原型阶段 `buffs` 数组是空的
- [ ] 木筏朝小图标 / 端口高亮这类复杂显示

---

## 阶段 0.9 · 原型收尾与归并

> **策略变更（2026-12-04）**：原型是唯一战场。目标是一次性把玩法验证完，然后**原样并入**上一棒留下的 C# 项目；归并完成即停止维护原型，接龙后面的人直接用归并后的项目。
> 归并时**以原型为准**：原项目里用不上的东西直接弃用，只把「原型缺、但原项目已经有」的部分转写成 `.gd`。
> 因此原型阶段可以砍功能——凡是不影响「子弹路由 → 拼船 → 打怪」这条闭环的，一律后置，归并后再补。

### 0.9.1 原型必须完成的闭环

> 这六块的顺序就是依赖顺序。全部做完即视为原型完成，可以开始归并。

- [x] `0.8.5` 敌人状态接入：状态机替代 `behavior`，敌人能贴近并发射子弹 ✅ 2026-12-04
- [x] `0.8.5b` 数据驱动敌人：`EnemyConfig` + `EnemyStats`，敌人不再写子类 ✅ 2026-12-04
- [x] `0.8.6` 拼船阶段：放置、旋转、拆除、战斗 / 拼船切换（试发射与视觉表现后置）✅ 2026-12-04
- [x] `0.8.7` `EnemyManager`：波次生成、`wave_cleared` 自动切阶段（对象池后置）✅ 2026-12-04
- [x] `0.8.8` 木筏数据驱动：`RaftConfig` + `RaftState` / `RaftStateMachine`，删遗留子类 ✅ 2026-12-04
- [x] 原型验收：能打完一波、能拼一次船、木筏能改变子弹路由并打出伤害 ✅ 2026-12-04

### 0.9.2 原型阶段明确后置的

> 不写进原型，归并后再做。理由统一：不影响闭环验证，但会明显拖慢原型。
> **2026-12-05 追记**：归并之后继续在正式项目上补，下面带 `[x]` 的已经是补完的状态。

- [x] 对象池：`PoolManager`（autoload）已接入 `BulletSprite`，死亡表现后回池 ✅ 2026-12-05
- [x] `BulletBuff` 数值模型：`Damage` / `BulletBuff` / `BulletType`，三种伤害类型各自加算 + 独立乘区 ✅ 2026-12-05
- [x] 子弹命中改 `cast_motion` 形状扫掠，不再穿模 ✅ 2026-12-05
- [ ] 子弹路径可视化（贴图随增益变色 / 变大），现在只有 `modulate` 变红
- [ ] 拼船阶段的完整 UI（待选池、放置预览、撤销 / 重放），现在只有右侧深蓝占位
- [ ] 波次配置表，原型写死数量与间隔
- [x] 相机：固定相机 + 战斗 / 拼船两套参数，位置由缩放和宽高比自动算 ✅ 2026-12-05
- [ ] 死亡界面 / 失败流程，原型直接重开场景
- [x] 拼船范围限制：左右 3 格、上下 5 格，锚点格不可拆 ✅ 2026-12-05
- [x] **木筏改由 `RaftManager` 按配置创建**：`RaftPlacement`（`scene` / `config` / `cell` / `raft_rot`）+ `RaftManager.initial_layout`，场景里只剩 `PlayerShip` / `BulletManager` / `RaftManager` 三个节点，核心也由配置生成 ✅ 2026-12-05
- [x] **核心不再固定在 `(0,0)`、支持多核心**：`BulletManager.core` 删除，`CoreRaft` 自己调 `spawn_bullet`；`RaftManager.get_cores()` + `Sandbox.set_all_cores_firing()` 统一开关 ✅ 2026-12-05
- [x] `CoreRaft` 发射改为帧计数（`FIRE_INTERVAL_FRAMES = 60`）✅ 2026-12-05

### 0.9.3 归并执行结果

> **决策变更（2026-12-05）**：输入 / 相机 / 对象池**都不转写**，归并只做「让原项目跑原型」。这三项留到归并后的独立阶段。

**目录**

- [x] `_Project/Prototype/` 下的内容全部上移到 `_Project/`，空目录删除 ✅ 2026-12-05
- [x] 全局替换 `res://_Project/Prototype/` → `res://_Project/`，涉及 5 处 `preload` 与 9 个场景 / 配置 ✅ 2026-12-05
- [x] `Scripts/base_classes/direction.gd` 移到 `_Project/basic_classes/` ✅ 2026-12-05
- [x] 删 `enums.gd`（全项目无引用）✅ 2026-12-05

**场景**

- [x] `Scenes/main.tscn` 换成 `sandbox.tscn` 的实例，保留 uid `uid://bca5ghctvddee`（`run/main_scene` 指着它）✅ 2026-12-05

**C# 处置**

- [x] 删全部 14 个 `.cs` 与 `.cs.uid`：`RaftBase` / `LifeCycle` / `CenterRaft` / `NormalRaft` / `CheckPoint` / `StateBase` / `Idle` `Splice` `Follow` / `RaftManager` / `PoolManager` / `RaftSpawner` / `CameraAutoZoom` / `PlayerInputHandle` ✅ 2026-12-05
- [x] 删 `Prefabs/normal_raft.tscn` ✅ 2026-12-05
- [x] 清掉 `[autoload] PlayerInputHandle`（指向已删的 `.cs`，留着启动直接失败）✅ 2026-12-05
- [x] **保留** `RelayGame3.csproj` / `.sln` / `[dotnet]` 段 / `config/features` 的 `"C#"` / `.godot/mono/`，下一棒想用 C# 可以直接写 ✅ 2026-12-05
- [x] 已验证：删光 `.cs` 后保留 `"C#"` 特性，headless 启动无报错 ✅ 2026-12-05

**验收**

- [x] headless 全量导入零报错 ✅ 2026-12-05
- [x] 运行 `main.tscn` 180 帧，正常进入战斗、无脚本错误 ✅ 2026-12-05

**归并后待做**

- [x] `3.1`~`3.5` 输入层 + 玩家移动（见 `0.9.4`）✅ 2026-12-05
- [x] `7.1`~`7.4` 相机布局与两套参数（见 `0.9.4`）✅ 2026-12-05
- [x] `6.2` / `6.3` 对象池（见 `0.9.2`）✅ 2026-12-05
- [x] 木筏改由 `RaftManager` 按配置创建（见 `0.9.2`）✅ 2026-12-05

### 0.9.4 原型可玩性补齐

> 归并之后继续在正式项目上做的第一轮。目标是把「能跑通」补成「能玩」。

**玩家操作**

- [x] 输入映射：`move_left/right/up/down`（WASD + 方向键）、`focus_mode`（Shift + 鼠标右键）✅ 2026-12-05
- [x] `PlayerShip` 移动 + 低速（`slow_ratio = 0.4`）+ 范围 `clamp` ✅ 2026-12-05
- [x] 拼船阶段禁止移动 ✅ 2026-12-05
- [x] 拼船时船回到 `(0,0)` ✅ 2026-12-05

**画面布局**

- [x] 游玩区宽高比 `play_area_aspect` 控制宽度，四边按像素内收 ✅ 2026-12-05
- [x] 相机坐标由缩放和宽高比自动计算，缩放改单值 ✅ 2026-12-05
- [x] 战斗时 `(0,0)` 距游玩区底边 `battle_player_bottom_offset` ✅ 2026-12-05
- [x] 拼船相机 zoom 4、船居中 ✅ 2026-12-05
- [x] 右侧 40% 深蓝色 UI 占位（`UILayer` / `UIPanel`）✅ 2026-12-05

**阶段节奏**

- [x] 黑屏淡入淡出过场（单程 1.2 秒）✅ 2026-12-05
- [x] 「关卡完成」与「切阶段」分开：`WAVE_CLEAR_DELAY_FRAMES = 90` ✅ 2026-12-05
- [x] 「进入阶段」与「关卡开始」分开：`WAVE_START_DELAY_FRAMES = 60` ✅ 2026-12-05

**子弹**

- [x] `Bullet` 移动状态机（`BulletState` / `BulletStateMachine` / `straight_state`），由 `BulletType` 决定 ✅ 2026-12-05
- [x] 飞出屏幕自动销毁（玩家子弹 + 敌人子弹两条路径）✅ 2026-12-05
- [x] 命中时输出伤害调试信息 ✅ 2026-12-05

**木筏**

- [x] 拼船放置范围限制（左右 3 格 / 上下 5 格），锚点格不可拆 ✅ 2026-12-05
- [x] 木筏挂到 `RaftManager` 下 ✅ 2026-12-05

**遗留**

- [ ] 子弹类型行为：穿透 / 追踪（用户 2026-12-05 明确说还没让动，等指令）。追踪已有 `homing_raft`，穿透还缺
- [x] 音效接入：`AudioManager` 递归扫 `Arts/sounds/`，按文件名当 key；已接木筏放下 / 拆下、核心发射、子弹命中、进入战斗、本波清空、玩家死亡、敌人死亡 ✅ 2026-12-05
- [x] autoload 脚本收进 `_Project/autoload/` ✅ 2026-12-05
- [x] 音效文件中文名改英文 ✅ 2026-12-05
- [x] **护盾接入**：`EnemyConfig` / `PlayerShip` 各配 `max_shield`，`EnemyStats.setup` 和 `PlayerShip._create_stats` 灌进 `ShipStats`。敌人默认 5 盾，玩家默认 15 盾 ✅ 2026-12-05
	  > `Damage` 只管按类型存数值，怎么消费由 `ShipStats.take_damage` 决定
	  > 护盾是所有 `Ship` 都有的属性，默认 0，谁要护盾就给它赋值
	  > 恢复方式由具体 `state` 或行为驱动，不做通用恢复机制
- [x] **右键拆掉的木筏进右侧 UI 暂存**，允许反悔重放 ✅ 2026-12-05
- [x] **放置前的朝向预览**：`Sandbox.set_build_preview` 实例化真实木筏当虚影，通道 / 箭头跟着走 ✅ 2026-12-05
- [ ] **拆除没有连通性检测**，可以把船拆成孤立的一块；用户表示可以留给后人
- [x] **木筏显示相关**：端口通道、单向端口箭头、中心覆盖层、`RaftVisualState` 占用闪烁、拼船预览改用实例化木筏 ✅ 2026-12-05
- [x] 敌人死亡音效，自然离开屏幕时不播 ✅ 2026-12-05
- [x] **波次系统**：`EnemyWaveConfig`（只存 `enemy_configs` 列表 + `behavior_script` + `state_scripts`）+ `WaveState` / `WaveStateMachine`，`game/waves/` 按 `wave_数字` 命名扫描并按数字升序排。`BattleState` 开波时推进下标，用完回绕 ✅ 2026-12-05
- [x] **敌人配置结构对齐木筏**：`other_classes/` 放 `EnemyConfig` / `EnemyStats` / `EnemyState` / `EnemyStateMachine`，自定义敌人放 `enemies/<名字>/`，一个 `EnemyConfig` 只描述本体的血量护盾和 `behavior_script`，具体数值全在状态里 ✅ 2026-12-05
- [x] **三种敌人**：`basic_enemy`（减速下移 + 三连发带 5° 扩散）、`big_enemy`（下移停下 + 环形弹幕）、`small_enemy`（定向匀速 + 连发 5 发） ✅ 2026-12-05
- [x] **`EnemyShip.extra_data` 字典**：`EnemyShip` 不为任何子类预留具体字段，外部往字典塞 key，状态按约定读取 ✅ 2026-12-05
- [x] **玩家死亡后的瞄准占位**：`EnemyManager.last_target_position` 缓存目标最后位置，目标销毁后写进所有活敌人的 `extra_data[&"fallback_target"]` ✅ 2026-12-05
- [x] **子弹类型扩展**：`BulletType` 加 `modulate` / `scale` / `speed_ratio`，子弹在 `_on_ready` 里应用 ✅ 2026-12-05
- [x] **伤害数字**：`ShipStats.take_damage` 返回实际伤害总和，`Bullet._on_hit` 在命中位置飘出两位小数的数字，0.5 秒上飘淡出 ✅ 2026-12-05
- [x] **双血量条**：敌人和玩家各两根（护盾浅蓝在上、本体黄色在下），接 `hp_changed` / `shield_changed` 两个信号 ✅ 2026-12-05
- [x] **新木筏**：分流器（上/右/左轮转）、霰弹（炸成 4 颗基础伤害 0.2 倍的弹丸）、重炮（吸收子弹充能，每 5 点打一发）、能量盾（能量伤害 0.1 倍转玩家护盾） ✅ 2026-12-05
- [x] **敌人节点名**：日志里显示成 `@Area2D@N`，未设置具名 ✅ 2026-12-05（用户决定留给后人）

---

## 阶段 1 · 类型地基

> **定位变更（2026-12-04）**：本节及之后的阶段 2~9 是按「全量重写 C# 项目」写的。归并策略改成「以原型为准、只转写缺口」后，大部分条目作废。实际执行以 [阶段 0.9](#阶段-09--原型收尾与归并) 为准，本节保留原文只作存量核对。
> **依赖**：无 ｜ **产物**：`Scripts/Core/`（或现有 `Scripts/Base`）下一组 `.gd`
> **理由**：所有脚本都依赖这几个类型，先定死名字和数值，后面才不会反复改。

- [x] `1.1` `ESideType` / `ERaftType` / `EStateType` → `enums.gd`（`class_name Enums` 或独立文件），枚举值改 UPPER_SNAKE
- [x] `1.2` 方向改为位掩码常量 `UP=1, LEFT=2, DOWN=4, RIGHT=8`，放在 `direction.gd`（`class_name Direction`，`extends RefCounted`）
	  > **0 基改 1 基**：`0` 从此表示“无方向”。场景里 4 个 `PointDir`（原 1/2/3/默认 0）全部失效，阶段 8 必须逐个重设，见 `D-02`
- [x] `1.2b` `Direction` 提供常量 `ALL` 和 `opposite()` / `has()` / `to_str()`（**别用 `to_string`，会覆盖 `Object.to_string()`**）；`opposite()` 只收单 bit
- [ ] `1.3` **（推迟到阶段 3 执行，现在别动）** 消除双方向枚举
	  > **为什么现在不能做**：`PlayerInputHandle.cs` 里那份 `EDirection` 被同文件 **27 处**引用（`Directions` 数组、两个 `event`、缓冲队列、`ToActionName`、`ToVector`、`_Input` 里的循环全靠它）。删掉或注释掉 → C# 编译失败 → autoload 加载失败 → 游戏直接起不来。
	  > **到阶段 3 怎么做**：写 `player_input.gd` 时，方向一律用 `Direction.UP` 这类位常量，**不要再定义第二份枚举**；C# 的 `PlayerInputHandle.cs` 不单独删枚举，而是等阶段 8 随文件整体删除。
	  > **验收**：全项目搜索 `EDirection`，结果只应出现在待删的 `.cs` 文件里；`.gd` 文件中零命中。
- [ ] `1.4` **（暂缓，等阶段 0.6 原型跑完再写）** 定义木筏数据 `RaftData`（`extends Resource`）
	  > **旧版 `RaftUnit` 作废**：它存的是"四面胶水"，新玩法里没有胶水，只有"子弹进→出"，所以 `glue_mask` 这套设计不再适用。
	  > **大致字段**（原型跑完再定稿）：`raft_type`（`Enums.ERaftType`）、`rotation_steps`（0~3，对应 90° 倍数）、`params`（效果参数，如 `+N` 伤害）。
	  > **大致方法**：`in_to_out(in_dir: int) -> int`，按 `rotation_steps` 把输入方向旋成输出方向。
	  > **为什么先写原型**：木筏到底需要哪些字段，取决于子弹路由跑起来之后的手感，现在定等于拍脑袋。
	  > 前提：`ESideType` 永远只有 normal/glue 两态。若以后要加第三类边，位掩码不够用，得退回 `Array[ESideType]`，见 `N-08`
- [ ] `1.5` 定命名规范并写进项目约定：文件 `snake_case.gd`、类 `PascalCase`、方法/变量 `snake_case`、常量/枚举值 `UPPER_SNAKE`

---

## 阶段 2 · 检测点 CheckPoint

> **已作废（2026-12-04）**：自动吸附玩法取消，`CheckPoint` 整套不再迁移，本节全部跳过。
> **依赖**：阶段 1 ｜ **产物**：`Scripts/Others/check_point.gd`（`extends Area2D`）

- [ ] `2.1` 迁移 `set_edge()` / `set_occupied()`；`monitoring`、`monitorable`、`CollisionShape2D.disabled` 继续用 `set_deferred()`（物理回调里改状态必须延迟，这是**原生正确做法**，不是历史包袱）
- [ ] `2.2` 保留"隐藏节点 ≠ 停止 Area2D 触发"这个结论，失活必须同时关显隐 + 监测 + 形状
- [ ] `2.3` `owner_raft` 改用 `get_parent().get_parent()` 或放宽类型为 `Node2D`，避免与 `RaftBase` 形成 `class_name` 循环引用（见 `D-03`）
- [ ] `2.4` `body_entered` 改为 `body_entered.connect(_on_body_entered)`
- [ ] `2.5` 去掉 `ownerRaft` 的 NodePath 手配依赖（当前 `.tscn` 里写死 `"../.."`）

---

## 阶段 3 · 输入层

> **依赖**：阶段 1 ｜ **产物**：`Scripts/Managers/player_input.gd`（autoload）
> **理由**：`CenterRaft.Move()` 直接依赖它，必须先于阶段 5 定稿。

- [ ] `3.1` 动作改到 `project.godot` 的 `[input]` 段里配置（编辑器 → 项目设置 → 输入映射）；也可直接复用内置 `ui_left/right/up/down`、`ui_accept`、`ui_cancel`
- [ ] `3.2` 删掉运行时 `InputMap.AddAction` 那套注册逻辑（`register_actions()` / `add_key_action()` / `has_key_event()` 全部作废）
- [ ] `3.3` 查询接口收敛成三样：`move_vector()`（`Input.get_vector()`）、`is_held(dir)`、`is_just_pressed(dir)`；`confirm` / `cancel` 同理
- [ ] `3.4` 删掉 4 条上限的方向缓冲队列与 C# `event Action<T>`；若确实需要输入缓冲，用 `Array` + `signal` 重做，并写清为什么需要
- [ ] `3.5` 事件接收从 `_input` 改成 `_unhandled_input`（别抢 UI 输入）；需要拦截时 `get_viewport().set_input_as_handled()`

---

## 阶段 4 · 木筏核心 + 状态机

> **大幅缩减（2026-12-04）**：`4.3`~`4.6`、`4.10` 针对自动吸附（`Splice` / `Follow` 状态、`try_claim_connection`、`is_cell_taken`）的部分全部作废。原型已有 `Raft` + `RaftConfig` + 状态机骨架，`0.8.8` 之后连木筏行为也走状态，归并时直接搬。本节只在需要补节点类型（`D-01` 的 `AnimatableBody2D`）时参考。
> **依赖**：阶段 1、2、3 ｜ **产物**：`raft_base.gd` + `states/*.gd`
> **注意**：`try_claim_connection()`、`is_cell_taken()`、状态流转图这三块逻辑是对的，**算法原样搬**，只换承载方式。

- [ ] `4.1` `raft_base.gd` 定根节点类型：推荐根直接是 `AnimatableBody2D`（或 `CharacterBody2D`），把 `Sprite2D` + `CollisionShape2D` 放它下面
	  > 现在木筏是 `Node2D` 带一个 `StaticBody2D` 子节点，每帧被父节点带着移动 —— 静态体不该动，见 `D-01`
- [ ] `4.2` 删掉 `LifeCycle` 整层：改用 `_ready()` / `_process(delta)` / `_physics_process(delta)`，不设 `Awake`/`Start`/`Update`/`FixedUpdate`
- [ ] `4.3` 状态机改造：每个状态一个 `Node` 子节点（`states/idle.gd`、`splice.gd`、`follow.gd`），由状态自己开 `_process` / `_physics_process`；或最简用 `match` + enum。**删掉 `StateBase` 抽象类 + `Dictionary` 注册 + 每帧 `currentState.LogicUpdate()` 转发**
- [ ] `4.4` `change_state()` 加目标状态存在性检查（原 `states[state]` 越界会直接报错）
- [ ] `4.5` `is_anchored` 不再用 `is CenterRaft` 判断，改给中心筏打 `is_center` 标记或加 `center_raft` 组
- [ ] `4.6` `is_cell_taken()` 的整树递归改为遍历 `add_to_group("raft")` 的节点，避免每帧全场景扫
- [ ] `4.7` `move_speed` / `health` 改 `@export` 或 `var` + setter；删 `set_health()` 这类纯 setter 方法
- [ ] `4.8` 删 `is_glue_side(int i)`，直接 `randi() % 2 == 0`
- [ ] `4.9` `get_point(dir)` / `opposite(dir)` 保留，改 snake_case；`opposite()` 加单 bit 断言
- [ ] `4.10` 状态节点 `GetPointCheck` 改 `on_point_entered(point, other_raft)`，语义化命名

---

## 阶段 5 · 具体木筏

> **已作废（2026-12-04）**：`CenterRaft` / `normal_raft` 由原型的 `CoreRaft` / `Raft` 取代，木筏差异改由 `RaftConfig` + 状态表达，不单独重写。
> **依赖**：阶段 4 ｜ **产物**：`center_raft.gd` / `normal_raft.gd`

- [ ] `5.1` `center_raft.gd`；中心筏加 `is_center = true` 或 `add_to_group("center_raft")`
- [ ] `5.2` 移动改成 `_physics_process(delta)` 内完成；用 `CharacterBody2D` 时走 `move_and_slide()`，纯 `Node2D` 时 `position += dir * speed * delta`
- [ ] `5.3` `normal_raft.gd`；把 `Start` + `OnEnable` 双入口初始化收敛成显式 `reset_for_spawn()`，由生成方在取出后调用
	  > 依据：`_ready` 在移除后重新 `add_child` 时**不会**再调用（引擎文档明确），`_enter_tree` 会，见 `D-04`
- [ ] `5.4` 初始化函数保持"可重复调用"（原有设计优点，保留）
- [ ] `5.5` 删掉 `_initialized` 这类 C# 遗留 guard

---

## 阶段 6 · 管理器（池 / 生成）

> **部分保留（2026-12-04）**：只保留 `PoolManager` 转写（`6.1` / `6.3` / `6.4` 作参考）和预制体登记；`6.6`~`6.7` 的随机刷筏作废，`RaftSpawner` 不迁移。`6.2` 的对象池取舍推迟到原型验收之后。
> **依赖**：阶段 4、5

- [ ] `6.1` `raft_manager.gd` 简化为 `const PREFABS := { ... preload(...) }` 或 `match`；删 `attactRaft` 拼写错误，删 `center_raft` 未配的占位
- [ ] `6.2` **先做取舍决策**：场上木筏 ≤ 20 块，评估是否真的需要对象池。若不需要 → `instantiate()` + `queue_free()`，`PoolManager` 整个删掉
- [ ] `6.3` 若保留池：用 `Array` 存"不在树上"的实例（`remove_child` 后就不 process、不碰撞）；删掉 `__pool_prefab` / `__pool_active` / `__pool_layer` / `__pool_mask` / `__pool_generation` 五个 meta 键、碰撞层清零、代次计数
- [ ] `6.4` `return_later()` 改 `await get_tree().create_timer(t).timeout`，代次作废逻辑整段删除
- [ ] `6.5` 静态单例 `public static instance` → autoload（真全局）或 `get_first_node_in_group()`；场景内节点不要自建单例
- [ ] `6.6` `raft_spawner.gd`：开局生成用 `await get_tree().process_frame` 或 `call_deferred()`，替代"等到第一次 Update 才刷"的绕法
- [ ] `6.7` `player` 目标改用 `@export` 节点引用或 `player` 组，删掉 `"CenterRaft(Player)"` 字符串查找
- [ ] `6.8` `_draw()` / `queue_redraw()` 写法保留（原生），只改函数名与命名规范

---

## 阶段 7 · 相机

> **依赖**：阶段 1、4 ｜ **产物**：`camera_auto_zoom.gd`
> **说明**：这块算法是干净的，基本 1:1 翻译。

- [ ] `7.1` 迁移包围盒收缩放 + 取景中心 + 帧率无关指数平滑（`1 - exp(-k * dt)`）
- [ ] `7.2` `chain_root` 改 `@export` 或 `get_parent()`，删掉字符串兜底查找
- [ ] `7.3` `_process(delta)` 直接用 `delta` 参数，删 `get_process_delta_time()`
- [ ] `7.4` 核对 `position_smoothing_enabled = false`、`zoom` / `offset` 语义未变

---

## 阶段 8 · 场景重挂 + 去 C#

> **前提**：所有 `.gd` 已就位 ｜ **这一步做完，项目才算切到 GDScript**

- [ ] `8.1` 重挂脚本：`Scenes/main.tscn` 共 8 处 `ext_resource`（CenterRaft / CheckPoint / RaftManager / normal_raft.tscn / PoolManager / RaftSpawner / CameraAutoZoom），`Prefabs/normal_raft.tscn` 若干处
	  > 在编辑器里重新拖脚本，让 Godot 自己写 `uid`，别手改 `.tscn` 文本
- [ ] `8.2` 导出属性改名后，逐个在 Inspector 重连：`left_point` / `right_point` / `up_point` / `down_point` / `point_dir` / `owner_raft` / `spawn_interval` 等
	  > 旧名字的赋值会**静默失效**（变 null / 0，不报错），见 `D-05`
	  > **`point_dir` 不是改名问题，是数值变了**：4 个点全部从 0 基重设为 1/2/4/8，`PointUP` 尤其不能留空，见 `D-02`
- [ ] `8.3` `project.godot` → `[autoload]` 指向新的 `.gd`
- [ ] `8.4` `project.godot` → `config/features` 去掉 `"C#"`
- [ ] `8.5` `project.godot` → 删掉整个 `[dotnet]` 段
- [ ] `8.6` 删除 `RelayGame3.csproj`、`RelayGame3.sln`、全部 `.cs` 与 `.cs.uid`
- [ ] `8.7` 删 `.godot/mono/`（或整个 `.godot/` 让它重建）
- [ ] `8.8` 打开编辑器，确认无 `unknown uid`、`missing script`、`Could not resolve class` 报错

---

## 阶段 9 · 归并验收

> 原验收项是按旧玩法（自动吸附）写的，归并后按新玩法重写。旧项标作废但仍保留，方便对照阶段 0 的基线。

- [ ] `9.1` ~~移动、吸附、跟随、链不散~~ —— 旧玩法，作废
- [ ] `9.2` 相机取景正确，船体拼大后整体可见
- [ ] `9.3` ~~随机生成不叠、不贴脸~~ —— 不再随机刷游离木筏，作废
- [ ] `9.4` 物理回调里回收 / 改父节点不报错
- [ ] `9.5` 性能抽查：没有敌人时状态机不空跑
- [ ] `9.6` 已知问题、未做事项分别落到附录 B / D
- [ ] `9.7` 归并后原项目能启动、能拼船、能打怪，无任何 C# 残留

---

## 附录 A · C# 封装 → GDScript 原生 速查

> 新增行请按现有格式追加，不用编号。

| C# 写法 | GDScript |
| --- | --- |
| `LifeCycle.Awake/Start/Update/FixedUpdate` | `_ready()` / `_process(delta)` / `_physics_process(delta)` |
| `IPoolable.OnEnable/OnDisable` | `signal` / `has_method()` / 不用池 |
| `PoolManager.instance.Get(...)` | autoload 名直呼 / `get_first_node_in_group()` |
| `ReturnLater` + 代次 meta | `await get_tree().create_timer(t).timeout` |
| `GodotObject.IsInstanceValid(x)` | `is_instance_valid(x)` |
| `GD.PushError / PushWarning / Print` | `push_error() / push_warning() / print()` |
| `node.GetMeta(k).AsBool()` | `node.get_meta(k, false)` |
| `QueueFree / QueueRedraw / SetProcess` | `queue_free / queue_redraw / set_process` |
| `GetNodeOrNull<T>()` / `FindChild()` | `get_node_or_null()` / `find_child()` |
| `GetProcessDeltaTime()` | 回调的 `delta` 参数 |
| `Random.Shared.NextDouble()` | `randf()` / `randf_range()` |
| `Mathf.Tau / Sqrt / Lerp / Clamp / Min / Max / Exp` | `TAU / sqrt / lerp / clampf / minf / maxf / exp` |
| `Vector2.Zero / One / Normalized()` | `Vector2.ZERO / ONE / normalized()` |
| `SetDeferred(Area2D.PropertyName.Monitoring, v)` | `set_deferred("monitoring", v)` |
| `[Export] public float x` | `@export var x` |
| `[ExportGroup("…")]` | `@export_group("…")` |
| `Stack<Node>` + `Pop()` | `Array` + `pop_back()` |
| PascalCase 方法名 | `snake_case` |

---

## 附录 B · 地雷清单

> 编号 `D-xx` 固定不复用。每条注明"为什么"和"怎么绕"。

**D-01 `StaticBody2D` 当移动中的木筏碰撞体**
静态体在物理服务器里被当作不动对象，每帧被父节点改变换会持续触发 broadphase 更新，官方也不建议移动它。→ 换 `AnimatableBody2D` 或 `CharacterBody2D`。

**D-02 `PointDir` 存的是整数，改位掩码后全部要重配**
原值：`PointLeft=1`、`PointRight=3`、`PointDown=2`、`PointUP` 未写（默认 0 = Up）。
**当前方向值已改为顺时针排列**：`UP=1, RIGHT=2, DOWN=4, LEFT=8`（原先是 `UP=1, LEFT=2, DOWN=4, RIGHT=8`，为了让旋转能用"索引相加"）。
旧值一个都不能用：`1` 仍是 Up、`2` 现在变成 Right、`3` 变成 UP|RIGHT、`0` 变成“无方向”（`PointUP` 因此彻底失效）。阶段 8 必须逐个重设四个点的 `point_dir`。
**连带影响**：任何 `@export_enum("UP:1","LEFT:2","DOWN:4","RIGHT:8")` 或 `@export_flags("UP","LEFT","DOWN","RIGHT")` 都必须同步成新顺序，否则下拉框选“左”实际开出“右”，而且**不报错**。

**D-03 `class_name` 循环引用**
C# 里 `RaftBase` ↔ `CheckPoint` ↔ `StateBase` 互相引用毫无问题；GDScript 里三者互相做类型标注容易解析失败。→ 放宽类型为 `Node2D`/`Area2D`、用 `get_parent()` 取、或用 `inner class` 破环。

**D-04 `_ready` 不会因池复用重跑**
移除后重新 `add_child`，`_ready` 不再调用；`_enter_tree` 会再调用。所以"取出即重置"必须写成显式方法，不能挂在生命周期上。

**D-05 导出属性名与 `.tscn` 是字符串绑定**
改名后场景里的旧赋值静默失效，不报错、不提示。→ 重挂脚本时逐个 Inspector 核对。

**D-06 C# 一个文件塞多个类型**
`RaftBase.cs` 里有 4 个 enum + `RaftUnit` + `RaftBase`；GDScript 一个文件只能一个 `class_name`。→ 拆文件，或统一收进一个枚举/常量脚本。

**D-07 `_tscn` 的 uid + path 双写**
只改 `path` 不改 `uid`，编辑器会先报未知 uid 再回退。→ 一切重挂在编辑器里做。

**D-08 `LifeCycle` 让所有木筏常驻 `_process`**
只要脚本重写了 `_Process`，Godot 就给该节点开 idle 处理。原设计里所有木筏每帧都在跑空转发。→ 状态节点自行开关 process。

**D-09 位掩码的两个语义陷阱**
1. `0` 从“Up”变成“无方向”，任何未初始化字段都会静默读成“无方向”；
2. `opposite()` 只对单一位有定义，传入 `UP|DOWN` 这类组合值必须 `assert` 拦下，否则会返回错误方向。

**D-10 从 `Script` 造实例要求无参构造**
`EnemyConfig` 里存的是 `Script`，`new()` 传不进 `enemy_ship` 这类运行时依赖。任何打算被数据驱动创建的类（状态、状态机、将来子弹的状态）都必须能无参构造，依赖走 `_setup_state` / setter 注入。带必需参数的 `_init` 会让 `new()` 返回 null，症状是“状态目录里有文件但一个都没注册”。
→ `_init` 只做与外部依赖无关的初始化，比如 `state_name = &"chase"`。

**D-11 状态实例不能跨状态机共享**
`register_state` 会写 `state.state_machine = self`，`_setup_state` 会写 `state.enemy_ship = ...`。两个敌人共用同一批状态实例（缓存 / 单例 / 脚本级池）时，后注册的覆盖先注册的，表现是“A 敌人的状态在操作 B 敌人”。
→ 一次扫描 = 一批新实例，生命周期 1:1 跟状态机，不跨状态机复用。

**D-12 `String` 和 `StringName` 在 Dictionary 里是不同 key**
`&"chase"` 和 `"chase"` 用 `==` 比较相等，但哈希不同，`dict[&"chase"]` 取不到 `dict["chase"]`。
→ 注册和查询入口统一 `StringName()` 归一化，不要指望调用方传对类型。

**D-13 `Resource` 经 `load()` 全局共享**
`EnemyConfig` 被多个敌人引用时拿到的是同一个实例，往里写 hp / 冷却会同时污染全场。
→ config 只读；运行时状态落在 `EnemyStats`、状态实例、`EnemyShip` 上。

**D-14 Inspector 里能拖进任何脚本**
`@export var state_machine_script: Script` 不限制具体类型，拖错脚本只在 `new()` 后才暴露，甚至可能构造出一个能跑但类型不对的对象。
→ `new()` 之后必须 `is EnemyStateMachine` / `is State` 校验，失败 `push_error` 并带上 config 名字。

**D-15 通用敌人场景的碰撞形状是共享子资源**
`enemy_ship.tscn` 里内联的 `CircleShape2D` 是 `SubResource`，所有实例共用一个。按 config 改 `radius` 会改掉场上所有敌人的判定箱。
→ 改之前 `shape = shape.duplicate()`，或者把形状做成独立 `.tres` 由 config 引用。

---

## 附录 C · 变更记录

> 每次批量修改追加一行：`| 日期 | 改了什么 | 影响条目 |`

| 日期 | 变更 | 影响条目 |
| --- | --- | --- |
| 2026-12-02 | 首版建立：基于交接文档 + 全量代码审计 | 全部 |
| 2026-12-02 | 方向改为位掩码方案：`1.2`/`1.2b` 重写、`1.4` 改用 `glue_mask`、`D-02` 更新、新增 `D-09`、`8.2` 补重配要求 | 1.2 / 1.2b / 1.4 / 8.2 / D-02 / D-09 |
| 2026-12-02 | 修正 `1.2b`：`all()` 改为 `ALL` 常量；`to_string()` 改为 `to_str()`（与 `Object.to_string()` 重名） | 1.2b |
| 2026-12-02 | 新增阶段 0.5：玩法改为「拼木筏打怪」，两阶段循环、子弹改装链、手动拼船；标注现有代码处置 | 0.5 / 2.x / 4.x / 5.x / 6.x |
| 2026-12-02 | 0.5 迭代：改为子弹路由玩法（导流/复制/吸收）、木筏可旋转、可视化、增量数值模型；新增 0.5.11 子弹三层架构、0.5.12 BulletManager 方案 | 0.5 |
| 2026-12-02 | 新增阶段 0.6 沙盒原型；调整执行顺序 sprite→core→manager→raft；勾选 0.6.1 | 0.6 / 1.4 |
| 2026-12-04 | 状态机改为目录自动注册：`State.state_name` + `StateMachine.register_states_from_dir()` + `_setup_state` 注入钩子；两个基类按官方 Code order 重排；新增 D-10~D-15 | 0.8.5 / D-10~D-15 |
| 2026-12-04 | 新增 `0.8.5b` 数据驱动敌人（`EnemyConfig` / `EnemyStats`）；`0.8.7` 生成逻辑改为读 config；修正 `0.8.5` 里"补 `class_name`"的过时写法；`N-13` 重号改为 `N-14` | 0.8.5 / 0.8.5b / 0.8.7 / N-13 / N-14 |
| 2026-12-04 | 按实际代码补勾 `0.7.1` / `0.7.4` 前半（`BulletState` 枚举、`RaftConfig` 接入均已存在）；推进度速览表补 0.5~0.8 四行 | 0.7.1 / 0.7.4 / 第 1 节 |
| 2026-12-04 | **归并策略变更**：原型验证完直接并入原项目，此后不再维护原型；新增阶段 0.9（原型收尾与归并）；阶段 2 / 4 / 5 标作废、阶段 6 缩减、阶段 9 改归并验收；`0.8.8` 补「木筏行为也由状态机控制」的方向 | 0.9 / 0.8.8 / 2 / 4 / 5 / 6 / 9 |
| 2026-12-04 | 敌人改为状态机驱动 + 数据驱动：`EnemyConfig` / `EnemyStats` / `Ship` 钩子拆层（`_ready` + `_create_stats`）/ `Bullet` 阵营判断 / `StateMachine.initial_state_key` / 删除 `behavior/`；**敌人改为远程发射子弹，状态里不再出现扣血代码** | 0.8.5 / 0.8.5b / 0.8.7 / 0.9.1 |
| 2026-12-04 | `0.8.6` 完成：新增 `RaftManager` 接管木筏登记，`BulletManager` 剥离 `grid` 只负责子弹；阶段机 `GameState` / `GameStateMachine` + `battle` / `build`；`CoreRaft.is_firing`；拼船放置 / 旋转 / 拆除 | 0.8.6 / 0.9.1 / N-10 |
| 2026-12-04 | `0.8.7` 完成：`EnemyManager` 波次生成 + `wave_cleared` 自动切阶段；`EnemyConfig` / `BulletData` 抽成独立 `.tres`；`sandbox.tscn` 移除静态敌人；`Raft` / `CoreRaft` 加临时 `_draw`，拼船加鼠标格子预览 | 0.8.7 / 0.9.1 |
| 2026-12-04 | `0.8.8` 完成：木筏行为改由 `RaftState` / `RaftStateMachine` 驱动，`RaftConfig` 加 `texture` / `state_machine_script` / `states_dir_path` / `initial_state_key`；`Raft` 改 `Sprite2D`；删 `SplitRaft` / `DamageBuffRaft` | 0.8.8 / 0.9.1 |
| 2026-12-05 | **归并完成**：`Prototype/` 内容上移到 `_Project/`、路径全局替换；`main.tscn` 改为实例化 `sandbox.tscn`；删全部 14 个旧 C# 与 `normal_raft.tscn`；**保留 csproj / sln / C# 工具链**；清 autoload；删 `enums.gd` | 0.9.3 / 9 |
| 2026-12-05 | 舱内子弹改为帧驱动：`BulletSprite` 退化为数据 + 贴图、`tick() -> Event`；`BulletManager` 四段处理 + 停留 / 运动双表；木筏通过 `%BulletManager` 请求生成；每格交接 `HANDOVER` | 0.8.8 / 0.9.3 |
| 2026-12-05 | 木筏改由 `RaftPlacement` + `RaftManager.initial_layout` 生成，核心也进布局并支持多个；`CoreRaft` 自发射 + 帧计数；`BulletManager.core` 删除；`PoolManager` 对象池（`BulletSprite` 死亡表现后回池）；子弹命中改 `cast_motion` 扫掠 | 0.9.2 / 0.9.3 |
| 2026-12-05 | 伤害模型：`Damage`（护盾 / 本体 / 能量）+ `BulletBuff`（三类型加算 + 独立乘区）+ `BulletType extends BulletBuff`；`ShipStats` 加护盾与穿透比例结算；`Bullet` 移动状态机（`BulletState` / `BulletStateMachine` / `straight_state`） | 0.9.2 / 0.9.4 |
| 2026-12-05 | 玩家操作与画面：输入映射（WASD + 方向键 / Shift + 右键低速）、`PlayerShip` 移动 clamp、两套相机参数由缩放和宽高比自动算、黑屏淡入淡出过场、右侧深蓝 UI 占位；拼船范围限制与锚点保护；阶段节奏拆成「进入 → 刷怪」和「清波 → 过场」两段计时；子弹出屏销毁 | 0.9.2 / 0.9.4 |
| 2026-12-05 | 拼船随机池 + 候选横排 UI；拆除回收进候选；拼船预览改用实例化木筏；`Raft` 端口通道 / 箭头 / 中心盖板 / `RaftVisualState`；核心木筏数据化（`is_core` + `fire_interval_frames`，删 `CoreRaft`）；`RaftConfig` 加 `display_name` / `center_texture` / `visual_state_script` / `modulate` | 0.9.4 |
| 2026-12-05 | 音效：`AudioManager` 递归扫 `Arts/sounds/` 按文件名登记，8 个播放器轮转；接入 7 个事件。子弹类型行为：`pierce_count` 穿透 + `homing_state` 追踪。autoload 脚本收进 `_Project/autoload/`，音效文件中文名改英文 | 0.9.4 |
| 2026-12-04 | **原型闭环完成**：战斗 → 拼船 → 战斗循环跑通；阶段切换清全部子弹；`0.9.1` 六项全部达成 | 0.9.1 |

---

## 附录 D · 待定 / 未排期

> 想法、疑点、以后再说的事，编号 `N-xx`，想清楚后再挪进正式阶段。

- [ ] `N-01` 是否需要 `GlueRaft` / `ProduceRaft` / `AttackRaft`？目前三者都指向 `normal_raft.tscn`，是空占位
- [ ] `N-02` 网格尺寸 124 / 木筏 128 / 生成最小间距 150 三者是否要统一（关系到随机生成的疏密手感）
- [ ] `N-03` `health` 目前只写不读，是否加入战斗系统
- [x] `N-04` 对象池是否保留 —— **已确认保留**，`PoolManager`（autoload）已接入 `BulletSprite`，按 `PackedScene` 分桶，归还有 meta 记录来源 ✅ 2026-12-05
- [ ] `N-05` 是否需要输入缓冲（等 `3.4` 的决定）
- [ ] `N-06` 物理层是否需要命名分层（现在全部 layer 1）
- [ ] `N-07` 是否给接龙后一棒留一个可玩的新机制
- [ ] `N-08` 边类型（`ESideType`）是否只保留 normal/glue 两态？若以后要加锁定/传送/单向边，`glue_mask` 方案必须退回 `Array[ESideType]`
- [ ] `N-09` `out_dir` 在 Inspector 里的合法性约束：可用 `_validate_property()` 按 `out_ports_mask` 动态生成下拉，配合 `_get_configuration_warnings()` 兜底。**低优先级**——运行时已经有 `assert`，编辑器体验可以后补
- [ ] `N-10` 船体结构从 `BulletManager` 剥离：之后把 `grid` 移到独立的 `ShipGrid`（或 `Boat` 聚合根），`BulletManager` 只依赖最小接口。**推荐依赖 `ShipGrid` 而不是 `Boat`**，避免 `Boat` 变上帝对象；`Boat` 若要通知发射，用信号而不是持有 `BulletManager`，否则两个 `class_name` 互相引用会循环。原型阶段先把 `grid.get()` 收成一个 `get_raft()` 方法即可
- [ ] `N-11` 视觉平滑：逻辑继续跑在 `_physics_process`，表现层在 `_process` 用 `Engine.get_physics_interpolation_fraction()` 在最近两个物理帧之间插值；或者直接开启 Godot 内建的 `physics_interpolation`。**后置**——60Hz 下台阶感不明显，等目标平台确认是 120Hz+ 再动
- [ ] `N-12` 玩家船碰撞箱：固定大框 vs 按木筏形状动态更新。**建议固定框**——船级血量不需要精确到木筏；动态形状合并涉及凸包拆分、多形状、旋转顶点变换，原型阶段不值得。如果以后要“打坏某个木筏”，正确方向是“每个木筏带一个受击区、把伤害转发给 `PlayerShip`”，而不是合并成一个船级大形状
- [x] `N-13` 尺寸比例 —— **已按「压缩格子 + 保留敌人尺寸」处理**：`Raft.CELL_SIZE` 40 → 16，敌人贴图仍是 32，现在敌人比单块木筏大一圈 ✅ 2026-12-05
	  > 如果以后觉得敌人还不够大，继续放大敌船贴图即可，不用再动 `CELL_SIZE`
- [ ] `N-14` `Tickable` 基类：把 `MoveState`、`ShipStats` 等“需要每帧推进”的类抽共同基类。**暂不做**——“有 tick 方法”不足以构成共同抽象；等出现第三个需要 `tick` 的类，或出现“统一调度 / 暂停 / 序列化”这类共同约束时再抽，否则基类会是空壳
- [ ] `N-15` **所有行为都归状态决定** ✅ 已落地（2026-12-05）：`EnemyConfig` 只留 `max_hp` / `move_speed`，攻击参数拆成 `EnemyAttackConfig`，由 `AttackState` 自己 `preload`。不会攻击的敌人不需要这份配置。
- [x] `N-16` **子弹类型的 `states_dir_path` / `initial_state_key` 要不要内置进状态机脚本** ✅ 已落地（2026-12-05）：
	  > 最终方案：三个配置类（`BulletType` / `RaftConfig` / `EnemyConfig`）统一为 `behavior_script`（State 子类，状态机也是 State）+ `state_scripts`（可配子状态数组），删掉 `state_machine_script` / `states_dir_path` / `initial_state_key`
	  > 状态机在 `_init` 里设 `initial_state_key` 和 `default_state_scripts`（preload），`on_enter()` 自动注册并切初始状态；外部 `state_scripts` 非空时覆盖默认
	  > 自定义木筏放 `raft/rafts/<名字>/`，自定义敌人放 `ship/enemy_ship/enemies/<名字>/`，各自自带 config / 状态 / 状态机；随机池递归扫 `raft/rafts/` 按 `is_core` 排除核心
