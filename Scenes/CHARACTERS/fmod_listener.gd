extends FmodListener2D

## Top-down camera that never rotates: the ears keep the screen orientation, whatever the car heading
@export var screen_rotation : float = PI * 0.5  # global rotation that gave the right sides with the car facing right


func _process(_delta : float) -> void:
	global_rotation = screen_rotation
