
# 方法调用

本文档汇总 `_Project/Scripts` 中**可以被其他脚本调用**的接口、方法、字段和事件，以及装配这些脚本时必须满足的约定。
私有实现细节写在源码注释里，这里只讲"怎么用、传什么、注意什么"。

## 目录

- [0. 快速索引](#0-快速索引)
- [1. 全局枚举与数据结构](#1-全局枚举与数据结构)
- [2. LifeCycle 生命周期基类](#2-lifecycle-生命周期基类)
- [3. 对象池 PoolManager](#3-对象池-poolmanager)
- [4. RaftManager 预制体登记表](#4-raftmanager-预制体登记表)
- [5. RaftBase 木筏基类](#5-raftbase-木筏基类)
- [6. CenterRaft / NormalRaft](#6-centerraft--normalraft)
- [7. CheckPoint 拼接检测点](#7-checkpoint-拼接检测点)
- [8. 状态机 StateBase / Idle / Splice / Follow](#8-状态机-statebase--idle--splice--follow)
- [9. RaftSpawner 随机生成器](#9-raftspawner-随机生成器)
- [10. CameraAutoZoom 相机自适应](#10-cameraautozoom-相机自适应)
- [11. PlayerInputHandle 输入入口](#11-playerinputhandle-输入入口)
- [12. 典型调用组合](#12-典型调用组合)
- [13. 装配检查清单](#13-装配检查清单)
- [14. 坑位清单](#14-坑位清单)

---

## 0. 快速索引

| 我想…… | 调用 |
| --- | --- |
| 生成一块木筏 | `PoolManager.instance.Get(ERaftType.normalRaft, root, pos)` |
| 生成特效 / 飘字 / 子弹 | `PoolManager.instance.Get<Node2D>(prefab, root, pos)` |
| 回收一个对象 | `PoolManager.instance.Return(node)` |
| 播完自动回收 | `PoolManager.instance.ReturnLater(node, 1.2f)` |
| 关卡开始预热 | `PoolManager.instance.Prewarm(ERaftType.normalRaft, 20)` |
| 按类型查预制体 | `RaftManager.instance.GetRaftPrefab(type)` |
| 读玩家移动方向 | `PlayerInputHandle.instance.MoveVector` |
| 读一次性方向输入 | `PlayerInputHandle.instance.TryConsumeDirection(out var dir)` |
| 切木筏状态 | `raft.ChangeCurrentState(EStateType.follow)` |
| 手动建立一次连接 | `raft.TryClaimConnection(point, otherRaft)` |
| 判断木筏是否已挂到链上 | `raft.IsAnchored` |
| 判断目标格是否被占 | `raft.IsCellTaken(cell, ignoreA, ignoreB)` |
| 判断节点是否来自对象池 | `PoolManager.IsFromPool(node)` |

**类型总览**

| 类型 | 文件 | 基类 | 实例获取方式 |
| --- | --- | --- | --- |
| `LifeCycle` | `Scripts/Base/LifeCycle/LifeCycle.cs` | `Node2D` | 挂在节点上 |
| `PoolManager` | `Scripts/Managers/PoolManager.cs` | `LifeCycle` | `PoolManager.instance` |
| `RaftManager` | `Scripts/Managers/RaftManager.cs` | `LifeCycle` | `RaftManager.instance` |
| `RaftSpawner` | `Scripts/Managers/RaftSpawner.cs` | `LifeCycle` | 场景节点，无对外方法 |
| `PlayerInputHandle` | `Scripts/Managers/PlayerInputHandle.cs` | `Node2D` | `PlayerInputHandle.instance`（Autoload） |
| `RaftBase` | `Scripts/Base/RaftBase.cs` | `LifeCycle` + `IPoolable` | 场景摆放或对象池取出 |
| `CenterRaft` | `Scripts/Rafts/CenterRaft/CenterRaft.cs` | `RaftBase` | 同上 |
| `NormalRaft` | `Scripts/Rafts/NormalRaft/NormalRaft.cs` | `RaftBase` | 同上 |
| `CheckPoint` | `Scripts/Others/CheckPoint.cs` | `Area2D` | 挂在木筏下，Inspector 配置 |
| `StateBase` | `Scripts/StateMachine/Base/StateBase.cs` | 纯抽象类 | 由 `RaftBase` 内部创建 |
| `CameraAutoZoom` | `Scripts/Camera/CameraAutoZoom.cs` | `Camera2D` | 挂在 Camera2D 上 |

---

## 1. 全局枚举与数据结构

### 1.1 `ESideType` —— 边的材质

| 值 | 含义 |
| --- | --- |
| `ESideType.normal` | 普通边：不主动检测，但**仍可作为槽位**被别人的胶水边贴上 |
| `ESideType.glue` | 胶水边：主动检测，也允许别人从这一侧贴上来 |

### 1.2 `ERaftType` —— 木筏种类

| 值 | 含义 | 对应 `RaftManager` 字段 |
| --- | --- | --- |
| `centerRaft` | 中心木筏（玩家锚点） | `centerRaft` |
| `normalRaft` | 普通木筏 | `normalRaft` |
| `glueRaft` | 胶水木筏 | `glueRaft` |
| `produceRaft` | 生产木筏 | `produceRaft` |
| `attackRaft` | 武器木筏 | `attactRaft`（**注意字段名少一个 c**） |

### 1.3 `EDirection` —— 全局方向枚举（`RaftBase.cs`）

`Up = 0`、`Left = 1`、`Down = 2`、`Right = 3`，**没有 `None`**。
`CheckPoint.PointDir`、`RaftBase.GetPoint()`、`RaftUnit.GetSide()`、`RaftBase.Opposite()` 都用它。

> ⚠️ `PlayerInputHandle` 内部**另有一个同名嵌套枚举** `PlayerInputHandle.EDirection`（`None = 0, Up, Down, Left, Right`），数值顺序与全局枚举完全不同。见 [11.3](#113-方向枚举的重要提醒)。

### 1.4 `EStateType` —— 木筏状态

| 值 | 含义 | 对应状态类 |
| --- | --- | --- |
| `idle` | 待机（游离，等待吸附） | `IdleState` |
| `splice` | 拼接中（正被拉向锚点） | `SpliceState` |
| `follow` | 跟随（已挂到父筏下） | `FollowState` |

### 1.5 `RaftUnit` —— 一格木筏的属性数据

```csharp
public class RaftUnit
{
    public ERaftType thisRaftType;                                  // 木筏种类
    public ESideType upSide, rightSide, leftSide, downSide;         // 四面材质（注意字段声明顺序）
    public RaftUnit(ERaftType type, ESideType up, ESideType down, ESideType left, ESideType right);
    public ESideType GetSide(EDirection dir);                        // 按方向取边的材质，越界返回 normal
}
```

**构造参数顺序是 `up, down, left, right`**（不是字段声明顺序 `up, right, left, down`）。

### 1.6 `IPoolable` —— 对象池回调接口

```csharp
public interface IPoolable
{
    void OnEnable();    // 从池里取出、挂回场景之后调用
    void OnDisable();   // 回收进池之前调用（此时还挂在原父节点下）
}
```

`LifeCycle` 已经把这两个方法声明为 `public virtual`，因此**只要继承 `LifeCycle` 就自动满足 `IPoolable`**，需要回调时重写即可（`RaftBase` 就是这么做的，`NormalRaft` 重写了两个）。

---

## 2. LifeCycle 生命周期基类

所有游戏对象脚本统一继承 `LifeCycle : Node2D`，用自定义回调替代 Godot 的 `_Ready` / `_Process`。

| 可重写方法 | 触发时机 | 调用者 |
| --- | --- | --- |
| `virtual void Awake()` | 进入场景树时，**整个生命周期只执行一次** | `_EnterTree` |
| `virtual void Start()` | `_Ready` 时 | `_Ready` |
| `virtual void Update()` | 每帧 | `_Process` |
| `virtual void FixedUpdate(double delta)` | 每个物理帧 | `_PhysicsProcess` |
| `virtual void OnEnable()` | 被对象池取出后 | `PoolManager` |
| `virtual void OnDisable()` | 被对象池回收前 | `PoolManager` |

用法：

```csharp
public partial class MyThing : LifeCycle
{
    public override void Awake()   { /* 建状态机、缓存引用 */ }
    public override void Start()   { /* 依赖其它节点的初始化 */ }
    public override void Update()  { /* 每帧逻辑 */ }
    public override void FixedUpdate(double delta) { /* 物理 / 位移 */ }
}
```

> 关键点：`Awake` 有 `_awaked` 标记兜底，**重复 `_EnterTree` 不会重复执行**；`Start` 只在 `_Ready` 时触发一次。
> 对象池复用靠 `Reparent` 完成，不会重跑 `_EnterTree` / `_Ready`，所以 **复用时的重置逻辑必须写进 `OnEnable`，不能指望 `Start` 再跑一遍**。

---

## 3. 对象池 PoolManager

场景单例，挂在 `main.tscn` 的 `Managers/PoolManager` 上。取实例用 `PoolManager.instance`。

### 3.1 对外接口一览

| 签名 | 说明 |
| --- | --- |
| `RaftBase Get(ERaftType type, Node parent = null, Vector2? position = null)` | 按木筏类型取 |
| `Node Get(PackedScene prefab, Node parent = null, Vector2? position = null)` | 按预制体取 |
| `T Get<T>(PackedScene prefab, Node parent = null, Vector2? position = null) where T : Node` | 泛型版，省一次强转 |
| `void Return(Node node)` | 立即回收 |
| `void ReturnLater(Node node, float delaySeconds)` | 延迟回收 |
| `void Prewarm(PackedScene prefab, int count)` | 预热指定预制体 |
| `void Prewarm(ERaftType type, int count)` | 预热指定木筏类型 |
| `int GetCachedCount(PackedScene prefab)` | 池中空闲数量（调试） |
| `int GetCachedCount(ERaftType type)` | 同上，按类型 |
| `int GetActiveCount(PackedScene prefab)` | 已借出数量（调试） |
| `static bool IsFromPool(Node node)` | 该节点是否由池管理 |

**配置项**

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `[Export] int maxCachedPerPrefab` | `64` | 单条池最多缓存多少空闲实例；`0` 表示不限制。超出部分会被真正释放 |

### 3.2 Get —— 取对象

```csharp
// ① 按木筏类型取（池里没有时才向 RaftManager 要预制体）
RaftBase raft = PoolManager.instance.Get(ERaftType.normalRaft, gridRoot, new Vector2(x, y));

// ② 按具体脚本类型取，省一次强制转换
NormalRaft one = PoolManager.instance.Get<NormalRaft>(RaftManager.instance.normalRaft, gridRoot, pos);

// ③ 特效 / 飘字之类，不关心具体类型
Node effect = PoolManager.instance.Get(effectPrefab, gridRoot, pos);
```

参数说明：

- `type` / `prefab`：要生成什么。传 `null` 会打印错误并返回 `null`。
- `parent`：挂到哪个节点下。传 `null` 时挂到**当前场景根节点**。
- `position`：2D **局部坐标**（内部就是 `node2D.Position = position`）。传 `null` 时归零。
  父节点不是场景根时，需自己把世界坐标换算成局部坐标：
  ```csharp
  Vector2 local = spawnRoot.ToLocal(worldPosition);
  PoolManager.instance.Get(ERaftType.normalRaft, spawnRoot, local);
  ```

`Get(ERaftType)` 的追加规则：

1. 该类型已经建好池 → 直接复用池里的实例；
2. 池里没有这种物体 → 调 `RaftManager.instance.GetRaftPrefab(type)` 要预制体，再新建；
3. 同一个预制体只建一条池：多个 `ERaftType` 指向同一预制体时**共用缓存**。

`Get<T>` 的额外保护：取出的节点不是 `T` 时，打印错误并**自动回收该节点**，返回 `null`。

### 3.3 Return —— 立即回收

```csharp
PoolManager.instance.Return(raft);
```

传入需要回收的物体。回收流程：

1. 不是池里出来的节点 → 打印警告并 `QueueFree()`（**直接用 `new` / 场景手摆的节点不要交给池回收**）；
2. 重复回收 → 打印警告并忽略（用元数据 `__pool_active` 拦截）；
3. 调 `IPoolable.OnDisable()`（此时还挂在原父节点下，可正常访问场景）；
4. 挂到 `PoolRecycleBin` 节点下、`Position` 归零、递归清零碰撞层 / 掩码（原值存进元数据，取出时原样还原）；
5. 池已满（`maxCachedPerPrefab`）→ 真正 `QueueFree()`。

**不要对池对象调用 `QueueFree()`**，那只是把对象真的删掉，池的计数要靠 `Return` 才对得上。

### 3.4 ReturnLater —— 延迟回收

```csharp
PoolManager.instance.ReturnLater(effect, 2f);
```

传入（物体，延迟时间）。适合子弹、特效这类"播完自动消失"的对象。

内部用 `SceneTreeTimer` + **借出代次（generation）**：如果计时期间对象已经被回收并再次借出，旧计时器会因代次不匹配而作废，不会误杀新一轮的对象。节点提前被释放也不会报错。

### 3.5 Prewarm —— 预热

```csharp
// 关卡加载 / Start 里调用，避免第一次生成时卡顿
PoolManager.instance.Prewarm(RaftManager.instance.normalRaft, 20);
PoolManager.instance.Prewarm(ERaftType.normalRaft, 20);   // 按类型，内部先向 RaftManager 要预制体
```

`count <= 0` 直接返回；预制体为空打印错误。

### 3.6 使用约定

1. **用完就 `Return`**，不要 `QueueFree`。
2. **同一个节点不要重复 `Return`**（有拦截，但说明逻辑写错了）。
3. 在物理回调（`body_entered` 之类）里回收，用 `ReturnLater(node, 0f)`，让换父节点的操作等到本帧物理结束再执行。
4. 空闲实例统一挂在 `PoolRecycleBin` 下：整棵子树不可见、`ProcessMode = Disabled`、碰撞层清零，所以不会继续跑逻辑，也没有渲染 / 物理开销。
5. 复用时的状态重置写在 `OnEnable()` 里（`Reparent` 不会重跑 `_Ready`）。
6. `GetCachedCount` / `GetActiveCount` 只用于调试观察；`Active` 只在 `Return` 时递减。

---

## 4. RaftManager 预制体登记表

场景单例，挂在 `main.tscn` 的 `Managers/RaftManager` 上。

| `[Export] PackedScene` | 供 `ERaftType` |
| --- | --- |
| `normalRaft` | `normalRaft` |
| `centerRaft` | `centerRaft` |
| `glueRaft` | `glueRaft` |
| `produceRaft` | `produceRaft` |
| `attactRaft` | `attackRaft` |

**唯一对外方法**

```csharp
PackedScene GetRaftPrefab(ERaftType type);
```

传入 `ERaftType`，返回对应预制体；未配置的字段返回 `null`。一般不需要直接调用——`PoolManager.Get(ERaftType, ...)` 内部会替你问。

**用法**

```csharp
PackedScene prefab = RaftManager.instance.GetRaftPrefab(ERaftType.normalRaft);
```

> 当前 `main.tscn` 里 `normalRaft / glueRaft / produceRaft / attactRaft` 都指向 `normal_raft.tscn`，**`centerRaft` 尚未配置**；
> 中心木筏是场景里直接摆放的玩家节点，不走池，所以暂时不影响运行。

---

## 5. RaftBase 木筏基类

### 5.1 公开字段 / 属性

| 成员 | 类型 | 说明 |
| --- | --- | --- |
| `raftSelf` | `RaftUnit`（`get; private set;`） | 本格的种类与四面材质，由 `InitRaftUnit` 创建 |
| `health` | `float`（`get; private set;`） | 生命值，用 `SetHealth` 修改 |
| `nowState` | `EStateType`（`[Export]`） | 当前状态，由 `ChangeCurrentState` 维护 |
| `fatherRaft` | `RaftBase` | 上游木筏（锚点）；null 表示游离 |
| `TargetPoint` | `CheckPoint` | 连接目标：父筏上被占用的检测点（吸附目的地） |
| `SourcePoint` | `CheckPoint` | 连接源：本筏上参与本次连接的检测点 |
| `isTouch` | `bool` | 是否已被检测点认领，`IdleState` 据此切到 `splice` |
| `moveSpeed` | `float`（默认 `600`） | 被拉向锚点的移动速度，中心筏设为 `300` |
| `LeftPoint` `RightPoint` `UpPoint` `DownPoint` | `CheckPoint`（`[Export]`） | 四面临界检测点 |

### 5.2 对外方法一览

| 签名 | 说明 |
| --- | --- |
| `protected void InitRaftUnit(ERaftType type, ESideType up, ESideType down, ESideType left, ESideType right)` | 创建 `raftSelf`。**参数顺序 up, down, left, right** |
| `void SetHealth(float value)` | 设置生命值 |
| `ESideType IsGlueSide(int i)` | 把 `Random.Shared.Next(2)` 之类的整数转成边材质：`0` → `normal`，其它 → `glue` |
| `bool IsAnchored { get; }` | 是否已属于玩家主链：`this is CenterRaft` 或 `fatherRaft` 有效 |
| `CheckPoint GetPoint(EDirection dir)` | 按方向取本筏对应的检测点，无对应返回 `null` |
| `static EDirection Opposite(EDirection dir)` | 取反方向 |
| `protected void ResetPointOccupancy()` | 清空四个检测点的占用状态 |
| `bool IsCellTaken(Vector2 cell, RaftBase ignoreA, RaftBase ignoreB, CheckPoint ignorePoint = null)` | 目标格是否已被占用（见 5.4） |
| `bool TryClaimConnection(CheckPoint point, RaftBase other)` | 连接判定，成功返回 `true` 并写入连接关系，见 5.5 |
| `void ChangeCurrentState(EStateType state)` | 切换状态，自动执行旧状态的 `OnExit` 与新状态的 `OnEnter` |
| `void GetPointCheck(CheckPoint point, RaftBase raft)` | 检测点触发入口，转发给当前状态（一般由 `CheckPoint` 调用） |

### 5.3 调用示例

```csharp
// 切换状态（idle / splice / follow）
raft.ChangeCurrentState(EStateType.follow);

// 设置血量
raft.SetHealth(100f);

// 查询某方向是否有胶水边
bool glue = raft.raftSelf.GetSide(EDirection.Right) == ESideType.glue;

// 取对应检测点并标记占用
CheckPoint point = raft.GetPoint(EDirection.Up);
point?.SetOccupied(true);

// 判断是否已挂接
if (raft.IsAnchored) { /* 属于主链 */ }
```

### 5.4 IsCellTaken —— 格子占用判定

```csharp
bool taken = raft.IsCellTaken(cellWorldPosition, ignoreRaftA, ignoreRaftB, ignorePoint);
```

`true` 表示该世界坐标已经被占用。**为什么不只查检测点：**

1. 检测点按 `124` 偏移布置，斜对角的两个槽位会落在同一个世界坐标上；
2. 随机生成的游离木筏可能停在目标格附近，被拉过来的木筏会叠在它身上。

因此在 `MinRaftSpacing = 118f`（格子间距 124，留 6px 容差）半径内，满足任一条件即视为占用：

- 有一个**被占用**的 `CheckPoint`（且不是 `ignorePoint`）；
- 有一个**可见**的 `RaftBase`（且不是 `ignoreA` / `ignoreB`）。

要做整棵树递归扫描，需要 `GetTree()` 可用。

### 5.5 TryClaimConnection —— 连接判定

```csharp
bool ok = raft.TryClaimConnection(point, otherRaft);
```

`point` 属于当前木筏（owner），`other` 是撞入的对方木筏。
**只有"一方已挂接、另一方游离"时才建立连接**：锚点固定不动，游离木筏被拉向锚点检测点，然后挂到锚点下面跟随。

逐条规则（任一不满足就返回 `false`）：

1. `point` / `other` 有效，且 `other != this`；
2. 两边 `raftSelf` 都已初始化；
3. `IsAnchored != other.IsAnchored`（两边都游离或都已挂接时不连接，避免两块静止木筏互相吸附、两条链互连成环）；
4. 游离方必须干净：`fatherRaft == null`、`isTouch == false`、`nowState == idle`（防止同一帧被两个锚点重复认领）；
5. 两端的检测点都存在且不是同一个；
6. `anchorSocket.IsOccupied == false` 且 `looseSocket.IsOccupied == false`（已接过的槽位不能再接第二格）；
7. `IsCellTaken(anchorSocket.GlobalPosition, this, other) == false`（目标格没有木筏停着、也没有被别的连接预定）；
8. **任意一边是胶水边**即可拼接（`anchor` 朝 `loose` 的那面，或 `loose` 朝 `anchor` 的那面）。

成功后的副作用：

```csharp
loose.isTouch   = true;
loose.fatherRaft  = anchor;
loose.TargetPoint = anchorSocket;
loose.SourcePoint = looseSocket;
anchorSocket.SetOccupied(true);
looseSocket.SetOccupied(true);
```

> 注意：`TryClaimConnection` **只建立连接意图，不切换状态**。
> 游离方在下一帧 `IdleState.LogicUpdate` 里检测到 `isTouch` 才会切到 `splice`。

### 5.6 生命周期与池的配合

`RaftBase.Awake()` 会注册三个状态（`idle` / `splice` / `follow`）并切到 `idle`。
`Update()` 转发 `currentState?.LogicUpdate()`，`FixedUpdate()` 转发 `currentState?.PhysicsUpdate(delta)`。

子类需要在 `Start()`（场景摆放实例）和 `OnEnable()`（池中复用实例）里都完成初始化——两者都可能被调用。

---

## 6. CenterRaft / NormalRaft

### 6.1 CenterRaft —— 中心木筏（玩家）

| 行为 | 说明 |
| --- | --- |
| `Start()` | `InitRaftUnit(centerRaft, glue, glue, glue, glue)`、`moveSpeed = 300f`、四面设为胶水边、清空占用、清空 `fatherRaft` / `TargetPoint` / `SourcePoint` |
| `FixedUpdate(delta)` | 调 `base.FixedUpdate` 后执行 `Move()` |
| `Move()` | 读 `PlayerInputHandle.instance.MoveVector`，按 `moveSpeed * delta` 平移 `GlobalPosition` |

- 它是整条链的锚点，**不走对象池**，直接摆在 `main.tscn` 里（节点名 `CenterRaft(Player)`）。
- 没有重写 `OnEnable` / `OnDisable`，因此不要把它塞回池里使用。
- 移动速度比木筏吸附速度（默认 600）慢，避免吸附过程永远追不上。

### 6.2 NormalRaft —— 普通木筏

| 行为 | 说明 |
| --- | --- |
| `Start()` | `_initialized` 为 false 时调 `InitializeRaft()`（仅首次） |
| `OnEnable()` | 每次从池里取出都调 `InitializeRaft()` |
| `OnDisable()` | 清空 `isTouch` / `fatherRaft` / `TargetPoint` / `SourcePoint`，并 `ResetPointOccupancy()` |
| `InitializeRaft()`（私有） | 四面各自 `IsGlueSide(Random.Shared.Next(2))` 随机材质、重置连接状态、切回 `idle`、逐面 `SetEdge(glue)`、清空占用、`SetHealth(100f)` |

> 池化实例在 `Instantiate` + `AddChild` 时会先跑一次 `Start`，取出时再跑一次 `OnEnable`，所以 `InitializeRaft` 会被执行两遍（后排覆盖）。
> 写新木筏时把初始化做成**可重复调用**的即可，不需要额外去重。

---

## 7. CheckPoint 拼接检测点

继承 `Area2D`，挂在木筏下，按方向偏移（本项目为 `±124`）。

### 7.1 字段

| 成员 | 类型 | 说明 |
| --- | --- | --- |
| `ownerRaft` | `RaftBase`（`[Export]`） | 所属木筏，**必须在 Inspector 里配置**（`main.tscn` / `normal_raft.tscn` 里是 `NodePath("../..")`） |
| `PointDir` | `EDirection`（`[Export]`） | 检测点相对所属木筏的方向 |
| `PointActive` | `bool` | 这条边是不是胶水边：胶水边主动检测，也允许别人贴上来 |
| `IsOccupied` | `bool` | 是否已被一次连接占用（占用后不能再接第二格） |

### 7.2 对外方法

| 签名 | 说明 |
| --- | --- |
| `void SetEdge(bool glue)` | 设置这条边是不是胶水边，并立即刷新监测 / 显示 / 碰撞 |
| `void SetOccupied(bool occupied)` | 设置是否被占用，并立即刷新监测 / 显示 / 碰撞 |

```csharp
// 胶水边主动检测，普通边只当槽位
point.SetEdge(type == ESideType.glue);

// 连接成功后锁住槽位
point.SetOccupied(true);
```

`ApplyState()` 的实际生效规则：**只有"胶水边且未被占用"** 的检测点参与检测。

- `PointActive` / `IsOccupied` **立即生效**，保证同一帧里后续的 `body_entered` 被忽略；
- `Monitoring` / `Monitorable` / `CollisionShape2D.Disabled` 用 `SetDeferred` 修改，避免在物理回调里直接改状态。

> 隐藏节点不会停止 `Area2D` 触发，所以失活必须同时关掉显隐、监测和碰撞形状。

### 7.3 触发链路

```
Area2D.BodyEntered
  → CheckPoint.OnBodyEntered(body)
      - 未激活 / 已占用 / ownerRaft 无效 → 直接返回
      - body as RaftBase ?? body.GetParent() as RaftBase → 找到对方木筏
  → ownerRaft.GetPointCheck(this, otherRaft)
  → currentState.GetPointCheck(point, otherRaft)
  → idle / follow 状态里都调 raft.TryClaimConnection(point, otherRaft)
```

`PointDir` 在场景里的取值：`PointLeft = 1`、`PointRight = 3`、`PointDown = 2`、`PointUP` 未写（默认 `0`，即 `Up`）。

---

## 8. 状态机 StateBase / Idle / Splice / Follow

### 8.1 StateBase 抽象契约

```csharp
public abstract class StateBase
{
    public abstract void OnEnter();                                  // 进入状态
    public abstract void LogicUpdate();                              // 每帧逻辑（RaftBase.Update）
    public abstract void PhysicsUpdate(double delta);                 // 每物理帧（RaftBase.FixedUpdate）
    public abstract void OnExit();                                   // 离开状态
    public abstract void GetPointCheck(CheckPoint point, RaftBase targetraft);   // 检测点触发
}
```

> `StateBase` 是**纯 C# 抽象类**，不是 `Node` / `Resource`，由 `RaftBase` 在 `Awake` 里 `new` 出来并持有。

### 8.2 三个具体状态

| 状态 | `GetPointCheck` | `LogicUpdate` / `PhysicsUpdate` |
| --- | --- | --- |
| `IdleState` | 调 `raft.TryClaimConnection(point, targetraft)` | `LogicUpdate`：若 `raft.isTouch` 为真 → `ChangeCurrentState(splice)` |
| `SpliceState` | **空实现**（拼接中的木筏不再受理新连接） | `PhysicsUpdate`：以 `moveSpeed` 向 `TargetPoint.GlobalPosition` 做 `MoveToward`；到达后 `Arrive()`，失败则 `Abort()` |
| `FollowState` | 调 `raft.TryClaimConnection(point, targetraft)`（与待机共用同一条规则） | 空实现（位置由父节点刚性带动） |

`SpliceState` 的内部行为：

- `OnEnter`：`canMove = true`，记录起点 `_startPosition`；
- `Arrive`：到达前再确认一次 `IsCellTaken`（飞行期间目标格可能被抢占），通过则 `Reparent(father, true)` 保留全局变换 → `isTouch = false` → `ChangeCurrentState(follow)`；
- `Abort`：还原两端检测点占用 → 退回 `_startPosition` → 清空 `fatherRaft` / `TargetPoint` / `SourcePoint` → 切回 `idle`；
- 目标点或父筏在飞行中失效时也会 `Abort`。

### 8.3 状态流转

```
         isTouch = true
  idle ─────────────────► splice
   ▲  ▲                     │
   │  └──── Abort ──────────┤
   └────────────────────────┘
                           │ Arrive
                           ▼
                        follow ──GetPointCheck──► TryClaimConnection（继续接新的游离木筏）
```

### 8.4 新增状态的步骤

1. 新建 `XxxState : StateBase`，实现 5 个抽象方法，构造函数接收 `RaftBase`；
2. 在 `EStateType` 里加枚举值；
3. 在 `RaftBase.Awake()` 的 `states.Add(...)` 里注册；
4. 需要切换时调 `raft.ChangeCurrentState(EStateType.xxx)`。

---

## 9. RaftSpawner 随机生成器

挂在 `Managers/RaftSpawner`。**没有对外可调用的公开方法**，完全靠 Inspector 参数驱动；生命周期为 `Start` 解析玩家 → `Update` 定时补充 + 回收。

### 9.1 参数

| `[Export]` | 默认 | 说明 |
| --- | --- | --- |
| `playerPath` | 空 | 玩家节点；留空则自动找 `CenterRaft`（先按名字 `CenterRaft(Player)`，再找第一个） |
| `minRadius` | `260` | 内半径，比这近不生成，避免贴脸 |
| `maxRadius` | `620` | 外半径，生成环带的外沿 |
| `minSeparation` | `150` | 两个木筏之间的最小间距（木筏约 128px） |
| `initialCount` | `6` | 开局先生成多少个（实际取 `Min(initialCount, maxCount)`） |
| `maxCount` | `12` | 场上最多同时存在多少个；已挂到玩家链上的不算 |
| `spawnInterval` | `0.6` | 补充间隔（秒）；`main.tscn` 里覆盖为 `3.0` |
| `spawnAttempts` | `12` | 每个木筏最多尝试几次选点 |
| `recycleFarRafts` | `true` | 玩家走远后把游离木筏还回池里 |
| `recycleRadius` | `900` | 超过这个距离就回收 |
| `raftType` | `normalRaft` | 要生成哪种木筏 |
| `prewarmCount` | `8` | 开局预热多少个实例 |
| `debugDraw` | `false` | 画出半径参考圈，方便调参数 |

### 9.2 行为要点

- 生成走 `PoolManager.Get(raftType, _spawnRoot, localPosition)`，和手动刷木筏同一条路径，**不需要配置预制体**。
- 生成物挂在**当前场景根节点**下（和场景里手摆的木筏同层级），不挂在玩家或 `Managers` 下。
- 环带采样用 `sqrt` 让面积均匀，角度均匀，再对玩家、场景木筏、链上木筏、拼接中木筏的目标格做间距检测。
- 回收只针对 `IsFromPool(raft) && !raft.IsAnchored && nowState == idle` 的木筏——场景手摆的、已挂链的、拼接中的都不动。
- `debugDraw` 时在 `_Draw` 里画 `minRadius` / `maxRadius` / `recycleRadius` 三个参考圈。
- 场景里没有 `PoolManager` 时会打印错误并 `SetProcess(false)` 停用自身。

---

## 10. CameraAutoZoom 相机自适应

挂在 `CenterRaft(Player)/Camera2D` 上，继承 `Camera2D`。**没有对外方法**，只改 `Zoom` 和 `Offset`，不动节点位置。

| `[Export]` | 默认 | 说明 |
| --- | --- | --- |
| `chainRootPath` | `".."` | 链条根节点（中心木筏），默认取父节点 |
| `raftSize` | `128` | 单块木筏可视尺寸（像素），用来把中心点扩成矩形 |
| `padding` | `80` | 画面四周留白（世界像素） |
| `minZoom` | `0.3` | 最小缩放 |
| `maxZoom` | `1` | 最大缩放 |
| `zoomOutSharpness` | `6` | 缩小平滑速度（缩小更急） |
| `zoomInSharpness` | `2` | 放大平滑速度 |
| `maxFocusOffset` | `260` | 取景中心最多偏离玩家多少世界像素；`0` 表示始终以玩家为中心 |
| `centerSharpness` | `4` | 取景偏移平滑速度 |

每帧流程：递归收集链上所有 `RaftBase` 的世界坐标（链是嵌套的，只查直接子节点会漏）→ 按 `raftSize` 扩张成包围盒 → 用"包围盒 + padding"反推刚好装下的 `zoom` 并夹到 `[minZoom, maxZoom]` → 取景中心取包围盒中心、但偏离玩家不超过 `maxFocusOffset` → 两者都做指数平滑（帧率无关）。

`_Ready` 里会把 `PositionSmoothingEnabled` 关掉，跟随由父节点刚性带动，避免多一层延迟。

---

## 11. PlayerInputHandle 输入入口

**所有键位绑定、输入轮询、输入事件都只在本脚本里处理**，其他脚本只调用这里的查询接口，不要直接用 `Input`。

### 11.1 装配要求

在「项目设置 → 全局 → 自动加载」中注册，名称必须是 `PlayerInputHandle`，运行时位于 `/root/PlayerInputHandle`：

```
PlayerInputHandle="*res://_Project/Scripts/Managers/PlayerInputHandle.cs"
```

`_EnterTree` 里会自动 `RegisterActions()`；若项目设置的 Input Map 里已有同名动作，保留原绑定并补齐缺失按键。

### 11.2 动作与键位

| 常量 | 动作名 | 默认按键 |
| --- | --- | --- |
| `ActionMoveLeft` | `move_left` | `A` / `←` |
| `ActionMoveRight` | `move_right` | `D` / `→` |
| `ActionMoveUp` | `move_up` | `W` / `↑` |
| `ActionMoveDown` | `move_down` | `S` / `↓` |
| `ActionConfirm` | `confirm` | `Space` / `Enter` |
| `ActionCancel` | `cancel` | `Escape` |

使用的都是 `PhysicalKeycode`，和键盘布局无关（换 AZERTY 也还是这几个位置）。

### 11.3 方向枚举的重要提醒

`PlayerInputHandle` 内部有**自己的嵌套枚举**：

```csharp
public enum EDirection { None = 0, Up, Down, Left, Right }   // PlayerInputHandle.EDirection
```

而全局还有一个 `EDirection`（`RaftBase.cs`）：`Up = 0, Left = 1, Down = 2, Right = 3`。

**两者数值顺序不同，不要混用：**

- `PlayerInputHandle` 的 `ToVector` / `ToActionName` / `TryConsumeDirection` / 事件 用**嵌套枚举**；
- `RaftBase.GetPoint` / `RaftUnit.GetSide` / `CheckPoint.PointDir` / `RaftBase.Opposite` 用**全局枚举**。

在 `PlayerInputHandle` 内部写代码时，嵌套枚举会遮蔽全局枚举，需要显式写 `PlayerInputHandle.EDirection.Left`。

### 11.4 事件

```csharp
public event Action<EDirection> DirectionPressed;   // 按下瞬间（长按不重复触发）
public event Action<EDirection> DirectionReleased;  // 松开瞬间

// 订阅
PlayerInputHandle.instance.DirectionPressed += OnDirectionPressed;
```

### 11.5 查询接口

| 成员 | 类型 | 说明 |
| --- | --- | --- |
| `MoveVector` | `Vector2` | 连续方向向量，长度已归一（斜向不会变快） |
| `IsAnyDirectionHeld` | `bool` | 当前是否有方向被按住 |
| `static IsDirectionHeld(EDirection)` | `bool` | 指定方向是否按住 |
| `static IsDirectionJustPressed(EDirection)` | `bool` | 指定方向是否本帧刚按下（不经缓冲队列） |
| `TryConsumeDirection(out EDirection)` | `bool` | 从缓冲队列取出一次方向输入，取完返回 `false` |
| `HasBufferedDirection` | `bool` | 缓冲队列是否非空 |
| `ClearBuffer()` | `void` | 清空缓冲队列 |
| `static IsConfirmJustPressed()` | `bool` | 确认键是否本帧按下 |
| `static IsCancelJustPressed()` | `bool` | 取消键是否本帧按下 |
| `static ToActionName(EDirection)` | `string` | 方向 → 动作名 |
| `static ToVector(EDirection)` | `Vector2` | 方向 → 单位向量（2D 里向上是 `-Y`） |

**输入缓冲**：同一帧内多次按键不会丢，按顺序存进队列（最多 4 条，同方向连续入队会去重），由使用方按自己的节奏消费。

**用法**

```csharp
// ① 每帧平滑移动（CenterRaft.Move 就是这么用的）
Vector2 dir = PlayerInputHandle.instance.MoveVector;
GlobalPosition += dir * moveSpeed * (float)GetPhysicsProcessDeltaTime();

// ② 格子步进：消费一次就动一格
if (PlayerInputHandle.instance.TryConsumeDirection(out var step))
{
    MoveOneCell(PlayerInputHandle.ToVector(step));
}

// ③ 轮询按住状态
if (PlayerInputHandle.IsDirectionHeld(PlayerInputHandle.EDirection.Left)) { ... }

// ④ 菜单键
if (PlayerInputHandle.IsConfirmJustPressed()) { Confirm(); }
```

---

## 12. 典型调用组合

```csharp
// —— 关卡开始：预热 + 开局刷一批 ——
PoolManager.instance.Prewarm(ERaftType.normalRaft, 20);

for (int i = 0; i < 6; i++)
{
    Vector2 local = spawnRoot.ToLocal(RandomPointAroundPlayer());
    PoolManager.instance.Get(ERaftType.normalRaft, spawnRoot, local);
}

// —— 生成一个一次性特效（位置是父节点局部坐标） ——
var effect = PoolManager.instance.Get<Node2D>(effectPrefab, gridRoot, localPos);
PoolManager.instance.ReturnLater(effect, 0.8f);

// —— 物理回调里回收（避免在回调中改树） ——
private void OnBodyExited(Node2D body)
{
    if (body is RaftBase raft && PoolManager.IsFromPool(raft))
    {
        PoolManager.instance.ReturnLater(raft, 0f);
    }
}

// —— 手动让一块木筏连到另一块上 ——
if (anchor.TryClaimConnection(anchor.GetPoint(EDirection.Right), loose))
{
    // 连接意图已建立，loose 会在下一帧自己切到 splice
}

// —— 判断并读取状态 ——
if (raft.IsAnchored && raft.nowState == EStateType.follow) { /* 已稳定挂在链上 */ }
```

---

## 13. 装配检查清单

- [ ] `project.godot` 的 `[autoload]` 里有 `PlayerInputHandle`，路径指向 `PlayerInputHandle.cs`。
- [ ] 场景里有 `Managers/RaftManager`，并给需要的字段赋上 `PackedScene`（**`centerRaft` 目前为空**）。
- [ ] 场景里有 `Managers/PoolManager`（`LifeCycle` 的 `Awake` 里注册 `instance`）。
- [ ] 木筏预制体根节点挂了 `RaftBase` 子类脚本，并配置了 `LeftPoint / RightPoint / UpPoint / DownPoint` 四个 `CheckPoint`。
- [ ] 每个 `CheckPoint` 都是 `Area2D` + `CollisionShape2D`，`ownerRaft` 指向木筏（`NodePath("../..")`），`PointDir` 与本侧方向一致。
- [ ] 玩家节点是 `CenterRaft`，节点名建议保持 `CenterRaft(Player)`（`RaftSpawner` / `CameraAutoZoom` 会按名字兜底查找）。
- [ ] `Camera2D` 挂在玩家下，并挂了 `CameraAutoZoom`（`chainRootPath` 默认 `".."` 已够用）。
- [ ] 走池的节点由 `PoolManager` 生成 / 回收，**不要**对它们调用 `QueueFree()`。

### 新增一种木筏类型的步骤

1. 新建 `public partial class GlueRaft : RaftBase`；
2. 在 `Start()` 与 `OnEnable()` 里调 `Initialize`：
   ```csharp
   InitRaftUnit(ERaftType.glueRaft, ESideType.glue, ESideType.glue, up, down);   // up, down, left, right
   UpPoint.SetEdge(true);  DownPoint.SetEdge(true);
   LeftPoint.SetEdge(left == ESideType.glue);  RightPoint.SetEdge(right == ESideType.glue);
   ResetPointOccupancy();
   SetHealth(100f);
   ChangeCurrentState(EStateType.idle);
   ```
3. 预制体根节点挂新脚本，配好四个 `CheckPoint`；
4. 在 `RaftManager` 对应字段里赋上该预制体；
5. 之后就能用 `PoolManager.instance.Get(ERaftType.glueRaft, parent, pos)` 生成。

---

## 14. 坑位清单

1. **`Get` 的 `position` 是相对父节点的局部坐标**，父节点不是场景根时要自己 `ToLocal` 换算。
2. **`Awake` 只执行一次，`Start` 不会因池复用重跑**，复用重置逻辑必须写在 `OnEnable`。
3. **`Return` 不是 `QueueFree`**；不是池里出来的节点交给 `Return` 会被直接销毁。
4. **重复 `Return` 会被拦截但说明逻辑有问题**，会在输出里留下警告。
5. **物理回调里不要直接改父节点**，用 `ReturnLater(node, 0f)`。
6. **两个 `EDirection` 枚举数值顺序不同**，跨模块传参时注意命名空间限定。
7. **`RaftManager.attactRaft` 拼写**是 `attact`（少个 c），`ERaftType.attackRaft` 才是正确拼写。
8. **`InitRaftUnit` 的参数顺序是 `up, down, left, right`**，虽然 `RaftUnit` 字段声明顺序是 `up, right, left, down`。
9. **`IsCellTaken` / `TryClaimConnection` 依赖 `GetTree()`**，不在场景树里的木筏上调用会拿到不完整的结果。
10. **`PointDir` 必须与检测点实际方位一致**，否则锚点算出的方向会错，木筏会被拉到错误的一侧。
11. **`CenterRaft` 没有实现 `OnEnable` / `OnDisable`**，不要把它放进对象池。
