extends Node2D

const SAW = preload("uid://dmpgkp1cor6kw")
@export var carrier_data : WeaponData

@export var arc_radius : float = 30.0     # distance of the saws from the launcher
@export var ring_center_offset : Vector2 = Vector2(0.0, 20.0)  # ring center, in launcher local space (follows the car rotation)
@onready var car : CharacterBody2D = $"/root/World/Car"
@export var sfx_min_interval: float = 0.08  # one shot sound at most every N seconds (no buzz)
@export var shot_event_path: String = "event:/SX/Plr/Weapons/sx_uni_plr_car_saw_rotating"
var shot_event_description: FmodEventDescription = null  # cached once: no path lookup per shot
@onready var bullets_container : Node = $"/root/World/Bullets"

@export var pool_size : int = 30  # saws created up front; more are added if a salvo needs them
var saw_pool : Array[Node2D] = []

# ---- MANEUVER-DRIVEN FIRE -----
@export var auto_fire: bool = false   # legacy auto-targeting bursts (off: fire on maneuvers only)
@export var loop_event_path : String = "event:/SX/Plr/Weapons/sx_uni_plr_car_saw_rotating"  # FMOD loop, plays while at least one saw flies
const FMOD_STOP_ALLOW_FADEOUT : int = 0  # FMOD_STUDIO_STOP_ALLOWFADEOUT
const FMOD_STOP_IMMEDIATE : int = 1      # FMOD_STUDIO_STOP_IMMEDIATE
var saw_loop : FmodEvent = null
var saws_in_flight : int = 0
@export var hit_event_path : String = "event:/REPLACE/saw_hit"  # FMOD one-shot when a saw cuts an enemy
@export var hit_sfx_min_interval_ms : int = 50  # many saws in a horde: a rhythm, not a buzz
var hit_event_description : FmodEventDescription = null
var last_hit_sfx_ms : int = -100000
@export var wall_hit_event_path : String = "event:/REPLACE/saw_wall_hit"  # FMOD one-shot when a saw bites into a wall
@export var wall_hit_sfx_min_interval_ms : int = 60  # a salvo against a building: a rhythm, not a buzz
var wall_hit_event_description : FmodEventDescription = null
var last_wall_hit_sfx_ms : int = -100000


var combo_multiplier : float = 1.0
var game_paused : bool = false

func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	SignalManager.maneuver_performed.connect(_on_maneuver_performed)
	SignalManager.combo_changed.connect(_on_combo_changed)
	SignalManager.maneuver_salvo_repeated.connect(_on_maneuver_performed)

	# One persistent loop instance, started and stopped with the saws in flight
	var loop_description : FmodEventDescription = AudioMaster.get_event_description(loop_event_path)
	if loop_description != null:
		saw_loop = FmodServer.create_event_instance_from_description(loop_description)
	hit_event_description = AudioMaster.get_event_description(hit_event_path)
	wall_hit_event_description = AudioMaster.get_event_description(wall_hit_event_path)
	
	_create_saws(pool_size)

func _on_combo_changed(multiplier : float, _combo_count : int) -> void:
	combo_multiplier = multiplier

func _on_maneuver_performed(maneuver_type: ManeuverManager.Type, intensity: float, drift_level: int, is_amplified: bool, attack_angle: float) -> void:
	if !carrier_data.weapon_is_active or LoadoutManager.get_weapon(maneuver_type) != carrier_data:
		return
	var pattern : Vector3 = ManeuverManager.get_pattern(maneuver_type)
	if pattern.z < 0.0:
		return
	var count : int = carrier_data.get_salvo_count(maneuver_type, intensity, drift_level, is_amplified, combo_multiplier)
	if count <= 0:
		return
	var damage_multiplier : float = carrier_data.get_combo_damage_multiplier(combo_multiplier, maneuver_type)
	var ring_center : Vector2 = to_global(ring_center_offset)
	for i : int in count:
		var angle : float = ManeuverManager.get_spread_angle(i, count, pattern.y, attack_angle)
		var direction : Vector2 = Vector2.RIGHT.rotated(angle)
		var saw : Node2D = _get_saw()
		saw.throw(ring_center + direction * arc_radius, direction, damage_multiplier)
	_on_saws_thrown(count)

func _create_saws(count : int) -> void:
	for i : int in count:
		var saw : Node2D = SAW.instantiate()
		saw.launcher = self
		bullets_container.add_child(saw)
		saw_pool.append(saw)

## A pooled saw, or a new one when the whole pool is in flight
func _get_saw() -> Node2D:
	if saw_pool.is_empty():
		_create_saws(1)
	return saw_pool.pop_back()

## Called by a saw when it stops (wall, off-screen): the loop fades out with the last one
func return_saw(saw : Node2D) -> void:
	saw_pool.append(saw)
	saws_in_flight = maxi(saws_in_flight - 1, 0)
	if saws_in_flight == 0 and saw_loop != null:
		saw_loop.stop(FMOD_STOP_ALLOW_FADEOUT)

func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause
	if saw_loop != null:
		saw_loop.set_paused(game_on_pause)

## First saw in flight: the rotating loop starts (it keeps going while more saws are thrown)
func _on_saws_thrown(count : int) -> void:
	var was_silent : bool = saws_in_flight == 0
	saws_in_flight += count
	if was_silent and saw_loop != null:
		saw_loop.start()


## Leaving World (extraction, death, menu): the loop never outlives the raid
func _exit_tree() -> void:
	if saw_loop == null:
		return
	saw_loop.stop(FMOD_STOP_IMMEDIATE)
	saw_loop.release()
	saw_loop = null



## Called by a saw cutting an enemy: one hit sound at most every hit_sfx_min_interval_ms, all saws together
func on_saw_hit() -> void:
	if game_paused:
		return
	var now_ms : int = Time.get_ticks_msec()
	if now_ms - last_hit_sfx_ms < hit_sfx_min_interval_ms:
		return
	last_hit_sfx_ms = now_ms
	AudioMaster.play_event(hit_event_description)



## Called by a saw hitting a wall: one sound at most every wall_hit_sfx_min_interval_ms, all saws together
func on_saw_wall_hit() -> void:
	if game_paused:
		return
	var now_ms : int = Time.get_ticks_msec()
	if now_ms - last_wall_hit_sfx_ms < wall_hit_sfx_min_interval_ms:
		return
	last_wall_hit_sfx_ms = now_ms
	AudioMaster.play_event(wall_hit_event_description)
