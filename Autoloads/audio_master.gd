extends Node

const LEVEL_UP_ARCADE = preload("uid://btlemu36v2gmy")
const PICK_UP_XP = preload("uid://d3dy3rwu1gt4t")
const PICK_UP_GEARS = preload("uid://dw8ppl08udpfq")
const CASH_REGISTER = preload("uid://dcs41hr6yu2n")


# FMOD event paths (copied from the Fmod Explorer)
const UI_CLICK_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_click"
const UI_SOUND_META : StringName = &"ui_sound"

const UI_FOCUS_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_mouseover"
const FOCUS_AFTER_CLICK_MUTE_MS : int = 150  # focus grabbed by a menu right after a click stays silent

const UI_BACK_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_back"
const UI_TAB_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_click"


var last_ui_click_ms : int = -100000
var focus_sound_pending : bool = false
var last_focused_control : Control = null

# Event descriptions resolved once, then played without any string lookup
var ui_event_descriptions : Dictionary[String, FmodEventDescription] = {}


var engine_db : int


func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	engine_db = -11
	get_tree().node_added.connect(_on_node_added)
	get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)
	


func _on_game_paused(game_on_pause : bool) -> void : 
	if game_on_pause : 
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), -80)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Skids"), -80)
	else :
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), engine_db)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Skids"), engine_db)
	

## Every button entering the tree gets its click sound, without any code in the menus.
## Optional metadata "ui_sound" (String, set in the inspector): "" = silent, otherwise an FMOD event path.
func _on_node_added(node : Node) -> void:
	if not node is BaseButton:
		return
	var event_path : String = UI_CLICK_EVENT
	if node.has_meta(UI_SOUND_META):
		event_path = str(node.get_meta(UI_SOUND_META))
	if event_path.is_empty():
		return
	var description : FmodEventDescription = _get_ui_event_description(event_path)
	if description == null:
		return
	var button : BaseButton = node as BaseButton
	var play_callable : Callable = _play_ui_event.bind(description)
	# A button removed then re-added to the tree must not get a second connection
	if not button.pressed.is_connected(play_callable):
		button.pressed.connect(play_callable)


func _get_ui_event_description(event_path : String) -> FmodEventDescription:
	if ui_event_descriptions.has(event_path):
		return ui_event_descriptions[event_path]
	var description : FmodEventDescription = null
	if FmodServer.check_event_path(event_path):
		description = FmodServer.get_event(event_path)
	else:
		push_warning("AudioMaster: unknown FMOD event " + event_path)
	# null is cached too: one warning per wrong path, not one per button
	ui_event_descriptions[event_path] = description
	return description


func _play_ui_event(description : FmodEventDescription) -> void:
	last_ui_click_ms = Time.get_ticks_msec()
	FmodServer.play_one_shot_using_event_description(description)
	

## Focus sound for keyboard / gamepad navigation
func _on_gui_focus_changed(control : Control) -> void:
	# Focus coming from nowhere (new scene, menu just shown) is not navigation: stay silent
	var comes_from_navigation : bool = is_instance_valid(last_focused_control) \
		and last_focused_control.is_inside_tree() \
		and last_focused_control.is_visible_in_tree()
	last_focused_control = control
	if not comes_from_navigation:
		return
	# A mouse click grabs focus too: the click sound is enough
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	if focus_sound_pending:
		return
	focus_sound_pending = true
	# Deferred: the button's own pressed handlers (which may open a menu and grab focus) run first
	_play_focus_sound.call_deferred()


func _play_focus_sound() -> void:
	focus_sound_pending = false
	if Time.get_ticks_msec() - last_ui_click_ms < FOCUS_AFTER_CLICK_MUTE_MS:
		return
	var description : FmodEventDescription = _get_ui_event_description(UI_FOCUS_EVENT)
	if description == null:
		return
	FmodServer.play_one_shot_using_event_description(description)


## Back sound, only while a menu control has focus (the same key may be used while driving)
func _process(_delta : float) -> void:
	if Input.is_action_just_pressed("ui_cancel") and get_viewport().gui_get_focus_owner() != null:
		play_ui(UI_BACK_EVENT)


## For UI sounds triggered by code (tab change, car selection...)
func play_ui(event_path : String) -> void:
	var description : FmodEventDescription = _get_ui_event_description(event_path)
	if description == null:
		return
	FmodServer.play_one_shot_using_event_description(description)
