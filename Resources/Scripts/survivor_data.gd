extends Resource
class_name SurvivorData

@export var name : String
@export var age : int
@export var job_ressource : JobData
@export var bio : String
@export var icon : Texture2D
@export var weapon : WeaponData
@export var is_on_board : bool = false
@export var max_life : int = 100
@export var rescue_lines : Array[String] = []
@export_placeholder("event:/SX/...") var rescue_voice_event : String = ""  # FMOD recording played when rescued (empty = silent)
var current_life : int
