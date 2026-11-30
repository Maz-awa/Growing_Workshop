using Godot;
using System;
using System.Collections.Generic;

/// <summary>
/// 玩家输入统一入口（C 方案：自定义 InputMap 动作）。
/// 约定：所有键位绑定、输入轮询、输入事件都只在本脚本里处理，
/// 其他脚本（如 CenterRaft）只调用这里的查询接口，不要直接调用 Input。
/// 用法：本脚本挂在 Autoload 上（项目设置 → 全局 → 自动加载），
/// 名称必须为 PlayerInputHandle，运行时位于 /root/PlayerInputHandle。
/// </summary>
public partial class PlayerInputHandle : Node2D
{
	//__________________________单例______________________________________

	public static PlayerInputHandle instance;

	//__________________________动作名（C 方案）__________________________

	public const string ActionMoveLeft = "move_left";
	public const string ActionMoveRight = "move_right";
	public const string ActionMoveUp = "move_up";
	public const string ActionMoveDown = "move_down";
	public const string ActionConfirm = "confirm";
	public const string ActionCancel = "cancel";

	//__________________________方向枚举__________________________________

	public enum EDirection
	{
		None = 0,
		Up,
		Down,
		Left,
		Right
	}

	/// <summary>四个方向，遍历用</summary>
	public static readonly EDirection[] Directions =
	{
		EDirection.Up, EDirection.Down, EDirection.Left, EDirection.Right
	};

	//__________________________对外事件__________________________________

	/// <summary>方向“按下瞬间”触发（长按不会重复触发，适合格子步进）</summary>
	public event Action<EDirection> DirectionPressed;

	/// <summary>方向“松开瞬间”触发（适合松开即停、蓄力等）</summary>
	public event Action<EDirection> DirectionReleased;

	//__________________________输入缓冲__________________________________

	/// <summary>同一帧内多次按键也不丢：按顺序存起来，由使用方按自己的节奏消费</summary>
	private readonly Queue<EDirection> _directionQueue = new();
	private const int MaxBufferedDirections = 4;

	//__________________________生命周期__________________________________

	public override void _EnterTree()
	{
		if (instance != null && instance != this && GodotObject.IsInstanceValid(instance))
		{
			GD.PushError("[PlayerInputHandle] 场景中存在重复的输入管理器（Autoload 之外又放了一个），已移除重复节点");
			QueueFree();
			return;
		}

		instance = this;

		// 必须在任何输入读取之前完成注册
		RegisterActions();
	}

	public override void _ExitTree()
	{
		if (instance == this)
		{
			instance = null;
		}

		_directionQueue.Clear();
		DirectionPressed = null;
		DirectionReleased = null;
	}

	public override void _Input(InputEvent @event)
	{
		foreach (EDirection dir in Directions)
		{
			string action = ToActionName(dir);

			// 第二个参数 allowEcho 默认 false：按住不放只会触发一次
			if (@event.IsActionPressed(action))
			{
				EnqueueDirection(dir);
				DirectionPressed?.Invoke(dir);
			}
			else if (@event.IsActionReleased(action))
			{
				DirectionReleased?.Invoke(dir);
			}
		}
	}

	//__________________________查询接口（外部脚本只用这些）______________

	/// <summary>
	/// 连续方向向量，长度已被限制为 1（斜向不会变快）。
	/// 适合每帧平滑移动，例如 CenterRaft.FixUpdate。
	/// </summary>
	public Vector2 MoveVector =>
		Input.GetVector(ActionMoveLeft, ActionMoveRight, ActionMoveUp, ActionMoveDown);

	/// <summary>当前是否有方向被按住</summary>
	public bool IsAnyDirectionHeld => MoveVector != Vector2.Zero;

	/// <summary>指定方向是否按住</summary>
	public static bool IsDirectionHeld(EDirection dir) =>
		Input.IsActionPressed(ToActionName(dir));

	/// <summary>指定方向是否在本帧刚按下（不经过缓冲队列）</summary>
	public static bool IsDirectionJustPressed(EDirection dir) =>
		Input.IsActionJustPressed(ToActionName(dir));

	/// <summary>从缓冲队列里取出一次方向输入，取完返回 false</summary>
	public bool TryConsumeDirection(out EDirection dir)
	{
		if (_directionQueue.Count > 0)
		{
			dir = _directionQueue.Dequeue();
			return true;
		}

		dir = EDirection.None;
		return false;
	}

	public bool HasBufferedDirection => _directionQueue.Count > 0;

	public void ClearBuffer() => _directionQueue.Clear();

	/// <summary>确认键是否本帧按下</summary>
	public static bool IsConfirmJustPressed() => Input.IsActionJustPressed(ActionConfirm);

	/// <summary>取消键是否本帧按下</summary>
	public static bool IsCancelJustPressed() => Input.IsActionJustPressed(ActionCancel);

	//__________________________工具方法__________________________________

	/// <summary>方向 → 动作名</summary>
	public static string ToActionName(EDirection dir)
	{
		switch (dir)
		{
			case EDirection.Up: return ActionMoveUp;
			case EDirection.Down: return ActionMoveDown;
			case EDirection.Left: return ActionMoveLeft;
			case EDirection.Right: return ActionMoveRight;
			default: return ActionMoveUp;
		}
	}

	/// <summary>方向 → 单位向量（2D 里向上是 -Y）</summary>
	public static Vector2 ToVector(EDirection dir)
	{
		switch (dir)
		{
			case EDirection.Up: return Vector2.Up;
			case EDirection.Down: return Vector2.Down;
			case EDirection.Left: return Vector2.Left;
			case EDirection.Right: return Vector2.Right;
			default: return Vector2.Zero;
		}
	}

	//__________________________C 方案：动作注册__________________________

	private static void RegisterActions()
	{
		// 物理键位：跟键盘布局无关（换 AZERTY 也还是这几个位置）
		AddKeyAction(ActionMoveLeft, Key.A, Key.Left);
		AddKeyAction(ActionMoveRight, Key.D, Key.Right);
		AddKeyAction(ActionMoveUp, Key.W, Key.Up);
		AddKeyAction(ActionMoveDown, Key.S, Key.Down);
		AddKeyAction(ActionConfirm, Key.Space, Key.Enter);
		AddKeyAction(ActionCancel, Key.Escape);
	}

	/// <summary>
	/// 注册一个动作并绑定按键。
	/// 如果项目设置（Input Map）里已经定义了同名动作，则保留已有绑定，只补齐缺失的按键。
	/// </summary>
	private static void AddKeyAction(string action, params Key[] keys)
	{
		if (!InputMap.HasAction(action))
		{
			InputMap.AddAction(action);
		}

		foreach (Key key in keys)
		{
			if (HasKeyEvent(action, key))
			{
				continue;
			}

			InputMap.ActionAddEvent(action, new InputEventKey
			{
				PhysicalKeycode = key
			});
		}
	}

	private static bool HasKeyEvent(string action, Key key)
	{
		foreach (InputEvent @event in InputMap.ActionGetEvents(action))
		{
			if (@event is InputEventKey keyEvent && keyEvent.PhysicalKeycode == key)
			{
				return true;
			}
		}

		return false;
	}

	//__________________________内部方法__________________________________

	private void EnqueueDirection(EDirection dir)
	{
		// 同一方向连续入队时去重，避免手柄/键盘同时触发时重复移动
		if (_directionQueue.Count > 0 && PeekLast() == dir)
		{
			return;
		}

		_directionQueue.Enqueue(dir);

		while (_directionQueue.Count > MaxBufferedDirections)
		{
			_directionQueue.Dequeue();
		}
	}

	private EDirection PeekLast()
	{
		EDirection last = EDirection.None;
		foreach (EDirection dir in _directionQueue)
		{
			last = dir;
		}

		return last;
	}
}
