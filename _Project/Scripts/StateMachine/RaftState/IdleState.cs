using Godot;
using System;

public partial class IdleState : StateBase
{
    //用于数据传输
    RaftBase raft;

    public IdleState(RaftBase raft)
    {
        this.raft = raft;
    }


    public override void OnEnter()
    {
        
        
    }

    public override void OnExit()
    {
        
    }

    public override void PhysicsUpdate(double delta)
    {
        
    }

    public override void LogicUpdate()
    {
        //如果碰到了触发点，就进入拼接状态
        if (raft.isTouch)
        {
            raft.ChangeCurrentState(EStateType.splice);
            
        }
    }

    public override void GetPointCheck(CheckPoint point,RaftBase targetraft)
    {
        
        GD.Print(111);

        raft.isTouch = true;
        //设置上游木筏
        raft.fatherRaft = targetraft;

        switch (point.PointDir)
        {
            case EDirection.Up:
                raft.TargetPoint =targetraft.DownPoint;
                break;
            case EDirection.Down:
                raft.TargetPoint =targetraft.UpPoint;
                break;
            case EDirection.Left:
                raft.TargetPoint =targetraft.RightPoint;
                break;
            case EDirection.Right:
                raft.TargetPoint =targetraft.LeftPoint;
                break;
        }
    
    }

}
