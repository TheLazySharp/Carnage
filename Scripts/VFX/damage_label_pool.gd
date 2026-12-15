class_name DamageLabelPool
extends Node2D
## Damage numbers, graphic artist's look: arc to the left or right, one-step pop scale,
## pixel snapped, color and transparency over the lifetime.
## RING BUFFER of labels created once. Every number has the same lifetime, so the active
## ones expire in spawn order: they form one contiguous window of the ring, animated
## in a single _process. Under overload the oldest number is recycled.
## Must sit in the WORLD (not under the HUD CanvasLayer) so the numbers stay anchored when the camera moves

@export var pool_size: int = 1000

@export_group("Text")
@export var font: Font                       # pixel font (.ttf imported without antialiasing), at its native size
@export var font_size: int = 8
@export var outline_color: Color = Color.BLACK
@export var outline_size: int = 1

@export_group("Animation")
@export var duration: float = 0.8            # total lifetime (seconds)
@export var arc_height: float = 14.0         # arc height (pixels)
@export var horizontal_distance: float = 18.0  # horizontal travel (pixels)
@export var end_drop: float = 6.0            # final drop below the start point (pixels)
@export var spread: float = 4.0              # random scatter of the start point (pixels)
@export var pop_scale: float = 2.0           # start scale: keep an integer for pixel art (2.0, 3.0...)
@export var pop_duration: float = 0.08       # how long the start scale is applied (seconds)
@export var snap_to_pixel: bool = true       # rounds the position to whole pixels
@export var color_over_time: Gradient        # color AND transparency over the lifetime (0 = spawn, 1 = end)

var labels: Array[Label] = []
var start_positions: PackedVector2Array = PackedVector2Array()
var directions: PackedFloat32Array = PackedFloat32Array()     # +1 right arc, -1 left arc
var elapsed_times: PackedFloat32Array = PackedFloat32Array()
var write_cursor: int = 0
var oldest_active: int = 0                   # first index of the active window
var active_count: int = 0
var game_paused: bool = false


func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	if color_over_time == null:
		color_over_time = _make_default_gradient()
	labels.resize(pool_size)
	start_positions.resize(pool_size)
	directions.resize(pool_size)
	elapsed_times.resize(pool_size)
	for index: int in pool_size:
		labels[index] = _create_label()
	set_process(false)


func show_damages(damage_value: int, pos: Vector2) -> void:
	var index: int = write_cursor
	write_cursor = (write_cursor + 1) % pool_size
	if active_count == pool_size:
		# Overload: this slot is the oldest active number, recycled
		oldest_active = (oldest_active + 1) % pool_size
	else:
		active_count += 1
	var label: Label = labels[index]
	label.text = str(damage_value)
	# Minimum text size, then pivot at the centre (for the start scale)
	label.reset_size()
	label.pivot_offset = label.size / 2.0
	start_positions[index] = pos + Vector2(randf_range(-spread, spread), randf_range(-spread, spread))
	directions[index] = 1.0 if randf() < 0.5 else -1.0
	elapsed_times[index] = 0.0
	_animate_label(index, 0.0)  # no frame at the previous position
	label.show()
	set_process(true)


func _process(delta: float) -> void:
	if game_paused:
		return
	var expired_count: int = 0
	for window_offset: int in active_count:
		var index: int = (oldest_active + window_offset) % pool_size
		elapsed_times[index] += delta
		var life_ratio: float = elapsed_times[index] / duration
		if life_ratio >= 1.0:
			# Same lifetime for all: the expired ones are always at the front of the window
			labels[index].hide()
			expired_count += 1
			continue
		_animate_label(index, life_ratio)
	if expired_count > 0:
		oldest_active = (oldest_active + expired_count) % pool_size
		active_count -= expired_count
	if active_count == 0:
		set_process(false)


## life_ratio goes from 0 to 1 over the whole lifetime
func _animate_label(index: int, life_ratio: float) -> void:
	var label: Label = labels[index]
	# Horizontal: ease-out (fast start, slows down)
	var horizontal_ratio: float = 1.0 - (1.0 - life_ratio) * (1.0 - life_ratio)
	# Vertical: parabola (up then down) + progressive drop
	var offset: Vector2 = Vector2(
		directions[index] * horizontal_distance * horizontal_ratio,
		-arc_height * 4.0 * life_ratio * (1.0 - life_ratio) + end_drop * life_ratio)
	var label_position: Vector2 = start_positions[index] + offset - label.size / 2.0  # centred on the point
	label.global_position = label_position.round() if snap_to_pixel else label_position
	label.modulate = color_over_time.sample(life_ratio)
	# Scale in a single step (no interpolation) to stay sharp
	var label_scale: float = pop_scale if life_ratio * duration < pop_duration else 1.0
	label.scale = Vector2(label_scale, label_scale)


func _create_label() -> Label:
	var label: Label = Label.new()
	label.z_index = 100
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", outline_color)
	label.add_theme_constant_override("outline_size", outline_size)
	label.hide()
	add_child(label)
	return label


func _on_game_paused(game_on_pause: bool) -> void:
	game_paused = game_on_pause


func _make_default_gradient() -> Gradient:
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color.WHITE)                      # start: white
	gradient.set_color(1, Color(1.0, 0.23, 0.23, 0.0))      # end: transparent red
	gradient.add_point(0.35, Color("ffd84a"))               # yellow
	gradient.add_point(0.75, Color("ff3b3b"))               # red
	return gradient
