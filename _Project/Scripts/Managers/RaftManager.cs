using Godot;
using System;
using System.Collections;

public partial class RaftManager : LifeCycle
{
    public static RaftManager instance;

    [Export]
    public PackedScene normalRaft;
    [Export]
    public PackedScene centerRaft;
    [Export]
    public PackedScene glueRaft;
    [Export]
    public PackedScene produceRaft;
    [Export]
    public PackedScene attactRaft;








    public override void Awake()
    {
        base.Awake();
        instance = this;

    }

    public PackedScene GetRaftPrefab(ERaftType type)
    {
        switch (type)
        {
            case ERaftType.centerRaft:
            return centerRaft;
            case ERaftType.normalRaft:
            return normalRaft;
            case ERaftType.glueRaft:
            return glueRaft;
            case ERaftType.produceRaft:
            return produceRaft;
            case ERaftType.attackRaft:
            return attactRaft;
        }

        GD.PushError($"[RaftManager] 未配置 {type} 对应的预制体");
        return null;
    }





}
