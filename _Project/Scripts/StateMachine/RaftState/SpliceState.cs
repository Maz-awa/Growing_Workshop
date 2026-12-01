using Godot;

/// <summary>
/// 拼接状态：把被认领的游离木筏拉向锚点检测点，到达后重新挂到锚点下面跟随。
/// </summary>
public partial class SpliceState : StateBase
{
    RaftBase raft;

    bool canMove = false;

    /// <summary>认领时的起点，连接失败就退回去，免得停在别人身上</summary>
    Vector2 _startPosition;

    public SpliceState(RaftBase raft)
    {
        this.raft = raft;
    }

    public override void OnEnter()
    {
        canMove = true;
        _startPosition = raft.GlobalPosition;
    }

    public override void OnExit()
    {
        canMove = false;
    }

    public override void PhysicsUpdate(double delta)
    {
        if (!canMove)
        {
            return;
        }

        if (!GodotObject.IsInstanceValid(raft.TargetPoint) || !GodotObject.IsInstanceValid(raft.fatherRaft))
        {
            Abort();
            return;
        }

        float speed = Mathf.Max(1f, raft.moveSpeed);
        float step = speed * (float)delta;

        Vector2 target = raft.TargetPoint.GlobalPosition;
        Vector2 next = raft.GlobalPosition.MoveToward(target, step);
        raft.GlobalPosition = next;

        // MoveToward 在距离小于步长时会精确返回目标点
        if (next == target)
        {
            Arrive();
        }
    }

    public override void LogicUpdate()
    {
    }

    private void Arrive()
    {
        RaftBase father = raft.fatherRaft;

        // 飞行期间目标格可能被别的连接抢占，到达时再确认一次，避免两块木筏叠在同一格。
        if (raft.IsCellTaken(raft.GlobalPosition, raft, father, raft.TargetPoint))
        {
            Abort();
            return;
        }

        // 保留全局变换，避免换父节点后位置跳变
        raft.Reparent(father, true);
        raft.isTouch = false;
        raft.ChangeCurrentState(EStateType.follow);
    }

    private void Abort()
    {
        raft.isTouch = false;

        // 连接没有完成，把占用的检测点还原，并退回认领前的位置
        if (GodotObject.IsInstanceValid(raft.SourcePoint))
        {
            raft.SourcePoint.SetOccupied(false);
        }

        if (GodotObject.IsInstanceValid(raft.TargetPoint))
        {
            raft.TargetPoint.SetOccupied(false);
        }

        raft.GlobalPosition = _startPosition;
        raft.fatherRaft = null;
        raft.TargetPoint = null;
        raft.SourcePoint = null;
        raft.ChangeCurrentState(EStateType.idle);
    }

    public override void GetPointCheck(CheckPoint point, RaftBase targetraft)
    {
        // 拼接中的木筏不再受理新的连接。
    }
}
