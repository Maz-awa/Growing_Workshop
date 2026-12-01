using Godot;
using System.Collections.Generic;

/// <summary>
/// 相机自动缩放：让整条木筏链始终留在画面里。
/// 挂在 CenterRaft(Player) 下面的 Camera2D 上。
///
/// 做法：
/// 1. 每帧收集链上所有木筏（CenterRaft 本身 + 拼接到链上的子木筏）的世界包围盒；
/// 2. 用“包围盒 + 留白”反推刚好能装下的 zoom；
/// 3. zoom 和取景偏移都做指数平滑，缩小时快一点、放大时慢一点，避免画面突然拉扯；
/// 4. 取景中心优先取包围盒中心（这样链偏在一侧时不会浪费半屏），
///    但偏离玩家超过 maxFocusOffset 就拉回来，免得链很长时玩家被挤到边缘；
///    通过 Camera2D.Offset 实现（Offset 是世界单位，不受 zoom 影响）。
///
/// 注意：这里只改 Zoom 和 Offset，不动节点的位置，所以相机继续挂在玩家下面也没问题。
/// </summary>
public partial class CameraAutoZoom : Camera2D
{
    //__________________________配置______________________________________

    [ExportGroup("取景")]

    /// <summary>链条根节点（中心木筏）。默认取父节点，也就是 Camera2D 挂在谁下面就跟谁。</summary>
    [Export] public NodePath chainRootPath = new("..");

    /// <summary>单块木筏的可视尺寸（像素），用来把中心点扩成矩形。</summary>
    [Export] public float raftSize = 128f;

    /// <summary>画面四周留白（世界像素）。</summary>
    [Export] public float padding = 80f;

    [ExportGroup("缩放")]

    /// <summary>最小缩放，链再长也不会缩得比这个更小。</summary>
    [Export] public float minZoom = 0.3f;

    /// <summary>最大缩放，链很短时不会把画面放得更大。</summary>
    [Export] public float maxZoom = 1f;

    /// <summary>缩小的平滑速度（越大越快）。</summary>
    [Export] public float zoomOutSharpness = 6f;

    /// <summary>放大的平滑速度。</summary>
    [Export] public float zoomInSharpness = 2f;

    [ExportGroup("构图")]

    /// <summary>
    /// 取景中心最多偏离玩家多少（世界像素）。
    /// 0 表示始终以玩家为中心；数值越大越偏向整条链的中心。
    /// 默认 260：链很长时既能看全，玩家也不会被挤到屏幕边缘。
    /// </summary>
    [Export] public float maxFocusOffset = 260f;

    /// <summary>取景偏移的平滑速度（画面横向平移快慢）。</summary>
    [Export] public float centerSharpness = 4f;

    //__________________________状态______________________________________

    private Node2D _chainRoot;
    private readonly List<Vector2> _raftPositions = new();
    private Vector2 _offset;
    private bool _initialized;

    //__________________________生命周期__________________________________

    public override void _Ready()
    {
        // 跟随由父节点（玩家）刚性带动，这里不要再开内置平滑，否则会多出一层跟随延迟。
        PositionSmoothingEnabled = false;
        ResolveChainRoot();
    }

    public override void _Process(double delta)
    {
        if (!IsInstanceValid(_chainRoot))
        {
            ResolveChainRoot();

            if (_chainRoot == null)
            {
                return;
            }
        }

        if (!TryGetChainBounds(out Vector2 min, out Vector2 max))
        {
            return;
        }

        Vector2 viewport = GetViewportRect().Size;

        if (viewport.X < 1f || viewport.Y < 1f)
        {
            return;
        }

        // 取景中心：包围盒中心，但最多偏离玩家 maxFocusOffset。
        Vector2 focus = ComputeFocus(min, max);

        // 离中心最远的那一侧决定需要多少视野，这样无论中心在哪都能保证链全部可见。
        float halfWidth = Mathf.Max(focus.X - min.X, max.X - focus.X) + padding;
        float halfHeight = Mathf.Max(focus.Y - min.Y, max.Y - focus.Y) + padding;

        float fit = Mathf.Min(viewport.X / (halfWidth * 2f), viewport.Y / (halfHeight * 2f));
        float targetZoom = Mathf.Clamp(fit, minZoom, maxZoom);

        if (!_initialized)
        {
            // 开局直接对齐，别从默认 zoom 滑过去。
            _initialized = true;
            Zoom = Vector2.One * targetZoom;
            _offset = focus - GlobalPosition;
            Offset = _offset;
            return;
        }

        float dt = (float)GetProcessDeltaTime();

        // 缩小比放大更急：链长出去要尽快全部看见，缩回来则可以慢一些。
        float zoomSharpness = targetZoom < Zoom.X ? zoomOutSharpness : zoomInSharpness;
        Zoom = Zoom.Lerp(Vector2.One * targetZoom, Ease(zoomSharpness, dt));

        // 只平滑“取景偏移”，不平滑绝对坐标：相机挂在玩家下面，
        // 跟随本身是刚性的，玩家移动时不该额外滞后一截。
        _offset = _offset.Lerp(focus - GlobalPosition, Ease(centerSharpness, dt));
        Offset = _offset;
    }

    //__________________________内部实现__________________________________

    /// <summary>
    /// 取景中心：先取包围盒中心，偏离玩家超过 maxFocusOffset 时沿连线拉回来。
    /// 直接用包围盒中心取景，链很长且只朝一侧生长时，玩家会被挤到屏幕边缘。
    /// </summary>
    private Vector2 ComputeFocus(Vector2 min, Vector2 max)
    {
        Vector2 boundsCenter = (min + max) * 0.5f;
        Vector2 player = GlobalPosition;
        float maxOffset = Mathf.Max(0f, maxFocusOffset);

        if (maxOffset <= 0f)
        {
            return player;
        }

        Vector2 delta = boundsCenter - player;

        return delta.LengthSquared() > maxOffset * maxOffset
            ? player + delta.Normalized() * maxOffset
            : boundsCenter;
    }

    /// <summary>收集链上所有木筏，返回按 raftSize 扩张后的世界包围盒。</summary>
    private bool TryGetChainBounds(out Vector2 min, out Vector2 max)
    {
        min = Vector2.Zero;
        max = Vector2.Zero;

        _raftPositions.Clear();
        CollectRafts(_chainRoot, _raftPositions);

        if (_raftPositions.Count == 0)
        {
            return false;
        }

        Vector2 first = _raftPositions[0];
        min = first;
        max = first;

        for (int i = 1; i < _raftPositions.Count; i++)
        {
            Vector2 position = _raftPositions[i];
            min = new Vector2(Mathf.Min(min.X, position.X), Mathf.Min(min.Y, position.Y));
            max = new Vector2(Mathf.Max(max.X, position.X), Mathf.Max(max.Y, position.Y));
        }

        float half = Mathf.Max(0f, raftSize) * 0.5f;
        min -= new Vector2(half, half);
        max += new Vector2(half, half);
        return true;
    }

    /// <summary>
    /// 递归收集 RaftBase。拼接时子木筏被 Reparent 到父筏下面，所以链是嵌套的；
    /// 只查直接子节点会漏掉后面的木筏。
    /// </summary>
    private void CollectRafts(Node node, List<Vector2> positions)
    {
        if (node is RaftBase raft && IsInstanceValid(raft))
        {
            positions.Add(raft.GlobalPosition);
        }

        foreach (Node child in node.GetChildren())
        {
            CollectRafts(child, positions);
        }
    }

    private void ResolveChainRoot()
    {
        _chainRoot = null;

        if (chainRootPath != null && !chainRootPath.IsEmpty)
        {
            _chainRoot = GetNodeOrNull<Node2D>(chainRootPath);
        }

        if (_chainRoot == null)
        {
            _chainRoot = GetParent() as Node2D;
        }

        if (_chainRoot == null && IsInsideTree())
        {
            _chainRoot = GetTree().Root.FindChild("CenterRaft(Player)", true, false) as Node2D;
        }

        if (_chainRoot == null)
        {
            GD.PushWarning("[CameraAutoZoom] 找不到链条根节点，自动缩放已跳过");
        }
    }

    /// <summary>帧率无关的指数平滑权重。</summary>
    private static float Ease(float sharpness, float dt)
    {
        return sharpness <= 0f ? 1f : 1f - Mathf.Exp(-sharpness * dt);
    }
}
