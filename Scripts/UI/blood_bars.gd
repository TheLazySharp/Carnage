extends CanvasLayer

enum ConduitFlow { PASS_THROUGH, PING_PONG }  # flow through the conduit (direction alternates) / fill forth and back

@export_group("Bars")
@export var primary_bar: TextureProgressBar            # car blood
@export var secondary_bar: TextureProgressBar          # driver blood
@export var car_life_label: Label                      # "270/300"
@export var blood_q: Label                             # blood tank amount
@export_group("Wave tip")
@export var wave_sprite: AnimatedSprite2D              # tip of the car bar (child of primary_bar)
@export var wave_animation: StringName = &"lifebar_wave"
@export_range(0.0, 1.0) var wave_follow_limit: float = 0.88   # above this share, the tip stops moving
@export var wave_offset_x: float = 0.0                 # aligns the tip on the end of the fill
@export var loss_particles: CPUParticles2D             # played on every car blood loss (One Shot)
@export_group("Conduits")
@export var conduits: Array[TextureProgressBar] = []   # Conduit01, Conduit02, Conduit03
@export var conduit_thresholds: PackedFloat32Array = PackedFloat32Array([0.05, 0.16, 0.27])  # car blood share above which each conduit flows
@export var conduit_flow: ConduitFlow = ConduitFlow.PASS_THROUGH
@export var conduit_cycle_times: PackedFloat32Array = PackedFloat32Array([0.6, 0.75, 0.5])     # one fill + one empty, per conduit (seconds)
@export var conduit_phase_offsets: PackedFloat32Array = PackedFloat32Array([0.0, 0.35, 0.7])   # start shift per conduit (share of its period)
@export var conduit_reversed: Array[bool] = [false, true, false]                               # PING_PONG: fills from the other end
@onready var blood_tank: HBoxContainer = $BloodTank

var player : SurvivorData
var car : CarData
var sandbox_active : bool = false
var bars_inited: bool = false

var last_car_life: int = -1                            # -1 = no previous value (no particles on init)
var conduit_active: Array[bool] = []
var conduit_times: PackedFloat32Array = PackedFloat32Array()        # per conduit, over two cycles
var conduit_forward_modes: PackedInt32Array = PackedInt32Array()    # fill mode set in the scene = forward direction


func _ready() -> void:
	SignalManager.update_fortune.connect(_on_fortune_updated)
	SignalManager.game_is_over.connect(_on_game_over)
	SignalManager.loading_screen_closed.connect(_on_loading_ended)
	SignalManager.sandbox_mode.connect(_on_sandbox_mode)
	SignalManager.shop_entered.connect(_on_shop_entered)
	# Conduits are driven as a 0..1 ratio; their scene fill mode is the forward direction
	var conduit_count: int = conduits.size()
	conduit_active.resize(conduit_count)
	conduit_active.fill(false)
	conduit_times.resize(conduit_count)
	conduit_forward_modes.resize(conduit_count)
	for conduit_index: int in conduit_count:
		var conduit: TextureProgressBar = conduits[conduit_index]
		conduit.min_value = 0.0
		conduit.max_value = 1.0
		conduit.step = 0.0
		conduit.value = 0.0
		conduit_forward_modes[conduit_index] = conduit.fill_mode
		var phase_offset: float = conduit_phase_offsets[conduit_index] if conduit_index < conduit_phase_offsets.size() else 0.0
		conduit_times[conduit_index] = phase_offset * _conduit_cycle(conduit_index) * 2.0
	set_process(false)
	hide()


func init() -> void : 
	bars_inited = true
	player = SurvivorsManager.on_board_survivors[0]
	car = CarManager.selected_car
	last_car_life = -1
	update_blood_tank()
	update_car_blood()
	update_survivor_blood()
	show()


func update_car_blood() -> void : 
	if !bars_inited:
		init()
	var max_life : float = car.max_life.get_value()
	primary_bar.max_value = max_life
	primary_bar.value = car.current_life
	car_life_label.text = "%d/%d" % [car.current_life, int(max_life)]
	var life_ratio: float = clampf(car.current_life / max_life, 0.0, 1.0) if max_life > 0.0 else 0.0
	# The tip first: a loss from full life shows it again before its particles play
	_update_wave(life_ratio)
	if last_car_life >= 0 and car.current_life < last_car_life and loss_particles != null:
		loss_particles.restart()
	last_car_life = car.current_life
	_update_conduits(life_ratio)


func update_survivor_blood() -> void : 
	if !bars_inited:
		init()
	secondary_bar.max_value = player.max_life
	secondary_bar.value = player.current_life
	# Driver blood text: not displayed for now


func update_blood_tank() -> void:
	if !bars_inited:
		init()
	if InventoryManager.blood_tank_q < 0:
		InventoryManager.blood_tank_q = 0
	blood_q.text = str(InventoryManager.blood_tank_q)


## Tip of the car bar: follows the end of the fill between the lowest conduit threshold
## and wave_follow_limit, then stays put while the fill passes under it.
## Hidden at full life and below the lowest conduit threshold. Hidden with self_modulate:
## its loss particles (children) stay visible
func _update_wave(life_ratio: float) -> void:
	if wave_sprite == null:
		return
	var lowest_threshold: float = 0.0
	if not conduit_thresholds.is_empty():
		lowest_threshold = conduit_thresholds[0]
		for threshold: float in conduit_thresholds:
			lowest_threshold = minf(lowest_threshold, threshold)
	@warning_ignore("incompatible_ternary")
	var bar_width: float = primary_bar.texture_progress.get_width() if primary_bar.texture_progress != null else primary_bar.size.x
	wave_sprite.position.x = primary_bar.texture_progress_offset.x + bar_width * clampf(life_ratio, lowest_threshold, wave_follow_limit) + wave_offset_x
	if life_ratio >= 1.0 or life_ratio < lowest_threshold:
		wave_sprite.stop()
		wave_sprite.self_modulate.a = 0.0
		return
	wave_sprite.self_modulate.a = 1.0
	if not wave_sprite.is_playing():
		wave_sprite.play(wave_animation)


## Cosmetic flow: a conduit flows while the car bar reaches it
func _update_conduits(life_ratio: float) -> void:
	var any_active: bool = false
	for conduit_index: int in conduits.size():
		var is_active: bool = conduit_index < conduit_thresholds.size() and life_ratio > conduit_thresholds[conduit_index]
		conduit_active[conduit_index] = is_active
		if is_active:
			any_active = true
		else:
			conduits[conduit_index].value = 0.0
			_set_conduit_mode(conduit_index, conduit_forward_modes[conduit_index])
	set_process(any_active and visible)


func _process(delta: float) -> void:
	for conduit_index: int in conduits.size():
		if not conduit_active[conduit_index]:
			continue
		var cycle_time: float = _conduit_cycle(conduit_index)
		# Two cycles per period: PASS_THROUGH goes forward then backward
		conduit_times[conduit_index] = fmod(conduit_times[conduit_index] + delta, cycle_time * 2.0)
		var period_progress: float = conduit_times[conduit_index] / cycle_time  # 0..2
		var forward_mode: int = conduit_forward_modes[conduit_index]
		var conduit: TextureProgressBar = conduits[conduit_index]
		match conduit_flow:
			ConduitFlow.PASS_THROUGH:
				var is_backward: bool = period_progress >= 1.0
				var cycle_progress: float = period_progress - 1.0 if is_backward else period_progress  # 0..1
				var entry_mode: int = _opposite_mode(forward_mode) if is_backward else forward_mode
				if cycle_progress < 0.5:
					# Blood comes in from the entry end
					_set_conduit_mode(conduit_index, entry_mode)
					conduit.value = cycle_progress * 2.0
				else:
					# Blood leaves through the exit end: the empty part grows from the entry end
					_set_conduit_mode(conduit_index, _opposite_mode(entry_mode))
					conduit.value = (1.0 - cycle_progress) * 2.0
			ConduitFlow.PING_PONG:
				var is_reversed: bool = conduit_index < conduit_reversed.size() and conduit_reversed[conduit_index]
				_set_conduit_mode(conduit_index, _opposite_mode(forward_mode) if is_reversed else forward_mode)
				conduit.value = pingpong(fmod(period_progress, 1.0) * 2.0, 1.0)


func _on_fortune_updated() -> void : 
	update_blood_tank()


func _on_game_over(game_is_over : bool) -> void : 
	if game_is_over:
		bars_inited = false
		set_process(false)
		self.hide()


func _on_sandbox_mode() -> void : 
	sandbox_active = true


#func _unhandled_input(event : InputEvent) -> void:
	#if sandbox_active and event.is_action_pressed("sandbox_toggle_weapons"):
		#self.hide()

func _on_loading_ended() -> void : 
	if !bars_inited:
		init()
	if !visible:
		show()
	if car != null:
		_update_conduits(clampf(car.current_life / car.max_life.get_value(), 0.0, 1.0))
	blood_tank.hide()


func _on_shop_entered() -> void : 
	blood_tank.show()

func _conduit_cycle(conduit_index: int) -> float:
	var cycle_time: float = conduit_cycle_times[conduit_index] if conduit_index < conduit_cycle_times.size() else 0.6
	return maxf(cycle_time, 0.05)


## Opposite linear fill mode (left/right, top/bottom); other modes are kept as is
func _opposite_mode(mode: int) -> int:
	if mode <= TextureProgressBar.FILL_BOTTOM_TO_TOP:
		return mode ^ 1
	return mode


func _set_conduit_mode(conduit_index: int, mode: int) -> void:
	var conduit: TextureProgressBar = conduits[conduit_index]
	if conduit.fill_mode != mode:
		conduit.fill_mode = mode as TextureProgressBar.FillMode


func unload() -> void : 
	bars_inited = false
	set_process(false)
	hide()
