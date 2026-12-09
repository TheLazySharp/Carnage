extends Node

## Raid sounds owned by the World scene (emptied as the sounds move to FMOD)

var current_biome: String
var sfx_volume: int
var game_paused : bool = false

@onready var level_up_sfx_player: AudioStreamPlayer = $LevelUpSfx


func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	XPManager.level_up_sfx.connect(_on_level_up)
	SignalManager.start_background_music.connect(_on_map_async_generation)
	level_up_sfx_player.stream = AudioMaster.LEVEL_UP_ARCADE


func _on_game_paused(game_on_pause : bool) -> void:
	game_paused = game_on_pause


func _on_level_up() -> void:
	level_up_sfx_player.play()


func _on_map_async_generation() -> void:
	AudioMaster.start_raid_music()


## Leaving World: a raid quit midway ends its music, after the extraction it goes on in the menus
func _exit_tree() -> void:
	AudioMaster.on_raid_left()
