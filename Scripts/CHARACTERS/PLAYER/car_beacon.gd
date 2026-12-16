extends Node2D

@onready var car: CharacterBody2D = $".."
@onready var car_neons : CarNeons = get_tree().get_first_node_in_group(&"car_neons") as CarNeons
const BEACON_EVENT : String = "event:/SX/Plr/Weapons/sx_uni_plr_beacon_bips"
const BEACON_DISTANCE_PARAMETER : String = "beacon_bips_distance"  # 0 = on the target, 100 = far (max_sound_distance and beyond)
@export var max_sound_distance : float = 2000.0  # px: from this distance on, the parameter stays at 100
var beacon_description : FmodEventDescription = null
@onready var beep_timer: Timer = $BeepTimer
@onready var survivors_spawner: Node2D

var beacon_pos : Vector2 = Vector2.ZERO
var survivor_is_saved : bool = false
var close_far_threshold : float = 800
var beeps_steps : float = 200
var beacon_activated : bool = false
var mission_completed : bool = false

func _ready() -> void:
	if GameMaster.is_debug():
		return
	SignalManager.beacon_initiated.connect(_on_beacon_initiated)
	SignalManager.beacon_stop.connect(stop_beacon)
	SignalManager.beacon_start.connect(activate_beacon)
	SignalManager.mission_completed.connect(_on_mission_completed)
	SignalManager.game_paused.connect(_on_game_paused)
	beacon_description = AudioMaster.get_event_description(BEACON_EVENT)
	

func _input(event: InputEvent) -> void:
	if mission_completed:
		return
	if event.is_action_pressed("activate_beacon") and !GameMaster.is_debug():
		if beacon_activated:
			stop_beacon()
		else:
			if !beacon_activated:
				activate_beacon()
		


func _process(_delta: float) -> void:
	if mission_completed:
		return
	if GameMaster.is_debug() or GameMaster.game_mode == GameMaster.GAME_MODES.GOD or GameMaster.game_mode == GameMaster.GAME_MODES.SANDBOX or !beacon_activated:
		return
	# Distance computed once per frame, then matched against the steps from the farthest
	var distance : float = get_distance_from_beacon()
	var wait_time : float
	if distance > 2000.0:
		wait_time = 2.0
	elif distance > 1500.0:
		wait_time = 1.5
	elif distance > 1000.0:
		wait_time = 1.0
	elif distance > 800.0:
		wait_time = 0.8
	elif distance > 600.0:
		wait_time = 0.6
	elif distance > 400.0:
		wait_time = 0.4
	elif distance > 200.0:
		wait_time = 0.2
	else:
		wait_time = 0.1
	beep_timer.wait_time = wait_time


func _on_beacon_initiated(new_pos : Vector2) -> void:
	if mission_completed:
		return
	beacon_pos = new_pos
	

func get_distance_from_beacon()-> float:
	return car.global_position.distance_to(beacon_pos)
	

func _on_beep_timer_timeout() -> void:
	if mission_completed:
		return
	if GameMaster.is_debug() or GameMaster.game_mode == GameMaster.GAME_MODES.GOD or GameMaster.game_mode == GameMaster.GAME_MODES.SANDBOX or !beacon_activated:
		return
	_play_bip()
	car_neons.beacon_pulse()
		
	
## The bips follow the game pause: the one-shots are short, only the rhythm has to wait
func _on_game_paused(game_paused : bool) -> void:
	beep_timer.paused = game_paused

func activate_beacon() -> void :
	if mission_completed:
		return
	if beacon_pos == Vector2.ZERO or beacon_activated:
		return
	beacon_activated = true
	_play_bip()  # first bip right away, the timer gives the rhythm after
	car_neons.start_beacon(beacon_pos)


func stop_beacon() -> void : 
	if mission_completed:
		return
	if !beacon_activated:
		return
	beacon_activated = false
	if car_neons.is_beacon_active():
		car_neons.stop_beacon()

func _on_mission_completed() -> void:
	mission_completed = true



## One bip from the target: spatialized by the sound designer, the listener on the car gives its direction.
## Its sound is set by the distance: 0 = on the target, 100 = far (max_sound_distance and beyond).
func _play_bip() -> void:
	if beacon_description == null:
		return
	var distance_ratio : float = clampf(get_distance_from_beacon() / max_sound_distance, 0.0, 1.0)
	var bip : FmodEvent = FmodServer.create_event_instance_from_description(beacon_description)
	bip.set_2d_attributes(Transform2D(0.0, beacon_pos))
	bip.set_parameter_by_name(BEACON_DISTANCE_PARAMETER, distance_ratio * 100.0)
	bip.start()
	bip.release()  # FMOD destroys it when the bip is over
