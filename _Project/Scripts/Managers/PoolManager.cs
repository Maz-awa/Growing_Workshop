using Godot;
using System;
using System.Collections.Generic;

/// <summary>
/// 对象池回调。
/// 想让节点在“取出 / 回收”时做自己的初始化与清理，就让它的脚本实现这个接口
/// （例如 RaftBase : IPoolable）。不实现也可以，PoolManager 已经处理好了显隐、暂停和碰撞。
/// </summary>
public interface IPoolable
{
    /// <summary>从池里取出、重新挂回场景之后调用（适合重置状态、重新随机格子）</summary>
    void OnEnable();

    /// <summary>被回收进池之前调用，此时它还挂在原来的父节点下（适合解绑、清空引用）</summary>
    void OnDisable();
}

/// <summary>
/// 通用对象池。
/// 用法：
/// <code>
/// // 按木筏类型取（池里没有时才向 RaftManager 要预制体）
/// RaftBase raft = PoolManager.instance.Get(ERaftType.normalRaft, gridRoot, pos);
///
/// // 按预制体取（特效、飘字之类）
/// var effect = PoolManager.instance.Get&lt;Node2D&gt;(effectPrefab, gridRoot, pos);
///
/// PoolManager.instance.Return(raft);                                  // 手动回收
/// PoolManager.instance.ReturnLater(effect, 0.5f);                     // 延迟回收
/// PoolManager.instance.Prewarm(RaftManager.instance.normalRaft, 20);  // 关卡开始时预热
/// </code>
/// 约定：
/// 1. 同一个 PackedScene 共用一条池，取出 / 回收都按预制体区分。
/// 2. 空闲实例统一挂在 PoolManager 的 PoolRecycleBin 节点下：整棵子树不可见、
///    不处理、碰撞层清零，所以不会继续跑逻辑，也不会有渲染和物理开销。
/// 3. 用完请 Return，不要 QueueFree；池满时池内部才会真正释放实例。
/// 4. 同一个节点重复 Return 会被拦截，避免计数错乱。
/// 5. 取出时调用 OnEnable，回收时调用 OnDisable（见 IPoolable）。
/// </summary>
public partial class PoolManager : LifeCycle
{
    //__________________________单例______________________________________

    public static PoolManager instance;

    //__________________________配置______________________________________

    /// <summary>每条池最多缓存多少个空闲实例，0 表示不限制。超出部分会被真正释放</summary>
    [Export]
    public int maxCachedPerPrefab = 64;

    //__________________________元数据键__________________________________

    /// <summary>这个节点属于哪个预制体的池</summary>
    private const string MetaPrefab = "__pool_prefab";

    /// <summary>当前是否借出中（用于拦截重复回收）</summary>
    private const string MetaActive = "__pool_active";

    /// <summary>回收前的碰撞层 / 掩码，取出时原样还原</summary>
    private const string MetaLayer = "__pool_layer";
    private const string MetaMask = "__pool_mask";

    /// <summary>借出代次：每次取出递增，用来作废旧一轮的延迟回收</summary>
    private const string MetaGeneration = "__pool_generation";

    //__________________________内部数据__________________________________

    /// <summary>一条池：一个预制体对应一条</summary>
    private sealed class PoolBucket
    {
        public PackedScene Prefab;

        /// <summary>空闲实例，后进先出，常用实例会一直留在缓存里</summary>
        public readonly Stack<Node> Idle = new();

        /// <summary>实例化过的总个数，用来观察池是否在反复扩容</summary>
        public int Created;

        /// <summary>当前借出个数（调试参考）</summary>
        public int Active;
    }

    private readonly Dictionary<PackedScene, PoolBucket> _buckets = new();

    /// <summary>木筏类型 → 池。只在第一次取某类型时向 RaftManager 要预制体</summary>
    private readonly Dictionary<ERaftType, PoolBucket> _raftBuckets = new();

    /// <summary>所有空闲实例的父节点：整体隐藏 + 停止处理</summary>
    private Node2D _recycleRoot;

    //__________________________生命周期__________________________________

    public override void Awake()
    {
        base.Awake();

        if (instance != null && instance != this && GodotObject.IsInstanceValid(instance))
        {
            GD.PushError("[PoolManager] 场景中存在多个 PoolManager，已移除重复实例");
            QueueFree();
            return;
        }

        instance = this;
    }

    public override void _ExitTree()
    {
        base._ExitTree();

        if (instance == this)
        {
            instance = null;
        }

        _buckets.Clear();
        _raftBuckets.Clear();
        _recycleRoot = null;
    }

    //__________________________对外接口：预热____________________________

    /// <summary>
    /// 提前实例化一批放进池里，避免游戏中第一次生成时卡顿。
    /// 一般放在关卡加载（Start）里调用。
    /// </summary>
    public void Prewarm(PackedScene prefab, int count)
    {
        if (prefab == null)
        {
            GD.PushError("[PoolManager] Prewarm 的预制体是空的");
            return;
        }

        if (count <= 0)
        {
            return;
        }

        EnsureRecycleRoot();
        PoolBucket bucket = GetOrCreateBucket(prefab);

        for (int i = 0; i < count; i++)
        {
            bucket.Idle.Push(CreateInstance(prefab, bucket));
        }
    }

    /// <summary>按木筏类型预热：内部会先向 RaftManager 要预制体</summary>
    public void Prewarm(ERaftType type, int count)
    {
        PackedScene prefab = ResolveRaftPrefab(type);

        if (prefab == null)
        {
            return;
        }

        Prewarm(prefab, count);
    }

    //__________________________对外接口：按下标取出______________________

    /// <summary>
    /// 按木筏类型取出一个 RaftBase：
    /// 池里已经有这种类型的实例就直接复用；
    /// 池里没有对应的物体时，才向 RaftManager.GetRaftPrefab(type) 要预制体并新实例化。
    /// </summary>
    public RaftBase Get(ERaftType type, Node parent = null, Vector2? position = null)
    {
        // 1. 这个类型的池已经建好：直接复用池里的实例
        if (_raftBuckets.TryGetValue(type, out PoolBucket bucket) && bucket.Prefab != null)
        {
            return Get<RaftBase>(bucket.Prefab, parent, position);
        }

        // 2. 池里没有对应物体：问 RaftManager 要这种类型的预制体
        PackedScene prefab = ResolveRaftPrefab(type);

        if (prefab == null)
        {
            return null;
        }

        // 同一个预制体只建一条池：两个类型指向同一预制体时会共用缓存
        bucket = GetOrCreateBucket(prefab);
        _raftBuckets[type] = bucket;

        return Get<RaftBase>(prefab, parent, position);
    }

    //__________________________对外接口：按预制体取出____________________

    /// <summary>
    /// 从池里取出一个实例并挂到 parent 下；池里没有空闲的就新实例化一个。
    /// </summary>
    /// <param name="prefab">要生成的预制体</param>
    /// <param name="parent">挂到哪个节点下，传 null 时挂到当前场景根节点</param>
    /// <param name="position">2D 本地坐标，传 null 时归零</param>
    public Node Get(PackedScene prefab, Node parent = null, Vector2? position = null)
    {
        if (prefab == null)
        {
            GD.PushError("[PoolManager] Get 的预制体是空的");
            return null;
        }

        EnsureRecycleRoot();
        PoolBucket bucket = GetOrCreateBucket(prefab);

        Node node = TakeIdle(bucket) ?? CreateInstance(prefab, bucket);

        Activate(node, bucket, parent, position);
        return node;
    }

    /// <summary>泛型版本，省一次强制转换：Get&lt;NormalRaft&gt;(...)</summary>
    public T Get<T>(PackedScene prefab, Node parent = null, Vector2? position = null) where T : Node
    {
        Node node = Get(prefab, parent, position);

        if (node is T typed)
        {
            return typed;
        }

        if (node != null)
        {
            GD.PushError($"[PoolManager] 预制体 {prefab.ResourcePath} 的根节点不是 {typeof(T).Name}，已自动回收");
            Return(node);
        }

        return null;
    }

    //__________________________对外接口：回收____________________________

    /// <summary>
    /// 把一个不再使用的实例还回池里：会从场景上摘下来，但不会销毁。
    /// 回收前会调用 OnDisable。
    /// 注意：如果是在物理回调（body_entered 之类）里回收，建议用 ReturnLater(node, 0f)，
    /// 让换父节点的操作等到本帧物理结束再做。
    /// </summary>
    public void Return(Node node)
    {
        if (node == null || !GodotObject.IsInstanceValid(node))
        {
            return;
        }

        // 不是池里出来的：不做池管理
        if (!node.HasMeta(MetaPrefab))
        {
            GD.PushWarning($"[PoolManager] 节点 {node.Name} 不是从池里取出的，直接销毁");
            node.QueueFree();
            return;
        }

        // 已经还过一次了
        if (!node.GetMeta(MetaActive).AsBool())
        {
            GD.PushWarning($"[PoolManager] 节点 {node.Name} 已经回收过了，本次忽略");
            return;
        }

        PackedScene prefab = node.GetMeta(MetaPrefab).As<PackedScene>();

        if (prefab == null || !_buckets.TryGetValue(prefab, out PoolBucket bucket))
        {
            GD.PushWarning($"[PoolManager] 找不到 {node.Name} 对应的池，直接销毁");
            node.QueueFree();
            return;
        }

        node.SetMeta(MetaActive, false);

        // 通知对象自己：我要下场了。此时还挂在原父节点下，可以正常访问场景
        if (node is IPoolable poolable)
        {
            poolable.OnDisable();
        }

        // 挂回回收站，显隐与暂停由回收站统一负责
        AttachTo(node, _recycleRoot);

        if (node is Node2D node2D)
        {
            node2D.Position = Vector2.Zero;
        }

        // 隐藏不等于没有碰撞，必须单独关掉
        SetCollisionEnabled(node, false);

        bucket.Active = Mathf.Max(0, bucket.Active - 1);

        // 池满了就真的释放，避免缓存无限膨胀
        if (maxCachedPerPrefab > 0 && bucket.Idle.Count >= maxCachedPerPrefab)
        {
            bucket.Created--;
            node.QueueFree();
            return;
        }

        bucket.Idle.Push(node);
    }

    /// <summary>
    /// 延迟回收：适合子弹、特效这类“播完就自动消失”的对象。
    /// 内部用 SceneTreeTimer，节点提前被释放也不会报错。
    /// </summary>
    public void ReturnLater(Node node, float delaySeconds)
    {
        if (node == null || !GodotObject.IsInstanceValid(node))
        {
            return;
        }

        SceneTreeTimer timer = GetTree().CreateTimer(Mathf.Max(0f, delaySeconds));
        ulong generation = GetMetaGeneration(node);

        timer.Timeout += () =>
        {
            if (!GodotObject.IsInstanceValid(node))
            {
                return;
            }

            // 计时期间对象可能已经回收并再次借出，此时旧计时器不能回收新一轮的对象。
            if (GetMetaGeneration(node) != generation)
            {
                return;
            }

            if (node.GetMeta(MetaActive).AsBool())
            {
                Return(node);
            }
        };
    }

    //__________________________对外接口：查询（调试用）__________________

    /// <summary>当前池里有多少个空闲实例</summary>
    public int GetCachedCount(PackedScene prefab)
    {
        return prefab != null && _buckets.TryGetValue(prefab, out PoolBucket bucket)
            ? bucket.Idle.Count
            : 0;
    }

    /// <summary>某类型木筏当前池里有多少个空闲实例</summary>
    public int GetCachedCount(ERaftType type)
    {
        return _raftBuckets.TryGetValue(type, out PoolBucket bucket) && bucket.Prefab != null
            ? GetCachedCount(bucket.Prefab)
            : 0;
    }

    /// <summary>当前借出多少个实例（只统计通过 Return 归还的数量，调试参考）</summary>
    public int GetActiveCount(PackedScene prefab)
    {
        return prefab != null && _buckets.TryGetValue(prefab, out PoolBucket bucket)
            ? bucket.Active
            : 0;
    }

    /// <summary>这个节点是不是对象池管理的</summary>
    public static bool IsFromPool(Node node)
    {
        return node != null && GodotObject.IsInstanceValid(node) && node.HasMeta(MetaPrefab);
    }

    private static ulong GetMetaGeneration(Node node)
    {
        return node.HasMeta(MetaGeneration) ? node.GetMeta(MetaGeneration).AsUInt64() : 0UL;
    }

    //__________________________内部方法__________________________________

    /// <summary>取一个还活着的空闲实例（可能已被外部 QueueFree，直接丢掉），没有就返回 null</summary>
    private static Node TakeIdle(PoolBucket bucket)
    {
        while (bucket.Idle.Count > 0)
        {
            Node candidate = bucket.Idle.Pop();

            if (GodotObject.IsInstanceValid(candidate))
            {
                return candidate;
            }

            bucket.Created--;
        }

        return null;
    }

    /// <summary>把实例挂进场景、摆位置、恢复碰撞，然后通知它 OnEnable</summary>
    private void Activate(Node node, PoolBucket bucket, Node parent, Vector2? position)
    {
        // Reparent 不会重新触发 _EnterTree/_Ready，所以 Awake/Start 不会重复执行
        Node targetParent = parent ?? GetTree()?.CurrentScene ?? this;
        AttachTo(node, targetParent);

        if (node is Node2D node2D)
        {
            node2D.Position = position ?? Vector2.Zero;
        }

        // 还原碰撞
        SetCollisionEnabled(node, true);

        bucket.Active++;
        node.SetMeta(MetaGeneration, GetMetaGeneration(node) + 1UL);
        node.SetMeta(MetaActive, true);

        // 通知对象自己：我上场了
        if (node is IPoolable poolable)
        {
            poolable.OnEnable();
        }
    }

    /// <summary>按类型向 RaftManager 要预制体（池里没东西时才用得到）</summary>
    private static PackedScene ResolveRaftPrefab(ERaftType type)
    {
        if (RaftManager.instance == null)
        {
            GD.PushError($"[PoolManager] 场景里没有 RaftManager，取不到 {type} 的预制体");
            return null;
        }

        PackedScene prefab = RaftManager.instance.GetRaftPrefab(type);

        if (prefab == null)
        {
            GD.PushError($"[PoolManager] RaftManager 上没有配置 {type} 对应的预制体");
        }

        return prefab;
    }

    /// <summary>懒创建回收站：第一次用到池时才建，不依赖场景里的节点顺序</summary>
    private void EnsureRecycleRoot()
    {
        if (_recycleRoot != null && GodotObject.IsInstanceValid(_recycleRoot))
        {
            return;
        }

        _recycleRoot = new Node2D
        {
            Name = "PoolRecycleBin",

            // 整棵子树不可见：隐藏会顺着 CanvasItem 往下继承
            Visible = false,

            // 整棵子树不处理：空闲对象不会继续跑 _Process/_PhysicsProcess
            ProcessMode = ProcessModeEnum.Disabled
        };

        AddChild(_recycleRoot);
    }

    private PoolBucket GetOrCreateBucket(PackedScene prefab)
    {
        if (_buckets.TryGetValue(prefab, out PoolBucket bucket))
        {
            return bucket;
        }

        bucket = new PoolBucket { Prefab = prefab };
        _buckets.Add(prefab, bucket);
        return bucket;
    }

    /// <summary>实例化一个新对象，直接放进回收站待命</summary>
    private Node CreateInstance(PackedScene prefab, PoolBucket bucket)
    {
        Node node = prefab.Instantiate();

        node.SetMeta(MetaPrefab, prefab);
        node.SetMeta(MetaActive, false);

        _recycleRoot.AddChild(node);
        SetCollisionEnabled(node, false);

        bucket.Created++;
        return node;
    }

    /// <summary>
    /// 换父节点：在树上用 Reparent（不会重跑 _EnterTree/_Ready），
    /// 不在树上就直接 AddChild。
    /// </summary>
    private static void AttachTo(Node node, Node parent)
    {
        if (parent == null || node.GetParent() == parent)
        {
            return;
        }

        if (node.IsInsideTree())
        {
            node.Reparent(parent, false);
        }
        else
        {
            parent.AddChild(node);
        }
    }

    /// <summary>
    /// 递归开关子树里所有碰撞体的碰撞层 / 掩码。
    /// 回收时把原值存进元数据，取出时原样还原，不会破坏 Inspector 里的配置。
    /// </summary>
    private static void SetCollisionEnabled(Node root, bool enabled)
    {
        if (root is CollisionObject2D body)
        {
            if (enabled)
            {
                if (body.HasMeta(MetaLayer))
                {
                    body.CollisionLayer = body.GetMeta(MetaLayer).AsUInt32();
                    body.CollisionMask = body.GetMeta(MetaMask).AsUInt32();
                    body.RemoveMeta(MetaLayer);
                    body.RemoveMeta(MetaMask);
                }
            }
            else if (!body.HasMeta(MetaLayer))
            {
                body.SetMeta(MetaLayer, body.CollisionLayer);
                body.SetMeta(MetaMask, body.CollisionMask);
                body.CollisionLayer = 0;
                body.CollisionMask = 0;
            }
        }

        foreach (Node child in root.GetChildren())
        {
            SetCollisionEnabled(child, enabled);
        }
    }
}
