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
    public CheckPoint TargetPoint;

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
    public void GetPointCheck(CheckPoint point,RaftBase raft)=> currentState.GetPointCheck(point,raft);


    

	
}
