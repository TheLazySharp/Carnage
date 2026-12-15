extends Node2D

@export var mine_data : WeaponData
@export var explosion_scene : PackedScene
var damages : int
var damages_upgrade : int

var current_lvl : int
var max_lvl : int
var expl_limitor : int = 0
var knockback_force : float = 400.0
var targets: Array[Node2D]
var player_trigger_count : int = 0
var damage_multiplier : float = 1.0  # set by the launcher (combo)
var sprite_base_scale : Vector2 = Vector2.ONE  # the flight scales the sprite only, never the areas

@onready var animation_mine: AnimatedSprite2D = $AnimationMine
@onready var explosion_area: Area2D = $ExplosionArea
@onready var camera_2d: Camera2D = $/root/World/Car/Camera2D
@onready var trigger_area: Area2D = $TriggerArea

@export var explosion_event_path: String = "event:/SX/Plr/Weapons/sx_uni_plr_mine_explosion"
var explosion_event_description: FmodEventDescription = null  # cached once: no path lookup per shot
@export var beep_event_path : String = "event:/SX/Plr/Weapons/sx_uni_plr_mine_beep"
@export var beep_delay : float = 0.25  # seconds between the beep and the blast (0 = together)
var beep_event_description : FmodEventDescription = null
var beep_time_left : float = 0.0
var beeping : bool = false
var game_paused : bool = false


func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)

	max_lvl = mine_data.max_level
	
	# FMOD explosion sound: the path is checked once
	if not explosion_event_path.is_empty():
		if FmodServer.check_event_path(explosion_event_path):
			explosion_event_description = FmodServer.get_event(explosion_event_path)
		else:
			push_warning("landmine: unknown FMOD event path '%s'" % explosion_event_path)
	
	damages = int(mine_data.dmg.get_value())
	sprite_base_scale = animation_mine.scale
	beep_event_description = AudioMaster.get_event_description(beep_event_path)
	set_process(false)  # only counts down between the beep and the blast


func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause

## Thrown by the launcher: short fake flight (top-down: the sprite grows then shrinks), armed on landing
func throw_to(target : Vector2, duration : float, scale_peak : float) -> void:
	trigger_area.monitoring = false  # not armed while flying
	var tween : Tween = create_tween()
	tween.tween_property(self, "global_position", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_method(_set_flight_scale.bind(scale_peak), 0.0, 1.0, duration)
	tween.tween_callback(_arm)


func _set_flight_scale(progress : float, scale_peak : float) -> void:
	animation_mine.scale = sprite_base_scale * (1.0 + 4.0 * progress * (1.0 - progress) * scale_peak)


## Landed: an enemy already standing on it is reported as entering, so it can blow up at once
func _arm() -> void:
	animation_mine.scale = sprite_base_scale
	trigger_area.monitoring = true

func explosion()-> void:
	if expl_limitor >= 1:
		return
	expl_limitor = 1
	
	var new_explosion : Node2D = explosion_scene.instantiate()
	new_explosion.global_position = self.global_position
	get_node("/root/World/VFX/Explosions").add_child(new_explosion)
	
	animation_mine.stop()
	animation_mine.hide()
	camera_2d.screen_shake(8,0.5)
	
	var dealt : int = roundi(mine_data.dmg.get_value() * damage_multiplier)
	for i in range(targets.size() -1, -1, -1):
		if is_instance_valid(targets[i]):
			if targets[i].is_in_group("ennemies") and "get_damages" in targets[i]:
				# reminder : func get_damages(damages: int, hit_direction: Vector2 = Vector2.ZERO, knockback_force: float = 0.0, death_type: EnemyManager.Death_Types = DEFAULT) -> void:
				var push_direction : Vector2 = targets[i].global_position - global_position   # outward from the blast center
				targets[i].get_damages(dealt, push_direction, knockback_force, mine_data.death_type)
				mine_data.total_damages_dealt += dealt
			elif targets[i].is_in_group("explosives") and "chain_explosion" in targets[i]:
				targets[i].chain_explosion(self)
	targets.clear()
	trigger_area.set_deferred("monitoring", false)
	trigger_area.set_deferred("monitorable", false)
	explosion_area.set_deferred("monitoring", false)
	explosion_area.set_deferred("monitorable", false)

	# The FMOD sound lives on its own: the mine can go now
	_play_sound_here(explosion_event_description)
	queue_free()


func chain_explosion(from_mine : Node2D) -> void:
	for i in range(targets.size()-1,-1,-1):
		if targets[i] == from_mine:
			targets.remove_at(i)
			break
	#print("explosion from chain")
	await get_tree().create_timer(0.2).timeout
	explosion()


func _on_explosion_animation_finished() -> void:
	targets.clear()
	expl_limitor = 0
	self.queue_free()


func _on_explosion_area_shape_entered(_area_rid: RID, area: Area2D, _area_shape_index: int, _local_shape_index: int) -> void:
	if area.is_in_group("explosives"):
		targets.append(area.get_parent())


func _on_trigger_area_entered(area: Area2D) -> void:
	if area.is_in_group("ennemies") :
		if targets.has(area):
			_start_beep()


func _on_explosion_area_entered(area: Area2D) -> void:
	if area.is_in_group("ennemies"):
		targets.append(area)


func _on_explosion_area_exited(area: Area2D) -> void:
	if area.is_in_group("ennemies") and targets.has(area):
		for i in range(targets.size()-1,-1,-1):
			if is_instance_valid(targets[i]):
				if targets[i] == area : 
					targets.remove_at(i)


## FMOD event at the mine position, independent of this node (freed right after the blast).
## Released at once: FMOD destroys the instance when the sound has finished
func _play_sound_here(description : FmodEventDescription) -> void:
	if description == null:
		return
	var sound_event : FmodEvent = FmodServer.create_event_instance_from_description(description)
	sound_event.set_2d_attributes(Transform2D(0.0, global_position))
	sound_event.start()
	sound_event.release()


## Enemy on the mine: beep first, then the blast after beep_delay (paused with the game)
func _start_beep() -> void:
	if beeping or expl_limitor >= 1:
		return
	beeping = true
	_play_sound_here(beep_event_description)
	if beep_delay <= 0.0:
		explosion()
		return
	beep_time_left = beep_delay
	set_process(true)


func _process(delta : float) -> void:
	if game_paused:
		return
	beep_time_left -= delta
	if beep_time_left <= 0.0:
		set_process(false)
		explosion()
