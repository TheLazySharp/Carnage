extends CharacterBody2D

var player : CarData

@onready var car_sprite : Sprite2D = $CarSprite

# ---------------- CAR DATA ----------------
@export_group("Driving")
## input opposing the motion brakes this much harder (arcade)
@export var brake_multiplier : float = 3.0  
## rotation floor while drifting: fast spins even at low speed
@export var drift_min_steer_factor : float = 0.4
## Steering without throttle below this speed makes the car crawl (px/s)
@export var creep_speed : float = 60.0
## How fast the crawl speed is reached (px/s²)
@export var creep_accel : float = 200.0

@export_group("Charms")
@export var second_life_invincibility : float = 2.0    # seconds of invincibility after the revival
@export var second_life_blink_interval : float = 0.15  # one flash every N seconds while invincible
@export var second_life_slowmo_duration : float = 0.6  # real seconds of slow motion
@export var second_life_slowmo_scale : float = 0.3     # game speed during the slow motion
@export var ram_cone_deg : float = 30.0         # front bumper mastery: half angle of the frontal cone
@export var ram_min_speed_ratio : float = 0.5   # share of the max speed needed (moving forward)
@export var overdrive_target_types : Array[EnemyManager.Enemy_Types] = [EnemyManager.Enemy_Types.COMMON]

var is_dashing : bool = false #overdrive charm use


# ---------------- SFX (FMOD one-shots, paths copied from the Fmod Explorer) ----------------
const DAMAGE_EVENT : String = "event:/SX/Plr/Car/sx_uni_plr_car_damage"
const DEATH_EVENT : String = "event:/SX/Plr/Car/sx_uni_plr_car_explosion"
const DRIFT_HIT_EVENT : String = "event:/SX/Npc/Zombie/sx_uni_npc_zombie_punch_in_the_air"
const CAR_HIT_EVENT : String = "event:/SX/Plr/Car/sx_uni_plr_car_hit"
const AIR_THROW_EVENT : String = "event:/SX/Npc/Zombie/sx_uni_npc_zombie_throw_in_the_air"
const INVINCIBLE_EVENT : String = "event:/SX/Plr/Car/sx_uni_plr_car_invincible"  # loop while invincible
const FMOD_STOP_ALLOW_FADEOUT : int = 0  # FMOD_STUDIO_STOP_ALLOWFADEOUT
const FMOD_STOP_IMMEDIATE : int = 1      # FMOD_STUDIO_STOP_IMMEDIATE
const DRIFT_HIT_SFX_MIN_INTERVAL : float = 0.08  # several enemies in one swipe: one sound, not a buzz
const DAMAGE_SFX_MIN_INTERVAL : float = 0.1      # stuck in a horde: a rhythm, not a buzz

@onready var engine_sfx_player : Node = $Audio/Engine
var damage_sound : FmodEventDescription = null
var death_sound : FmodEventDescription = null
var drift_hit_sound : FmodEventDescription = null
var car_hit_sound : FmodEventDescription = null
var air_throw_sound : FmodEventDescription = null
var invincible_loop : FmodEvent = null
var invincible_loop_playing : bool = false
var last_damage_sfx_time : float = -1000.0
var last_drift_hit_sfx_time : float = -1000.0
var last_car_hit_sfx_time : float = -1000.0
var last_air_throw_sfx_time : float = -1000.0
var last_car_hit_shake_time : float = -1000.0


# ---------------- SKID ----------------
@export_group("Visuals")
@export var rear_left : Marker2D
@export var rear_right : Marker2D
@export var rear_left_burn_anim : AnimatedSprite2D
@export var rear_right_burn_anim : AnimatedSprite2D
@export var drivin_smoke_r_2 : CPUParticles2D
@export var drivin_smoke_l_2 : CPUParticles2D

var drifting : bool = false
var braking : bool = false
var angular_speed : float = 0.0  #read by the perfect drift hit

# ---------------- COMPONENTS ----------------
@onready var drift_manager : Node2D = $DriftManager
@onready var bloody_engine : Node2D = $BloodyEngine
@onready var burnout_manager : BurnoutManager = $BurnoutManager
@onready var dash_manager : DashManager = $DashManager
@onready var sprite_fx : SpriteFXManager = $SpriteFX
@onready var collect_zone: CollisionShape2D = $CollectZone/CollectZone

# Signals
signal burnout_ok(burnout : bool)
signal revving(revving : bool)
signal dashing
signal dash_end
signal wall_impact(impact_speed : float)

# ---------------- COLLISION / TIMERS ----------------
@onready var collision_shape : CollisionShape2D = $CollisionShape
@onready var taking_damages : Timer = $TakingDamages

# ---------------- GAME ----------------
signal game_over(game_is_over : bool)
signal start_time(game_start : bool)
signal engine_ignited
var game_is_over : bool = false
var game_paused : bool = false
var is_taking_damages : bool = false
var can_drive : bool = false
var forward_only : bool = false

# ---------------- VFX ----------------
@onready var car_explosion : AnimatedSprite2D = $VFX/CarExplosion
@onready var sparkles : CPUParticles2D = $VFX/Sparkles
@onready var flash : AnimationPlayer = $CarSprite/Flash

# ---------------- INVINCIBILITY ----------------
var invincibility_tween : Tween = null
var glow_sprite : Sprite2D = null



# ---------------- AUTOPILOT ----------------
enum AutopilotState { NONE, ZOOM, DRIVE, EXIT }
var autopilot_state : AutopilotState = AutopilotState.NONE
var autopilot_speed : float = 0.0
var autopilot_exit_accel : float = 800.0

# ---------------- CONSTANTS ----------------
const WALL_BOUNCE_DAMP : float = 0.9
const WALL_ALIGN_LERP : float = 0.3
const WALL_ROTATION_SPEED : float = 5.0
const MIN_STEER_FACTOR : float = 0.25
const WALL_IMPACT_MIN_SPEED : float = 80.0  # min frontal speed component to emit wall_impact
const WALL_GLANCE_DAMP : float = 1.0   # damp at grazing angle (no speed loss)
const JUICE = preload("uid://dbohpdgym7v6q")
var drift_locked : bool = false  # set on wall hit, cleared when the drift key is released
var enemy_hit_frame : int = -1            # physics frame of the current slowdown budget
var enemy_hit_loss_budget : float = 0.0   # speed share still losable this frame

# ---------------- MOB DAMAGES ----------------
const MOB_DMG_SPEED_RATIO : float = 0.35     # below this share of max speed, mobs can hurt the car
const REAL_SPEED_SMOOTHING : float = 10.0    # higher = reacts faster to speed changes
var real_speed : float = 0.0                 # smoothed actual displacement speed (px/s)
var last_position : Vector2 = Vector2.ZERO

# ---------------- DEBUG ----------------
#@export var debug_drive_mode : bool = false  # drop the car scene in a map test scene: driving only
@export_group("Debug")
@export var debug_car_data : CarData = null  # CarData used when launching outside the normal game flow


func _input(event : InputEvent) -> void:
	if event.is_action_pressed("dash") and !game_paused:
		dash_manager.try_dash()

func _ready() -> void:
	add_to_group("player")  # used by the camera to find the car
	last_position = global_position  # avoids a speed spike on the first frame
	if GameMaster.is_debug():
		_ready_debug()
		return
	player = CarManager.selected_car

	SignalManager.game_paused.connect(_on_game_paused)
	SignalManager.start_autopilot_transition.connect(_on_autopilot_transition_start)
	SignalManager.end_autopilot_transition.connect(_on_exit_transition)
	SignalManager.autopilot_zoom_completed.connect(_on_zoom_complete)
	SignalManager.player_invincible.connect(_on_invincible)
	SignalManager.second_life_triggered.connect(_on_second_life_triggered)
	SignalManager.engine_started.connect(_on_start_engine_finished)
	ItemManager.repair.connect(_on_repair_picked_up)


	# COMPONENTS
	drift_manager.init_drift(self, player, rear_left, rear_right)
	burnout_manager.init_burnout(rear_left_burn_anim, rear_right_burn_anim)
	burnout_manager.rev_changed.connect(func(is_revving : bool) -> void: revving.emit(is_revving))
	burnout_manager.burnout_ended.connect(func() -> void: burnout_ok.emit(false))
	burnout_manager.burnout_launched.connect(_on_burnout_launched)
	dash_manager.init_dash(self, player,SurvivorsManager.on_board_survivors[0])
	dash_manager.dash_started.connect(func() -> void:
		is_dashing = true
		dashing.emit())
	dash_manager.dash_ended.connect(func() -> void:
		is_dashing = false
		dash_end.emit())
	sprite_fx.init_fx(self, car_sprite, dash_manager)

	# FUEL
	bloody_engine.init_bloody_engine(player, car_sprite, dash_manager)

	# AUDIO
	_resolve_sounds()
	AudioMaster.register_listener(self)  # the FMOD listener is on the car: one-shots play here

	# VFX
	car_sprite.texture = player.car_sprite

	# LIFE
	if TimeManager.current_day == 1:
		player.current_life = int(player.max_life.get_value())

	if visible:
		engine_ignited.emit()
	
	# JOBS
	#Hunter
	collect_zone.shape.radius = player.collect_radius.get_value()


func _physics_process(delta : float) -> void:
	if game_paused or !can_drive or game_is_over:
		return

	match autopilot_state:
		AutopilotState.NONE:
			_process_player_inputs(delta)
		AutopilotState.ZOOM:
			_process_autopilot_zoom(delta)
		AutopilotState.DRIVE:
			_process_autopilot_drive(delta)
		AutopilotState.EXIT:
			_process_autopilot_exit(delta)

	# Actual speed from real displacement (walls and horde slowdown included), smoothed
	var frame_speed : float = global_position.distance_to(last_position) / delta
	last_position = global_position
	real_speed = lerpf(real_speed, frame_speed, minf(REAL_SPEED_SMOOTHING * delta, 1.0))


func _process_player_inputs(delta : float) -> void:
	engine_sfx_player.update_engine_sfx(velocity.length(), burnout_manager.is_revving())
	dash_manager.update_dash(delta)

	var forward : Vector2 = Vector2.RIGHT.rotated(rotation)
	var lateral : Vector2 = forward.rotated(PI / 2)

	# ----------------- INPUTS -----------------
	var throttle : float = Input.get_action_strength("accelerate")
	if throttle == 0.0:
		throttle = -Input.get_action_strength("back")
	var steer : float = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	
	if drift_locked and !Input.is_action_pressed("drift"):
		drift_locked = false  # key released: drifting is allowed again
	drifting = !drift_locked and Input.is_action_pressed("drift") and throttle > 0.0

	if forward_only:
		throttle = maxf(throttle, 0.0)
		steer = 0.0
		drifting = false

	player.drifting = drifting

	# ----------------- BURNOUT / REV -----------------
	throttle = burnout_manager.process_burnout(delta, throttle, velocity.length())

	# ----------------- ACCELERATION -----------------
	braking = throttle * velocity.dot(forward) < 0.0
	if throttle != 0.0:
		var accel_force : float = player.acceleration.get_value()
		# Braking: the input opposes the current motion -> much stronger force.
		# Not while drifting: a spin moves backward for a moment and must keep its momentum
		if !drifting and braking:
			accel_force *= brake_multiplier
		velocity += forward * throttle * accel_force * delta
	else:
		var forward_speed : float = velocity.dot(forward)
		if steer != 0.0 and absf(forward_speed) < creep_speed and !burnout_manager.is_revving():
			# Steering at a standstill: the car crawls instead of staying still
			var creep_dir : float = -1.0 if forward_speed < -1.0 else 1.0
			velocity = velocity.move_toward(forward * creep_dir * creep_speed * absf(steer), creep_accel * delta)
		elif !dash_manager.is_dashing:
			# No friction while dashing: the boost keeps all its push
			velocity = velocity.move_toward(Vector2.ZERO, player.friction * delta)

	velocity = velocity.limit_length(player.unscaled_speed())

	# ----------------- ROTATION -----------------
	var speed : float = velocity.dot(forward)
	# Outside drift and rev, rotation follows the speed (constant turning radius, like a real car):
	# no more spinning on the spot. The rev keeps its floor for the donut
	var min_steer : float = MIN_STEER_FACTOR if burnout_manager.is_revving() else 0.0
	if drifting:
		min_steer = drift_min_steer_factor
	var steer_factor : float = clampf(absf(speed) / player.unscaled_speed(), min_steer, 1.0)

	if drifting:
		steer *= player.drift_turn_bonus.get_value()
	elif drift_manager.is_sliding():
		# Auto-slide behaves like a lighter manual drift:
		# extra rotation + low grip -> the rear steps out and the car takes an angle
		steer *= drift_manager.get_slide_turn_bonus()

	angular_speed = steer * player.turn_speed * steer_factor
	rotation += angular_speed * delta

	var forward_velocity : Vector2 = forward * velocity.dot(forward)
	var lateral_velocity : Vector2 = lateral * velocity.dot(lateral)

	velocity = drift_manager.update_drift(delta, drifting, forward_velocity, lateral_velocity, forward, velocity)

	# ----------------- COLLISION -----------------
	var motion : Vector2 = velocity * delta
	var collision : KinematicCollision2D = move_and_collide(motion)
	if collision:
		var collider : Node = collision.get_collider() as Node
		if collider and collider.is_in_group("walls"):
			_handle_wall_collision(collision, forward, delta)

	# ----------------- VFX -----------------
	if Input.is_action_pressed("accelerate") and (Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_right")) :
		play_drivin_smokes()


func _handle_wall_collision(collision : KinematicCollision2D, forward : Vector2, delta : float) -> void:
	var n : Vector2 = collision.get_normal()

	# Speed component going into the wall (before damping)
	var impact_speed : float = maxf(-velocity.dot(n), 0.0)
	if impact_speed >= WALL_IMPACT_MIN_SPEED:
		wall_impact.emit(impact_speed)
		# Thump proportional to the impact
		var impact_ratio : float = clampf(impact_speed / player.unscaled_speed(), 0.0, 1.0)
		Haptics.pulse(0.3 * impact_ratio, 0.8 * impact_ratio, 0.15)

	# Angle-proportional damping: grazing hits keep their speed,
	# head-on hits lose up to (1 - WALL_BOUNCE_DAMP)
	var into_wall : float = 0.0
	if velocity.length_squared() > 0.01:
		into_wall = clampf(-velocity.normalized().dot(n), 0.0, 1.0)
	var damp : float = lerpf(WALL_GLANCE_DAMP, WALL_BOUNCE_DAMP, into_wall)
	velocity = velocity.slide(n) * damp

	var wall_tan : Vector2 = Vector2(-n.y, n.x)
	var is_moving_forward : bool = velocity.dot(forward) > 0.0
	if velocity.dot(wall_tan) < 0.0:
		wall_tan = -wall_tan

	var new_speed : float = velocity.length()
	if new_speed > 0.01:
		velocity = velocity.normalized().lerp(wall_tan, WALL_ALIGN_LERP) * new_speed

	var target_rotation : float = wall_tan.angle()
	if !is_moving_forward:
		target_rotation += PI
	rotation = lerp_angle(rotation, target_rotation, WALL_ROTATION_SPEED * delta)

	# Consume the motion lost to the impact: slide the remainder along the wall
	# so the car keeps moving on the same frame instead of freezing
	var remainder : Vector2 = collision.get_remainder().slide(n)
	if remainder != Vector2.ZERO:
		var second : KinematicCollision2D = move_and_collide(remainder)
		if second:
			velocity = velocity.slide(second.get_normal()) * damp

	if drifting:
		SignalManager.wall_collision.emit()
		if player.wall_keeps_drift: # Hammer charm
			return
		drifting = false
		drift_locked = true  # drift stays dead until the key is released (see fix 2)
		drift_manager.force_stop_skid()

## Burnout launch: straight to top speed, then a timed dash
func _on_burnout_launched() -> void:
	velocity = Vector2.RIGHT.rotated(rotation) * player.unscaled_speed()
	dash_manager.try_timed_dash()

# ---------------- AUTOPILOT ----------------
func _process_autopilot_zoom(delta : float) -> void:
	var forward : Vector2 = Vector2.RIGHT.rotated(rotation)
	velocity = velocity.move_toward(forward * player.unscaled_speed(), 60.0 * delta)
	move_and_collide(velocity * delta)
	engine_sfx_player.update_engine_sfx(velocity.length(), false)


func _process_autopilot_drive(delta : float) -> void:
	rotation = lerp_angle(rotation, 0.0, 3.0 * delta)
	autopilot_speed = move_toward(autopilot_speed, player.unscaled_speed(), player.acceleration.get_value() * delta)
	velocity = (Vector2.RIGHT * autopilot_speed).limit_length(player.unscaled_speed())
	move_and_collide(velocity * delta)
	engine_sfx_player.update_engine_sfx(velocity.length(), false)


func _process_autopilot_exit(delta : float) -> void:
	rotation = lerp_angle(rotation, 0.0, 5.0 * delta)
	autopilot_speed += autopilot_exit_accel * delta
	velocity = (Vector2.RIGHT * autopilot_speed).limit_length(player.unscaled_speed() + 30.0)
	move_and_collide(velocity * delta)
	engine_sfx_player.update_engine_sfx(velocity.length(), false)


func _on_autopilot_transition_start() -> void:
	autopilot_state = AutopilotState.ZOOM
	autopilot_speed = velocity.length()
	braking = false

func _on_zoom_complete() -> void:
	autopilot_state = AutopilotState.DRIVE


func _on_exit_transition() -> void:
	autopilot_state = AutopilotState.EXIT
	await get_tree().create_timer(2.0).timeout
	SceneManager.load_level(SceneManager.SCENES.ROADMAP)


# ---------------- DAMAGES / LIFE ----------------
func get_damages_from_mob(damages_on_player : int) -> void:
	if player.invincible or game_paused or game_is_over:
		return
	# Mobs only hurt the car once it has been slowed down enough (stuck in a horde, against a wall...)
	if real_speed >= player.unscaled_speed() * MOB_DMG_SPEED_RATIO:
		return

	is_taking_damages = true
	#player.current_life = maxi(player.current_life - damages_on_player, 0)
	sparkles.emitting = true
	damages_sfx()
	flash.play("flash")
	taking_damages.start()
	emit_life_changed(- damages_on_player)
	SignalManager.emit_signal("car_blood_loss", damages_on_player)


func get_damages(damages_on_player : int) -> void:
	if player.invincible or game_paused or game_is_over:
		return

	#player.current_life = maxi(player.current_life - damages_on_player, 0)
	sparkles.emitting = true
	flash.play("flash")
	emit_life_changed(- damages_on_player)
	SignalManager.emit_signal("car_blood_loss", damages_on_player)


func emit_life_changed(life_change : int) -> void:
	SignalManager.emit_signal("car_blood_changed",life_change)


func _on_repair_picked_up(repair_amount : int) -> void:
	emit_life_changed(repair_amount)


func on_death() -> void:
	can_drive = false
	is_taking_damages = false
	WeaponsManager.activate_weapons(false)
	dash_manager.end_dash()
	bloody_engine.set_process(false)
	car_sprite.modulate = Color.WHITE
	stop_invincibility_vfx()
	_play_invincible_loop(false)
	car_sprite.hide()
	drift_manager.force_stop_skid()
	collision_shape.set_deferred("disabled", true)
	car_explosion.play("Explosion")
	AudioMaster.play_event(death_sound)
	SignalManager.screen_shake_requested.emit(15.0, 1.0)
	game_is_over = true
	SignalManager.game_is_over.emit(game_is_over)
	await get_tree().create_timer(2).timeout
	game_over.emit(game_is_over)
	queue_free()


func _on_taking_damages_timeout() -> void:
	is_taking_damages = false


func _on_hitbox_area_entered(area : Area2D) -> void:
	if game_paused or !area.is_in_group("ennemies"):
		return
	var hit_enemy : Enemy = area as Enemy
	if hit_enemy == null:
		return
	# Tail swipe while drifting: the enemy becomes a projectile, the car keeps its speed
	if _is_perfect_drift_hit(hit_enemy):
		_perfect_drift_hit(hit_enemy)
		return
	# Front bumper mastery: frontal hit at speed, thrown ahead (classic perfect hit, never a rocket)
	if _is_ram_hit(hit_enemy):
		_throw_enemy(hit_enemy, velocity, false)
		return
	var overdrive_kill : bool = _is_overdrive_kill(hit_enemy)
	var damages : int = 0
	if overdrive_kill:
		damages = maxi(roundi(player.dmg.get_value()), hit_enemy.current_life)
		StatsManager.total_car_dmg += damages
	elif velocity.length() >= player.velocity_floor:
		damages = roundi(player.dmg.get_value())
		StatsManager.total_car_dmg += damages
	var forward : Vector2 = Vector2.RIGHT.rotated(rotation)
	var speed_ratio : float = velocity.length() / player.unscaled_speed()
	if hit_enemy.hit_by_car(damages, velocity, forward, global_position, speed_ratio):
		if !overdrive_kill:
			_apply_enemy_hit_slowdown()
		sprite_fx.car_hit_kick(hit_enemy.global_position, speed_ratio)
		JuiceManager.on_car_hit(speed_ratio)
		_car_hit_feedback(hit_enemy.air_duration > 0.0, speed_ratio)

## Each hit costs a bit of speed, capped per physics frame:
## ploughing into 15 zombies at once costs the same as 3
func _apply_enemy_hit_slowdown() -> void:
	if !JUICE.car_slowdown_enabled:
		return
	var frame : int = Engine.get_physics_frames()
	if frame != enemy_hit_frame:
		enemy_hit_frame = frame
		enemy_hit_loss_budget = JUICE.car_max_speed_loss_per_frame
	var loss : float = minf(JUICE.car_speed_loss_per_hit, enemy_hit_loss_budget)
	if loss <= 0.0:
		return
	enemy_hit_loss_budget -= loss
	velocity *= 1.0 - loss

## Sound + shake of a standard car hit, rate limited: a horde gives a rhythm, not a buzz
func _car_hit_feedback(thrown_in_air : bool, speed_ratio : float) -> void:
	var now : float = Time.get_ticks_msec() / 1000.0
	if thrown_in_air:
		_play_air_throw_sfx()
	elif now - last_car_hit_sfx_time >= JUICE.car_hit_sfx_min_interval:
		last_car_hit_sfx_time = now
		AudioMaster.play_event(car_hit_sound)
	# One shared shake limiter, the air throw shakes harder
	if now - last_car_hit_shake_time < JUICE.car_hit_shake_min_interval:
		return
	last_car_hit_shake_time = now
	if thrown_in_air:
		SignalManager.screen_shake_requested.emit(JUICE.air_throw_shake, JUICE.air_throw_shake_time)
	else:
		SignalManager.screen_shake_requested.emit(JUICE.car_hit_shake * clampf(speed_ratio, 0.3, 1.0), JUICE.car_hit_shake_time)


## Rear of the car + drifting (or catching grip) + fast enough + spinning fast
func _is_perfect_drift_hit(hit_enemy : Enemy) -> bool:
	if !JUICE.drift_hit_enabled:
		return false
	if !drifting and !drift_manager.is_recovering():
		return false
	if velocity.length() < player.unscaled_speed() * JUICE.drift_hit_min_speed_ratio:
		return false
	if absf(angular_speed) < deg_to_rad(JUICE.drift_hit_min_spin_deg):
		return false
	var forward : Vector2 = Vector2.RIGHT.rotated(rotation)
	return (hit_enemy.global_position - global_position).dot(forward) < 0.0


func _perfect_drift_hit(hit_enemy : Enemy) -> void:

	var offset : Vector2 = hit_enemy.global_position - global_position
	var tail_velocity : Vector2 = velocity + Vector2(-offset.y, offset.x) * angular_speed
	var direction : Vector2 = tail_velocity if tail_velocity.length_squared() > 1.0 else offset
	if _throw_enemy(hit_enemy, direction, true):
		SignalManager.perfect_drift_hit.emit(hit_enemy.global_position)


func _is_ram_hit(hit_enemy : Enemy) -> bool:
	if !player.ram_enabled:
		return false
	var forward : Vector2 = Vector2.RIGHT.rotated(rotation)
	if velocity.dot(forward) < player.unscaled_speed() * ram_min_speed_ratio:
		return false
	var to_enemy : Vector2 = hit_enemy.global_position - global_position
	if to_enemy.length_squared() < 0.01:
		return false
	return to_enemy.normalized().dot(forward) >= cos(deg_to_rad(ram_cone_deg))

func _is_overdrive_kill(hit_enemy : Enemy) -> bool:
	return player.overdrive_enabled and is_dashing and overdrive_target_types.has(hit_enemy.type)

func _throw_enemy(hit_enemy : Enemy, direction : Vector2, can_pierce : bool) -> bool:
	if !hit_enemy.launch_drift_hit(direction, player.drift_hit_power.get_value(), can_pierce):
		return false
	# Every hit: sprite kick and sound
	sprite_fx.car_hit_kick(hit_enemy.global_position, 1.0)
	_play_drift_hit_sfx()
	_play_air_throw_sfx()  # perfect hit and ram: the enemy is sent flying too
	# Time and camera effects: once per cooldown, never chained inside a horde
	if JuiceManager.try_drift_hit_juice():
		JuiceManager.hit_stop(JUICE.drift_hit_stop_duration)
		SignalManager.screen_shake_requested.emit(JUICE.drift_hit_launch_shake, 0.25)
		Haptics.pulse(0.4, 1.0, 0.15)
		SignalManager.drift_hit_juice.emit(hit_enemy.global_position)
	return true


func _play_drift_hit_sfx() -> void:
	var now : float = Time.get_ticks_msec() / 1000.0
	if now - last_drift_hit_sfx_time < DRIFT_HIT_SFX_MIN_INTERVAL:
		return
	last_drift_hit_sfx_time = now
	AudioMaster.play_event(drift_hit_sound)



## Enemy sent flying (air throw, perfect hit, ram): one shared limiter, a horde gives a rhythm, not a buzz
func _play_air_throw_sfx() -> void:
	var now : float = Time.get_ticks_msec() / 1000.0
	if now - last_air_throw_sfx_time < JUICE.car_hit_sfx_min_interval:
		return
	last_air_throw_sfx_time = now
	AudioMaster.play_event(air_throw_sound)

# ---------------- GAME STATE ----------------
func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause
	if invincible_loop != null:
		invincible_loop.set_paused(game_on_pause)


func _on_start_engine_finished() -> void:
	if can_drive:
		return  # once per raid, whatever triggers it
	can_drive = true
	start_time.emit(can_drive)
	SignalManager.start_timer.emit()
	WeaponsManager.activate_weapons(true)


func _on_full_command(full_command : bool) -> void:
	if !full_command:
		can_drive = false


func _on_forward_only(car_only_forward : bool) -> void:
	forward_only = car_only_forward


# ---------------- SFX / VFX HELPERS ----------------
func damages_sfx() -> void:
	if game_paused or game_is_over:
		return
	var now : float = Time.get_ticks_msec() / 1000.0
	if now - last_damage_sfx_time < DAMAGE_SFX_MIN_INTERVAL:
		return
	last_damage_sfx_time = now
	AudioMaster.play_event(damage_sound)


## Every car event resolved once: each sound is then a direct call
func _resolve_sounds() -> void:
	damage_sound = AudioMaster.get_event_description(DAMAGE_EVENT)
	death_sound = AudioMaster.get_event_description(DEATH_EVENT)
	drift_hit_sound = AudioMaster.get_event_description(DRIFT_HIT_EVENT)
	car_hit_sound = AudioMaster.get_event_description(CAR_HIT_EVENT)
	air_throw_sound = AudioMaster.get_event_description(AIR_THROW_EVENT)
	# One persistent loop instance, started and stopped with the invincibility
	var invincible_description : FmodEventDescription = AudioMaster.get_event_description(INVINCIBLE_EVENT)
	if invincible_description != null:
		invincible_loop = FmodServer.create_event_instance_from_description(invincible_description)


func play_drivin_smokes() -> void:
	if game_paused or game_is_over:
		return
	drivin_smoke_r_2.emitting = true
	drivin_smoke_l_2.emitting = true


func get_drift_factor() -> float:
	return drift_manager.get_drift_factor()


func _on_invincible(player_invincible : bool) -> void:
	if player_invincible:
		start_invincibility_vfx()
	else:
		stop_invincibility_vfx()
	_play_invincible_loop(player_invincible)


func start_invincibility_vfx() -> void:
	if glow_sprite == null:
		glow_sprite = Sprite2D.new()
		glow_sprite.offset = car_sprite.offset
		glow_sprite.flip_h = car_sprite.flip_h
		glow_sprite.flip_v = car_sprite.flip_v
		glow_sprite.texture = car_sprite.texture
		glow_sprite.light_mask = car_sprite.light_mask
		var mat : CanvasItemMaterial = CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow_sprite.material = mat
		glow_sprite.z_index = car_sprite.z_index - 1
		glow_sprite.scale = Vector2.ONE * 1.15  # a bit bigger than the car: the edges show, the glow blooms from them
		car_sprite.add_child(glow_sprite)

	if invincibility_tween:
		invincibility_tween.kill()
	invincibility_tween = create_tween().set_loops()
	invincibility_tween.tween_property(glow_sprite, "modulate", Color(3.0, 2.5, 0.0, 1.0), 0.18).set_trans(Tween.TRANS_SINE)
	invincibility_tween.tween_property(glow_sprite, "modulate", Color(0.0, 0.0, 0.0, 0.0), 0.18).set_trans(Tween.TRANS_SINE)

func stop_invincibility_vfx() -> void:
	if invincibility_tween:
		invincibility_tween.kill()
		invincibility_tween = null
	if glow_sprite:
		glow_sprite.queue_free()
		glow_sprite = null


## Invincibility loop: starts once, ends with the FMOD fade out.
## Never before the raid starts: the charm timers also run during the loadings (autoload)
func _play_invincible_loop(on : bool) -> void:
	if invincible_loop == null or on == invincible_loop_playing:
		return
	if on and !can_drive:
		return
	invincible_loop_playing = on
	if on:
		invincible_loop.start()
	else:
		invincible_loop.stop(FMOD_STOP_ALLOW_FADEOUT)


## Leaving World (extraction, death, menu): the loop never outlives the raid
func _exit_tree() -> void:
	if invincible_loop == null:
		return
	invincible_loop.stop(FMOD_STOP_IMMEDIATE)
	invincible_loop.release()
	invincible_loop = null


func _on_second_life_triggered() -> void:
	player.invincible = true
	JuiceManager.hit_stop(second_life_slowmo_duration, second_life_slowmo_scale)
	SignalManager.charm_triggered.emit(ShopManager.CONST_REFS.Charm_Heart)
	var blinks : int = ceili(second_life_invincibility / second_life_blink_interval)
	for i : int in blinks:
		if game_is_over:
			return
		# stop() first: play() does not restart an animation already playing
		flash.stop()
		flash.play("flash")
		# process_always = false: the blinking waits during the pause menu
		await get_tree().create_timer(second_life_blink_interval, false).timeout
	if !game_is_over:
		player.invincible = false

func _ready_debug() -> void:
	# Minimal init for map test scenes: driving only.
	# No weapons, no run flow, BloodyEngine off (it needs the World HUD/blood pool).
	player = debug_car_data if debug_car_data != null else CarManager.selected_car
	if player == null:
		push_error("[RigidCar] debug_drive_mode: no CarData (set debug_car_data in the inspector)")
		set_physics_process(false)
		return
	player.init_stats()


	# COMPONENTS
	drift_manager.init_drift(self, player, rear_left, rear_right)
	burnout_manager.init_burnout(rear_left_burn_anim, rear_right_burn_anim)
	burnout_manager.burnout_launched.connect(_on_burnout_launched)
	dash_manager.init_dash(self, player, null)  # no driver: the dash is free
	sprite_fx.init_fx(self, car_sprite, dash_manager)

	# VFX / AUDIO / LIFE
	car_sprite.texture = player.car_sprite
	_resolve_sounds()
	player.current_life = int(player.max_life.get_value())

	can_drive = true  # no engine-start sound gate in debug
