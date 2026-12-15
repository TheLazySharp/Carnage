extends Node2D

@export var flamer_data : WeaponData
const FLAME = preload("uid://baidslgub6j8k")

@export var auto_fire : bool = false      # legacy: permanent flames firing at enemies in range
@export var burn_duration : float = 1.5   # seconds a maneuver keeps the flames burning
@export var arc_radius : float = 30.0     # distance of the flames from the launcher
@export var ring_center_offset : Vector2 = Vector2(0.0, 20.0)  # ring center, in launcher local space (follows the car rotation)

@onready var car : CharacterBody2D = $"/root/World/Car"

var flames : Array[Area2D] = []
var combo_multiplier : float = 1.0

@export var loop_event_path : String = "event:/SX/Plr/Weapons/sx_uni_plr_car_flamelauncher_fire"  # FMOD loop, plays while the flames burn
const LOOP_PARAMETER : String = "flamethrower"  # 0 = loop, 1 = play the end of the loop
const FMOD_STOP_IMMEDIATE : int = 1  # FMOD_STUDIO_STOP_IMMEDIATE
var flame_loop : FmodEvent = null
var burn_time_left : float = 0.0  # mirrors the flames' timer: the loop ends when the last flame goes out
var game_paused : bool = false

func _ready() -> void:
	if auto_fire:
		flamer_data.nb_projectile.stat_adjusted.connect(_on_nb_projectile_changed)
		spawn_flame(car.rotation)
		return
	# Maneuver mode: a pool of idle flames, placed and lit on each maneuver
	for i : int in flamer_data.max_projectile:
		var flame : Area2D = FLAME.instantiate()
		add_child(flame)
		flames.append(flame)
	SignalManager.maneuver_performed.connect(_on_maneuver_performed)
	SignalManager.combo_changed.connect(_on_combo_changed)
	SignalManager.maneuver_salvo_repeated.connect(_on_maneuver_performed)
	SignalManager.game_paused.connect(_on_game_paused)
	# One persistent loop instance, started and ended with the burn
	var loop_description : FmodEventDescription = AudioMaster.get_event_description(loop_event_path)
	if loop_description != null:
		flame_loop = FmodServer.create_event_instance_from_description(loop_description)
		
	for parameter : FmodParameterDescription in loop_description.get_parameters():  # TEMP check
		print("flame loop parameter: ", parameter.get_name(), " | min ", parameter.get_minimum(), " | max ", parameter.get_maximum(), " | global ", parameter.is_global())  # TEMP check
		
	set_process(false)  # only counts down while the flames burn


func spawn_flame(car_rotation : float, p_nb_projectile : int = int(flamer_data.nb_projectile.get_value()), origin : Vector2 = self.global_position) -> void : 
	if get_child_count(false) > 0:
		for i in get_children().size():
			get_children()[i].queue_free()
	var angle_step : float = 30
	var start_angle : float = -((p_nb_projectile - 1) * angle_step) * .5

	for i in range(p_nb_projectile):
		var angle : float = car_rotation + deg_to_rad(start_angle + i * angle_step)
		var offset : Vector2 = Vector2.RIGHT.rotated(angle) * arc_radius
		var flame : Area2D = FLAME.instantiate()
		flame.auto_fire = true
		add_child(flame)
		flame.global_position = origin + offset
		flame.global_rotation = angle


func _on_nb_projectile_changed(_final_value : float) -> void : 
	spawn_flame(car.rotation)

func _on_combo_changed(multiplier : float, _combo_count : int) -> void:
	combo_multiplier = multiplier


func _on_maneuver_performed(maneuver_type: ManeuverManager.Type, intensity: float, drift_level: int, is_amplified: bool, attack_angle: float) -> void:
	if !flamer_data.weapon_is_active or LoadoutManager.get_weapon(maneuver_type) != flamer_data:
		return
	var pattern : Vector3 = ManeuverManager.get_pattern(maneuver_type)
	if pattern.z < 0.0:
		return
	var count : int = mini(flamer_data.get_salvo_count(maneuver_type, intensity, drift_level, is_amplified, combo_multiplier), flames.size())
	var damage_multiplier : float = flamer_data.get_combo_damage_multiplier(combo_multiplier, maneuver_type)
	var ring_center : Vector2 = to_global(ring_center_offset)
	for i : int in count:
		var angle : float = ManeuverManager.get_spread_angle(i, count, pattern.y, attack_angle)
		var flame : Area2D = flames[i]
		flame.global_rotation = angle
		flame.global_position = ring_center + Vector2.RIGHT.rotated(angle) * arc_radius
		flame.ignite(burn_duration, damage_multiplier)
	if count > 0:
		_start_burn_sound()



## Flames lit: the loop (re)starts if silent, its end follows the longest burn (same rule as the flames)
func _start_burn_sound() -> void:
	if flame_loop == null:
		return
	if burn_time_left <= 0.0:
		# Back to the loop part first: start() also restarts an end still playing
		flame_loop.set_parameter_by_name(LOOP_PARAMETER, 0.0)
		flame_loop.start()
		set_process(true)
	burn_time_left = maxf(burn_time_left, burn_duration)


func _process(delta : float) -> void:
	if game_paused:
		return
	burn_time_left -= delta
	# Last flame out, or weapon removed from the loadout: FMOD plays the end of the loop
	if burn_time_left <= 0.0 or !flamer_data.weapon_is_active:
		burn_time_left = 0.0
		flame_loop.set_parameter_by_name(LOOP_PARAMETER, 1.0)
		set_process(false)


func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause
	if flame_loop != null:
		flame_loop.set_paused(game_on_pause)


## Leaving World (extraction, death, menu): the loop never outlives the raid
func _exit_tree() -> void:
	if flame_loop == null:
		return
	flame_loop.stop(FMOD_STOP_IMMEDIATE)
	flame_loop.release()
	flame_loop = null
