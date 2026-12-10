extends Control
class_name BloodHud

@onready var car_neons : CarNeons = get_tree().get_first_node_in_group(&"car_neons") as CarNeons
var neons_call_threshold : float = 0.15

@onready var time_ui: Control = $TimeUI
@onready var fps: Label = $FPS

@export_category("Blue Scale")
@export var color_max : Color = Color(1.0, 0.145, 0.239)
@export var color_12_11 : Color = Color(0.184, 0.941, 1.0, 1.0)
@export var color_10_9 : Color = Color(0.18, 0.757, 0.957, 1.0)
@export var color_8_7 : Color = Color(0.0, 0.596, 1.0, 1.0)
@export var color_6_5 : Color = Color(0.071, 0.376, 0.882, 1.0)
@export var color_4_3 : Color = Color(0.0, 0.141, 0.945, 1.0)
@export var color_2_1 : Color = Color(0.031, 0.039, 0.631, 1.0)

func _ready() -> void:
	if GameMaster.tutorial_active:
		time_ui.hide()
		fps.hide()

func _on_car_blood_changed(current_life : int, max_life : int) -> void:
	if current_life < max_life * neons_call_threshold:
		car_neons.play(&"low_health", Color(1.0, 0.05, 0.02, 1.0), CarNeons.Pattern.BLINK, CarNeons.HOLD_UNTIL_STOP, CarNeons.PRIORITY_LOW_HEALTH, 0.3)
	if current_life >= max_life * neons_call_threshold:
		car_neons.stop(&"low_health")

## Blue scale of the multiplier bar, darkest (segments 1-2) to brightest (segments 11-12)
func get_blue_scale() -> PackedColorArray:
	return PackedColorArray([color_2_1, color_4_3, color_6_5, color_8_7, color_10_9, color_12_11])


## Color of a multiplier bar segment (1 = bottom of the full bar); above the scale = max segment
@warning_ignore("integer_division")
func get_segment_color(segment_number: int) -> Color:
	var blue_scale: PackedColorArray = get_blue_scale()
	var pair_index: int = maxi(segment_number - 1, 0) / 2
	if pair_index >= blue_scale.size():
		return color_max
	return blue_scale[pair_index]
