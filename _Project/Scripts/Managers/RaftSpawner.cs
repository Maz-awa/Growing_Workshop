using Godot;
using System;

/// <summary>
/// 木筏随机生成器（走对象池）。
/// 在玩家周围 [minRadius, maxRadius] 的环带里随机选点，避开玩家、场景里已摆放的木筏
/// 以及已经挂到玩家链上的木筏，再通过 PoolManager 取出实例。
/// 玩家走远后，把还是“游离状态”的木筏还回池里。
///
/// 挂法：放在 Managers 节点下即可，不需要配置预制体——
/// 取哪个预制体由 PoolManager 按 ERaftType 向 RaftManager 要，和手动刷木筏走同一条路径。
/// </summary>
public partial class RaftSpawner : LifeCycle
{
    //__________________________配置______________________________________

    [ExportGroup("跟随目标")]

    /// <summary>玩家节点；留空则自动在场景里找 CenterRaft。</summary>
    [Export] public NodePath playerPath = new();

    [ExportGroup("生成范围")]

    /// <summary>内半径：比这个近不生成，避免贴脸。</summary>
    [Export] public float minRadius = 260f;

    /// <summary>外半径：生成环带的外沿。</summary>
    [Export] public float maxRadius = 620f;

    /// <summary>两个木筏之间的最小间距（木筏约 128px）。</summary>
    [Export] public float minSeparation = 150f;

    [ExportGroup("数量与节奏")]

    /// <summary>开局先生成多少个。</summary>
    [Export] public int initialCount = 6;

    /// <summary>场上最多同时存在多少个；已经挂到玩家链上的不算，会自动补新的。</summary>
    [Export] public int maxCount = 12;

    /// <summary>补充间隔（秒）。</summary>
    [Export] public float spawnInterval = 0.6f;

    /// <summary>每个木筏最多尝试几次选点。</summary>
    [Export] public int spawnAttempts = 12;

    [ExportGroup("回收")]

    /// <summary>玩家走远后把木筏还回对象池（已经挂到玩家链上的不回收）。</summary>
    [Export] public bool recycleFarRafts = true;

    /// <summary>超过这个距离就回收。</summary>
    [Export] public float recycleRadius = 900f;

    [ExportGroup("其它")]

    /// <summary>要生成哪种木筏；目前 RaftManager 里几个类型都指向同一个预制体。</summary>
    [Export] public ERaftType raftType = ERaftType.normalRaft;

    /// <summary>开局预热多少个实例，避免第一次生成时卡一下。</summary>
    [Export] public int prewarmCount = 8;

    /// <summary>画出半径参考圈，方便调参数。</summary>
    [Export] public bool debugDraw = false;

    //__________________________状态______________________________________

    private CenterRaft _player;
    private bool _initialized;
    private Node2D _spawnRoot;
    private float _spawnTimer;

    //__________________________生命周期__________________________________

    public override void Start()
    {
        ResolvePlayer();
        _spawnRoot = ResolveSpawnRoot();

        if (_player == null)
        {
            return;
        }

        if (PoolManager.instance == null)
        {
            GD.PushError("[RaftSpawner] 场景里没有 PoolManager，生成器已停用");
            SetProcess(false);
        }
    }

    public override void Update()
    {
        if (PoolManager.instance == null)
        {
            return;
        }

        if (!IsInstanceValid(_player))
        {
            ResolvePlayer();

            if (_player == null)
            {
                return;
            }
        }

        // 开局这批要等到第一帧再刷：场景还在 _Ready 传播时，
        // 往场景根节点 AddChild / Reparent 会报 “Parent node is busy setting up children”。
        if (!_initialized)
        {
            _initialized = true;
            SpawnInitial();
        }

        if (debugDraw)
        {
            QueueRedraw();
        }

        _spawnTimer -= (float)GetProcessDeltaTime();

        if (_spawnTimer > 0f)
        {
            return;
        }

        _spawnTimer = Mathf.Max(0.05f, spawnInterval);

        if (CountActive() < maxCount)
        {
            SpawnOne();
        }

        if (recycleFarRafts)
        {
            RecycleFarRafts();
        }
    }

    //__________________________生成______________________________________

    /// <summary>预热 + 开局生成一批。</summary>
    private void SpawnInitial()
    {
        if (prewarmCount > 0)
        {
            PoolManager.instance.Prewarm(raftType, prewarmCount);
        }

        int count = Mathf.Min(initialCount, maxCount);

        for (int i = 0; i < count; i++)
        {
            SpawnOne();
        }

        // 开局这批已经刷完，从下一个间隔开始补充。
        _spawnTimer = Mathf.Max(0.05f, spawnInterval);
        QueueRedraw();
    }

    /// <summary>生成物挂在当前场景根节点下，和场景里手摆的木筏同一层级。</summary>
    private Node2D ResolveSpawnRoot()
    {
        // 为什么不挂在玩家或 Managers 下面：前者会跟着玩家一起动（甚至被 Reparent 带走），
        // 后者会被 Managers 的变换影响。
        Node2D root = GetTree().CurrentScene as Node2D;

        if (root == null)
        {
            GD.PushWarning("[RaftSpawner] 当前场景根不是 Node2D，木筏将挂在本节点下");
            return this;
        }

        return root;
    }

    /// <summary>在环带里找一个空位并生成一个木筏；找不到空位或取不到实例时返回 null。</summary>
    private RaftBase SpawnOne()
    {
        if (!TryFindSpawnPosition(out Vector2 globalPosition))
        {
            return null;
        }

        // PoolManager 设置的是“相对父节点”的位置，先换算到场景根节点的局部坐标。
        Vector2 localPosition = _spawnRoot.ToLocal(globalPosition);

        RaftBase raft = PoolManager.instance.Get(raftType, _spawnRoot, localPosition);

        if (raft == null)
        {
            GD.PushWarning($"[RaftSpawner] 取不到 {raftType} 的实例，检查 RaftManager 是否配置了预制体");
        }

        return raft;
    }

    /// <summary>
    /// 环带内随机取点：
    /// 半径用 sqrt 采样，保证面积均匀（直接对半径取均匀分布会把木筏挤在内圈）；
    /// 角度均匀分布；最后对已有木筏做间距检测，最多试 spawnAttempts 次。
    /// </summary>
    private bool TryFindSpawnPosition(out Vector2 position)
    {
        Vector2 center = _player.GlobalPosition;

        float minSq = Mathf.Max(0f, minRadius * minRadius);
        float maxSq = Mathf.Max(minSq, maxRadius * maxRadius);

        for (int i = 0; i < spawnAttempts; i++)
        {
            float angle = (float)Random.Shared.NextDouble() * Mathf.Tau;
            float radius = Mathf.Sqrt(Mathf.Lerp(minSq, maxSq, (float)Random.Shared.NextDouble()));

            Vector2 candidate = center + new Vector2(Mathf.Cos(angle), Mathf.Sin(angle)) * radius;

            if (IsPositionFree(candidate))
            {
                position = candidate;
                return true;
            }
        }

        position = Vector2.Zero;
        return false;
    }

    /// <summary>候选点是否离玩家和所有已有木筏都足够远。</summary>
    private bool IsPositionFree(Vector2 position)
    {
        float minSq = minSeparation * minSeparation;

        if (position.DistanceSquaredTo(_player.GlobalPosition) < minSq)
        {
            return false;
        }

        // 场景里直接摆放的木筏 + 本生成器刷出来的木筏（都是场景根的直接子节点）
        foreach (Node child in _spawnRoot.GetChildren())
        {
            if (child is RaftBase raft && IsInstanceValid(raft))
            {
                if (position.DistanceSquaredTo(raft.GlobalPosition) < minSq)
                {
                    return false;
                }

                // 正在被拉过去的木筏还没到位，把它的目标格也当成占用，
                // 否则生成物会和随后吸附过来的木筏叠在一起。
                if (raft.nowState == EStateType.splice && IsInstanceValid(raft.TargetPoint) &&
                    position.DistanceSquaredTo(raft.TargetPoint.GlobalPosition) < minSq)
                {
                    return false;
                }
            }
        }

        // 已经挂到玩家链上的木筏（链可能嵌套好几层，递归查）
        return !IsChainBlocking(_player, position, minSq);
    }

    private static bool IsChainBlocking(Node node, Vector2 position, float minSq)
    {
        foreach (Node child in node.GetChildren())
        {
            if (child is RaftBase raft && IsInstanceValid(raft) &&
                position.DistanceSquaredTo(raft.GlobalPosition) < minSq)
            {
                return true;
            }

            if (IsChainBlocking(child, position, minSq))
            {
                return true;
            }
        }

        return false;
    }

    //__________________________回收______________________________________

    /// <summary>
    /// 玩家走远后回收。注意：
    /// 1. 只回收池里出来的实例（IsFromPool），场景里手摆的木筏不动；
    /// 2. 已经挂进玩家链的（IsAnchored）或正在拼接的（非 idle）不回收，否则会把链拆坏。
    /// </summary>
    private void RecycleFarRafts()
    {
        Vector2 center = _player.GlobalPosition;
        float limitSq = recycleRadius * recycleRadius;

        foreach (Node child in _spawnRoot.GetChildren())
        {
            if (child is not RaftBase raft || !IsInstanceValid(raft))
            {
                continue;
            }

            if (!PoolManager.IsFromPool(raft) || raft.IsAnchored || raft.nowState != EStateType.idle)
            {
                continue;
            }

            if (raft.GlobalPosition.DistanceSquaredTo(center) > limitSq)
            {
                PoolManager.instance.Return(raft);
            }
        }
    }

    /// <summary>当前场上由生成器刷出来的木筏数量。</summary>
    private int CountActive()
    {
        int count = 0;

        foreach (Node child in _spawnRoot.GetChildren())
        {
            if (child is RaftBase raft && IsInstanceValid(raft) && PoolManager.IsFromPool(raft))
            {
                count++;
            }
        }

        return count;
    }

    //__________________________工具______________________________________

    private void ResolvePlayer()
    {
        _player = null;

        if (playerPath != null && !playerPath.IsEmpty)
        {
            _player = GetNodeOrNull<CenterRaft>(playerPath);
        }

        if (_player == null && IsInsideTree())
        {
            _player = GetTree().Root.FindChild("CenterRaft(Player)", true, false) as CenterRaft;
        }

        if (_player == null && IsInsideTree())
        {
            _player = FindFirst<CenterRaft>(GetTree().Root);
        }

        if (_player == null)
        {
            GD.PushWarning("[RaftSpawner] 找不到玩家 CenterRaft，本次不生成");
        }
    }

    private static T FindFirst<T>(Node node) where T : Node
    {
        if (node is T found)
        {
            return found;
        }

        foreach (Node child in node.GetChildren())
        {
            T result = FindFirst<T>(child);

            if (result != null)
            {
                return result;
            }
        }

        return null;
    }

    //__________________________调试绘制__________________________________

    public override void _Draw()
    {
        if (!debugDraw || !IsInstanceValid(_player))
        {
            return;
        }

        Vector2 center = ToLocal(_player.GlobalPosition);

        DrawArc(center, minRadius, 0f, Mathf.Tau, 64, new Color(0.2f, 0.9f, 0.4f, 0.9f), 2f);
        DrawArc(center, maxRadius, 0f, Mathf.Tau, 96, new Color(0.9f, 0.6f, 0.2f, 0.9f), 2f);

        if (recycleFarRafts)
        {
            DrawArc(center, recycleRadius, 0f, Mathf.Tau, 128, new Color(0.9f, 0.2f, 0.2f, 0.6f), 1f);
        }
    }
}
