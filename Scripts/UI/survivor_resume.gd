extends Control
class_name SurvivorResume

@export var survivor_icon: TextureRect
@export var survivor_name: Label
@export var pnj_age: Label
@export var pnj_job_name: Label
@export var pnj_job_descr: Label
@export var pnj_bio: Label
@export var weapon_icon: TextureRect
@export var weapon_descr: Label
@export var weapon_name: Label

var hidden_by_player : bool = false


func refresh(survivor : SurvivorData) -> void : 
	survivor_icon.texture = survivor.icon
	survivor_name.text = survivor.name
	pnj_age.text = str(survivor.age) + " years old"
	pnj_job_name.text = tr(survivor.job_ressource.name)
	pnj_job_descr.text = tr(survivor.job_ressource.description)
	pnj_bio.text = survivor.bio
	weapon_icon.texture = survivor.weapon.weapon_icon
	weapon_descr.text = survivor.weapon.description
	weapon_name.text = survivor.weapon.weapon_name


func display(survivor : SurvivorData) -> void:
	if survivor == null:
		hide()
		return
	refresh(survivor)
	visible = !hidden_by_player


func toggle() -> void:
	hidden_by_player = !hidden_by_player
	visible = !hidden_by_player
