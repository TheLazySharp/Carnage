class_name ManeuverList
extends Container
## Last maneuvers, newest on top. The lines are fixed slots with a fixed style per slot:
## a new maneuver shifts the texts down one slot. Lines disappear oldest first
## after a delay without maneuver

@export var entry_labels: Array[Label] = []           # the maneuver lines, top (newest) to bottom
@export_group("Style")
@export var hud: BloodHud                             # owns the blue scale (multiplier bar colors)
@export var newest_font_size: int = 0                 # 0 = keep the scene font size
@export_range(0.0, 1.0) var oldest_alpha: float = 0.35    # opacity of the last line (the newest is opaque)
@export var locked_color: Color = Color(0.55, 0.55, 0.55)
@export_group("Timing")
@export var first_hide_delay: float = 5.0             # without maneuver, the oldest line goes after this
@export var next_hide_delay: float = 3.0              # then one more line every this many seconds

const JUICE = preload("uid://dbohpdgym7v6q")

var slot_colors: PackedColorArray = PackedColorArray()
var entry_texts: PackedStringArray = PackedStringArray()
var entry_locked: Array[bool] = []
var visible_count: int = 0
var hide_timer: Timer = null
var pop_tween: Tween = null
var amplify_key_pending: String = ""


func _ready() -> void:
	var entry_count: int = entry_labels.size()
	slot_colors.resize(entry_count)
	entry_texts.resize(entry_count)
	entry_locked.resize(entry_count)
	entry_locked.fill(false)
	# Newest line: max color. Older lines: blue scale from brightest to darkest,
	# evenly picked when there are fewer lines than colors
	var blue_scale: PackedColorArray = hud.get_blue_scale() if hud != null else PackedColorArray([Color.WHITE])
	for slot_index: int in entry_count:
		var label: Label = entry_labels[slot_index]
		var depth_ratio: float = float(slot_index) / float(maxi(entry_count - 1, 1))
		if slot_index == 0:
			slot_colors[slot_index] = hud.color_max if hud != null else Color.WHITE
			if newest_font_size > 0:
				label.add_theme_font_size_override("font_size", newest_font_size)
		else:
			var gradient_ratio: float = float(slot_index - 1) / float(maxi(entry_count - 2, 1))
			var scale_index: int = blue_scale.size() - 1 - roundi(gradient_ratio * (blue_scale.size() - 1))
			slot_colors[slot_index] = blue_scale[scale_index]
		label.modulate.a = lerpf(1.0, oldest_alpha, depth_ratio)
		label.pivot_offset_ratio = Vector2(0.5, 0.5)  # the pop grows from the centre, whatever the text length
		label.visible = false
	hide_timer = Timer.new()
	hide_timer.one_shot = true
	hide_timer.timeout.connect(_on_hide_timer_timeout)
	add_child(hide_timer)
	SignalManager.maneuver_locked.connect(_on_maneuver_locked)
	SignalManager.maneuver_rated.connect(_on_maneuver_rated)
	SignalManager.charm_triggered.connect(_on_charm_triggered)
	SignalManager.game_paused.connect(_on_game_paused)


## The ComboManager rated the maneuver: DASH / PERFECT HIT prefixes, drift charge as ! / !! / !!!
func _on_maneuver_rated(maneuver_type: ManeuverManager.Type, drift_level: int, is_amplified: bool, perfect_hit: bool) -> void:
	# The loop (car ultimate) is not listed
	if maneuver_type == ManeuverManager.Type.LOOP:
		return
	var label_text: String = LoadoutManager.get_maneuver_display_name(maneuver_type)
	if perfect_hit:
		label_text = "%s  %s" % [tr("MANEUVER_PERFECT_HIT"), label_text]
	if is_amplified:
		# Amplified by a charm instead of the dash: the charm word
		var amplify_key: String = "MANEUVER_DASH" if amplify_key_pending.is_empty() else amplify_key_pending
		label_text = "%s  %s" % [tr(amplify_key), label_text]
	amplify_key_pending = ""
	# One ! per drift charge tier reached (no charge = nothing)
	if drift_level > 0:
		label_text += " " + "!".repeat(drift_level)
	_push_entry(label_text, false)


func _on_maneuver_locked(maneuver_type: ManeuverManager.Type) -> void:
	_push_entry("%s  LOCKED" % LoadoutManager.get_maneuver_display_name(maneuver_type), true)


func _on_charm_triggered(ref: int) -> void:
	if ref == ShopManager.CONST_REFS.Charm_dices:
		amplify_key_pending = "MANEUVER_LUCKY"
	elif ref == ShopManager.CONST_REFS.Charm_Syringe:
		amplify_key_pending = "MANEUVER_ADRENALINE"


func _on_game_paused(game_on_pause: bool) -> void:
	hide_timer.paused = game_on_pause


## New line on top: every text moves down one slot, the oldest drops out when the list is full
func _push_entry(label_text: String, is_locked: bool) -> void:
	var entry_count: int = entry_labels.size()
	if entry_count == 0:
		return
	for slot_index: int in range(entry_count - 1, 0, -1):
		entry_texts[slot_index] = entry_texts[slot_index - 1]
		entry_locked[slot_index] = entry_locked[slot_index - 1]
	entry_texts[0] = label_text
	entry_locked[0] = is_locked
	visible_count = mini(visible_count + 1, entry_count)
	_refresh_labels()
	_pop()
	# Every maneuver restarts the delay for the whole list
	hide_timer.start(first_hide_delay)


func _refresh_labels() -> void:
	for slot_index: int in entry_labels.size():
		var label: Label = entry_labels[slot_index]
		var is_shown: bool = slot_index < visible_count
		label.visible = is_shown
		if not is_shown:
			continue
		label.text = entry_texts[slot_index]
		label.add_theme_color_override("font_color", locked_color if entry_locked[slot_index] else slot_colors[slot_index])


## The newest line pops: big then back to size, in real time (the hit stop does not freeze it)
func _pop() -> void:
	var newest_label: Label = entry_labels[0]
	if pop_tween != null:
		pop_tween.kill()
	newest_label.scale = Vector2.ONE * JUICE.maneuver_name_pop_scale
	pop_tween = create_tween().set_ignore_time_scale(true)
	pop_tween.tween_property(newest_label, "scale", Vector2.ONE, JUICE.maneuver_name_pop_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The oldest visible line goes; the next one follows after next_hide_delay
func _on_hide_timer_timeout() -> void:
	if visible_count == 0:
		return
	visible_count -= 1
	entry_labels[visible_count].visible = false
	if visible_count > 0:
		hide_timer.start(next_hide_delay)
