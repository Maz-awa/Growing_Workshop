using Godot;
using System;

public partial class FollowState : StateBase
{
    //用于数据传输
    RaftBase raft;

    public FollowState(RaftBase raft)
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
        
    }

    public override void GetPointCheck(CheckPoint point,RaftBase targetraft)
    {
        // 与待机状态共用同一条连接规则，避免“已挂接木筏”用自己的旧逻辑重复挂接。
        raft.TryClaimConnection(point, targetraft);
    }



}
