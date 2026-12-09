extends Control

@onready var start: Button = $VBoxContainer/Start
@onready var quit: Button = $VBoxContainer/Quit
@onready var race: Button = $VBoxContainer/Race
@onready var training: Button = $VBoxContainer/Commands


func _ready() -> void:
	AudioMaster.end_raid_music()  # back from a run or the tutorial: the raid track fades out
	LoadoutManager.unload()
	
	#TUTO TO BE UPDATED
	SceneManager.tuto_completed = true
	
	start.grab_focus()
	if !SceneManager.tuto_completed:
		training.hide()
	else: 
		training.show()



func _on_start_pressed() -> void:
	SceneManager.race_mode = false
	TempStatManager.clear_all_modifiers()
	if !SceneManager.commands_displayed:
		SceneManager.load_level(SceneManager.SCENES.COMMANDS)
		return
	
	if !SceneManager.tuto_completed:
		CarManager.selected_car = CarManager.cars[0]

		#SceneManager.load_level(SceneManager.SCENES.tuto)
	else:
		#SceneManager.unload_game()
		SceneManager.load_level(SceneManager.SCENES.SURVIVORS)
		#SignalManager.emit_signal("game_paused",false)

func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_skip_tuto_pressed() -> void:
	if !SceneManager.tuto_completed :
		SceneManager.tuto_completed = true

	else : SceneManager.tuto_completed = false


func _on_god_mode_pressed() -> void:
		lunch_god_mode()
		SignalManager.emit_signal("game_paused",false)


func lunch_god_mode() -> void : 
		GameMaster.game_mode = GameMaster.GAME_MODES.GOD
		TimeManager.day_lenght = 120
		SceneManager.load_level(SceneManager.SCENES.SURVIVORS)


func lunch_sandbox() -> void : 
	GameMaster.game_mode = GameMaster.GAME_MODES.SANDBOX
	SceneManager.load_level(SceneManager.SCENES.SURVIVORS)


func _on_commands_pressed() -> void:
	SceneManager.load_level(SceneManager.SCENES.COMMANDS)
	SceneManager.commands_from_menu = true


func _on_race_pressed() -> void:
	SceneManager.race_mode =  true
	SignalManager.emit_signal("set_new_race")
	SceneManager.load_level(SceneManager.SCENES.SURVIVORS)

func _on_sandbox_pressed() -> void:
	lunch_sandbox()
	SignalManager.emit_signal("sandbox_mode")


func _on_tutorial_pressed() -> void:
	TutorialManager.launch(load("res://Resources/Cars/skyline.tres") as CarData)
