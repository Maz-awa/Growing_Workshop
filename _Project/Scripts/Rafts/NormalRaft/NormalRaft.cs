using Godot;
using System;

public partial class NormalRaft : RaftBase
{
    private bool _initialized;

    // 场景中直接摆放的木筏走 Start；对象池里的实例由 OnEnable 在每次借出时重新初始化。
    public override void Start()
    {
        if (!_initialized)
        {
            InitializeRaft();
        }
    }

    public override void OnEnable()
    {
        InitializeRaft();
    }

    public override void OnDisable()
    {
        isTouch = false;
        fatherRaft = null;
        TargetPoint = null;
        SourcePoint = null;
        ResetPointOccupancy();
    }

    //__________内部方法_________________

    /// <summary>
    /// 完整重置一格木筏：边属性、检测点、生命值和连接状态。
    /// 每次生成 / 复用都必须走这里，避免残留上一次的随机边和隐藏检测点。
    /// </summary>
    private void InitializeRaft()
    {
        ESideType up = IsGlueSide(Random.Shared.Next(2));
        ESideType down = IsGlueSide(Random.Shared.Next(2));
        ESideType left = IsGlueSide(Random.Shared.Next(2));
        ESideType right = IsGlueSide(Random.Shared.Next(2));

        InitRaftUnit(ERaftType.normalRaft, up, down, left, right);

        isTouch = false;
        fatherRaft = null;
        TargetPoint = null;
        SourcePoint = null;

        if (nowState != EStateType.idle)
        {
            ChangeCurrentState(EStateType.idle);
        }

        ConfigureCheckPoint(UpPoint, up);
        ConfigureCheckPoint(DownPoint, down);
        ConfigureCheckPoint(LeftPoint, left);
        ConfigureCheckPoint(RightPoint, right);
        ResetPointOccupancy();

        SetHealth(100f);
        _initialized = true;
    }

    private static void ConfigureCheckPoint(CheckPoint point, ESideType type)
    {
        if (point == null)
        {
            GD.PushError("[NormalRaft] 检查点未配置");
            return;
        }

        // 非胶水边不主动检测，但仍然可以作为连接槽位被别人贴上来。
        point.SetEdge(type == ESideType.glue);
    }
}
