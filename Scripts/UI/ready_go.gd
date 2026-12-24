extends Control
class_name ReadyGO

const READY_EVENT : String = "event:/SX/Ui/In-game/sx_uni_ready"
const GO_EVENT : String = "event:/SX/Ui/In-game/sx_uni_go"

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var banner_label : RichTextLabel = $Control/READY

var showing_go : bool = false  # second pass of the animation: GO
var banner_running : bool = false  # true from the launch to the end of GO: other animation ends are ignored


func _ready() -> void:
	SignalManager.loading_screen_closed.connect(_launch_animation)
	self.hide()


## READY first with its sound, then the same animation again with GO and its sound
func _launch_animation() -> void:
	showing_go = false
	banner_running = true
	banner_label.text = "READY"
	self.show()
	AudioMaster.play_event(AudioMaster.get_event_description(READY_EVENT))
	animation_player.play("ready")


func _on_animation_finished(_anim_name: StringName) -> void:
	# An animation ending outside the sequence (autoplay, RESET at scene load): nothing to do
	if !banner_running:
		return
	if !showing_go:
		showing_go = true
		banner_label.text = "GO"
		AudioMaster.play_event(AudioMaster.get_event_description(GO_EVENT))
		animation_player.stop()
		animation_player.play("ready")
		return
	banner_running = false
	animation_player.stop()
	self.hide()
