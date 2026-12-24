extends Node

const LEVEL_UP_ARCADE = preload("uid://btlemu36v2gmy")

# FMOD event paths (copied from the Fmod Explorer)
const UI_CLICK_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_click"
const UI_SOUND_META : StringName = &"ui_sound"
const UI_CUSTOM_NAVIGATION_META : StringName = &"ui_custom_navigation"  # the screen plays its own focus / back sounds

const UI_FOCUS_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_mouseover"
const FOCUS_AFTER_CLICK_MUTE_MS : int = 150  # focus grabbed by a menu right after a click stays silent

const UI_BACK_EVENT : String = "event:/SX/Ui/Menu/sx_menu_ui_back"
const UI_TAB_EVENT : String = "event:/SX/Plr/sx_uni_plr_maneuver_loadout_management_click"

const UI_BUY_EVENT : String = "event:/In-game/sx_uni_ui_buying_action_click"
const UI_CANNOT_BUY_EVENT : String = "event:/In-game/sx_uni_ui_not_enough_gas_click"

# ---- RAID MUSIC ----
# One track drawn at random per raid (paths copied from the Fmod Explorer)
var raid_music_events : PackedStringArray = PackedStringArray([
	"event:/MX/mx_city",
	"event:/MX/mx_desert",
	"event:/MX/mx_countryside",
	"event:/MX/mx_seaside",
])
const RAID_MUSIC_VOLUME : float = 1         # linear, temporary mix until the settings menu (VCA) exists
const RAID_MUSIC_PAUSE_RATIO : float = 0.35   # share of RAID_MUSIC_VOLUME kept while the game is paused
const FMOD_STOP_IMMEDIATE : int = 1           # FMOD_STUDIO_STOP_IMMEDIATE

const FMOD_STOP_ALLOW_FADEOUT : int = 0       # FMOD_STUDIO_STOP_ALLOWFADEOUT
const MENU_MUSIC_EVENT : String = "event:/MX/mx_menu"
const GAME_OVER_MUSIC_EVENT : String = "event:/MX/mx_gameover"

# "music_progression" parameter set by the sound designer on every raid track
const MUSIC_PROGRESSION_PARAMETER : String = "music_progression"
const MUSIC_PROGRESSION_LOOP : int = 0         # raid
const MUSIC_PROGRESSION_MENU : int = 1         # extraction passed, menus between raids
const MUSIC_PROGRESSION_END : int = 2          # game over / leaving: FMOD fades the track out
const RAID_MUSIC_END_DELAY : float = 4.0       # real seconds left to the FMOD fade out before the instance is freed

var raid_music_instance : FmodEvent = null
var raid_music_progression_is_global : bool = false
var raid_music_progression : int = MUSIC_PROGRESSION_LOOP
var last_raid_music_index : int = -1
var menu_music_instance : FmodEvent = null
var game_over_music_instance : FmodEvent = null

var last_ui_click_ms : int = -100000
var focus_sound_pending : bool = false
var last_focused_control : Control = null

# Event descriptions resolved once, then played without any string lookup
var ui_event_descriptions : Dictionary[String, FmodEventDescription] = {}
var last_play_ms_by_event : Dictionary[FmodEventDescription, int] = {}  # rate limit shared by every emitter
var listener_node : Node2D = null  # the car while a raid runs: unpositioned one-shots play at its position
var fmod_muted : bool = false  # debug toggle (F7)
var engine_db : int


func _ready() -> void:
	SignalManager.game_paused.connect(_on_game_paused)
	SignalManager.game_paused.connect(_on_game_paused_music)
	SignalManager.game_is_over.connect(_on_raid_game_over)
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
	# Screens with their own navigation play their own focus sound
	if control.has_meta(UI_CUSTOM_NAVIGATION_META):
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
	if !Input.is_action_just_pressed("ui_cancel"):
		return
	var focus_owner : Control = get_viewport().gui_get_focus_owner()
	# Screens with their own navigation play their own back sound
	if focus_owner != null and !focus_owner.has_meta(UI_CUSTOM_NAVIGATION_META):
		play_ui(UI_BACK_EVENT)


## For UI sounds triggered by code (tab change, car selection...)
func play_ui(event_path : String) -> void:
	var description : FmodEventDescription = _get_ui_event_description(event_path)
	if description == null:
		return
	FmodServer.play_one_shot_using_event_description(description)


# ---------------- RAID MUSIC ----------------

## Raid start: the previous track (menu mode) ends, then a new one at random, never the previous one
func start_raid_music() -> void:
	# Menu or game over track still playing (first raid, retry): it fades out
	menu_music_instance = _stop_music(menu_music_instance)
	game_over_music_instance = _stop_music(game_over_music_instance)
	if raid_music_progression_is_global:
		# A global parameter would be reset to 0 by the new track: the old one stops at once instead
		_release_music(raid_music_instance)
		raid_music_instance = null
	else:
		end_raid_music()
	var track_count : int = raid_music_events.size()
	if track_count == 0:
		return
	var track_index : int = randi() % track_count
	# Never the same track twice in a row: draw among the others
	if track_count > 1 and last_raid_music_index >= 0:
		track_index = randi() % (track_count - 1)
		if track_index >= last_raid_music_index:
			track_index += 1
	last_raid_music_index = track_index
	var description : FmodEventDescription = get_event_description(raid_music_events[track_index])
	if description == null:
		return
	var parameter : FmodParameterDescription = description.get_parameter_by_name(MUSIC_PROGRESSION_PARAMETER)
	raid_music_progression_is_global = parameter != null and parameter.is_global()
	raid_music_instance = FmodServer.create_event_instance_from_description(description)
	raid_music_instance.set_volume(RAID_MUSIC_VOLUME)
	set_raid_music_progression(MUSIC_PROGRESSION_LOOP)
	raid_music_instance.start()


## 0 = raid loop, 1 = menus between raids (extraction), 2 = end (fade out handled by FMOD)
func set_raid_music_progression(progression : int) -> void:
	if raid_music_instance == null:
		return
	raid_music_progression = progression
	if raid_music_progression_is_global:
		FmodServer.set_global_parameter_by_name(MUSIC_PROGRESSION_PARAMETER, float(progression))
	else:
		raid_music_instance.set_parameter_by_name(MUSIC_PROGRESSION_PARAMETER, float(progression))


## Game over, back to the main menu, next raid: FMOD fades the track out, the instance is freed afterwards
func end_raid_music() -> void:
	if raid_music_instance == null:
		return
	set_raid_music_progression(MUSIC_PROGRESSION_END)
	var ending_music : FmodEvent = raid_music_instance
	raid_music_instance = null
	# Real time: a hit stop must not delay it
	get_tree().create_timer(RAID_MUSIC_END_DELAY, true, false, true).timeout.connect(_release_music.bind(ending_music))


## Leaving World: only a raid still in progress ends its music (after the extraction it goes on in the menus)
func on_raid_left() -> void:
	if raid_music_progression == MUSIC_PROGRESSION_LOOP:
		end_raid_music()


## Death: the raid track fades out, the game over track takes over until the main menu
func _on_raid_game_over(game_is_over : bool) -> void:
	if !game_is_over:
		return
	end_raid_music()
	if game_over_music_instance == null:
		game_over_music_instance = _start_music(GAME_OVER_MUSIC_EVENT)


func _release_music(music : FmodEvent) -> void:
	if music == null:
		return
	music.stop(FMOD_STOP_IMMEDIATE)
	music.release()


## Paused game: the raid music keeps playing, quieter
func _on_game_paused_music(game_on_pause : bool) -> void:
	if raid_music_instance == null:
		return
	if game_on_pause:
		raid_music_instance.set_volume(RAID_MUSIC_VOLUME * RAID_MUSIC_PAUSE_RATIO)
	else:
		raid_music_instance.set_volume(RAID_MUSIC_VOLUME)

# ---------------- SHARED HELPERS ----------------

## Shared by every script: resolves an FMOD event once and caches it (null + one warning if the path is wrong)
func get_event_description(event_path : String) -> FmodEventDescription:
	return _get_ui_event_description(event_path)

## Null-safe one-shot, always played where the ears are: spatialized events stay at full volume.
## During a raid: attached to the car. Elsewhere (menus, score screen): at the last listener position,
## because the FMOD listener stays where the car was when it was freed
func play_event(description : FmodEventDescription) -> void:
	if description == null:
		return
	if is_instance_valid(listener_node):
		FmodServer.play_one_shot_using_event_description_attached(description, listener_node)
		return
	var sound : FmodEvent = FmodServer.create_event_instance_from_description(description)
	sound.set_2d_attributes(FmodServer.get_listener_transform2d(0))
	sound.start()
	sound.release()  # FMOD destroys it when the sound has finished


## The car registers itself while it exists: one-shots follow it
func register_listener(node : Node2D) -> void:
	listener_node = node


## One-shot shared by many emitters (enemies...): at most one play every min_interval_ms for this event
func play_event_rate_limited(description : FmodEventDescription, min_interval_ms : int) -> void:
	if description == null:
		return
	var now_ms : int = Time.get_ticks_msec()
	var last_ms : int = last_play_ms_by_event.get(description, -100000)
	if now_ms - last_ms < min_interval_ms:
		return
	last_play_ms_by_event[description] = now_ms
	play_event(description)

## Debug builds only: F7 mutes / unmutes every FMOD sound (Godot's own mute button does not reach FMOD)
func _input(event : InputEvent) -> void:
	if !OS.is_debug_build():
		return
	var key_event : InputEventKey = event as InputEventKey
	if key_event == null or !key_event.pressed or key_event.echo or key_event.keycode != KEY_F7:
		return
	fmod_muted = !fmod_muted
	if fmod_muted:
		FmodServer.mute_all_events()
	else:
		FmodServer.unmute_all_events()
		

# ---------------- MENU / GAME OVER MUSIC ----------------

## Main menu (boot, back from a run, the tutorial or a game over): the menu track, started once
func enter_main_menu() -> void:
	end_raid_music()
	game_over_music_instance = _stop_music(game_over_music_instance)
	if menu_music_instance == null:
		menu_music_instance = _start_music(MENU_MUSIC_EVENT)


func _start_music(event_path : String) -> FmodEvent:
	var description : FmodEventDescription = get_event_description(event_path)
	if description == null:
		return null
	var music : FmodEvent = FmodServer.create_event_instance_from_description(description)
	music.set_volume(RAID_MUSIC_VOLUME)  # same temporary music mix as the raids
	music.start()
	return music


## FMOD fade out, the instance frees itself once stopped. Returns null for the caller's variable
func _stop_music(music : FmodEvent) -> FmodEvent:
	if music != null:
		music.stop(FMOD_STOP_ALLOW_FADEOUT)
		music.release()
	return null
