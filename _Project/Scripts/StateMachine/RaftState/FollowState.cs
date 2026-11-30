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
        targetraft.isTouch = true;
        //设置上游木筏
        targetraft.fatherRaft = raft;
        targetraft.TargetPoint =point;
    }



}
