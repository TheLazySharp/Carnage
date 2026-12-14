extends Node2D

## Car engine: one FMOD loop (start-up sound included) driven by the global "Speed" parameter (0-100)

const ENGINE_EVENT : String = "event:/SX/Plr/Car/sx_uni_plr_engine"
const SPEED_PARAMETER : String = "Speed"
const SPEED_PARAMETER_MAX : float = 100.0
const NITRO_PARAMETER : String = "Nitro"
const NITRO_PARAMETER_MAX : float = 100.0  # 0 = no nitro, 100 = full nitro
const FMOD_STOP_ALLOW_FADEOUT : int = 0  # FMOD_STUDIO_STOP_ALLOWFADEOUT
const FMOD_STOP_IMMEDIATE : int = 1      # FMOD_STUDIO_STOP_IMMEDIATE

@export var speed_parameter_epsilon : float = 0.5  # smaller changes are not sent to FMOD
@export var start_up_duration : float = 2.0  # seconds of start-up sound at the beginning of the event, the car waits for it
@export var nitro_rise_speed : float = 400.0  # Nitro units per second while dashing (0 -> 100 in 0.25 s)
@export var nitro_fall_speed : float = 200.0  # Nitro units per second after the dash (100 -> 0 in 0.5 s)
@export_group("Burnout")
@export var burnout_base_speed : float = 70.0      # Speed value the engine revs around during a burnout
@export var burnout_amplitude : float = 10.0
@export var revving_speed : float = 40.0

var engine_instance : FmodEvent = null
var max_speed : float = 1.0
var sent_speed_parameter : float = -1.0
var burn_timer : float = 0.0
var game_over : bool = false
@onready var car_node : CharacterBody2D = $"../.."
var nitro_value : float = 0.0
var nitro_target : float = 0.0
var sent_nitro_parameter : float = 0.0
var nitro_is_global : bool = false

func _ready() -> void:
	if GameMaster.is_debug():
		# No engine sound in debug, but the car must still be allowed to drive
		SignalManager.start_background_music.connect(_on_start_up_finished)
		return
	var car_res : CarData = CarManager.selected_car
	max_speed = maxf(car_res.max_speed.get_value(), 1.0)
	SignalManager.game_is_over.connect(_on_game_over)
	SignalManager.game_paused.connect(_on_game_paused)
	SignalManager.start_background_music.connect(_start_engine)
	car_node.dashing.connect(_on_dash_started)
	car_node.dash_end.connect(_on_dash_ended)


## Map ready: the engine starts (the event begins with its start-up sound)
func _start_engine() -> void:
	if engine_instance != null or game_over:
		return
	if not FmodServer.check_event_path(ENGINE_EVENT):
		push_warning("Engine: unknown FMOD event " + ENGINE_EVENT)
		_on_start_up_finished()  # no sound, but the car must still drive
		return
	_send_speed_parameter(0.0)
	engine_instance = FmodServer.create_event_instance(ENGINE_EVENT)
	# Nitro: global or local parameter, depending on how the sound designer made it
	var nitro_description : FmodParameterDescription = FmodServer.get_event(ENGINE_EVENT).get_parameter_by_name(NITRO_PARAMETER)
	nitro_is_global = nitro_description != null and nitro_description.is_global()
	nitro_value = 0.0
	nitro_target = 0.0
	sent_nitro_parameter = 0.0
	_set_nitro_parameter(0.0)
	engine_instance.start()
	# Real time: a hit stop must not delay the start
	get_tree().create_timer(start_up_duration, true, false, true).timeout.connect(_on_start_up_finished)


func _on_start_up_finished() -> void:
	SignalManager.engine_started.emit()


## Called by the car every frame (same signature as before)
func update_engine_sfx(current_speed : float, is_burning : bool) -> void:
	if engine_instance == null:
		return
	var speed_parameter : float
	if is_burning:
		# Burnout: the engine revs around a high value while the car stays still
		burn_timer += get_process_delta_time()
		speed_parameter = burnout_base_speed + sin(burn_timer * revving_speed) * burnout_amplitude
	else:
		burn_timer = 0.0
		speed_parameter = absf(current_speed) / max_speed * SPEED_PARAMETER_MAX
	_send_speed_parameter(clampf(speed_parameter, 0.0, SPEED_PARAMETER_MAX))
	_update_nitro(get_physics_process_delta_time())


## Dirty check: FMOD only hears about real changes (0 and max are always sent, so idle and top speed are exact)
func _send_speed_parameter(value : float) -> void:
	var is_bound : bool = value == 0.0 or value == SPEED_PARAMETER_MAX
	if absf(value - sent_speed_parameter) < speed_parameter_epsilon and not is_bound:
		return
	if value == sent_speed_parameter:
		return
	sent_speed_parameter = value
	FmodServer.set_global_parameter_by_name(SPEED_PARAMETER, value)


func _on_game_paused(game_on_pause : bool) -> void:
	if engine_instance != null:
		engine_instance.set_paused(game_on_pause)


func _on_game_over(game_is_over : bool) -> void:
	game_over = game_is_over
	if game_over:
		_stop_engine(FMOD_STOP_ALLOW_FADEOUT)


## Leaving World (extraction, back to menu...): the engine never outlives the raid
func _exit_tree() -> void:
	_stop_engine(FMOD_STOP_IMMEDIATE)


func _stop_engine(stop_mode : int) -> void:
	if engine_instance == null:
		return
	engine_instance.stop(stop_mode)
	engine_instance.release()
	engine_instance = null




## Dash: the nitro parameter rises toward 100 while the boost lasts, then falls back to 0
func _on_dash_started() -> void:
	nitro_target = NITRO_PARAMETER_MAX


func _on_dash_ended() -> void:
	nitro_target = 0.0


## Progressive nitro: moves toward its target every frame, sent to FMOD only when it really changed
func _update_nitro(delta : float) -> void:
	if nitro_value == nitro_target:
		return
	var ramp_speed : float = nitro_rise_speed if nitro_target > nitro_value else nitro_fall_speed
	nitro_value = move_toward(nitro_value, nitro_target, ramp_speed * delta)
	var is_bound : bool = nitro_value == 0.0 or nitro_value == NITRO_PARAMETER_MAX
	if absf(nitro_value - sent_nitro_parameter) < speed_parameter_epsilon and not is_bound:
		return
	sent_nitro_parameter = nitro_value
	_set_nitro_parameter(nitro_value)


func _set_nitro_parameter(value : float) -> void:
	if nitro_is_global:
		FmodServer.set_global_parameter_by_name(NITRO_PARAMETER, value)
	elif engine_instance != null:
		engine_instance.set_parameter_by_name(NITRO_PARAMETER, value)
