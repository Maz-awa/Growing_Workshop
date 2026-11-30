using Godot;
using System;

public partial class LifeCycle : Node2D
{
	
    bool _awaked =false;


    //awake
    public override void _EnterTree()
    {
        base._EnterTree();

        //让awake只执行一次
        if(_awaked)return;
        _awaked =true;
        Awake();
    }
    public virtual void Awake()
    {
        
    }

    //start
	public override void _Ready()
    {
        Start();
    }
    public virtual void Start()
    {
        
    }

    //update
	public override void _Process(double delta)
	{
        Update();
	}
    public virtual void Update()
    {
        
    }

    //fixUpdate
    public override void _PhysicsProcess(double delta)
    {
        base._PhysicsProcess(delta);
        FixedUpdate(delta);
    }
    public virtual void FixedUpdate(double delta)
    {
        
    }

    //——————————————————————————————————————

    public virtual void OnEnable()
    {
        
    }

    public virtual void OnDisable()
    {
        
    }
}
