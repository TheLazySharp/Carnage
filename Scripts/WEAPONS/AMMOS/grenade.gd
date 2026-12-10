extends Node2D

signal grenade_landed(world_position : Vector2)

@export_category("GENERAL")
@export var grenade_data : WeaponData
@export var explosion_scene : PackedScene


@export_group("THROW")
@export var max_distance : float = 150.0
@export var max_distance_random : float = 25.0
@export var duration : float = 0.7 #in sec
@export var duration_random : float = 0.08

@export_group("LANDING")
@export var landing_rad_clearance : float = 14.0 #radius clear of buildings
@export var landing_attempts : int = 8
## Random deviation around a directed throw (degrees), widened on each blocked landing attempt
@export var direction_jitter_degrees : float = 10.0


@export_group("FLIGHT FX")
## Throw animations of the AnimatedSprite (the atlas draws the spin): one picked at random per throw
@export var throw_animations : Array[StringName] = [&"throw_a", &"throw_b"]
## Throw animation speed (frames per second)
#@export var animation_fps : float = 32.0
@export var arc_peak_scale : float = 1.9
## Extra upward sprite offset at the top of the arc, in pixels
@export var arc_peak_lift : float = 18.0

var start_pos : Vector2 = Vector2.ZERO
var target_pos : Vector2 = Vector2.ZERO
var sprite_base_scale : Vector2 = Vector2.ONE
var flight_tween : Tween = null
var flight_duration : float = 0.0
var can_launch : bool = false
var game_paused : bool = false

var damages : int
var knockback_force : float = 400.0
var current_lvl : int
var max_lvl : int
var expl_limitor : int = 0
var throw_angle : float = NAN        # set by the launcher for a directed throw, NAN = random direction
var damage_multiplier : float = 1.0  # set by the launcher (combo)

var targets: Array[Node2D]

@onready var flow_field: FlowFieldManager = $/root/World/FlowFieldManager
@onready var explosion_shape: CollisionShape2D = $ExplosionArea/ExplosionShape
@onready var camera_2d: Camera2D = $/root/World/Car/Camera2D
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite
@onready var grenade_pin: CPUParticles2D = $GrenadePin

@export var explosion_event_path: String = "event:/SX/Plr/Weapons/sx_uni_plr_car_grenade_explosion"
var explosion_event_description: FmodEventDescription = null  # cached once: no path lookup per shot


func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	sprite_base_scale = animated_sprite.scale
	max_lvl = grenade_data.max_level
	damages = int(grenade_data.dmg.get_value())

	# FMOD explosion sound: the path is checked once
	if not explosion_event_path.is_empty():
		if FmodServer.check_event_path(explosion_event_path):
			explosion_event_description = FmodServer.get_event(explosion_event_path)
		else:
			push_warning("grenade : unknown FMOD event path '%s'" % explosion_event_path)

	if flow_field == null:
		push_warning("Grenade: no FlowFieldManager in group 'flow_field', landing spots are not checked")

	# The launcher may have called launch_grenade() before add_child()
	if can_launch:
		can_launch = false
		start_flight()

## Called by the launcher. from_pos is the car global_position.
## p_throw_angle: world direction of a directed throw (NAN = random direction)
func launch_grenade(from_pos : Vector2, p_throw_angle : float = NAN, p_damage_multiplier : float = 1.0) -> void:
	start_pos = from_pos
	global_position = from_pos
	throw_angle = p_throw_angle
	damage_multiplier = p_damage_multiplier

	flight_duration = maxf(0.05, duration + randf_range(-duration_random, duration_random))

	# The target needs the physics world: defer until we are in the tree
	if not is_inside_tree():
		can_launch = true
		return
	start_flight()


func start_flight() -> void:
	target_pos = pick_landing_position(start_pos)
	_play_throw_animation()
	flight_tween = create_tween()
	flight_tween.tween_method(apply_flight, 0.0, 1.0, flight_duration)
	flight_tween.tween_callback(on_grenade_landed)
	# Thrown during a pause (deferred launch): wait for the game to resume
	if game_paused:
		flight_tween.pause()
		animated_sprite.pause()


## One of the throw animations at random, looping during the flight at animation_fps
func _play_throw_animation() -> void:
	var frames : SpriteFrames = animated_sprite.sprite_frames
	if frames == null or throw_animations.is_empty():
		return
	var animation_name : StringName = throw_animations.pick_random()
	if !frames.has_animation(animation_name):
		push_warning("Grenade: no animation '%s' in the AnimatedSprite" % animation_name)
		return
	# The SpriteFrames speed is ignored: the export sets it
	#animated_sprite.speed_scale = animation_fps / maxf(frames.get_animation_speed(animation_name), 0.001)
	animated_sprite.play(animation_name)
	grenade_pin.emitting = true


func pick_landing_position(from_pos : Vector2) -> Vector2:
	var base_distance : float = maxf(8.0, max_distance + randf_range(-max_distance_random, max_distance_random))

	# No grid yet : throw blind
	if flow_field == null or not flow_field.field_ready:
		var blind_angle : float = pick_throw_angle(0)
		return from_pos + Vector2(cos(blind_angle), sin(blind_angle)) * base_distance

	for attempt : int in landing_attempts:
		var angle : float = pick_throw_angle(attempt)
		var distance : float = maxf(landing_rad_clearance, base_distance * (1.0 - 0.1 * float(attempt)))
		var candidate : Vector2 = from_pos + Vector2(cos(angle), sin(angle)) * distance
		if is_landing_clear(candidate):
			return candidate

	# Built up all around: drop it at the launcher's feet, a drivable cell by
	# definition.
	return from_pos


func pick_throw_angle(attempt : int) -> float:
	if is_nan(throw_angle):
		return randf() * TAU
	# Directed throw: small jitter, widening with each blocked attempt
	return throw_angle + deg_to_rad(randf_range(-direction_jitter_degrees, direction_jitter_degrees)) * float(1 + attempt)


## Center cell plus four cardinal probes at landing_rad_clearance: five array reads,
## zero allocation. is_blocked_world() already returns true outside the map, so
## the map border needs no separate test.
func is_landing_clear(world_pos : Vector2) -> bool:
	if flow_field.is_blocked_world(world_pos):
		return false
	if flow_field.is_blocked_world(world_pos + Vector2(landing_rad_clearance, 0.0)):
		return false
	if flow_field.is_blocked_world(world_pos - Vector2(landing_rad_clearance, 0.0)):
		return false
	if flow_field.is_blocked_world(world_pos + Vector2(0.0, landing_rad_clearance)):
		return false
	if flow_field.is_blocked_world(world_pos - Vector2(0.0, landing_rad_clearance)):
		return false
	return true

func apply_flight(ratio : float) -> void:
	global_position = start_pos.lerp(target_pos, ratio)
	var height : float = sin(ratio * PI)
	animated_sprite.scale = sprite_base_scale * (1.0 + (arc_peak_scale - 1.0) * height)
	animated_sprite.position.y = -arc_peak_lift * height


func on_grenade_landed() -> void:
	animated_sprite.stop()
	animated_sprite.scale = sprite_base_scale
	animated_sprite.position = Vector2.ZERO
	grenade_landed.emit(global_position)
	self.hide()
	explosion()
	
func explosion()-> void:
	if expl_limitor >= 1:
		return
	expl_limitor = 1
	
	var new_explosion : Node2D = explosion_scene.instantiate()
	new_explosion.global_position = self.global_position
	get_node("/root/World/VFX/Explosions").add_child(new_explosion)
	
	_play_explosion_sound()
	camera_2d.screen_shake(8,0.5)
	
	var dealt : int = roundi(grenade_data.dmg.get_value() * damage_multiplier)
	for i in range(targets.size() -1, -1, -1):

		if is_instance_valid(targets[i]):
			if targets[i].is_in_group("ennemies") and "get_damages" in targets[i]:
				var push_direction : Vector2 = targets[i].global_position - global_position   # outward from the blast center
				targets[i].get_damages(dealt, push_direction, knockback_force, grenade_data.death_type)
				grenade_data.total_damages_dealt += dealt

			elif targets[i].is_in_group("explosives") and "chain_explosion" in targets[i]:
				targets[i].chain_explosion(self)
	targets.clear()
	queue_free()


func chain_explosion(from_mine : Node2D) -> void:
	for i in range(targets.size()-1,-1,-1):
		if targets[i] == from_mine:
			targets.remove_at(i)
			break
	await get_tree().create_timer(0.2).timeout
	explosion()


func _on_explosion_animation_finished() -> void:
	targets.clear()
	expl_limitor = 0
	self.queue_free()


func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause
	if flight_tween == null or !flight_tween.is_valid():
		return
	if game_on_pause:
		flight_tween.pause()
		animated_sprite.pause()
	else:
		flight_tween.play()
		animated_sprite.play()


func _on_explosion_area_entered(area: Area2D) -> void:
	if area.is_in_group("ennemies"):
		targets.append(area)


func _on_explosion_area_exited(area: Area2D) -> void:
	if area.is_in_group("ennemies") and targets.has(area):
		for i in range(targets.size()-1,-1,-1):
			if is_instance_valid(targets[i]):
				if targets[i] == area : 
					targets.remove_at(i)


func _on_explosion_area_shape_entered(_area_rid: RID, area: Area2D, _area_shape_index: int, _local_shape_index: int) -> void:
	if area.is_in_group("explosives"):
		targets.append(area.get_parent())


## FMOD event at the explosion position, independent of this node (freed right after).
## Released at once: FMOD destroys the instance when the sound has finished
func _play_explosion_sound() -> void:
	if explosion_event_description == null:
		return
	var explosion_event: FmodEvent = FmodServer.create_event_instance_from_description(explosion_event_description)
	explosion_event.set_2d_attributes(Transform2D(0.0, global_position))
	explosion_event.start()
	explosion_event.release()
