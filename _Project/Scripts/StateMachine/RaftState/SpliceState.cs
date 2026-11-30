using Godot;

/// <summary>
/// 拼接状态：把被认领的游离木筏拉向锚点检测点，到达后重新挂到锚点下面跟随。
/// </summary>
public partial class SpliceState : StateBase
{
    RaftBase raft;

    bool canMove = false;

    public SpliceState(RaftBase raft)
    {
        this.raft = raft;
    }

    public override void OnEnter()
    {
        canMove = true;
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

        // 保留全局变换，避免换父节点后位置跳变
        raft.Reparent(father, true);
        raft.isTouch = false;
        raft.ChangeCurrentState(EStateType.follow);
    }

    private void Abort()
    {
        raft.isTouch = false;

        // 连接没有完成，把占用的检测点还原
        if (GodotObject.IsInstanceValid(raft.SourcePoint))
        {
            raft.SourcePoint.SetOccupied(false);
        }

        if (GodotObject.IsInstanceValid(raft.TargetPoint))
        {
            raft.TargetPoint.SetOccupied(false);
        }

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
