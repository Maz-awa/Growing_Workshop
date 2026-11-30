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
        // 连接规则统一放在 RaftBase 里：已挂接的一方当锚点，游离的一方被拉过去。
        raft.TryClaimConnection(point, targetraft);
    }

}
