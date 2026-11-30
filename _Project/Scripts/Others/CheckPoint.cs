using Godot;

/// <summary>
/// 木筏边缘的拼接检测点。
/// 检测点只负责检测，真正的连接判断与状态切换交给木筏状态机。
/// 失活时必须同时关闭显隐、监测和碰撞形状，光隐藏节点不会停止 Area2D 触发。
/// </summary>
public partial class CheckPoint : Area2D
{
	[Export]
	public RaftBase ownerRaft;

	/// <summary>检测点所在的方向（相对所属木筏）</summary>
	[Export]
	public EDirection PointDir;

	/// <summary>这条边是不是胶水边：胶水边会主动检测，也允许别人从这一侧贴上来</summary>
	public bool PointActive = true;

	/// <summary>这个检测点是否已经被一次连接占用（占用的槽位不能再接第二格）</summary>
	public bool IsOccupied;

	public override void _Ready()
	{
		BodyEntered += OnBodyEntered;
		ApplyState();
	}

	/// <summary>设置这条边是不是胶水边</summary>
	public void SetEdge(bool glue)
	{
		PointActive = glue;
		ApplyState();
	}

	/// <summary>设置这个检测点是否已被连接占用</summary>
	public void SetOccupied(bool occupied)
	{
		IsOccupied = occupied;
		ApplyState();
	}

	private void ApplyState()
	{
		// 只有“胶水边且未被占用”的检测点需要参与检测。
		// PointActive / IsOccupied 立即生效，保证同一帧里后续的 body_entered 被忽略；
		// 监测状态和碰撞形状用 deferred 修改，避免在物理回调里直接改状态。
		bool detect = PointActive && !IsOccupied;

		Visible = detect;
		SetDeferred(Area2D.PropertyName.Monitoring, detect);
		SetDeferred(Area2D.PropertyName.Monitorable, detect);

		CollisionShape2D shape = FindShape(this);
		if (shape != null)
		{
			shape.SetDeferred(CollisionShape2D.PropertyName.Disabled, !detect);
		}
	}

	private static CollisionShape2D FindShape(Node node)
	{
		if (node is CollisionShape2D shape)
		{
			return shape;
		}

		foreach (Node child in node.GetChildren())
		{
			CollisionShape2D found = FindShape(child);
			if (found != null)
			{
				return found;
			}
		}

		return null;
	}

	private void OnBodyEntered(Node2D body)
	{
		if (!PointActive || IsOccupied || body == null)
		{
			return;
		}

		if (ownerRaft == null || !GodotObject.IsInstanceValid(ownerRaft))
		{
			GD.PushError($"[CheckPoint] {GetPath()} 没有配置有效的 ownerRaft");
			return;
		}

		// 木筏本体可能是碰撞节点本身，也可能挂在它的父节点上。
		RaftBase raft = body as RaftBase ?? body.GetParent() as RaftBase;
		if (raft == null || raft == ownerRaft || !GodotObject.IsInstanceValid(raft))
		{
			return;
		}

		ownerRaft.GetPointCheck(this, raft);
	}
}
