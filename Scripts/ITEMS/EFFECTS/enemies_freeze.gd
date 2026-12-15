extends ItemEffect

const FREEZE_EVENT : String = "event:/SX/Plr/Weapons/sx_uni_plr_freeze"


func activate() -> void:
	ItemManager.emit_signal("freeze")
	AudioMaster.play_event(AudioMaster.get_event_description(FREEZE_EVENT))

func deactivate() -> void:
	pass
