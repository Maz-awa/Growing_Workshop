using Godot;
using System;

public partial class CheckPoint : Area2D
{
	//————————————思路——————————————————————————
	//godot没有失活功能区完了（bushi
	//改一下逻辑，监测点只检测不做逻辑，逻辑交给状态机
	//这样就算重复也能避免重叠（吧



	[Export]
	public RaftBase ownerRaft;
	
	//Point位置
	[Export]
	public EDirection PointDir;

	public bool PointActive = true;

	//是否检测到木筏，用于拼接后清除重复监测点
	//public bool hasTouchRaft = false;


    public override void _Ready()
    {
		BodyEntered += OnBodyEntered;
    }


	void OnBodyEntered(Node2D body)
	{
		if(!PointActive)return;
		if (body.GetParent() is RaftBase raft)
		{
			ownerRaft.GetPointCheck(this,raft);

			//hasTouchRaft = true;

			
		}
	}


}
