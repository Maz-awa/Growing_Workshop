using Godot;
using System;

public abstract class StateBase
{
	
	public abstract void OnEnter();

	public abstract void LogicUpdate();

	public abstract void PhysicsUpdate(double delta);

	public abstract void OnExit();

	public abstract void GetPointCheck(CheckPoint point,RaftBase targetraft);

}
