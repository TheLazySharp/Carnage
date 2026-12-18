extends Node
class_name UltimateManager
## Car ultimate: charged over time (faster with the combo), triggered by closing a loop.
## The attack itself is the car's ultimate_scene, acting inside the loop drawn on the ground

@export var combo_recharge_share: float = 1.0   # share of the combo multiplier applied to the recharge speed
@export var combo_damage_share: float = 0.25    # share of the combo multiplier applied to the damage
@export var start_charged: bool = true          # generous: every raid starts with the ultimate ready

@onready var car: CharacterBody2D = $".."
@onready var maneuver_manager: ManeuverManager = $"../ManeuverManager"

var charge: float = 0.0  # 0..1, ready at 1
var combo_multiplier: float = 1.0
var game_paused: bool = false
@export var ult_ready_animation: StringName = &"ult_rdy"  # loops while the gauge is full
@export var ult_ready_event_path: String = "event:/SX/Plr/Weapons/sx_uni_plr_ultimate_ready"
const ULTIMATE_ATTACK_PARAMETER: String = "ultimate_attack"  # 0 = the loop starts, 1 = fade out
const FMOD_STOP_IMMEDIATE: int = 1  # FMOD_STUDIO_STOP_IMMEDIATE
var ultimate_attack_event: FmodEvent = null  # created on the first ultimate: the car data is not ready in _ready

const FMOD_STOP_ALLOW_FADEOUT: int = 0  # FMOD_STUDIO_STOP_ALLOWFADEOUT: lets the event play its fade-out
var ult_ready_event: FmodEvent = null

var gauge: TextureProgressBar = null
var ult_ready_player: AnimationPlayer = null
var is_ready_displayed: bool = false  # last ready state sent to the HUD


func _ready() -> void:
	# Found by group: the HUD layout can move it freely. Range (0..100) comes from the scene
	gauge = get_tree().get_first_node_in_group(&"ultimate_gauge") as TextureProgressBar
	if gauge != null:
		ult_ready_player = gauge.get_node_or_null("UltReadyTexture/AnimationPlayer") as AnimationPlayer
	# One event instance, created once and restarted on each ready state
	if not ult_ready_event_path.is_empty():
		if FmodServer.check_event_path(ult_ready_event_path):
			ult_ready_event = FmodServer.create_event_instance(ult_ready_event_path)
		else:
			push_warning("UltimateManager: unknown FMOD event path '%s'" % ult_ready_event_path)
	charge = 1.0 if start_charged else 0.0
	SignalManager.maneuver_performed.connect(_on_maneuver_performed)
	SignalManager.combo_changed.connect(_on_combo_changed)
	SignalManager.game_paused.connect(_on_game_paused)
	_update_gauge()


func _physics_process(delta: float) -> void:
	if game_paused or charge >= 1.0:
		return
	var car_data: CarData = car.player
	# Car statistic (level-ups, charms) x combo acceleration
	var recharge_speed: float = car_data.ultimate_recharge_speed.get_value() * (1.0 + (combo_multiplier - 1.0) * combo_recharge_share)
	charge = minf(charge + delta * recharge_speed / car_data.base_ultimate_recharge_time, 1.0)
	_update_gauge()

func _on_maneuver_performed(maneuver_type: ManeuverManager.Type, _intensity: float, _drift_level: int, _is_amplified: bool, _attack_angle: float) -> void:
	if maneuver_type != ManeuverManager.Type.LOOP or charge < 1.0:
		return
	var car_data: CarData = car.player
	if car_data == null or car_data.ultimate_scene == null:
		return
	var ultimate: Node2D = car_data.ultimate_scene.instantiate()
	var parent: Node = get_node_or_null("/root/World/VFX")
	if parent == null:
		parent = get_tree().current_scene
	parent.add_child(ultimate)
	# The loop polygon is in world space: the ultimate sits at the world origin
	ultimate.global_position = Vector2.ZERO
	ultimate.trigger(maneuver_manager.loop_polygon, 1.0 + (combo_multiplier - 1.0) * combo_damage_share)
	_start_ultimate_sound(ultimate)
	charge = 0.0
	_update_gauge()
	SignalManager.screen_shake_requested.emit(10.0, 0.5)


func _on_combo_changed(multiplier: float, _combo_count: int) -> void:
	combo_multiplier = multiplier


func _on_game_paused(game_on_pause: bool) -> void:
	game_paused = game_on_pause
	if ultimate_attack_event != null:
		ultimate_attack_event.set_paused(game_on_pause)


func _update_gauge() -> void:
	if gauge == null:
		return
	# charge is 0..1, the gauge range comes from the scene (0..100)
	gauge.value = lerpf(gauge.min_value, gauge.max_value, charge)
	var is_ready: bool = charge >= 1.0
	if is_ready != is_ready_displayed:
		is_ready_displayed = is_ready
		_on_ready_state_changed(is_ready)


## "ULT RDY": ult_ready loops and the FMOD event plays while the gauge is full, both stop otherwise
func _on_ready_state_changed(is_ready: bool) -> void:
	if ult_ready_event != null:
		if is_ready:
			ult_ready_event.start()
		else:
			ult_ready_event.stop(FMOD_STOP_ALLOW_FADEOUT)
	if ult_ready_player == null or not ult_ready_player.has_animation(ult_ready_animation):
		print("ultimate manager : ",ult_ready_animation)
		print("ultimate manager : ",ult_ready_player)
		return
	if is_ready:
		ult_ready_player.play(ult_ready_animation)
	else:
		ult_ready_player.stop()
		
func _exit_tree() -> void:
	if ult_ready_event != null:
		ult_ready_event.stop(FMOD_STOP_ALLOW_FADEOUT)
		ult_ready_event.release()
		ult_ready_event = null



## Ultimate loop of this car: starts with the attack, from the center of the loop drawn on the ground.
## Fades out (parameter 1) when the ultimate node leaves the tree
func _start_ultimate_sound(ultimate: Node2D) -> void:
	if ultimate_attack_event == null:
		var event_path: String = car.player.ultimate_event_path
		if event_path.is_empty():
			return
		var description: FmodEventDescription = AudioMaster.get_event_description(event_path)
		if description == null:
			return
		ultimate_attack_event = FmodServer.create_event_instance_from_description(description)
	ultimate_attack_event.set_2d_attributes(Transform2D(0.0, _get_loop_center()))
	ultimate_attack_event.set_parameter_by_name(ULTIMATE_ATTACK_PARAMETER, 0.0)
	ultimate_attack_event.start()
	get_tree().create_timer(1.0).timeout.connect(func() -> void: print("ultimate state after 1 s: ", ultimate_attack_event.get_playback_state() if ultimate_attack_event != null else -1, " | volume: ", ultimate_attack_event.get_volume() if ultimate_attack_event != null else -1.0))  # TEMP debug
	ultimate.tree_exiting.connect(_on_ultimate_finished)


func _on_ultimate_finished() -> void:
	if ultimate_attack_event != null:
		ultimate_attack_event.set_parameter_by_name(ULTIMATE_ATTACK_PARAMETER, 1.0)


## Average of the loop points: where the ultimate acts
func _get_loop_center() -> Vector2:
	var polygon: PackedVector2Array = maneuver_manager.loop_polygon
	if polygon.is_empty():
		return car.global_position
	var center: Vector2 = Vector2.ZERO
	for point: Vector2 in polygon:
		center += point
	return center / polygon.size()
