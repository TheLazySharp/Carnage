class_name FrostRenderer
extends Node2D
## FREEZE status visuals: ground frost, frost on the body, ice crystals.
## One canvas item per sprite layer and one shared emitter, whatever the number of frozen enemies.
## The Sprite2D placed under Under / Over are only a layout: read once (position, scale, frame), then hidden.
## Driven by EnemiesMultiMeshRenderer, so the frost moves in the same step as the enemy sprites.

@export_group("SPRITES")
## ON: each enemy shifts the frames chosen by the artist, so the horde does not repeat the same marks
@export var randomize_frames: bool = true
## Same z as the corpses: above them (tree order), below the living enemies
@export var under_z_index: int = -1
## The frost fades during the last seconds of the status (s)
@export var fade_out_duration: float = 0.4

@export_group("CRYSTALS")
## Crystals alive at the same time on each frozen enemy
@export var crystals_per_enemy: int = 3
## Above this number of visible frozen enemies, they share the same particle budget
@export var max_crystal_enemies: int = 64
## Half size of the emission square around each enemy (px)
@export var crystal_spread: float = 10.0

const VIEW_MARGIN: float = 64.0
## Unused emission points are sent far away: the density per enemy stays constant
const PARKED_POINT: Vector2 = Vector2(-100000.0, -100000.0)

@onready var under: Node2D = $Under
@onready var over: Node2D = $Over
@onready var crystals: CPUParticles2D = $Crystals

var frozen_enemies: Array[Enemy] = []
var visible_positions: PackedVector2Array = PackedVector2Array()
var crystal_points: PackedVector2Array = PackedVector2Array()
var crystals_speed_scale: float = 1.0
var has_drawn: bool = false

var under_item: RID
var over_item: RID
var under_rid: RID
var over_rid: RID
# One entry per mark (= per Sprite2D placed by the artist)
var under_rects: Array[Rect2] = []
var over_rects: Array[Rect2] = []
var under_frames: PackedInt32Array = PackedInt32Array()
var over_frames: PackedInt32Array = PackedInt32Array()
# One entry per frame of the sheet
var under_cells: Array[Rect2] = []
var over_cells: Array[Rect2] = []


func _ready() -> void:
	global_transform = Transform2D.IDENTITY
	under.z_index = under_z_index
	under_item = under.get_canvas_item()
	over_item = over.get_canvas_item()
	under_frames = read_layout(under, under_rects, under_cells)
	over_frames = read_layout(over, over_rects, over_cells)
	under_rid = get_layer_texture(under)
	over_rid = get_layer_texture(over)
	setup_crystals()
	SignalManager.game_paused.connect(_on_game_paused)
	print("FrostRenderer marks: under=", under_rects.size(), " over=", over_rects.size(), " z=", z_index)


## Reads the Sprite2D of a layer: fills rects (one per sprite) and cells (one per sheet frame),
## returns the frame of each sprite. All the sprites of a layer must share the same texture.
func read_layout(layer: Node2D, rects: Array[Rect2], cells: Array[Rect2]) -> PackedInt32Array:
	var frames: PackedInt32Array = PackedInt32Array()
	var layer_texture: Texture2D = null
	for child: Node in layer.get_children():
		var sprite: Sprite2D = child as Sprite2D
		if sprite == null or sprite.texture == null:
			continue
		sprite.visible = false
		var cell_size: Vector2 = sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
		if layer_texture == null:
			layer_texture = sprite.texture
			for frame: int in sprite.hframes * sprite.vframes:
				@warning_ignore("integer_division")
				cells.append(Rect2(Vector2(frame % sprite.hframes, frame / sprite.hframes) * cell_size, cell_size))
		elif sprite.texture != layer_texture:
			push_warning("FrostRenderer: " + sprite.name + " does not use the same texture as the other sprites of " + layer.name + ", ignored")
			continue
		var mark_size: Vector2 = cell_size * sprite.scale.abs()
		rects.append(Rect2(sprite.position - mark_size * 0.5, mark_size))
		frames.append(sprite.frame)
	return frames


func get_layer_texture(layer: Node2D) -> RID:
	for child: Node in layer.get_children():
		var sprite: Sprite2D = child as Sprite2D
		if sprite != null and sprite.texture != null:
			return sprite.texture.get_rid()
	return RID()


## The look (texture, speed, gravity, curves, colors) stays the one set in the editor.
## Only the emission is overridden: one shared emitter, fed with the frozen enemies positions.
func setup_crystals() -> void:
	crystals.emitting = false
	crystals.global_transform = Transform2D.IDENTITY
	crystals.local_coords = false
	crystals.one_shot = false
	crystals.explosiveness = 0.0
	crystals.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINTS
	crystals.amount = maxi(crystals_per_enemy * max_crystal_enemies, 1)
	crystals_speed_scale = crystals.speed_scale
	crystal_points.resize(max_crystal_enemies)
	crystal_points.fill(PARKED_POINT)


## Called by the enemy when it gets the FREEZE status.
## No remove function: update_frost() drops the enemies that are not frozen anymore.
func add_enemy(enemy: Enemy) -> void:
	if enemy.frost_seed >= 0:
		return  # already displayed
	enemy.frost_seed = randi() & 0xFFFF
	frozen_enemies.append(enemy)


func update_frost() -> void:
	if frozen_enemies.is_empty() and !has_drawn:
		return
	RenderingServer.canvas_item_clear(under_item)
	RenderingServer.canvas_item_clear(over_item)
	visible_positions.clear()

	var view_rect: Rect2 = (get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(VIEW_MARGIN)
	var fade_duration: float = maxf(fade_out_duration, 0.001)

	for i: int in range(frozen_enemies.size() - 1, -1, -1):
		if !is_instance_valid(frozen_enemies[i]):
			frozen_enemies.remove_at(i)
			continue
		var enemy: Enemy = frozen_enemies[i]
		if !enemy.is_frozen:
			enemy.frost_seed = -1
			frozen_enemies.remove_at(i)
			continue
		var enemy_position: Vector2 = enemy.global_position
		if enemy.mm_index < 0 or !view_rect.has_point(enemy_position):
			continue

		visible_positions.append(enemy_position)
		var frost_scale: float = enemy.enemy.frost_scale
		var frost_color: Color = Color(1.0, 1.0, 1.0, clampf(enemy.status_time_left / fade_duration, 0.0, 1.0))
		var frame_shift: int = enemy.frost_seed >> 2 if randomize_frames else 0

		# Ground frost: whole layout on a random quarter turn, hidden while the enemy is thrown in the air
		if !under_rects.is_empty() and enemy.air_duration <= 0.0:
			var under_rotation: float = PI * 0.5 * (enemy.frost_seed & 3)
			RenderingServer.canvas_item_add_set_transform(under_item, Transform2D(under_rotation, Vector2(frost_scale, frost_scale), 0.0, enemy_position))
			for mark: int in under_rects.size():
				RenderingServer.canvas_item_add_texture_rect_region(under_item, under_rects[mark], under_rid,
					under_cells[(under_frames[mark] + frame_shift) % under_cells.size()], frost_color)

		# Body frost: follows the sprite rotation and the fake flight (scale arc + spin)
		if !over_rects.is_empty():
			var over_rotation: float = enemy.mm_pool.instance_rotations[enemy.mm_index] + enemy.air_spin_angle
			var over_scale: float = frost_scale * enemy.air_scale
			RenderingServer.canvas_item_add_set_transform(over_item, Transform2D(over_rotation, Vector2(over_scale, over_scale), 0.0, enemy_position))
			for mark: int in over_rects.size():
				RenderingServer.canvas_item_add_texture_rect_region(over_item, over_rects[mark], over_rid,
					over_cells[(over_frames[mark] + frame_shift) % over_cells.size()], frost_color)

	has_drawn = !visible_positions.is_empty()
	update_crystals()


func update_crystals() -> void:
	var visible_count: int = visible_positions.size()
	if visible_count == 0:
		crystals.emitting = false
		return
	for slot: int in max_crystal_enemies:
		var source: int = slot if visible_count <= max_crystal_enemies else randi() % visible_count
		if source >= visible_count:
			crystal_points[slot] = PARKED_POINT
			continue
		crystal_points[slot] = visible_positions[source] + Vector2(
			randf_range(-crystal_spread, crystal_spread),
			randf_range(-crystal_spread, crystal_spread))
	crystals.emission_points = crystal_points
	if !crystals.emitting:
		crystals.emitting = true


func _on_game_paused(game_on_pause: bool) -> void:
	crystals.speed_scale = 0.0 if game_on_pause else crystals_speed_scale
