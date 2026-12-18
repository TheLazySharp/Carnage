extends Control
## End of raid score screen: score lines shown one by one (odometer style), then the total fills the
## speedometer: needle from left to right, a full sweep = one level gained (gear change), and so on.
## Data from StatsManager.get_raid_score() and XPManager.add_raid_xp(). Every sfx is optional

enum Phase { LINES, TOTAL, DOLLARS, NEEDLE, DONE }

@export_group("SFX (FMOD)")
@export var line_event_path : String = "event:/SX/Int/Items/sx_uni_int_item_4_pick_up"
@export var line_quantity_event_path : String = "event:/SX/Int/Items/sx_uni_int_item_5_pick_up"
@export var total_event_path : String = "event:/SX/Npc/Zombie/sx_uni_npc_zombie_punch_in_the_air"
@export var blood_event_path : String = "event:/In-game/sx_uni_ui_scoring_blood"
@export var xp_event_path : String = "event:/In-game/sx_uni_ui_scoring_xp"
## Pitch parameters to come from the sound designer (empty = played without parameter). Value sent = progress 0..1
@export var blood_count_parameter : String = ""
@export var xp_count_parameter : String = ""
## Seconds between two ticks of the blood counter / the XP needle: a rhythm, not a buzz
@export var count_tick_interval : float = 0.06

@export_group("TIMING")
@export var step_delay : float = 0.25         # min seconds between two displays (the only wait without sfx)
@export var needle_fill_speed : float = 0.6   # share of a level per second
@export var gear_change_pause : float = 0.25  # needle held at the left after a level up
@export var needle_drop_speed : float = 3.0   # share of a level per second when the needle falls back (gear change)
@export var dollar_count_duration : float = 1.0  # seconds for the dollars to count up from 0

@export_group("SPEEDOMETER")
@export var needle_min_degrees : float = -120.0  # 0 % of a level
@export var needle_max_degrees : float = 120.0   # 100 % of a level

@onready var stat_template : HBoxContainer = $Stats/EndGameStats/Stat
@onready var total_row : HBoxContainer = $Stats/EndGameStats/Total
@onready var needle : Control = $Speedometer/Needle
@onready var level_nb: Label = $Speedometer/VBoxContainer/Levels/LevelNb
@onready var ok_button : Button = $VBoxContainer/Ok
@onready var upgrades_nb: Label = $Speedometer/VBoxContainer/Upgrades/UpgradesNb

var score : Dictionary = {}
var segments : Array[Dictionary] = []
var line_rows : Array[HBoxContainer] = []
var phase : Phase = Phase.LINES
var upgrades : int = 0

# ---- Lines ----
var line_index : int = 0
var line_step : int = 0                          # 0 = quantity to show, 1 = score to show
var wait_left : float = 0.0

# ---- Needle ----
var segment_index : int = 0
var needle_ratio : float = 0.0
var consumed_xp : float = 0.0                    # XP of the segments already swept

var line_sound : FmodEventDescription = null
var line_quantity_sound : FmodEventDescription = null
var total_sound : FmodEventDescription = null
var blood_sound : FmodEventDescription = null
var xp_sound : FmodEventDescription = null
var needle_dropping : bool = false
var last_tick_ms : int = -100000
var shown_blood : int = -1
var tick_parameters : Dictionary[String, float] = {}  # reused for every tick: no allocation

# ---- Dollars ----
var dollars_earned : int = 0
var dollars_elapsed : float = 0.0
@export var dollars_row : HBoxContainer

func _ready() -> void:
	BloodBars.hide()
	stat_template.hide()
	ok_button.disabled = true
	line_sound = AudioMaster.get_event_description(line_event_path)
	if !line_quantity_event_path.is_empty():
		line_quantity_sound = AudioMaster.get_event_description(line_quantity_event_path)
	total_sound = AudioMaster.get_event_description(total_event_path)
	blood_sound = AudioMaster.get_event_description(blood_event_path)
	xp_sound = AudioMaster.get_event_description(xp_event_path)
	upgrades = 0
	upgrades_nb.text = str(upgrades)

	score = StatsManager.get_raid_score()
	segments = XPManager.add_raid_xp(score["total"])
	dollars_earned = roundi(score["total"] * StatsManager.score_settings.dollars_per_point)
	InventoryManager.blood_tank_q += dollars_earned
	BloodBars.update_blood_tank()


	_build_lines()
	_reset_total_row()
	_build_dollars_row()
	needle_ratio = segments[0]["from"]
	_set_needle(needle_ratio)
	level_nb.text = str(segments[0]["level"])



# ---------------- INPUT ----------------

func _input(event : InputEvent) -> void:
	if phase == Phase.LINES and event.is_action_pressed("ui_accept"):
		_skip_line()
		get_viewport().set_input_as_handled()
	elif phase == Phase.DOLLARS and event.is_action_pressed("ui_accept"):
		# The count ends at once
		dollars_elapsed = dollar_count_duration
		get_viewport().set_input_as_handled()


func _on_ok_pressed() -> void:
	SceneManager.load_level(SceneManager.SCENES.CAR_LEVELUP)


# ---------------- SEQUENCE ----------------

func _process(delta : float) -> void:
	wait_left -= delta
	match phase:
		Phase.LINES:
			_process_lines()
		Phase.TOTAL:
			if _step_done():
				_start_dollars()
		Phase.DOLLARS:
			_process_dollars(delta)
		Phase.NEEDLE:
			_process_needle(delta)


func _step_done() -> bool:
	return wait_left <= 0.0


## The step lasts as long as its sound (at least step_delay). null = silent step
func _start_step(description : FmodEventDescription) -> void:
	wait_left = step_delay
	if description == null:
		return
	AudioMaster.play_event(description)
	wait_left = maxf(step_delay, description.get_length() / 1000.0)


func _process_lines() -> void:
	if !_step_done():
		return
	if line_index >= line_rows.size():
		_show_total()
		return
	var row : HBoxContainer = line_rows[line_index]
	var line : Dictionary = score["lines"][line_index]
	if line_step == 0:
		_label(row, "Quantity").text = str(line["count"])
		_start_step(line_quantity_sound)  # silent step while the placeholder path is empty
		line_step = 1
	else:
		_label(row, "Score").text = str(line["subtotal"])
		_start_step(line_sound)
		line_step = 0
		line_index += 1


func _skip_line() -> void:
	if line_index >= line_rows.size():
		return
	var row : HBoxContainer = line_rows[line_index]
	var line : Dictionary = score["lines"][line_index]
	_label(row, "Quantity").text = str(line["count"])
	_label(row, "Score").text = str(line["subtotal"])
	line_index += 1
	line_step = 0
	wait_left = 0.0


func _show_total() -> void:
	phase = Phase.TOTAL
	var multiplier : float = score["combo_multiplier"] * score["extra_multiplier"]
	# subtotal x multiplier = total, only when there is a multiplier
	var has_multiplier : bool = !is_equal_approx(multiplier, 1.0)
	for label_name : String in ["Quantity", "Multiply", "Points", "Equal"]:
		_label(total_row, label_name).modulate.a = 1.0 if has_multiplier else 0.0
	_label(total_row, "Quantity").text = str(score["subtotal"])
	_label(total_row, "Points").text = String.num(multiplier, 2)
	_label(total_row, "Score").text = str(score["total"])
	print("total sound | found: ", total_sound != null, " | 3D: ", total_sound.is_3d() if total_sound != null else false, " | length ms: ", total_sound.get_length() if total_sound != null else -1)  # TEMP debug
	_start_step(total_sound)



func _process_needle(delta : float) -> void:
	if needle_dropping:
		needle_ratio = maxf(needle_ratio - needle_drop_speed * delta, 0.0)
		_set_needle(needle_ratio)
		if needle_ratio <= 0.0:
			needle_dropping = false
			wait_left = gear_change_pause
		return
	if wait_left > 0.0:
		return  # gear change pause
	var segment : Dictionary = segments[segment_index]
	var level_xp : float = XPManager.xp_levels[segment["level"]]
	needle_ratio = minf(needle_ratio + needle_fill_speed * delta, segment["to"])
	_set_needle(needle_ratio)
	_set_total_left(score["total"] - consumed_xp - (needle_ratio - segment["from"]) * level_xp)
	_play_count_tick(xp_sound, xp_count_parameter, needle_ratio)
	if needle_ratio < segment["to"]:
		return
	consumed_xp += (segment["to"] - segment["from"]) * level_xp
	segment_index += 1
	if segment["level_up"]:
		level_nb.text = str(segment["level"] + 1)
		upgrades += 1
		upgrades_nb.text = str(upgrades)
		# The needle falls back to the left before the next level
		needle_dropping = true
		return
	if segment_index >= segments.size():
		_finish()


func _finish() -> void:
	phase = Phase.DONE
	_set_total_left(0.0)
	ok_button.disabled = false
	ok_button.grab_focus()
	GuideManager.play(&"score", [
		{"text": "GUIDE_SCORE_LEVELS", "target": $Speedometer},
	])

# ---------------- DISPLAY ----------------

func _build_lines() -> void:
	var rows_parent : Node = stat_template.get_parent()
	var lines : Array = score["lines"]
	for i : int in lines.size():
		var line : Dictionary = lines[i]
		var row : HBoxContainer = stat_template.duplicate() as HBoxContainer
		rows_parent.add_child(row)
		rows_parent.move_child(row, stat_template.get_index() + 1 + i)
		row.show()
		_label(row, "Key").text = "%s :" % tr(line["key"])
		_label(row, "Points").text = str(line["points"])
		_label(row, "Quantity").text = ""
		_label(row, "Score").text = ""
		line_rows.append(row)


## Dedicated dollars row of the scene: total x rate = dollars, hidden until its turn
func _build_dollars_row() -> void:
	_label(dollars_row, "Key").text = "%s :" % tr("SCORE_DOLLARS")
	_label(dollars_row, "Quantity").text = str(score["total"])
	_label(dollars_row, "Points").text = String.num(StatsManager.score_settings.dollars_per_point, 2)
	_label(dollars_row, "Score").text = ""
	dollars_row.hide()


func _start_dollars() -> void:
	phase = Phase.DOLLARS
	dollars_elapsed = 0.0
	dollars_row.show()


## Blood counting up from 0: a tick each time the number goes up, then a short pause before the needle
func _process_dollars(delta : float) -> void:
	dollars_elapsed += delta
	var ratio : float = 1.0
	if dollar_count_duration > 0.0:
		ratio = minf(dollars_elapsed / dollar_count_duration, 1.0)
	var blood_shown : int = roundi(dollars_earned * ratio)
	_label(dollars_row, "Score").text = str(blood_shown)
	if blood_shown != shown_blood:
		shown_blood = blood_shown
		_play_count_tick(blood_sound, blood_count_parameter, ratio)
	if ratio < 1.0:
		return
	# The needle phase waits wait_left first (same pause as a gear change)
	wait_left = step_delay
	phase = Phase.NEEDLE


func _reset_total_row() -> void:
	_label(total_row, "Key").text = "%s :" % tr("SCORE_TOTAL")
	for label_name : String in ["Quantity", "Multiply", "Points", "Equal"]:
		_label(total_row, label_name).modulate.a = 0.0
	_label(total_row, "Score").text = ""


func _set_total_left(xp_left : float) -> void:
	_label(total_row, "Score").text = str(maxi(roundi(xp_left), 0))


func _set_needle(ratio : float) -> void:
	needle.rotation_degrees = lerpf(needle_min_degrees, needle_max_degrees, ratio)


func _label(row : HBoxContainer, label_name : String) -> Label:
	return row.get_node(label_name) as Label




## Counter tick (blood, XP needle), rate limited.
## progress 0..1 goes to the pitch parameter once the sound designer adds it
func _play_count_tick(description : FmodEventDescription, parameter_name : String, progress : float) -> void:
	if description == null:
		return
	var now_ms : int = Time.get_ticks_msec()
	if now_ms - last_tick_ms < int(count_tick_interval * 1000.0):
		return
	last_tick_ms = now_ms
	if parameter_name.is_empty():
		AudioMaster.play_event(description)
		return
	tick_parameters.clear()
	tick_parameters[parameter_name] = clampf(progress, 0.0, 1.0)
	FmodServer.play_one_shot_using_event_description_with_params(description, tick_parameters)
