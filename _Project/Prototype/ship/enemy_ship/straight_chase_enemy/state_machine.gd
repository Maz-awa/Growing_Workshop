extends EnemyStateMachine


const KEY_CHASE := &"chase"
const KEY_ATTACK := &"attack"

func _init(p_enemy_ship: EnemyShip, initial: State = null) -> void:
	super(p_enemy_ship, initial)
	register_state(KEY_CHASE, StraightChaseState.new(p_enemy_ship))
	register_state(KEY_ATTACK, AttackState.new(p_enemy_ship))
