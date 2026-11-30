using Godot;
using System;

public partial class NormalRaft : RaftBase
{

    public override void OnEnable()
    {
		//初始化格子，边缘胶水随机
		InitRaftUnit(ERaftType.normalRaft,SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Up),SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Down),SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Left),SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Right));
		//设置生命值
		SetHealth(100f);
    }


	public override void Start()
	{
		//初始化格子，边缘胶水随机
		InitRaftUnit(ERaftType.normalRaft,SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Up),SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Down),SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Left),SetCheckPoint(IsGlueSide(Random.Shared.Next(2)),EDirection.Right));
		//设置生命值
		SetHealth(100f);

	}


	//恢复初始化
    public override void OnDisable()
    {
		UpPoint.PointActive = true;
		DownPoint.PointActive = true;
		LeftPoint.PointActive = true;
		RightPoint.PointActive = true;
    }

	//__________内部方法_________________

	//设置检测点
	ESideType SetCheckPoint(ESideType type,EDirection dir)
	{
		//如果不是胶水边，则将检查点失活
		if (type != ESideType.glue)
		{
			switch (dir)
			{
				case EDirection.Up:
					UpPoint.PointActive = false;
					UpPoint.Visible = false;
					return type;
				case EDirection.Left:
					LeftPoint.PointActive = false;
					LeftPoint.Visible = false;
					return type;
				case EDirection.Down:
					DownPoint.PointActive = false;
					DownPoint.Visible = false;
					return type;
				case EDirection.Right:
					RightPoint.PointActive = false;
					RightPoint.Visible = false;
					return type;
			}
		}
		return type;
	}


}
