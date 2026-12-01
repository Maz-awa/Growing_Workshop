using Godot;
using System;
using System.Collections.Generic;
using System.Net.Http;

/// <summary>
/// 边缘胶水情况
/// </summary>
public enum ESideType
{
    /// <summary>
    /// 普通
    /// </summary>
    normal,
    /// <summary>
    /// 胶水
    /// </summary>
    glue
}

/// <summary>
/// 木筏种类
/// </summary>
public enum ERaftType
{
    /// <summary>
    /// 中心木筏
    /// </summary>
    centerRaft,
    /// <summary>
    /// 普通木筏
    /// </summary>
    normalRaft,
    /// <summary>
    /// 胶水木筏
    /// </summary>
    glueRaft,
    /// <summary>
    /// 生产木筏
    /// </summary>
    produceRaft,
    /// <summary>
    /// 武器木筏
    /// </summary>
    attackRaft,

}
/// <summary>
/// 方向枚举
/// </summary>
public enum EDirection
{
    Up,
    Left,
    Down,
    Right
}

public enum EStateType
{
    /// <summary>
    /// 待机状态
    /// </summary>
    idle,
    /// <summary>
    /// 拼接状态
    /// </summary>
    splice,
    /// <summary>
    /// 跟随状态
    /// </summary>
    follow
}



//木筏单元
public class RaftUnit
{
    //木筏种类
    public ERaftType thisRaftType;

    //四面胶水情况
    public ESideType upSide,rightSide,leftSide,downSide;

    //初始化
    public RaftUnit(ERaftType type,ESideType up,ESideType down,ESideType left,ESideType right)
    {
        thisRaftType = type;
        upSide = up;
        downSide = down;
        leftSide = left;
        rightSide = right;

    }

    public ESideType GetSide(EDirection dir)
    {
        switch (dir)
        {
            case EDirection.Up:
                return upSide;
            case EDirection.Left:
                return leftSide;
            case EDirection.Down:
                return downSide;
            case EDirection.Right:
                return rightSide;
        }
        return ESideType.normal;
    }

    
}


public partial class RaftBase : LifeCycle,IPoolable
{

    //__________________________私有/保护变量________________________________
	

    //状态机
    protected StateBase currentState;//当前状态
    //字典存储状态
    protected Dictionary<EStateType,StateBase> states = new Dictionary<EStateType, StateBase>();


    //__________________________公开变量_____________________________________
    public RaftUnit raftSelf{get;private set;}

    public float health{get;private set;}//生命值

    [Export]
    public EStateType nowState;

    public RaftBase fatherRaft{get;set;}//上游木筏
    public CheckPoint TargetPoint;//连接目标：父筏上被占用的检测点（吸附目的位置）
    public CheckPoint SourcePoint;//连接源：本筏上参与本次连接的检测点

    //检测点碰到木筏后，会将其拉入自己的位置，然后将目标木筏的父节点改为自己，这样就能跟随移动
    public bool isTouch = false;//判断是否碰到监测点

    public float moveSpeed = 600f;

    
	[Export]
	public CheckPoint LeftPoint,RightPoint,UpPoint,DownPoint;



    //__________________________生命周期_____________________________________

    public override void Awake()
    {
        //注册状态
        states.Add(EStateType.idle,new IdleState(this));
        states.Add(EStateType.splice,new SpliceState(this));
        states.Add(EStateType.follow,new FollowState(this));
        //初始化状态为待机
        ChangeCurrentState(EStateType.idle);
    }

    public override void Update()=> currentState?.LogicUpdate();

    public override void FixedUpdate(double delta)=> currentState?.PhysicsUpdate(delta);




    //__________________________内部方法_____________________________________

    




    //__________________________外部调用_____________________________________

    /// <summary>
    /// 设置木筏属性方法
    /// </summary>
    protected void InitRaftUnit(ERaftType type,ESideType up,ESideType down,ESideType left,ESideType right)
    {
        raftSelf = new RaftUnit(type,up,down,left,right);
    }

    //设置生命值
    public void SetHealth(float value) => health = value;
    
    /// <summary>
    /// 设置是否为胶水边，如果i==0则为普通边
    /// </summary>
    /// <param name="i">传入数字i</param>
    /// <returns>返回边的类型</returns>
    public ESideType IsGlueSide(int i)
    {
        if (i == 0)
        {
            return ESideType.normal;
        }
        else
        {
            return ESideType.glue;
        }

    }

    /// <summary>
    /// 是否已经属于玩家主链：中心木筏本身，或已经挂接到主链上的木筏。
    /// 吸附规则是“已挂接的一方当锚点，游离的一方被拉过去”，
    /// 这样两个方向的检测点同时触发时会得到同一个结果，不会互相拉扯。
    /// </summary>
    public bool IsAnchored =>
        this is CenterRaft || (fatherRaft != null && GodotObject.IsInstanceValid(fatherRaft));

    /// <summary>按方向取本筏对应的检测点</summary>
    public CheckPoint GetPoint(EDirection dir)
    {
        switch (dir)
        {
            case EDirection.Up:
                return UpPoint;
            case EDirection.Down:
                return DownPoint;
            case EDirection.Left:
                return LeftPoint;
            case EDirection.Right:
                return RightPoint;
            default:
                return null;
        }
    }

    public static EDirection Opposite(EDirection dir)
    {
        switch (dir)
        {
            case EDirection.Up:
                return EDirection.Down;
            case EDirection.Down:
                return EDirection.Up;
            case EDirection.Left:
                return EDirection.Right;
            case EDirection.Right:
                return EDirection.Left;
            default:
                return dir;
        }
    }

    /// <summary>清空四个检测点的占用状态（回收或重新初始化时调用）</summary>
    protected void ResetPointOccupancy()
    {
        UpPoint?.SetOccupied(false);
        DownPoint?.SetOccupied(false);
        LeftPoint?.SetOccupied(false);
        RightPoint?.SetOccupied(false);
    }

    /// <summary>
    /// 两块木筏中心允许的最小间距：格子间距是 124，留 6px 容差，
    /// 小于这个距离说明已经明显叠在一起（而不是正常的相邻格）。
    /// </summary>
    private const float MinRaftSpacing = 118f;

    /// <summary>
    /// 目标格是否已经被占用。
    /// 只判断“检测点是否被占用”不够：
    /// 1. 检测点按 124 偏移布置，斜对角的两个槽位会落在同一个世界坐标上；
    /// 2. 随机生成的游离木筏可能停在目标格附近，被拉过来的木筏会叠在它身上。
    /// 所以这里按世界坐标再检查一次：附近已有木筏，或附近已有被预定的槽位，都算占用。
    /// </summary>
    public bool IsCellTaken(Vector2 cell, RaftBase ignoreA, RaftBase ignoreB, CheckPoint ignorePoint = null)
    {
        SceneTree tree = GetTree();
        if (tree == null)
        {
            return false;
        }

        return ScanCell(tree.Root, cell, ignoreA, ignoreB, ignorePoint);
    }

    private static bool ScanCell(Node node, Vector2 cell, RaftBase ignoreA, RaftBase ignoreB, CheckPoint ignorePoint)
    {
        float minSq = MinRaftSpacing * MinRaftSpacing;

        if (node is CheckPoint point && point != ignorePoint && point.IsOccupied &&
            point.GlobalPosition.DistanceSquaredTo(cell) < minSq)
        {
            return true;
        }

        if (node is RaftBase raft && raft != ignoreA && raft != ignoreB &&
            GodotObject.IsInstanceValid(raft) && raft.IsVisibleInTree() &&
            raft.GlobalPosition.DistanceSquaredTo(cell) < minSq)
        {
            return true;
        }

        foreach (Node child in node.GetChildren())
        {
            if (ScanCell(child, cell, ignoreA, ignoreB, ignorePoint))
            {
                return true;
            }
        }

        return false;
    }

    /// <summary>
    /// 检测点触发后的连接判定。
    /// point 属于当前木筏（owner），other 是撞入的对方木筏。
    /// 只有“一方已挂接、另一方游离”时才建立连接；锚点固定不动，
    /// 游离木筏被拉向锚点对应的检测点，并挂到锚点下面跟随移动。
    /// </summary>
    public bool TryClaimConnection(CheckPoint point, RaftBase other)
    {
        if (point == null || !GodotObject.IsInstanceValid(point))
        {
            return false;
        }

        if (other == null || other == this || !GodotObject.IsInstanceValid(other))
        {
            return false;
        }

        if (raftSelf == null || other.raftSelf == null)
        {
            return false;
        }

        // 两边都是游离状态或都已挂接时不连接：避免两个静止木筏互相吸附、两条链互连成环。
        if (IsAnchored == other.IsAnchored)
        {
            return false;
        }

        RaftBase loose = IsAnchored ? other : this;
        RaftBase anchor = IsAnchored ? this : other;

        // 游离木筏必须处于干净的待机状态，避免同一帧被两个锚点重复认领。
        if (loose.fatherRaft != null || loose.isTouch || loose.nowState != EStateType.idle)
        {
            return false;
        }

        // 方向：从锚点指向游离木筏。point 可能属于锚点，也可能属于游离木筏。
        EDirection dirToLoose = IsAnchored ? point.PointDir : Opposite(point.PointDir);
        EDirection dirToAnchor = Opposite(dirToLoose);

        CheckPoint anchorSocket = anchor.GetPoint(dirToLoose);
        CheckPoint looseSocket = loose.GetPoint(dirToAnchor);

        if (anchorSocket == null || looseSocket == null || anchorSocket == looseSocket)
        {
            return false;
        }

        // 已经被占用（接过别的木筏）的检测点不能再连第二格。
        if (anchorSocket.IsOccupied || looseSocket.IsOccupied)
        {
            return false;
        }

        // 目标格已经有木筏停着（或正被别的连接预定）时不再吸附，避免叠在同一格。
        if (IsCellTaken(anchorSocket.GlobalPosition, this, other))
        {
            return false;
        }

        // 任意一边是胶水边即可拼接：胶水把两边粘住。
        if (anchor.raftSelf.GetSide(dirToLoose) != ESideType.glue &&
            loose.raftSelf.GetSide(dirToAnchor) != ESideType.glue)
        {
            return false;
        }

        loose.isTouch = true;
        loose.fatherRaft = anchor;
        loose.TargetPoint = anchorSocket;
        loose.SourcePoint = looseSocket;

        // 先占住两端的检测点，防止同一帧被其他木筏再次触发。
        anchorSocket.SetOccupied(true);
        looseSocket.SetOccupied(true);

        return true;
    }


    /// <summary>
    /// 设置状态
    /// </summary>
    /// <param name="state">需要设置的状态</param>
    public void ChangeCurrentState(EStateType state)
    {
        if (currentState != null)
        {
            currentState.OnExit();
        }

        currentState = states[state];
        currentState.OnEnter();

        nowState = state;

        //GD.Print("已切换到" + state + "状态");

    }

    //监测点触发则调用这个方法
    public void GetPointCheck(CheckPoint point,RaftBase raft)=> currentState?.GetPointCheck(point,raft);


    

	
}
