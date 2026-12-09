extends Node2D

const BULLET = preload("uid://doe8o0sd0xuas")

@export var minigun_data: WeaponData
@export var muzzle_flash_count: int = 4  #flashes pool
@export var oval_half_length: float = 24.0
@export var oval_half_width: float = 12.0
@export var oval_center_offset: Vector2 = Vector2.ZERO

@onready var timer: Timer = $FireRate
@onready var fire_point: Marker2D = $FirePoint

@onready var player: CharacterBody2D = $/root/World/Car
@export var shot_event_path : String = "event:/SX/Plr/Weapons/sx_uni_plr_car_machinegun_shot"
var shot_event_description : FmodEventDescription = null


# ---- MAIN STATS -----
var nb_ammo: float
var fire_rate : float

var nb_bullet: = 0
var is_firing: bool = false

var max_bullet_count : int = 400
var bullet_pool : Array[AmmoMG]
var bullet_index : int = 0
var bullet_spread_angle: float = 10
var bonus_bullet: int = 0

var target_pos: Vector2
var assign_target : bool = true
var enemies_in_range : Array[Area2D] = []
var current_target : Area2D = null

var game_paused: bool = false

var angle_step : float = 10

# ---- MANEUVER-DRIVEN FIRE -----
@export var auto_fire: bool = false   # legacy auto-targeting bursts (off: fire on maneuvers only)
@export var sfx_min_interval: float = 0.08  # one shot sound at most every N seconds (no buzz)
#@export var sfx_polyphony: int = 4          # overlapping shot sounds before the oldest is cut

var combo_multiplier: float = 1.0
var salvo: ManeuverSalvo = ManeuverSalvo.new()
var sfx_cooldown: float = 0.0
var muzzle_flashes: Array[MuzzleFlashVFX] = []
var muzzle_flash_index: int = 0

func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	SignalManager.maneuver_performed.connect(_on_maneuver_performed)
	SignalManager.combo_changed.connect(_on_combo_changed)
	SignalManager.maneuver_salvo_repeated.connect(_on_maneuver_performed)

	if FmodServer.check_event_path(shot_event_path):
		shot_event_description = FmodServer.get_event(shot_event_path)
	else:
		push_warning("Minigun: unknown FMOD event " + shot_event_path)
		
	create_bullet_pool(max_bullet_count)
	for i: int in maxi(muzzle_flash_count, 1):
		var muzzle_flash: MuzzleFlashVFX = minigun_data.muzzle_flash.instantiate() as MuzzleFlashVFX
		add_child(muzzle_flash)
		muzzle_flashes.append(muzzle_flash)

	nb_ammo = minigun_data.nb_ammo.get_value()
	timer.wait_time = minigun_data.fire_rate.get_value()
	
	minigun_data.fire_rate.stat_adjusted.connect(_on_fire_rate_modified)

func _process(_delta: float) -> void:
		
	if is_firing and game_paused and !timer.paused:
		timer.paused = true
	
	if is_firing and !game_paused and timer.paused:
		timer.paused = false

	if !minigun_data.weapon_is_active:
		desactivate()

func _physics_process(delta: float) -> void:
	if game_paused:
		return
	sfx_cooldown -= delta
	var due: int = salvo.advance(delta)
	if due == 0:
		return
	var flash_step: int = ceili(float(due) / muzzle_flashes.size())
	var car_rotation: float = player.global_rotation
	var oval_center: Vector2 = player.global_position + oval_center_offset.rotated(car_rotation)
	for i: int in due:
		_fire_salvo_bullet(salvo.next_angle(), oval_center, car_rotation, i % flash_step == 0)
	if sfx_cooldown <= 0.0:
		_play_shot_sound()
		sfx_cooldown = sfx_min_interval

func fire_bullet(p_target_pos : Vector2)-> void :
	var dir : Vector2 = fire_point.global_position.direction_to(p_target_pos)
	var base_angle : float = dir.angle()
	
	var start_offset : float = -((minigun_data.nb_projectile.get_value() - 1) * angle_step) * 0.5
	
	for i in range(minigun_data.nb_projectile.get_value()):
		var bullet_angle : float = base_angle + deg_to_rad(start_offset + i * angle_step)
		var bullet_dir : Vector2 = Vector2.RIGHT.rotated(bullet_angle)
		var bullet : AmmoMG = get_bullet_from_pool()
		bullet.fire(fire_point.global_position, bullet_dir, bullet_angle)
	_play_shot_sound()

func _on_fire_rate_timeout() -> void:
	if game_paused:
		return
	
	if !is_instance_valid(current_target):
		current_target = get_valid_target()
		if current_target == null:
			end_burst()
			return
	
	if nb_bullet < minigun_data.nb_ammo.get_value():
		nb_bullet += 1
		fire_bullet(current_target.global_position)
	else:
		end_burst()

func end_burst() -> void:
	timer.stop()
	is_firing = false
	nb_bullet = 0
	try_start_burst()

func get_bullet_from_pool() -> AmmoMG:
	var bullet : AmmoMG
	if bullet_pool.is_empty():
		print("bullet pool empty")
		create_bullet_pool(1)
		bullet = bullet_pool[0]
	else:
		bullet = bullet_pool[0] 
		bullet_pool.remove_at(0)
	return bullet

func create_bullet_pool(nb_bullets: int) -> void:
	for i in nb_bullets:
		var bullet : AmmoMG = BULLET.instantiate()
		bullet.desactivate()
		get_node("/root/World/Bullets").add_child(bullet)
		bullet_pool.append(bullet)

func add_bullet_to_pool(bullet: AmmoMG) -> void:
	bullet_pool.append(bullet)

func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause

func desactivate() -> void:
	timer.stop()
	is_firing = false
	nb_bullet = 0

func _on_fire_rate_modified(new_value: float) -> void : 
	timer.wait_time = new_value

func _on_range_area_entered(area: Area2D) -> void:
	if area.is_in_group("ennemies"):
		enemies_in_range.append(area)
		try_start_burst()

func _on_range_area_exited(area: Area2D) -> void:
	enemies_in_range.erase(area)

func try_start_burst() -> void:
	if !auto_fire or is_firing or !minigun_data.weapon_is_active or game_paused:
		return
	current_target = get_valid_target()
	if current_target == null:
		return
	is_firing = true
	nb_bullet = 0
	timer.start()

func get_valid_target() -> Area2D:
	for i in range(enemies_in_range.size() - 1, -1, -1):
		if !is_instance_valid(enemies_in_range[i]):
			enemies_in_range.remove_at(i)
	if enemies_in_range.is_empty():
		return null
	return enemies_in_range[0]

func _on_combo_changed(multiplier: float, _combo_count: int) -> void:
	combo_multiplier = multiplier

func _on_maneuver_performed(maneuver_type: ManeuverManager.Type, intensity: float, drift_level: int, is_amplified: bool, attack_angle: float) -> void:
	if !minigun_data.weapon_is_active or game_paused or LoadoutManager.get_weapon(maneuver_type) != minigun_data:
		return
	salvo.start(minigun_data, maneuver_type, intensity, drift_level, is_amplified, attack_angle, combo_multiplier)

func _fire_salvo_bullet(angle: float, oval_center: Vector2, car_rotation: float, with_flash: bool) -> void:
	var direction: Vector2 = Vector2.RIGHT.rotated(angle)
	var start_position: Vector2 = oval_center + _get_oval_offset(angle - car_rotation).rotated(car_rotation)
	var bullet: AmmoMG = get_bullet_from_pool()
	bullet.fire(start_position, direction, angle, salvo.damage_multiplier)
	if with_flash:
		_play_muzzle_flash(start_position, angle)


func _get_oval_offset(local_angle: float) -> Vector2:
	var local_direction: Vector2 = Vector2.RIGHT.rotated(local_angle)
	var x_ratio: float = local_direction.x / maxf(oval_half_length, 1.0)
	var y_ratio: float = local_direction.y / maxf(oval_half_width, 1.0)
	return local_direction / sqrt(x_ratio * x_ratio + y_ratio * y_ratio)

func _play_muzzle_flash(start_position: Vector2, angle: float) -> void:
	var muzzle_flash: MuzzleFlashVFX = muzzle_flashes[muzzle_flash_index]
	muzzle_flash_index = (muzzle_flash_index + 1) % muzzle_flashes.size()
	muzzle_flash.activate(start_position, angle)


func _play_shot_sound() -> void:
	if shot_event_description == null:
		return
	FmodServer.play_one_shot_using_event_description(shot_event_description)
