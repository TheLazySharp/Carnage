extends Control
class_name ReadyGO

@onready var animation_player: AnimationPlayer = $AnimationPlayer

func _ready() -> void:
	SignalManager.loading_screen_closed.connect(_launch_animation)
	self.hide()

func _launch_animation() -> void : 
	self.show()
	print("ready")
	animation_player.play("ready")

func _on_animation_finished(_anim_name: StringName) -> void:
	animation_player.stop()
	print("ready go")
	self.hide()
