extends CanvasLayer

var player : SurvivorData
var car : CarData

@onready var car_blood: ProgressBar = $CarBlood
@onready var car_blood_label: Label = $CarBlood/CarBloodLabel
@onready var car_sprite: Sprite2D = $CarBlood/CarSprite
@onready var survivor_blood: ProgressBar = $SurvivorBlood
@onready var survivor_blood_label: Label = $SurvivorBlood/SurvivorBloodLabel
@onready var survivor_sprite: Sprite2D = $SurvivorBlood/SurvivorSprite
@onready var blood_q: Label = $BloodTank/BloodQ
var sandbox_active : bool = false

var bars_inited: bool = false

func _ready() -> void:
	SignalManager.update_fortune.connect(_on_fortune_updated)
	SignalManager.game_is_over.connect(_on_game_over)
	SignalManager.loading_screen_closed.connect(_on_loading_ended)
	SignalManager.sandbox_mode.connect(_on_sandbox_mode)

	hide()


func init() -> void : 
	bars_inited = true
	player = SurvivorsManager.on_board_survivors[0]
	car = CarManager.selected_car
	update_blood_tank()
	update_car_blood()
	update_survivor_blood()
	car_sprite.texture = car.car_sprite
	survivor_sprite.texture = player.icon
	show()
	
func update_car_blood() -> void : 
	if !bars_inited:
		init()
	var max_life : float = car.max_life.get_value()
	car_blood.max_value = max_life
	car_blood.value = car.current_life
	car_blood_label.text = "%d / %d" % [car.current_life, max_life]

func update_survivor_blood() -> void : 
	if !bars_inited:
		init()
	survivor_blood.max_value = player.max_life
	survivor_blood.value = player.current_life
	survivor_blood_label.text = "%d / %d" % [player.current_life, player.max_life]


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
	
#func _on_map_generated() -> void : 
	#init()

func _on_game_over(game_is_over : bool) -> void : 
	if game_is_over:
		bars_inited = false
		self.hide()

func _on_sandbox_mode() -> void : 
	sandbox_active = true
	
func _unhandled_input(event : InputEvent) -> void:
	if sandbox_active and event.is_action_pressed("sandbox_toggle_weapons"):
		self.hide()


func _on_loading_ended() -> void : 
	if !bars_inited:
		init()
	if !visible:
		show()

func unload() -> void : 
	bars_inited = false
	hide()
