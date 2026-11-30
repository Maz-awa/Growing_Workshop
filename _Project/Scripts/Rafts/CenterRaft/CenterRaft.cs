using Godot;

public partial class CenterRaft : RaftBase
{
    public override void Start()
    {
        //中心格子，四面都有胶水
        InitRaftUnit(ERaftType.centerRaft, ESideType.glue, ESideType.glue, ESideType.glue, ESideType.glue);

        // 玩家推进速度，比拼接吸附慢，避免吸附过程永远追不上。
        moveSpeed = 300f;

        // 中心筏是整条链的锚点，四面都是胶水边，占用状态全部清空。
        SetAllPointsGlue(true);
        ResetPointOccupancy();
        isTouch = false;
        fatherRaft = null;
        TargetPoint = null;
        SourcePoint = null;
    }

    public override void FixedUpdate(double delta)
    {
        base.FixedUpdate(delta);
        Move();
    }

    private void Move()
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
        GlobalPosition += dir * moveSpeed * delta;
    }

    private void SetAllPointsGlue(bool glue)
    {
        UpPoint?.SetEdge(glue);
        DownPoint?.SetEdge(glue);
        LeftPoint?.SetEdge(glue);
        RightPoint?.SetEdge(glue);
    }
}
