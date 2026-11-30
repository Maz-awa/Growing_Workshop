using Godot;
using System;

public partial class CenterRaft : RaftBase
{
    [Export] public new float moveSpeed = 300f;

    public override void Start()
    {
        //中心格子，四面都有胶水
        InitRaftUnit(ERaftType.centerRaft, ESideType.glue, ESideType.glue, ESideType.glue, ESideType.glue);
    }

    public override void FixedUpdate(double delta)
    {
        Move();
    }

	void Move()
	{
		PlayerInputHandle input = PlayerInputHandle.instance;
        if (input == null)
        {
            return;
        }

        Vector2 dir = input.MoveVector;
        if (dir == Vector2.Zero)
        {
            return;
        }

        float delta = (float)GetPhysicsProcessDeltaTime();
        Position += dir * moveSpeed * delta;
	}
}
