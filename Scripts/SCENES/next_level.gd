extends Control
class_name NextLevel
## Screen between the shop and the raid. Before a rescue level: one survivor to choose.
## Before any other level: a start button. The loadout opens by itself when something must be placed

@export var level_label : Label
@export var choice_title : Label
@export var start_button : Button
@export var loadout_panel : LoadoutPanel
## Same order in both arrays: choice_buttons[i] picks the survivor shown by survivor_panels[i]
@export var survivor_panels : Array[SurvivorResume]
@export var choice_buttons : Array[Button]

var level : DistrictsData
var offer : Array[SurvivorData] = []
var raid_started : bool = false


func _ready() -> void:
	level = RoadMapManager.get_next_level()
	level_label.text = tr("NEXT_LEVEL") % RoadMapManager.get_level_number(level)
	if level.type == DistrictsData.types.SURVIVOR:
		offer = RoadMapManager.get_survivor_offer(level)
	start_button.pressed.connect(_start_raid.bind(null))
	_build_choices()

	# Run start: the loadout is built from the chosen car and the starting survivor
	if !RoadMapManager.run_started:
		RoadMapManager.run_started = true
		LoadoutManager.start_run(CarManager.selected_car)
		for survivor : SurvivorData in SurvivorsManager.on_board_survivors:
			LoadoutManager.add_pending_weapon(survivor.weapon)
	# Weapons to place (run start, survivor saved) or a maneuver bought at the shop
	if !LoadoutManager.pending_weapons.is_empty() or LoadoutManager.has_new_maneuver:
		loadout_panel.open()
	if BloodBars.visible:
		BloodBars.hide()

	# First game: guide shown before the first rescue, never on top of the loadout
	if RoadMapManager.get_level_number(level) == 2:
		if loadout_panel.visible:
			loadout_panel.closed.connect(_play_rescue_guide, CONNECT_ONE_SHOT)
		else:
			_play_rescue_guide()


func _build_choices() -> void:
	for i : int in survivor_panels.size():
		var has_survivor : bool = i < offer.size()
		survivor_panels[i].visible = has_survivor
		choice_buttons[i].visible = has_survivor
		if has_survivor:
			survivor_panels[i].refresh(offer[i])
			choice_buttons[i].pressed.connect(_start_raid.bind(offer[i]))
	# Nobody to save (other level, or empty pool): plain start button
	choice_title.visible = !offer.is_empty()
	start_button.visible = offer.is_empty()
	if offer.is_empty():
		start_button.grab_focus()
	else:
		choice_buttons[0].grab_focus()


func _start_raid(survivor : SurvivorData) -> void:
	# Double press guard
	if raid_started:
		return
	raid_started = true
	SceneManager.load_district(level)
	RoadMapManager.last_district = level
	RoadMapManager.selected_districts.append(level)
	SignalManager.selected_district.emit(level)
	# Null on a level without rescue: nothing spawns in the raid
	SignalManager.district_survivor.emit(survivor)


func _play_rescue_guide() -> void:
	GuideManager.play(&"rescue", [
		{"text": "GUIDE_ROADMAP_RESCUE"},
	])


func _input(event : InputEvent) -> void:
	if loadout_panel.visible or raid_started:
		return
	if event.is_action_pressed("loadout"):
		get_viewport().set_input_as_handled()
		loadout_panel.open()
	elif event.is_action_pressed("ui_back"):
		get_viewport().set_input_as_handled()
		if SceneManager.previous_scene == SceneManager.SCENES.CAR_SELECTION:
			SceneManager.load_level(SceneManager.SCENES.CAR_SELECTION)
		else:
			SceneManager.load_level(SceneManager.SCENES.SHOP)
