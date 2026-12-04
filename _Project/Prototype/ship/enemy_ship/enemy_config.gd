class_name EnemyConfig
extends Resource

@export var max_hp: float = 5.0
@export var move_speed: float = 60.0
@export var attack_range: float = 200.0
@export var attack_interval_frames: int = 60

@export var bullet_data: BulletData

@export var state_machine_script: Script
@export var states_dir_path: String
