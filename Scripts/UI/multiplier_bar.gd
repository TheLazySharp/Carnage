class_name ComboBar
extends TextureProgressBar
## Combo multiplier bar. The textures hold the segments of the absolute cap (x14);
## only the bottom segments up to the current max are shown, so the bar is full at max.
## The bar grows upward when the max rises; Max (child of this node) follows its top.
## A fractional max rounds up: its last segment fills when the max is reached

@export var absolute_max_multiplier: float = 14.0     # textures drawn for x1 -> x14 (13 segments)
@export var segment_height: int = 8                   # height of one segment in the textures
@export var steps_container: Container                # Steps (VBoxContainer: first child = top step)
@export var max_animation_player: AnimationPlayer
@export var max_on_animation: StringName = &"max_on"
@export var max_off_animation: StringName = &"RESET"
@export_group("Step animations")
@export var tier_last_steps: PackedInt32Array = PackedInt32Array([2, 4, 6, 8, 10, 12, 13])  # last step (1 = bottom) of each color tier
@export var tier_filling_animations: Array[StringName] = [&"combobar_step01-02", &"combobar_step03-04", &"combobar_step05-06", &"combobar_step07-08", &"combobar_step09-10", &"combobar_step11-12", &"combobar_step13"]  # looping animation of the segment being filled
@export var step_idle_animation: StringName = &"RESET"  # empty or filled segment (the filled color comes from the fill texture)

var step_nodes: Array[Control] = []            # index 0 = bottom step
var step_players: Array[AnimationPlayer] = []  # index 0 = bottom step
var under_atlas: AtlasTexture = null           # bottom crop of the full under texture
var progress_atlas: AtlasTexture = null        # bottom crop of the full progress texture
var bar_bottom_y: float = 0.0                  # the bar grows upward from this line
var segment_count: int = -1                    # segments shown (current max - 1, rounded up)
var step_offset: int = 0                       # hidden bottom steps: visible step 0 = physical step step_offset
var filled_step_count: int = 0
var next_step_index: int = -1                  # blinking step, -1 = none
var is_at_max: bool = false


func _ready() -> void:
	min_value = 0.0
	bar_bottom_y = position.y + size.y
	# The full textures are cropped from the bottom through atlas regions
	if texture_under != null:
		under_atlas = AtlasTexture.new()
		under_atlas.atlas = texture_under
		texture_under = under_atlas
	if texture_progress != null:
		progress_atlas = AtlasTexture.new()
		progress_atlas.atlas = texture_progress
		texture_progress = progress_atlas
	if steps_container != null:
		# Container order is top to bottom: reverse it so index 0 is the bottom step
		var children: Array[Node] = steps_container.get_children()
		children.reverse()
		for child: Node in children:
			step_nodes.append(child as Control)
			step_players.append(child.get_node_or_null("AnimationPlayer") as AnimationPlayer)


func set_multiplier(multiplier: float, combo_max: float) -> void:
	if not is_node_ready():
		return
	var max_segments: int = roundi(absolute_max_multiplier - 1.0)
	var new_count: int = clampi(ceili(combo_max - 1.0 - 0.001), 0, max_segments)
	var new_at_max: bool = new_count > 0 and multiplier >= combo_max - 0.001
	var new_filled_count: int = new_count if new_at_max else clampi(floori(multiplier - 1.0 + 0.001), 0, new_count)
	# The segment being filled is the first empty one (none at max)
	var new_next: int = new_filled_count if not new_at_max and new_filled_count < new_count else -1
	var count_changed: bool = new_count != segment_count
	if not count_changed and new_filled_count == filled_step_count and new_at_max == is_at_max:
		return
	if count_changed:
		segment_count = new_count
		_apply_layout()
		# New layout: every step restarts idle
		for step_player: AnimationPlayer in step_players:
			if step_player != null and step_player.has_animation(step_idle_animation):
				step_player.play(step_idle_animation)
		next_step_index = -1
	value = new_filled_count
	# Only the segment being filled is animated; filled and empty ones stay idle
	if new_next != next_step_index:
		_play_step(next_step_index, step_idle_animation)
		_play_step(new_next, _tier_animation(tier_filling_animations, new_next))
		next_step_index = new_next
	if new_at_max != is_at_max:
		_play_max(max_on_animation if new_at_max else max_off_animation)
	filled_step_count = new_filled_count
	is_at_max = new_at_max


## Shows only the top segment_count segments (the max shape stays on top); the bar keeps its bottom line
func _apply_layout() -> void:
	visible = segment_count > 0
	if segment_count == 0:
		return
	var bar_height: int = segment_count * segment_height
	if under_atlas != null:
		under_atlas.region = Rect2(0.0, 0.0, under_atlas.atlas.get_width(), bar_height)
	if progress_atlas != null:
		progress_atlas.region = Rect2(0.0, 0.0, progress_atlas.atlas.get_width(), bar_height)
	max_value = segment_count
	size.y = bar_height
	position.y = bar_bottom_y - bar_height
	# The bottom steps are hidden (the VBox collapses them, the top ones slide down)
	step_offset = roundi(absolute_max_multiplier - 1.0) - segment_count
	for physical_index: int in step_nodes.size():
		if step_nodes[physical_index] != null:
			step_nodes[physical_index].visible = physical_index >= step_offset


## Animation of the color tier of the segment shown at this step (tiers counted on the full texture, 1 = bottom)
func _tier_animation(tier_animations: Array[StringName], step_index: int) -> StringName:
	if step_index < 0 or tier_animations.is_empty():
		return &""
	var step_number: int = step_index + step_offset + 1
	var tier_index: int = tier_last_steps.size() - 1
	for candidate_tier: int in tier_last_steps.size():
		if step_number <= tier_last_steps[candidate_tier]:
			tier_index = candidate_tier
			break
	return tier_animations[mini(tier_index, tier_animations.size() - 1)]


## step_index counts visible steps from the bottom of the bar
func _play_step(step_index: int, animation_name: StringName) -> void:
	if step_index < 0:
		return
	var physical_index: int = step_index + step_offset
	if physical_index >= step_players.size():
		return
	var step_player: AnimationPlayer = step_players[physical_index]
	if step_player != null and step_player.has_animation(animation_name):
		step_player.play(animation_name)


func _play_max(animation_name: StringName) -> void:
	if max_animation_player != null and max_animation_player.has_animation(animation_name):
		max_animation_player.play(animation_name)

## Number (1 = bottom of the full bar) of the segment being filled; at max, the top segment. 0 = no bar
func get_filling_segment_number() -> int:
	if segment_count <= 0:
		return 0
	if next_step_index >= 0:
		return step_offset + next_step_index + 1
	return step_offset + segment_count
