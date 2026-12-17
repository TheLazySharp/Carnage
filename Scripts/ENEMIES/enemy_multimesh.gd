extends Area2D
class_name Enemy

var enemy : EnemyData

# MAIN STATS
@export_group("MAIN")
var speed: Statistic
var max_life: Statistic
var dmg: Statistic
var impact_force: Statistic
var knockback_friction: Statistic
var drift_hit_dmg: Statistic

@export var nb_xp: int = 1

var night_max_life_boost : float
var night_speed_boost: float
var night_damages_boost : float
var level_life_boost : int
var type : EnemyManager.Enemy_Types

@onready var current_life: int
var is_dead: bool = false
@export var leader: Enemy = null
var is_leader: bool = false
var dormant : bool = false  # pre-spawned final horde: no process, no physics, not rendered until wake()
var horde: Array
var horde_neighbors: Array
var velocity: Vector2 = Vector2.ZERO
## Sprite facing forced by the current state (ZERO = the renderer follows the velocity)
var facing_direction: Vector2 = Vector2.ZERO
@onready var state_machine: Node = $StateMachine
@onready var player: Node2D = null

@onready var hordes_manager: HordeManager = $/root/World/HordesManager

@onready var damage_label_pool: DamageLabelPool = $/root/World/VFX/DamageLabelPool
@onready var blood_impact_pool: BloodImpactPool = $/root/World/VFX/BloodImpactPool
@onready var flow_field: FlowFieldManager = $"/root/World/FlowFieldManager"
#@export var obstacle_probe_margin: float = 12.0 #half size of the sprite
@onready var collectable_pool : CollectablePool = get_node("/root/World/Collectables")
# MULTIMESH
@onready var renderer: EnemiesMultiMeshRenderer = $/root/World/EnemiesMMR2D
var mm_pool: EnemiesMultiMeshRenderer.EnemyTypePool = null # pool dédié au type de cet ennemi
var mm_index: int = -1 # -1 = not registered in mmr2D


# IMPACT ON PLAYER -------------------------------------- TO DO : transform in stats
var night_impact_force_boost : float = 4
var night_knockback_friction_boost : float = 4

@export_group("PHYSICS")
@export var chained_impacts_threshold: float = 200.0 
##impact chained to neighbours impact speed higher than threshold
var knockback_velocity : Vector2 = Vector2.ZERO
var losing_strenght_ratio: float = 0.6 #of impact speed is transfered to neighbours
var night_losing_strenght_boost : float = 2
var side_impact_ratio: float = 0.3
var front_impact_ratio: float = -1.2
var last_move_dir := Vector2.RIGHT
@export var speed_variation: float = 10.0

const JUICE = preload("uid://dbohpdgym7v6q")
## Above this knockback, an undirected death (car kill) keeps the current throw
const DEATH_KEEP_THROW_SPEED_SQ : float = 100.0

## Death animation state names (fallback when the enemy has no matching EnemySpriteState)
const DEFAULT_DEATH_STATE: String = "dead"
const CAR_DEATH_STATE: String = "dead_car"

# ---- AIR THROW (top-down fake flight: scale arc + spin, tuned in JuiceSettings) ----
var air_duration : float = 0.0     # 0 = on the ground
var air_time : float = 0.0
var air_spin_total : float = 0.0   # spin angle reached at landing (rad)
var air_scale : float = 1.0        # read by the renderer
var air_spin_angle : float = 0.0   # read by the renderer
var hit_pause_left : float = 0.0   # car hit-pause: frozen in white flash, then thrown
const AIR_STATE: String = "air"
var playing_air_animation : bool = false              # true while the air throw animation owns the sprite
var requested_animation_state : String = "walk"       # last state asked (state machine / death), applied on landing

const DRIFT_HIT_STATE: String = "thrown"  # non looping: holds its last frame until the burst
## What made a drift hit projectile burst (picks its sound)
enum BurstCause { WALL, ENEMY, OUT_OF_STEAM }

# ---- PERFECT DRIFT HIT (tuned in JuiceSettings) ----
var drift_projectile : bool = false
var drift_query : PhysicsShapeQueryParameters2D = null  # created on the first launch only
var drift_burst_shape : CircleShape2D = null
var drift_trail_fx : Node2D = null
var drift_hit_power : float = 1.0  # car rear bumper multiplier on the burst damages
var drift_pierce : bool = false          # rocket (rear bumper mastery): crosses the enemies instead of bursting on them
var drift_pierced : Array[Enemy] = []    # enemies already hit by this rocket (once each)

@export_group("WALLS PHYSICS")
var near_wall : bool = false
@export var wall_test_distance: float = 24.0
@export var wall_collision_mask: int = 8


@export_group("UI")
@onready var damages_text_pos: Marker2D = get_node("MarkerDamages")
@onready var damage_timer: Timer = $DamageLabelTimer
@onready var damage_timer_on_player: Timer = $DamageTimer_OnPlayer
@onready var damage_flash_timer: Timer = $DamageFlashTimer
@onready var collision_box: CollisionShape2D = $CollisionShape2D
@onready var marker_damages: Marker2D = $MarkerDamages
#@export var blood_particles: PackedScene = null

# GAME
@onready var day_manager: Node = $/root/World/DayManager
var day_is_ended: bool = false
var game_paused := false
var game_over := false

#@onready var bloody_engine: BloodyEngine = $/root/World/Car/BloodyEngine
@onready var blood_shot_pool: BloodShotPool = $/root/World/VFX/BloodShotPool

#PERFS STAGGER
var physics_skip_timer : float = 0
var physics_skip_steps : float = 0.032
var accumululated_delta : float

#NIGHT MODIFIERS
var night_speed_mod : Modifier
var night_dmg_mod : Modifier
var night_life_mod : Modifier

# STATUS (one active at a time: burn, poison, shock, freeze)
const FREEZE_DURATION: float = 3.0
var is_frozen: bool = false          # read by the renderer / state machine to lock facing (= status FREEZE)
var status : EnemyManager.Status = EnemyManager.Status.NONE
var status_time_left : float = 0.0
var status_tick_left : float = 0.0
var status_power : float = 0.0
var status_speed_mod : Modifier = null  # SHOCK slow / FREEZE stop, removed when the status ends
var frost_seed : int = -1  # set by FrostRenderer: -1 = not displayed, otherwise picks the frost variant

#SFX FMOD
const WALL_SPLAT_EVENT : String = "event:/SX/Npc/Zombie/sx_uni_npc_zombie_explosion"
const CHAINED_SPLAT_EVENT : String = "event:/SX/Npc/Zombie/sx_uni_npc_zombie_crushed"
const BURST_SFX_MIN_INTERVAL_MS : int = 40  # a chain reaction in a horde: a rhythm, not a buzz

func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	ItemManager.freeze.connect(_on_freeze)
 
	init_stats()
 
	night_max_life_boost  = enemy.base_night_life_bonus
	night_speed_boost = enemy.base_night_speed_bonus
	night_damages_boost = enemy.base_night_dmg_bonus
	level_life_boost = enemy.level_life_boost
	type = enemy.type
 
	if RoadMapManager.steps_reached > 1:
		max_life.remove_modifier(EnemyManager.max_life_mod)
		max_life.add_modifier(EnemyManager.max_life_mod)
	elif RoadMapManager.steps_reached == 1:
		max_life.add_modifier(EnemyManager.max_life_mod)
 
	current_life = int(max_life.get_value())
 
	night_speed_mod = Modifier.new(night_speed_boost,Modifier.Type.PERCENT_MULT,"day_end_enemy_speed_mod")
	night_dmg_mod = Modifier.new(night_damages_boost,Modifier.Type.PERCENT_MULT,"day_end_enemy_dmg_mod")
	night_life_mod = Modifier.new(night_max_life_boost,Modifier.Type.FLAT,"day_end_enemy_life_mod")
	if !dormant:
		call_deferred("register_to_renderer")
 
func init_stats() -> void:
	speed = Statistic.new(enemy.base_speed)
	max_life = Statistic.new(enemy.base_max_life)
	dmg = Statistic.new(enemy.base_dmg)
	impact_force = Statistic.new(enemy.base_impact_force)
	knockback_friction = Statistic.new(enemy.base_knockback_friction)
	drift_hit_dmg = Statistic.new(enemy.base_drift_hit_dmg)
 
	if enemy.speed_variation > 0.0:
		var variation := randf_range(-enemy.speed_variation, enemy.speed_variation)
		speed.add_modifier(Modifier.new(variation, Modifier.Type.FLAT, "speed variation"))
 
	SignalManager.emit_signal("enemy_stats_init", self)
 
func _process(delta: float) -> void:
	delta = minf(delta, 0.066)
	if game_paused:
		return
	if status != EnemyManager.Status.NONE:
		_update_status(delta)
	if hit_pause_left > 0.0:
		hit_pause_left -= delta
		return  # frozen: no move, no flight, no accumulated delta (no catch-up jump)
	if drift_projectile:
		update_drift_projectile(delta)
		return
	if air_duration > 0.0:
		update_air(delta)
	if is_dead:
		if knockback_velocity.length_squared() > 1.0:
			velocity = knockback_velocity
			var dead_length: float = move_toward(knockback_velocity.length(), 0.0, get_knockback_decel() * delta)
			knockback_velocity = knockback_velocity.normalized() * dead_length
			update_move(delta)
		else:
			knockback_velocity = Vector2.ZERO
			velocity = Vector2.ZERO
		return

	if knockback_velocity.length_squared() > 100:
		velocity = knockback_velocity
		var knockback_length: float = move_toward(knockback_velocity.length(), 0.0, get_knockback_decel() * delta)
		knockback_velocity = knockback_velocity.normalized() * knockback_length

	accumululated_delta += delta
	physics_skip_timer += delta
	if physics_skip_timer < physics_skip_steps:
		return
	physics_skip_timer -= physics_skip_steps

	update_move(accumululated_delta)
	accumululated_delta = 0
	chained_impacts()

func update_move(delta: float) -> void:
	if velocity.length_squared() < 0.01:
		return
	last_move_dir = velocity.normalized()
	if velocity.length_squared() < 0.01:
		return
	var move : Vector2 = velocity * delta
 
	if move.x != 0.0 and flow_field.is_blocked_world(global_position + Vector2(move.x, 0.0)):
		move.x = 0.0
	if move.y != 0.0 and flow_field.is_blocked_world(global_position + Vector2(0.0, move.y)):
		move.y = 0.0
 
	global_position += move
 
func register_to_renderer() -> void:
	if renderer:
		mm_pool = renderer.get_pool(enemy)
		mm_index = mm_pool.register_enemy(self)
 
func get_impact(car_forward: Vector2, car_right: Vector2, player_speed_ratio: float, player_global_pos : Vector2) -> void:
	if air_duration > 0.0 or drift_projectile:
		return  # flying over the ground / thrown by a drift hit: neighbours can't push it
	if car_right == Vector2.ZERO:
		knockback_velocity = car_forward.normalized() * impact_force.get_value() * player_speed_ratio
		return
 
	var impact_on_enemy: Vector2 = global_position - player_global_pos
	var lateral_dot: float = impact_on_enemy.dot(car_right)
	var forward_dot: float = impact_on_enemy.dot(car_forward)
	var impact_is_frontal: bool = abs(lateral_dot) < 30 and forward_dot > 0
 
	var push_direction: Vector2
	if impact_is_frontal:
		var random_side_push: float = 1.0 if randf() > 0.5 else -1.0
		push_direction = car_right * random_side_push * side_impact_ratio + car_forward * (front_impact_ratio)
	else:
		var side: int = sign(lateral_dot)
		push_direction = car_right * side + car_forward * side_impact_ratio
 
	knockback_velocity = push_direction.normalized() * impact_force.get_value() * player_speed_ratio
  
func chained_impacts() -> void:
	if air_duration > 0.0 or knockback_velocity.length_squared() < chained_impacts_threshold * chained_impacts_threshold:
		return
	for i in range(horde_neighbors.size()-1,-1,-1):
		if !is_instance_valid(horde_neighbors[i]):
			continue
		if global_position.distance_squared_to(horde_neighbors[i].global_position) < 900: #30px * 30px
			var push_dir: Vector2 = (horde_neighbors[i].global_position - global_position).normalized()
			var transferred_ratio: float = (knockback_velocity.length() / impact_force.get_value()) * losing_strenght_ratio
			horde_neighbors[i].get_impact(push_dir, Vector2.ZERO, transferred_ratio, global_position)
 
## Single entry point for a car contact: throw first, then hit-pause, then damages.
## Returns false when the hit is ignored (dead / paused / flying) so the car skips its feedback.
func hit_by_car(damages: int, car_velocity: Vector2, car_forward: Vector2, car_position: Vector2, car_speed_ratio: float) -> bool:
	if game_paused or is_dead or air_duration > 0.0 or drift_projectile:
		return false
	apply_car_impact(car_velocity, car_forward, car_position, car_speed_ratio)
	if JUICE.victim_pause_enabled:
		hit_pause_left = JUICE.victim_pause_duration
		flash_damage()  # also on non-lethal bumps below velocity_floor
	if damages > 0:
		get_damages_from_car(damages)
	return true


## Frontal hit at speed -> flung over the car (fake flight).
## Frontal hit, slow -> pushed ahead on the ground. Side hit -> flung sideways.
## Replaces the current knockback so repeated contacts never stack.
func apply_car_impact(car_velocity: Vector2, car_forward: Vector2, car_position: Vector2, car_speed_ratio: float) -> void:
	if !JUICE.enemy_impact_enabled:
		return
	var car_speed: float = car_velocity.length()
	# Motion axis, not facing: drift and reverse throw along the real motion
	var hit_axis: Vector2 = car_velocity / car_speed if car_speed > 1.0 else car_forward
	var hit_right: Vector2 = Vector2(-hit_axis.y, hit_axis.x)

	var to_enemy: Vector2 = global_position - car_position
	var distance: float = to_enemy.length()
	var frontality: float = 1.0
	if distance > 0.01:
		frontality = to_enemy.dot(hit_axis) / distance
	var side: float = signf(to_enemy.dot(hit_right))
	if side == 0.0:
		side = 1.0 if randf() > 0.5 else -1.0

	var direction: Vector2
	var throw_speed: float
	if frontality >= cos(deg_to_rad(JUICE.frontal_cone_deg)):
		if JUICE.air_throw_enabled and car_speed_ratio >= JUICE.air_min_speed_ratio:
			launch_over_car(car_velocity, car_speed_ratio)
			return
		var deflect: float = deg_to_rad(randf_range(JUICE.frontal_deflect_min_deg, JUICE.frontal_deflect_max_deg))
		direction = hit_axis.rotated(deflect * side)
		throw_speed = car_speed * JUICE.frontal_speed_transfer
	else:
		direction = (hit_right * side + hit_axis * JUICE.side_forward_carry).normalized()
		throw_speed = car_speed * JUICE.side_speed_transfer

	throw_speed *= impact_force.get_value() / JUICE.impact_force_reference
	knockback_velocity = direction * maxf(throw_speed, JUICE.min_throw_speed)

## The enemy keeps only a share of the car velocity: the car passes under it
## and it lands behind. Flight is faked by the renderer (scale arc + spin).
func launch_over_car(car_velocity: Vector2, car_speed_ratio: float) -> void:
	var spread: float = deg_to_rad(randf_range(-JUICE.air_spread_deg, JUICE.air_spread_deg))
	knockback_velocity = (car_velocity * JUICE.air_forward_carry).rotated(spread)
	var speed_t: float = clampf(inverse_lerp(JUICE.air_min_speed_ratio, 1.0, car_speed_ratio), 0.0, 1.0)
	air_duration = lerpf(JUICE.air_duration_min, JUICE.air_duration_max, speed_t)
	air_time = 0.0
	var spin_sign: float = 1.0 if randf() > 0.5 else -1.0
	air_spin_total = randf_range(JUICE.air_spin_turns_min, JUICE.air_spin_turns_max) * TAU * spin_sign
	air_spin_angle = 0.0
	air_scale = 1.0
	# Dedicated thrown animation, only if this enemy type has one
	if mm_pool != null and mm_index >= 0 and mm_pool.has_state(AIR_STATE):
		playing_air_animation = true
		mm_pool.set_enemy_state(mm_index, AIR_STATE)


## Scale follows a 0 -> 1 -> 0 arc, spin progresses linearly
func update_air(delta: float) -> void:
	air_time += delta
	var progress: float = air_time / air_duration
	if progress >= 1.0:
		land()
		return
	air_scale = 1.0 + 4.0 * progress * (1.0 - progress) * JUICE.air_scale_peak
	air_spin_angle = air_spin_total * progress


func land() -> void:
	air_duration = 0.0
	air_time = 0.0
	air_scale = 1.0
	knockback_velocity *= JUICE.air_landing_speed_keep
	if is_dead:
		air_spin_angle = air_spin_total   # corpse keeps its landing angle
	else:
		air_spin_angle = 0.0              # alive: renderer faces the car again
	if playing_air_animation:
		playing_air_animation = false
		# Back to the state asked during the flight (car death anim if killed in the air)
		if mm_pool != null and mm_index >= 0:
			mm_pool.set_enemy_state(mm_index, requested_animation_state.to_lower())
	#blow_up(global_position, -knockback_velocity.normalized())
	
	


## Knockback deceleration, reduced while flying
func get_knockback_decel() -> float:
	var decel: float = knockback_friction.get_value()
	if air_duration > 0.0:
		decel *= JUICE.air_friction_ratio
	return decel

func get_damages(damages: int, hit_direction: Vector2 = Vector2.ZERO, knockback_force: float = 0.0, death_type: EnemyManager.DEATH_TYPES = EnemyManager.DEATH_TYPES.DEFAULT) -> void:
	if game_paused or is_dead:
		return
	damage_timer.start()
	current_life -= damages
	SignalManager.emit_signal("weapon_damages", damages)
	flash_damage()
	display_damages(damages)
	apply_knockback(hit_direction, knockback_force)   # impact non létal
	if current_life <= 0:
		current_life = 0
		call_deferred("on_death", hit_direction, knockback_force, death_type)
		return
	
	var shot_rotation: float = hit_direction.angle() if hit_direction != Vector2.ZERO else last_move_dir.angle()
	blood_shot_pool.shoot_blood(global_position, shot_rotation)

 
func get_damages_from_car(damages: int,hit_direction: Vector2 = Vector2.ZERO) -> void:
	if not game_paused:
		damage_timer.start()
		current_life -= damages
		SignalManager.emit_signal("car_damages", damages)
		flash_damage()
		display_damages(damages)
		if current_life <= 0:
			current_life = 0
			call_deferred("on_death", Vector2.ZERO, 0.0, EnemyManager.DEATH_TYPES.CAR)
			#call_deferred("fuel_up")
 
	var hit_rotation: float = hit_direction.angle() if hit_direction != Vector2.ZERO else last_move_dir.angle()
	blood_shot_pool.shoot_blood(global_position, hit_rotation)


func flash_damage() -> void:
	if mm_pool == null or mm_index < 0:
		return
	mm_pool.set_enemy_flash(mm_index, true)
	damage_flash_timer.start()
 
func set_enemy_color(color: Color) -> void:
	if mm_pool == null or mm_index < 0:
		return
	mm_pool.set_enemy_color(mm_index, color)
 
func activate(spawn_position: Vector2) -> void:
	global_position = spawn_position
	current_life = int(max_life.get_value())
	show()
 
## Pre-spawned enemy brought into play: processing, physics, renderer slot, then activation
func wake(spawn_position : Vector2, chase : bool) -> void:
	dormant = false
	global_position = spawn_position
	process_mode = Node.PROCESS_MODE_INHERIT
	register_to_renderer()
	if chase:
		state_machine.state_transition_to("chase")
	activate(spawn_position)

func _on_damage_timer_timeout() -> void:
	damage_timer.stop()
 
func _on_game_paused(game_on_pause: bool) -> void:
	game_paused = game_on_pause
 
#func fuel_up() -> void:
	#bloody_engine.bloody_vaccum()
	#bloody_engine.fuel_up(1)
 
func on_death(death_direction: Vector2 = Vector2.ZERO, death_force: float = 0.0, death_type: EnemyManager.DEATH_TYPES = EnemyManager.DEATH_TYPES.DEFAULT) -> void:
	if is_dead:
		return
	is_dead = true
	drift_projectile = false
	# Frozen when dying: dedicated ice death, whatever the damage type (only if this enemy type has it)
	if status == EnemyManager.Status.FREEZE and mm_pool != null \
			and mm_pool.has_state(EnemyManager.get_death_state_name(EnemyManager.DEATH_TYPES.FREEZE)):
		death_type = EnemyManager.DEATH_TYPES.FREEZE
	# Poisoned when dying: leaves a poison puddle on the ground (to come)
	if status == EnemyManager.Status.POISON:
		SignalManager.poisoned_enemy_died.emit(global_position)
	clear_status()
	if drift_trail_fx != null:
		Vfx.release_loop(drift_trail_fx)
		drift_trail_fx = null
	#cut interractions
	collision_box.set_deferred("disabled", true)
	damage_timer_on_player.stop()
	if state_machine != null:
		state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	# Car hit-pause: keep the white flash, DamageFlashTimer ends it
	if hit_pause_left <= 0.0:
		damage_flash_timer.stop()
		if mm_pool != null and mm_index >= 0:
			mm_pool.set_enemy_flash(mm_index, false)

	# 2. drops
	#XP
	#collectable_pool.spawn_xp(global_position, XPManager.xp_ressources[enemy.xp_type])
	#if enemy.drops_dollar:
		#collectable_pool.spawn_dollar(global_position)

	StatsManager.frags += 1
	SignalManager.emit_signal("new_frag")
	SignalManager.emit_signal("enemy_is_dead", self, self.horde)

	set_process(true)
	process_mode = Node.PROCESS_MODE_INHERIT

	# 3. projection
	# Directed death (weapon): replaces the knockback.
	# Undirected death (car kill): keeps the throw set by hit_by_car() the same frame.
	var keeps_throw: bool = death_direction == Vector2.ZERO and knockback_velocity.length_squared() > DEATH_KEEP_THROW_SPEED_SQ
	if !keeps_throw:
		var push_direction: Vector2 = death_direction if death_direction != Vector2.ZERO else -last_move_dir
		var push_force: float = death_force if death_force > 0.0 else impact_force.get_value() * 0.5
		knockback_velocity = Vector2.ZERO
		apply_knockback(push_direction, push_force)

	# 4. blood vfx
	blow_up(global_position, -knockback_velocity.normalized())

	# 5. dead sprites :
	# Missing death state would never finish the death: fall back to the default one
	var death_state: String = EnemyManager.get_death_state_name(death_type)
	if mm_pool != null and !mm_pool.has_state(death_state):
		death_state = EnemyManager.get_death_state_name(EnemyManager.DEATH_TYPES.DEFAULT)
	set_animation_state(death_state)
	if mm_pool == null or mm_index < 0:
		on_death_finished()

func on_death_finished() -> void:
	mm_index = -1
	mm_pool = null
	queue_free()

func on_coloss_death() -> void :
	#blow_up(global_position)
	collision_box.set_deferred("disabled", true)
 
	unregister_from_renderer()
 
	#SignalManager.emit_signal("enemy_is_dead", self, self.horde)
  
func unregister_from_renderer() -> void:
	if mm_pool and mm_index >= 0:
		mm_pool.unregister_enemy(mm_index)
	mm_index = -1
	mm_pool = null
  
func _on_damage_timer_on_player_timeout() -> void:
	# Frozen: no damage, but the timer keeps running so the hits resume when the freeze ends
	if player == null or status == EnemyManager.Status.FREEZE:
		return
	if "get_damages_from_mob" in player:
		player.get_damages_from_mob(dmg.get_value())
  
func display_damages(damages: int) -> void:
	damage_label_pool.show_damages(damages, marker_damages.global_position)
  
func blow_up(blood_position: Vector2, blood_direction : Vector2)-> void:
	var blood_rotation: float = (blood_direction if blood_direction != Vector2.ZERO else last_move_dir).angle()
	blood_impact_pool.splat_blood(blood_position, blood_rotation)

 
func set_animation_state(state_name: String) -> void:
	requested_animation_state = state_name
	if playing_air_animation:
		return   # flying: the air animation keeps playing, this state is applied on landing
	if mm_pool and mm_index >= 0:
		mm_pool.set_enemy_state(mm_index, state_name.to_lower())
  
## Plays state_name if this enemy type has it, fallback_name otherwise.
## Returns false while the enemy is not registered in the renderer yet (the caller retries later).
func play_animation(state_name: String, fallback_name: String = "walk") -> bool:
	if mm_pool == null or mm_index < 0:
		return false
	var chosen: String = state_name if mm_pool.has_state(state_name) else fallback_name
	if chosen != requested_animation_state:
		set_animation_state(chosen)
	return true

func _on_hitbox_area_entered(area: Area2D) -> void:
	if !area.is_in_group("player") or status ==  EnemyManager.Status.FREEZE:
		return
	player = area.get_parent()
	if "get_damages_from_mob" in player:
		player.get_damages_from_mob(dmg.get_value())
	damage_timer_on_player.start()
  
func _on_hitbox_area_exited(area: Area2D) -> void:
	if !area.is_in_group("player"):
		return
	player = null
	damage_timer_on_player.stop()
 
func _on_damage_flash_timer_timeout() -> void:
	if mm_pool and mm_index >= 0:
		mm_pool.set_enemy_flash(mm_index, false)
	damage_flash_timer.stop()
 
func _on_freeze() -> void :
	if dormant:
		return
	apply_status(EnemyManager.Status.FREEZE, FREEZE_DURATION, 1.0)
 
func get_enemy_stat(stat: EnemyData.Enemy_Stats) -> Statistic:
	match stat:
		EnemyData.Enemy_Stats.SPEED: return speed
		EnemyData.Enemy_Stats.MAX_LIFE: return max_life
		EnemyData.Enemy_Stats.DMG: return dmg
		EnemyData.Enemy_Stats.IMPACT_FORCE: return impact_force
		EnemyData.Enemy_Stats.KNOCKBACK_FRICTION: return knockback_friction
		EnemyData.Enemy_Stats.DRIFT_HIT_DMG: return drift_hit_dmg
	return null

func apply_knockback(direction: Vector2, force: float) -> void:
	if direction == Vector2.ZERO or force <= 0.0:
		return
	knockback_velocity += direction.normalized() * force

## Perfect drift hit: thrown by the car's tail, the enemy flies until it meets an enemy or a wall.
## Returns false when the hit is ignored (the car then skips its feedback)
## can_pierce: false for throws that must stay a classic perfect hit (ram)
func launch_drift_hit(direction: Vector2, power: float = 1.0, can_pierce: bool = true) -> bool:
	if game_paused or is_dead or drift_projectile or air_duration > 0.0:
		return false
	drift_projectile = true
	drift_hit_power = power
	drift_pierce = can_pierce and CarManager.selected_car.rocket_enabled
	drift_pierced.clear()
	knockback_velocity = direction.normalized() * JUICE.drift_hit_throw_speed
	velocity = knockback_velocity
	if state_machine != null:
		state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	facing_direction = -knockback_velocity if JUICE.drift_hit_face_backward else knockback_velocity
	if mm_pool != null and mm_pool.has_state(DRIFT_HIT_STATE):
		set_animation_state(DRIFT_HIT_STATE)
	if JUICE.drift_hit_impact_vfx_enabled:
		_shoot_drift_hit_blood()
	if JUICE.drift_hit_trail_enabled and drift_trail_fx == null:
		drift_trail_fx = Vfx.attach_loop(JUICE.drift_hit_trail_vfx, self)
	flash_damage()
	if JUICE.victim_pause_enabled:
		hit_pause_left = JUICE.victim_pause_duration  # frozen in white, then launched
	if drift_query == null:
		drift_query = PhysicsShapeQueryParameters2D.new()
		drift_query.collide_with_areas = true
		drift_query.collide_with_bodies = false
		drift_query.collision_mask = collision_layer  # enemies share the same layer
		drift_query.exclude = [get_rid()]
		drift_burst_shape = CircleShape2D.new()
	return true

func _shoot_drift_hit_blood() -> void:
	var count : int = maxi(JUICE.drift_hit_blood_shots, 1)
	var base_angle : float = knockback_velocity.angle()
	var spread : float = deg_to_rad(JUICE.drift_hit_blood_spread_deg)
	for i : int in count:
		# Evenly spread across the fan; a single shot goes straight along the throw
		var ratio : float = 0.5 if count == 1 else float(i) / float(count - 1)
		blood_shot_pool.shoot_blood(global_position, base_angle + lerpf(-spread * 0.5, spread * 0.5, ratio))

func update_drift_projectile(delta: float) -> void:
	var move: Vector2 = knockback_velocity * delta
	# Wall ahead: burst against it
	if flow_field.is_blocked_world(global_position + move):
		burst_drift_projectile(BurstCause.WALL)
		return
	global_position += move
	velocity = knockback_velocity
	last_move_dir = knockback_velocity.normalized()
	# Rocket: keeps its speed until a wall (the map is closed). Classic throw: slows down, then bursts on its own
	if !drift_pierce:
		var flight_speed: float = move_toward(knockback_velocity.length(), 0.0, knockback_friction.get_value() * JUICE.drift_hit_friction_ratio * delta)
		knockback_velocity = last_move_dir * flight_speed
		if flight_speed < JUICE.drift_hit_end_speed:
			burst_drift_projectile(BurstCause.OUT_OF_STEAM)
			return
	drift_query.shape = collision_box.shape
	drift_query.transform = Transform2D(0.0, global_position)
	for result: Dictionary in get_world_2d().direct_space_state.intersect_shape(drift_query, 8):
		var other: Enemy = _get_enemy_from_collider(result["collider"])
		# Its own hitbox resolves to itself: skipped
		if other == null or other == self or other.is_dead:
			continue
		if drift_pierce:
			_pierce_enemy(other)
		else:
			# Classic throw: first living enemy touched, burst
			burst_drift_projectile(BurstCause.ENEMY)
			return

## Rocket: an enemy crossed takes the burst damages once, pushed aside of the flight line
func _pierce_enemy(other: Enemy) -> void:
	if drift_pierced.has(other):
		return
	drift_pierced.append(other)
	var side: Vector2 = last_move_dir.orthogonal()
	if (other.global_position - global_position).dot(side) < 0.0:
		side = -side
	other.get_damages(roundi(drift_hit_dmg.get_value() * drift_hit_power), side, JUICE.drift_hit_burst_knockback, EnemyManager.DEATH_TYPES.KNOCKED)
	# Dart charm: each enemy crossed counts as a chained hit
	SignalManager.emit_signal("drift_hit_chained", 1)

## The query returns an enemy's root area or one of its child areas (hitbox): both resolve to the enemy
func _get_enemy_from_collider(collider : Object) -> Enemy:
	var found : Enemy = collider as Enemy
	if found == null:
		var node : Node = collider as Node
		if node != null:
			found = node.get_parent() as Enemy
	return found


func burst_drift_projectile(cause : BurstCause = BurstCause.OUT_OF_STEAM) -> void:
	if !drift_projectile:
		return
	drift_projectile = false
	var flight_dir: Vector2 = last_move_dir
	drift_burst_shape.radius = JUICE.drift_hit_burst_radius
	drift_query.shape = drift_burst_shape
	drift_query.transform = Transform2D(0.0, global_position)
	var victims : Array[Enemy] = []
	# Cop job: the burst arrests the enemies around it (frozen)
	var freeze_time : float = CarManager.selected_car.drift_hit_freeze_duration
	for result: Dictionary in get_world_2d().direct_space_state.intersect_shape(drift_query, 32):
		var victim: Enemy = _get_enemy_from_collider(result["collider"])
		if victim == null or victim == self or victim.is_dead or victims.has(victim):
			continue
		victims.append(victim)
		var push: Vector2 = victim.global_position - global_position
		victim.get_damages(roundi(drift_hit_dmg.get_value() * drift_hit_power), push, JUICE.drift_hit_burst_knockback, EnemyManager.DEATH_TYPES.KNOCKED)
		if freeze_time > 0.0 and victim.current_life > 0:
			victim.apply_status(EnemyManager.Status.FREEZE, freeze_time, 1.0)
	# Dart charm: the burst hit other enemies
	if !victims.is_empty():
		SignalManager.emit_signal("drift_hit_chained",victims.size())
	SignalManager.emit_signal("screen_shake_requested",JUICE.drift_hit_shake, 0.2)
	_play_burst_sfx(cause)
	knockback_velocity = Vector2.ZERO
	current_life = 0
	on_death(flight_dir, 0.0, EnemyManager.DEATH_TYPES.SPLAT)
	
func _play_burst_sfx(cause : BurstCause) -> void:
	var event_path : String
	match cause:
		BurstCause.WALL:
			event_path = WALL_SPLAT_EVENT
		BurstCause.ENEMY:
			event_path = CHAINED_SPLAT_EVENT
		_:
			return
	AudioMaster.play_event_rate_limited(AudioMaster.get_event_description(event_path), BURST_SFX_MIN_INTERVAL_MS)
	
	# ---------------- STATUS ----------------

## One status at a time: the same one refreshes its duration, another one replaces it.
## power: BURN / POISON = damages per tick, SHOCK = slow share (0.85 = 85% slower), FREEZE = unused (full stop)
func apply_status(new_status : EnemyManager.Status, duration : float, power : float) -> void:
	if is_dead or new_status == EnemyManager.Status.NONE:
		return
	if new_status == status:
		status_time_left = maxf(status_time_left, duration)
		status_power = maxf(status_power, power)
		return
	clear_status()
	status = new_status
	status_time_left = duration
	status_power = power
	status_tick_left = EnemyManager.STATUS_TICK.get(status, 0.0)
	if status == EnemyManager.Status.SHOCK:
		status_speed_mod = Modifier.new(-clampf(power, 0.0, 1.0), Modifier.Type.PERCENT_MULT, "status shock")
	elif status == EnemyManager.Status.FREEZE:
		status_speed_mod = Modifier.new(-1.0, Modifier.Type.PERCENT_MULT, "status freeze")
		is_frozen = true
		if renderer != null and renderer.frost_renderer != null:
			renderer.frost_renderer.add_enemy(self)
	if status_speed_mod != null:
		speed.add_modifier(status_speed_mod)
	set_enemy_color(EnemyManager.STATUS_COLORS[status])


func clear_status() -> void:
	if status == EnemyManager.Status.NONE:
		return
	if status_speed_mod != null:
		speed.remove_modifier(status_speed_mod)
		status_speed_mod = null
	status = EnemyManager.Status.NONE
	status_time_left = 0.0
	is_frozen = false
	set_enemy_color(EnemyManager.STATUS_COLORS[EnemyManager.Status.NONE])


func _update_status(delta : float) -> void:
	status_time_left -= delta
	var tick : float = EnemyManager.STATUS_TICK.get(status, 0.0)
	if tick > 0.0:
		status_tick_left -= delta
		if status_tick_left <= 0.0:
			status_tick_left += tick
			_take_status_damage(roundi(status_power), EnemyManager.STATUS_DEATH[status])
	if status_time_left <= 0.0:
		clear_status()


## Damage over time tick: life, damage number and death only.
## No flash, knockback or blood shot: readable and cheap when a whole horde burns
func _take_status_damage(damages : int, death_type : EnemyManager.DEATH_TYPES) -> void:
	if damages <= 0 or is_dead:
		return
	current_life -= damages
	SignalManager.emit_signal("weapon_damages", damages)
	display_damages(damages)
	if current_life <= 0:
		current_life = 0
		call_deferred("on_death", Vector2.ZERO, 0.0, death_type)
