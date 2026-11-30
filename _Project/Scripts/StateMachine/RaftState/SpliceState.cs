using Godot;
using System;

public partial class SpliceState : StateBase
{
    RaftBase raft;

    bool canMove = false;
    Vector2 _target;

    public SpliceState(RaftBase raft)
    {
        this.raft = raft;
    }

    public override void OnEnter()
    {
        //进入状态时设置bool触发函数，然后在physicsupdate里调用移动
        canMove = true;
        
    }

    public override void OnExit()
    {
        canMove = false;
    }

    public override void PhysicsUpdate(double delta)
    {
        if (canMove)
        {
            SpliceRaft(delta);
        }
        
    }

    public override void LogicUpdate()
    {
        
    }


    //拼接木筏移动方法
    void SpliceRaft(double delta)
    {
        float step = raft.moveSpeed * (float)delta;

        _target = raft.TargetPoint.GlobalPosition;

        Vector2 next = raft.GlobalPosition.MoveToward(_target,step);

        bool arrived = next == _target;

        raft.GlobalPosition = next;
        //如果到达，则切换父节点，使之跟随
        if (arrived)
        {
            _target = default;
            ChangeRaftParent();

            //切换状态
            raft.ChangeCurrentState(EStateType.follow);
        }


    }

    //切花父节点方法
    void ChangeRaftParent()
    {
        raft.Reparent(raft.fatherRaft);
        raft.TargetPoint.ProcessMode = Node.ProcessModeEnum.Disabled;
    }

    public override void GetPointCheck(CheckPoint point,RaftBase targetraft)
    {
        
    }

}
